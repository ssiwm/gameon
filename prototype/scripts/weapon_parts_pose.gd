extends RefCounted
## Mechanika widocznej broni TPP: części ruszają się razem z dłonią (zamek, spust, pompka, magazynek, zbiornik HKM-9, gumy CIĘGNO-6, łamana
## lufa GNIEW-4 z zawiasem na krawędzi bębna, cewki WIDMO-1; pusty magazynek wypada przy EMPTY, zacięcie CLEAR dobija magazynek i przeładowuje
## rączką). Część z rusznikarni, która zastępuje ruchomy podzespół (meta `replaces` z GunModel.build), rusza się tak jak on.
## Osobne instancje dla obrazu i mapy normalnych; brak zmian amunicji lub kolizji.

const GunModel := preload("res://scripts/gun_model.gd")
const Props := preload("res://scripts/char_props.gd")
const GNIEW_HINGE := Vector3(0.260, 0.106, 0.0) ## zawias łamanej lufy GNIEW-4 na dolnej krawędzi przedniej ściany bębna
const MOVING := ["mag", "tank", "bolt", "trigger", "pump", "bands", "tube", "foregrip", "coils"]     ## podzespoły, które się ruszają
## Przednie zaczepy gum CIĘGNO-6 na prawym boku broni (lewy = odbicie w z), zmierzone na siatce modelu: fabryczne i części, które je zastępują.
const BAND_MOUNTS := {
	"": [Vector3(0.775, 0.133, 0.027), Vector3(0.775, 0.108, 0.027)],
	"c6_bands": [Vector3(0.785, 0.148, 0.027), Vector3(0.795, 0.130, 0.027), Vector3(0.795, 0.107, 0.027)],
}
const BAND_KNOT := Vector3(0.46, 0.131, 0.036)   ## węzeł linek za gumami w spoczynku; z — tuż za ścianką łoża (0,026) z zapasem na grubość gumy
## Środek lewej dłoni względem środka magazynka, który trzyma (m, układ broni): łukowy magazynek i długi magazynek LR-7 z lewego boku,
## bębny, zbiornik i ogniwa od spodu. Z tego samego punktu idzie poza dłoni (char3d.gd `_left_path`).
const MAG_PALM := {
	"m83": Vector3(0.022, -0.052, -0.014), "lr7": Vector3(-0.088, -0.060, -0.021),
	"sokol6": Vector3(0.025, -0.101, 0.0), "spread12": Vector3(0.024, -0.082, 0.0),
	"hkm9": Vector3(-0.020, -0.059, 0.0), "widmo1": Vector3(0.0, -0.054, 0.0),
}
const NEW_MAG := 0.37                            ## faza przeładowania z pustego, w której dłoń wyjmuje z ładownicy pełny magazynek
const P64_SEAT := Vector3(-0.002, 0.050, 0.0)    ## stopka wsuniętego magazynka P-64
const P64_RAKE := -16.0                          ## °: pochylenie magazynka w chwycie P-64
const P64_MAG_UP := 0.0465                       ## m: od stopki (część modelu broni) do środka całego magazynka
const P64_SLIP := 0.082                          ## m: tyle magazynek wysuwa się z chwytu, zanim wypadnie
const BAND_TOP := 0.166                          ## m — wysokość poprzeczki naciągu (nad bełtem na łożu)

var _root: Node3D
var _gun_key := ""
var _is_gniew := false
var _parts: Array[Node3D] = []
var _rest: Array[Transform3D] = []
var _kind: Array[String] = []        ## podzespół każdej części z `_parts` (nazwa z MOVING), ustalony przy podpięciu
var _mag: Array[Node3D] = []
var _mag_center: Array[Vector3] = []
var _port_open: Node3D
var _bolt_face: Node3D
var _jam_casing: Node3D
var _srut_port: Node3D
var _srut_bolt: Node3D
var _srut_lifter: Node3D
var _hkm9_hose: Node3D
var _tank_side := 0.0                ## m — bok zbiornika (króciec węża HKM-9), z obrysu założonego zbiornika
var _widmo_arcs: Array[Node3D] = []
var _ciegno_bolt: Node3D
var _bands_part := ""                ## część zamiast fabrycznych gum CIĘGNO-6 (klucz BAND_MOUNTS)
var _band_links: Array[Node3D] = []  ## naciągnięte gumy, po dwie (prawa, lewa) na każdy zaczep z BAND_MOUNTS
var _band_bar: Node3D
var _band_reel: Node3D
var _p64_barrel: Node3D
var _p64_chamber: Node3D
var _gniew_breech: Node3D
var _gniew_tube_lug: Node3D
var _mag_dropped := false
var mag_dropped_seq := 0
var mag_drop_xform := Transform3D.IDENTITY

## Podpina części modelu `gun`; `key` — klucz broni ("" = z nazw węzłów).
func bind(gun: Node3D, key := "") -> void:
	_root = gun
	_gun_key = key
	_is_gniew = false
	_parts.clear()
	_rest.clear()
	_kind.clear()
	_mag.clear()
	_mag_center.clear()
	_port_open = null
	_bolt_face = null
	_jam_casing = null
	_srut_port = null
	_srut_bolt = null
	_srut_lifter = null
	_hkm9_hose = null
	_widmo_arcs.clear()
	_ciegno_bolt = null
	_bands_part = ""
	_band_links.clear()
	_band_bar = null
	_band_reel = null
	_p64_barrel = null
	_p64_chamber = null
	_gniew_breech = null
	_gniew_tube_lug = null
	_mag_dropped = false
	for node in gun.find_children("*__*", "Node3D", true, false):
		var nm := String(node.name)
		if _gun_key == "" and nm.begins_with("gun_"):
			_gun_key = nm.get_slice("__", 0).trim_prefix("gun_")
		_bind_part(node, nm.get_slice("__", 1))
	for node in gun.get_children():
		if node is Node3D:
			for kind in node.get_meta("replaces", []):
				_bind_part(node, String(kind))
			if String(node.get_meta("part", "")) == "g4_loader":     # ładownik wisi pod rurą i łamie się razem z nią
				_bind_part(node, "foregrip")
	_is_gniew = _gun_key == "gniew4"
	_build_mechanical_details()

func _bind_part(node: Node3D, kind: String) -> void:
	if kind not in MOVING:
		return
	_parts.append(node)
	_rest.append(node.transform)
	_kind.append(kind)
	if kind in ["mag", "tank"]:
		var box := GunModel.bounds(node)
		_mag.append(node)
		_mag_center.append(box.get_center())
		_tank_side = box.end.z
	elif kind == "bands":
		_bands_part = String(node.get_meta("part", ""))

## Broń, której nikt nie trzyma (na plecach, w kaburze): ten sam kształt co w dłoniach w spoczynku. Wołać zaraz po GunModel.build. Szczegóły
## widoczne tylko w ruchu są od razu usuwane, bo nikt już nie wywoła dla tej broni `pose`.
static func rest(gun: Node3D, key: String) -> void:
	var p := new()
	p.bind(gun, key)
	p.pose(Transform3D.IDENTITY, Vector3.ZERO, "", -1.0, -1.0, -1.0, {}, 0)
	for n in gun.get_children():
		if n is Node3D and not (n as Node3D).visible:
			n.free()

## Szczegóły mechaniki, których nie ma siatka broni: stałe (okno i zamek SRUT-8, rura i zawór HKM-9, zawias GNIEW-4, szyna WIDMO-1) oraz widoczne
## tylko przy otwarciu zamka albo komory (okno M-83, lufa P-64, komory GNIEW-4, naciągnięte gumy CIĘGNO-6, wąż HKM-9).
func _build_mechanical_details() -> void:
	if _root == null:
		return
	var is_norm := false
	for mi in _root.find_children("*", "MeshInstance3D", true, false):
		if (mi as MeshInstance3D).layers == 2:
			is_norm = true
			break
	if is_norm:
		return
	if _gun_key == "m83":
		# Otwarte okno wyrzutowe M-83 z obramowaniem, a na nim stalowe suwadło i zacięta łuska (CLEAR).
		var port_grp := Node3D.new()
		port_grp.position = Vector3(0.168, 0.149, 0.0254)
		var pfr := MeshInstance3D.new()
		var pfm := BoxMesh.new()
		pfm.size = Vector3(0.122, 0.038, 0.004)
		var pfmat := StandardMaterial3D.new()
		pfmat.albedo_color = Color(0.24, 0.26, 0.28)
		pfmat.metallic = 0.88
		pfmat.roughness = 0.34
		pfm.material = pfmat
		pfr.mesh = pfm
		port_grp.add_child(pfr)
		var port := MeshInstance3D.new()
		var pm := BoxMesh.new()
		pm.size = Vector3(0.114, 0.032, 0.005)
		var pmat := StandardMaterial3D.new()
		pmat.albedo_color = Color(0.012, 0.012, 0.016)
		pmat.roughness = 0.98
		pmat.metallic_specular = 0.03
		pm.material = pmat
		port.mesh = pm
		port.position = Vector3(0.0, 0.0, 0.0012)
		port_grp.add_child(port)
		# Wnętrze komory zamkowej: prowadnica suwadła i brzeg komory nabojowej.
		var rail_m := StandardMaterial3D.new()
		rail_m.albedo_color = Color(0.46, 0.48, 0.52)
		rail_m.metallic = 0.92
		rail_m.roughness = 0.28
		var guide := MeshInstance3D.new()
		var gm := BoxMesh.new()
		gm.size = Vector3(0.106, 0.0045, 0.004)
		gm.material = rail_m
		guide.mesh = gm
		guide.position = Vector3(0.0, 0.010, 0.0032)
		port_grp.add_child(guide)
		var ch_ring := MeshInstance3D.new()
		var crm := CylinderMesh.new()
		crm.top_radius = 0.0085
		crm.bottom_radius = 0.0085
		crm.height = 0.012
		crm.material = rail_m
		ch_ring.mesh = crm
		ch_ring.rotation_degrees = Vector3(0.0, 0.0, 90.0)
		ch_ring.position = Vector3(0.044, -0.002, 0.0020)
		port_grp.add_child(ch_ring)
		port_grp.visible = false
		_root.add_child(port_grp)
		_port_open = port_grp
		var carrier := Node3D.new()
		var c_body := MeshInstance3D.new()
		var cm := BoxMesh.new()
		cm.size = Vector3(0.048, 0.024, 0.008)
		var cmat := StandardMaterial3D.new()
		cmat.albedo_color = Color(0.86, 0.88, 0.90)
		cmat.metallic = 0.95
		cmat.roughness = 0.16
		cm.material = cmat
		c_body.mesh = cm
		carrier.add_child(c_body)
		var c_lug := MeshInstance3D.new()
		var clm := BoxMesh.new()
		clm.size = Vector3(0.016, 0.010, 0.012)
		clm.material = pfmat
		c_lug.mesh = clm
		c_lug.position = Vector3(0.014, -0.004, 0.002)
		carrier.add_child(c_lug)
		carrier.position = Vector3(0.194, 0.149, 0.0280)
		carrier.visible = false
		_root.add_child(carrier)
		_bolt_face = carrier
		# Zacięta mosiężna łuska sterczy skośnie z okna wyrzutowego do czasu odciągnięcia zamka (CLEAR).
		var jc := MeshInstance3D.new()
		var jcm := CylinderMesh.new()
		jcm.top_radius = 0.0072
		jcm.bottom_radius = 0.0078
		jcm.height = 0.054
		var jmat := StandardMaterial3D.new()
		jmat.albedo_color = Color(0.92, 0.76, 0.28)
		jmat.metallic = 0.94
		jmat.roughness = 0.20
		jcm.material = jmat
		jc.mesh = jcm
		jc.position = Vector3(0.184, 0.168, 0.042)
		jc.rotation_degrees = Vector3(54.0, 14.0, -22.0)
		jc.visible = false
		_root.add_child(jc)
		_jam_casing = jc
	elif _gun_key == "srut8":
		# Ciemne okno wyrzutowe i cofający się zamek na prawej ściance komory SRUT-8 (zmierzona: z = 0,017–0,020).
		var port_grp := Node3D.new()
		port_grp.position = Vector3(0.152, 0.128, 0.0220)
		var frame := MeshInstance3D.new()
		var frm := BoxMesh.new()
		frm.size = Vector3(0.108, 0.038, 0.004)
		var fmat := StandardMaterial3D.new()
		fmat.albedo_color = Color(0.10, 0.11, 0.12)
		fmat.metallic = 0.78
		fmat.roughness = 0.42
		frm.material = fmat
		frame.mesh = frm
		port_grp.add_child(frame)
		var hole := MeshInstance3D.new()
		var hm := BoxMesh.new()
		hm.size = Vector3(0.096, 0.030, 0.005)
		var hmat := StandardMaterial3D.new()
		hmat.albedo_color = Color(0.008, 0.008, 0.010)
		hmat.roughness = 0.99
		hmat.metallic_specular = 0.01
		hm.material = hmat
		hole.mesh = hm
		hole.position = Vector3(0.0, 0.0, 0.0014)
		port_grp.add_child(hole)
		var sbmat := StandardMaterial3D.new()
		sbmat.albedo_color = Color(0.34, 0.35, 0.37)
		sbmat.metallic = 0.90
		sbmat.roughness = 0.38
		# Wewnętrzny rygiel komory i stalowy podajnik w oknie SRUT-8
		var s_rail := MeshInstance3D.new()
		var srm := BoxMesh.new()
		srm.size = Vector3(0.088, 0.004, 0.004)
		srm.material = sbmat
		s_rail.mesh = srm
		s_rail.position = Vector3(0.0, -0.011, 0.0032)
		port_grp.add_child(s_rail)
		_root.add_child(port_grp)
		_srut_port = port_grp
		var sb := MeshInstance3D.new()
		var sbm := BoxMesh.new()
		sbm.size = Vector3(0.052, 0.025, 0.006)
		sbm.material = sbmat
		sb.mesh = sbm
		sb.position = Vector3(0.156, 0.128, 0.0243)
		_root.add_child(sb)
		_srut_bolt = sb
		# Dolne okno ładowania i łyżka podajnika w spodzie komory (y = 0,074–0,084), widoczne przy wsuwaniu naboju.
		var bot_port := MeshInstance3D.new()
		var bpm := BoxMesh.new()
		bpm.size = Vector3(0.082, 0.010, 0.028)
		bpm.material = hmat
		bot_port.mesh = bpm
		bot_port.position = Vector3(0.168, 0.079, 0.0)
		_root.add_child(bot_port)
		var lift := MeshInstance3D.new()
		var lfm := BoxMesh.new()
		lfm.size = Vector3(0.068, 0.006, 0.022)
		lfm.material = sbmat
		lift.mesh = lfm
		lift.position = Vector3(0.166, 0.076, 0.0)
		_root.add_child(lift)
		_srut_lifter = lift
	elif _gun_key == "hkm9":
		# Rura gazowa z obejmami i mosiężny zawór, od którego wychodzi wąż do zbiornika.
		var cr_m := StandardMaterial3D.new()
		cr_m.albedo_color = Color(0.24, 0.26, 0.28)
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
		_root.add_child(rail_pipe)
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
			_root.add_child(collar)
		var valve := MeshInstance3D.new()
		var vm := CylinderMesh.new()
		vm.top_radius = 0.017
		vm.bottom_radius = 0.014
		vm.height = 0.052
		vm.material = br_m
		valve.mesh = vm
		valve.position = Vector3(0.240, 0.072, 0.036)
		valve.rotation_degrees = Vector3(72.0, 0.0, 0.0)
		_root.add_child(valve)
		# Wąż Ø29 mm w stalowym oplocie: 5 odcinków z pierścieniami, na końcach mosiężne nakrętki.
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
			hsm.top_radius = 0.0145
			hsm.bottom_radius = 0.0145
			hsm.height = 1.0
			hsm.material = braid_m
			tube_m.mesh = hsm
			hseg.add_child(tube_m)
			for ry in [-0.28, 0.0, 0.28]:
				var rng := MeshInstance3D.new()
				var rgm := CylinderMesh.new()
				rgm.top_radius = 0.0165
				rgm.bottom_radius = 0.0165
				rgm.height = 0.14
				rgm.material = br_m if (hi == 0 and ry < 0.0) or (hi == 4 and ry > 0.0) else ring_m
				rng.mesh = rgm
				rng.position = Vector3(0.0, ry, 0.0)
				hseg.add_child(rng)
			hose_grp.add_child(hseg)
		hose_grp.visible = false
		_root.add_child(hose_grp)
		_hkm9_hose = hose_grp
	elif _gun_key == "ciegno6":
		# Stalowy bełt CIĘGNO-6 z grotem i czerwonymi lotkami, wkładany przy naciąganiu.
		var arrow := Node3D.new()
		var shaft := MeshInstance3D.new()
		var sm := CylinderMesh.new()
		sm.top_radius = 0.0078
		sm.bottom_radius = 0.0078
		sm.height = 0.52
		var smat := StandardMaterial3D.new()
		smat.albedo_color = Color(0.84, 0.86, 0.88)
		smat.metallic = 0.94
		smat.roughness = 0.18
		sm.material = smat
		shaft.mesh = sm
		shaft.rotation_degrees = Vector3(0.0, 0.0, 90.0)
		arrow.add_child(shaft)
		var tip := MeshInstance3D.new()
		var tm := CylinderMesh.new()
		tm.top_radius = 0.001
		tm.bottom_radius = 0.014
		tm.height = 0.055
		tm.material = smat
		tip.mesh = tm
		tip.rotation_degrees = Vector3(0.0, 0.0, -90.0)
		tip.position = Vector3(0.285, 0.0, 0.0)
		arrow.add_child(tip)
		var flmat := StandardMaterial3D.new()
		flmat.albedo_color = Color(0.88, 0.16, 0.08)
		flmat.roughness = 0.48
		for f_rot in [0.0, 90.0]:
			var fletch := MeshInstance3D.new()
			var flm := BoxMesh.new()
			flm.size = Vector3(0.092, 0.036, 0.006)
			flm.material = flmat
			fletch.mesh = flm
			fletch.rotation_degrees = Vector3(f_rot, 0.0, 0.0)
			fletch.position = Vector3(-0.20, 0.0, 0.0)
			arrow.add_child(fletch)
		arrow.position = Vector3(0.58, 0.168, 0.0)
		arrow.visible = false
		_root.add_child(arrow)
		_ciegno_bolt = arrow
		# Naciągnięte gumy: od przednich zaczepów wzdłuż boków łoża do poprzeczki w prawej dłoni (układ broni); kolor z tekstury gum modelu.
		var str_m := StandardMaterial3D.new()
		str_m.albedo_color = Color(0.68, 0.45, 0.23)
		str_m.roughness = 0.36
		for si in 2 * (BAND_MOUNTS[_bands_part] as Array).size():
			var lnk := MeshInstance3D.new()
			lnk.name = "DrawStr_%d" % si
			var lkm := CylinderMesh.new()
			lkm.top_radius = 0.0068
			lkm.bottom_radius = 0.0068
			lkm.height = 1.0
			lkm.material = str_m
			lnk.mesh = lkm
			lnk.visible = false
			_root.add_child(lnk)
			_band_links.append(lnk)
		var serv := MeshInstance3D.new()
		serv.name = "DrawServing"
		var svm := CylinderMesh.new()
		svm.top_radius = 0.0105
		svm.bottom_radius = 0.0105
		svm.height = 2.0 * BAND_KNOT.z + 0.008
		var svmat := StandardMaterial3D.new()
		svmat.albedo_color = Color(0.86, 0.22, 0.12)
		svmat.roughness = 0.45
		svm.material = svmat
		serv.mesh = svm
		serv.rotation_degrees = Vector3(90.0, 0.0, 0.0)
		serv.visible = false
		_root.add_child(serv)
		_band_bar = serv
		# Przedni odcinek linki kołowrotka należy do siatki gum, więc gdy gumy modelu są ukryte, zastępuje go ten walec.
		var reel := MeshInstance3D.new()
		var rlm := CylinderMesh.new()
		rlm.top_radius = 0.0014
		rlm.bottom_radius = 0.0014
		rlm.height = 0.327
		var rlmat := StandardMaterial3D.new()
		rlmat.albedo_color = Color(0.47, 0.43, 0.39)
		rlmat.metallic = 0.3
		rlmat.roughness = 0.35
		rlm.material = rlmat
		reel.mesh = rlm
		reel.position = Vector3(0.5925, 0.0794, 0.0005)
		reel.rotation = Vector3(0.0, 0.0, atan2(0.0362, 0.325) - PI * 0.5)
		reel.visible = false
		_root.add_child(reel)
		_band_reel = reel
	elif _gun_key == "widmo1":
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
		_root.add_child(rail)
		# Trzy świecące pierścienie na szynie WIDMO-1, widoczne przy strzale i ładowaniu.
		var arc_m := StandardMaterial3D.new()
		arc_m.albedo_color = Color(0.22, 0.88, 1.0)
		arc_m.emission_enabled = true
		arc_m.emission = Color(0.18, 0.84, 1.0)
		arc_m.emission_energy_multiplier = 2.8
		arc_m.roughness = 0.20
		for ax in [0.34, 0.49, 0.64]:
			var ring := MeshInstance3D.new()
			var rgm := CylinderMesh.new()
			rgm.top_radius = 0.046
			rgm.bottom_radius = 0.046
			rgm.height = 0.018
			rgm.material = arc_m
			ring.mesh = rgm
			ring.rotation_degrees = Vector3(0.0, 0.0, 90.0)
			ring.position = Vector3(ax, 0.152, 0.0)
			ring.visible = false
			_root.add_child(ring)
			_widmo_arcs.append(ring)
	elif _gun_key == "p64":
		# Lufa P-64 i ciemna wnęka komory, odsłaniane przez cofnięty zamek; stal matowa, bez przepaleń w bloomie.
		var brl := MeshInstance3D.new()
		var bm := CylinderMesh.new()
		bm.top_radius = 0.0086
		bm.bottom_radius = 0.0086
		bm.height = 0.074
		var bmat := StandardMaterial3D.new()
		bmat.albedo_color = Color(0.62, 0.65, 0.68)
		bmat.metallic = 0.88
		bmat.roughness = 0.28
		bm.material = bmat
		brl.mesh = bm
		brl.rotation_degrees = Vector3(0.0, 0.0, 90.0)
		brl.position = Vector3(0.116, 0.168, 0.0)
		brl.visible = false
		_root.add_child(brl)
		_p64_barrel = brl
		var chm := MeshInstance3D.new()
		var ch_b := BoxMesh.new()
		ch_b.size = Vector3(0.044, 0.020, 0.024)
		var ch_m := StandardMaterial3D.new()
		ch_m.albedo_color = Color(0.02, 0.02, 0.025)
		ch_m.roughness = 0.95
		ch_b.material = ch_m
		chm.mesh = ch_b
		chm.position = Vector3(0.068, 0.166, 0.0)
		chm.visible = false
		_root.add_child(chm)
		_p64_chamber = chm
	elif _is_gniew:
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
		knuckle.position = GNIEW_HINGE + Vector3(-0.014, -0.006, 0.0)
		_root.add_child(knuckle)
		var tube_lug := MeshInstance3D.new()
		var tlm := BoxMesh.new()
		tlm.size = Vector3(0.056, 0.036, 0.052)
		tlm.material = hinge_m
		tube_lug.mesh = tlm
		tube_lug.position = GNIEW_HINGE + Vector3(0.018, 0.002, 0.0)
		_root.add_child(tube_lug)
		_gniew_tube_lug = tube_lug
		var pin := MeshInstance3D.new()
		var pim := CylinderMesh.new()
		pim.top_radius = 0.0115
		pim.bottom_radius = 0.0115
		pim.height = 0.078
		pim.material = pin_m
		pin.mesh = pim
		pin.rotation_degrees = Vector3(90.0, 0.0, 0.0)
		pin.position = GNIEW_HINGE
		_root.add_child(pin)
		var br := Node3D.new()
		br.position = Vector3(0.262, 0.150, 0.0)
		br.visible = false
		var face := MeshInstance3D.new()
		var fm := CylinderMesh.new()
		fm.top_radius = 0.044
		fm.bottom_radius = 0.044
		fm.height = 0.010
		var fmat := StandardMaterial3D.new()
		fmat.albedo_color = Color(0.24, 0.25, 0.27)
		fmat.metallic = 0.85
		fmat.roughness = 0.36
		fm.material = fmat
		face.mesh = fm
		face.rotation_degrees = Vector3(0.0, 0.0, 90.0)
		br.add_child(face)
		var bore_m := StandardMaterial3D.new()
		bore_m.albedo_color = Color(0.015, 0.015, 0.02)
		bore_m.roughness = 0.98
		var brass_m := StandardMaterial3D.new()
		brass_m.albedo_color = Color(0.90, 0.74, 0.26)
		brass_m.metallic = 0.94
		brass_m.roughness = 0.20
		var rim_m := StandardMaterial3D.new()
		rim_m.albedo_color = Color(0.54, 0.56, 0.59)
		rim_m.metallic = 0.90
		rim_m.roughness = 0.28
		for k in 6:
			var ang := float(k) * TAU / 6.0 + 0.3
			var cy := sin(ang) * 0.024
			var cz := cos(ang) * 0.024
			var rim := MeshInstance3D.new()
			var rmm := CylinderMesh.new()
			rmm.top_radius = 0.0146
			rmm.bottom_radius = 0.0146
			rmm.height = 0.008
			rmm.material = rim_m
			rim.mesh = rmm
			rim.rotation_degrees = Vector3(0.0, 0.0, 90.0)
			rim.position = Vector3(0.0055, cy, cz)
			br.add_child(rim)
			var ch := MeshInstance3D.new()
			var cm := CylinderMesh.new()
			cm.top_radius = 0.0132 if k < 2 else 0.0124
			cm.bottom_radius = 0.0132 if k < 2 else 0.0124
			cm.height = 0.017 if k < 2 else 0.011
			cm.material = brass_m if k < 2 else bore_m
			ch.mesh = cm
			ch.rotation_degrees = Vector3(0.0, 0.0, 90.0)
			ch.position = Vector3(0.009 if k < 2 else 0.0068, cy, cz)
			br.add_child(ch)
		_root.add_child(br)
		_gniew_breech = br

## Odciągnięcie zamka (0..1) w przeładowaniu: po wsunięciu magazynka do pustej broni i przy zacięciu. Dłoń (char3d.gd) idzie za tą krzywą.
static func rack(u: float, variant: int) -> float:
	if variant == 1:
		return sin(PI * clampf((u - 0.76) / 0.18, 0.0, 1.0))
	return sin(PI * clampf((u - 0.44) / 0.36, 0.0, 1.0)) if variant == 3 else 0.0

## Skok zamka (m).
static func slide_travel(key: String, info: Dictionary) -> float:
	return 0.088 if key == "m83" else (0.056 if key == "p64" else float(info.get("slide", 0.075)))

## Naciąg gum CIĘGNO-6 (0..1) w przeładowaniu i w cyklu po strzale oraz położenie poprzeczki naciągu wzdłuż broni (m).
static func bow_draw(reload_t: float, cycle_t: float) -> float:
	if reload_t >= 0.0:
		return smoothstep(0.16, 0.56, reload_t) * (1.0 - smoothstep(0.72, 0.92, reload_t))
	return sin(PI * clampf(cycle_t / 0.85, 0.0, 1.0)) * 0.75 if cycle_t >= 0.0 else 0.0

static func bow_x(draw: float) -> float:
	return lerpf(0.56, 0.22, maxf(draw, 0.0))

## Środek lewej dłoni na wsuniętym magazynku (układ broni).
func mag_palm() -> Vector3:
	if _gun_key == "p64":
		return P64_SEAT
	return _mag_center[0] + (MAG_PALM.get(_gun_key, Vector3.ZERO) as Vector3) if not _mag_center.is_empty() else Vector3(0.19, -0.035, -0.014)

## Broń bez magazynka (czyszczenie).
func hide_mag() -> void:
	for node in _mag:
		node.visible = false

## P-64: model ma tylko stopkę magazynka, więc wyjęty magazynek jest osobnym rekwizytem (char_props.gd `p64_mag`). Kiedy go widać: z pustego
## wysuwa się i wypada, potem nowy jedzie w dłoni; w taktycznym dłoń wyjmuje stary i wsuwa nowy.
static func p64_mag_out(u: float, variant: int) -> bool:
	if variant == 1:
		return (u >= 0.10 and u < 0.24) or (u >= NEW_MAG and u < 0.78)
	return variant != 3 and u >= 0.14 and u < 0.78

## Cały magazynek P-64 wsunięty w chwyt broni stojącej w `gx`.
static func p64_seat(gx: Transform3D) -> Transform3D:
	var tilt := Basis(Vector3.BACK, deg_to_rad(P64_RAKE))
	return Transform3D(gx.basis * tilt, gx * (Vector3(0.0, 0.057, 0.0) + tilt.y * P64_MAG_UP))

## Cały magazynek P-64 do upuszczenia, jak z GunModel.loose_mag: środek w zerze, meta `at` = miejsce w broni.
static func p64_loose_mag() -> Node3D:
	var seat := p64_seat(Transform3D.IDENTITY)
	var root := Node3D.new()
	var mag := Props.p64_mag()
	mag.transform.basis = seat.basis
	root.add_child(mag)
	root.set_meta("at", seat.origin)
	root.set_meta("half", 0.00875)                          # połowa grubości stopki
	return root

## Położenie tego magazynka: `seat` — wsunięty, `in_palm` — w lewej dłoni.
static func p64_mag_xf(u: float, variant: int, seat: Transform3D, in_palm: Transform3D) -> Transform3D:
	if variant == 1 and u < 0.24:
		return seat.translated(seat.basis.y * -P64_SLIP * smoothstep(0.10, 0.24, u))
	var carry := (1.0 if variant == 1 else smoothstep(0.14, 0.24, u)) * (1.0 - smoothstep(0.62, 0.75, u))
	return seat.interpolate_with(in_palm, carry)

## Kopia magazynka do upuszczenia (view3d.gd), do postawienia w `mag_drop_xform` × środek z meta `at`.
func loose_mag() -> Node3D:
	if _gun_key == "p64":
		return p64_loose_mag()
	return GunModel.loose_mag(_root, _mag) if _root != null and is_instance_valid(_root) else null

func pose(hand: Transform3D, palm: Vector3, kind: String, reload_t: float, cycle_t: float, fire_t: float, info: Dictionary, variant: int) -> void:
	if _root == null:
		return
	for i in _parts.size():
		_parts[i].transform = _rest[i]
		_parts[i].visible = true
	if reload_t < 0.0:
		_mag_dropped = false
	var pull := sin(PI * clampf((cycle_t - 0.12) / 0.6, 0.0, 1.0)) if kind == "shell" and cycle_t >= 0.0 else 0.0
	var slide := sin(PI * clampf(fire_t / 0.065, 0.0, 1.0)) if fire_t >= 0.0 else 0.0
	if reload_t >= 0.0:
		if variant == 1:
			if kind == "pistol":
				# P-64 z pustego: zamek stoi z tyłu na zatrzasku do zrzutu w 0,78–0,88. Poza nie zna stanu magazynka przed przeładowaniem,
				# więc zamek dochodzi do zatrzasku w jego pierwszych klatkach.
				slide = maxf(slide, smoothstep(0.0, 0.06, reload_t) * (1.0 - smoothstep(0.78, 0.88, reload_t)))
			else:
				slide = maxf(slide, rack(reload_t, variant))
		elif variant == 3:
			# Zacięcie (CLEAR): łuska trzyma zamek niedomknięty na 38% skoku, aż odciągnięcie (0,44–0,80, szczyt w 0,62) przejmie go i domknie.
			var jam_hold := 0.38 * smoothstep(0.0, 0.08, reload_t) if reload_t < 0.62 else 0.0
			slide = maxf(slide, maxf(jam_hold, rack(reload_t, variant)))
			if kind == "shell":                                   # SRUT-8: zacięcie usuwa ruch pompki
				pull = rack(reload_t, variant)
	var pulled := 0.0
	if kind == "bolt":
		if reload_t >= 0.0 or cycle_t >= 0.0:
			pulled = bow_draw(reload_t, cycle_t)
		elif fire_t >= 0.0 and fire_t < 0.14:
			pulled = -0.35 * sin(PI * clampf(fire_t / 0.14, 0.0, 1.0))
	var pull_x := bow_x(pulled)
	var bow_drawn := kind == "bolt" and pull_x < BAND_KNOT.x
	var tube_open := 0.0
	if _is_gniew and reload_t >= 0.0:
		tube_open = smoothstep(0.10, 0.24, reload_t) * (1.0 - smoothstep(0.76, 0.92, reload_t))
	var travel := slide_travel(_gun_key, info)
	if _port_open != null and is_instance_valid(_port_open):
		_port_open.visible = slide > 0.12
	if _bolt_face != null and is_instance_valid(_bolt_face):
		_bolt_face.visible = slide > 0.12
		_bolt_face.position.x = 0.194 - 0.056 * slide
	if _jam_casing != null and is_instance_valid(_jam_casing):
		_jam_casing.visible = (reload_t >= 0.0 and variant == 3 and reload_t < 0.46)
	if _srut_bolt != null and is_instance_valid(_srut_bolt):
		# W spoczynku zamek zakrywa okno; przy cofniętej pompce staje na x = 0,112 i odsłania komorę.
		_srut_bolt.position.x = 0.156 - 0.044 * pull
		_srut_bolt.scale.x = lerpf(1.78, 0.56, pull)
	if _srut_lifter != null and is_instance_valid(_srut_lifter):
		var rl_sh := sin(PI * clampf((reload_t - 0.25) / 0.55, 0.0, 1.0)) if reload_t >= 0.0 else 0.0
		_srut_lifter.rotation_degrees = Vector3(0.0, 0.0, 26.0 * rl_sh)
		_srut_lifter.position.y = 0.076 + 0.010 * rl_sh
	if _hkm9_hose != null and is_instance_valid(_hkm9_hose):
		_hkm9_hose.visible = false
	for wi in _widmo_arcs.size():
		var wn := _widmo_arcs[wi]
		if is_instance_valid(wn):
			var arc_on := (fire_t >= 0.0 and fire_t < 0.18) or (reload_t >= 0.0 and reload_t <= 0.86)
			wn.visible = arc_on
			if arc_on:
				var kick_w := sin(PI * clampf(fire_t / 0.22, 0.0, 1.0)) if fire_t >= 0.0 else 0.35 * sin(PI * clampf(reload_t, 0.0, 1.0))
				wn.position.x = [0.34, 0.49, 0.64][wi] - 0.065 * kick_w
	if _ciegno_bolt != null and is_instance_valid(_ciegno_bolt):
		# Dłoń sięga od x = 0,56 i na 0,46 dochodzi do węzła linek: do tej chwili widać gumy modelu, potem naciągnięte, z poprzeczką w dłoni.
		_ciegno_bolt.visible = bow_drawn
		_band_bar.visible = bow_drawn
		_band_reel.visible = bow_drawn
		_ciegno_bolt.position.x = pull_x + 0.28
		var bar := Vector3(pull_x, lerpf(BAND_KNOT.y, BAND_TOP, smoothstep(0.0, 0.10, BAND_KNOT.x - pull_x)), 0.0)
		_band_bar.position = bar
		var mounts: Array = BAND_MOUNTS[_bands_part]
		for si in _band_links.size():
			_band_links[si].visible = bow_drawn
			if bow_drawn:
				var side := Vector3(1.0, 1.0, 1.0 if si % 2 == 0 else -1.0)
				var from: Vector3 = (mounts[si / 2] as Vector3) * side
				var to := bar + Vector3(0.0, 0.0, BAND_KNOT.z * side.z)
				var along := from - to
				var up := along.normalized()
				var right := up.cross(Vector3.UP).normalized()
				_band_links[si].transform = Transform3D(Basis(right, along, right.cross(up)), (from + to) * 0.5)
	if _p64_barrel != null and is_instance_valid(_p64_barrel):
		_p64_barrel.visible = slide > 0.25
	if _p64_chamber != null and is_instance_valid(_p64_chamber):
		_p64_chamber.visible = slide > 0.25
	if _gniew_breech != null and is_instance_valid(_gniew_breech):
		_gniew_breech.visible = tube_open > 0.0
		_gniew_breech.position.x = lerpf(0.245, 0.262, smoothstep(0.0, 0.3, tube_open))   # wysuwa się zza przedniej ściany bębna
	if _gniew_tube_lug != null and is_instance_valid(_gniew_tube_lug):
		var rot_l := Basis(Vector3.BACK, deg_to_rad(-42.0) * tube_open)
		var base_l := Transform3D(Basis.IDENTITY, GNIEW_HINGE + Vector3(0.018, 0.002, 0.0))
		_gniew_tube_lug.transform = Transform3D(rot_l, GNIEW_HINGE - rot_l * GNIEW_HINGE) * base_l
	for i in _parts.size():
		var node := _parts[i]
		var component := _kind[i]
		if component == "bolt":
			node.position.x -= travel * slide
		elif component == "pump" and pull > 0.0:
			node.position.x -= 0.17 * pull
		elif component == "bands":
			# Naciągnięte gumy rysują `_band_links`; po strzale gumy modelu kurczą się na chwilę ku przednim zaczepom.
			node.visible = not bow_drawn
			if pulled < 0.0:
				var sc_x := 1.0 + 0.14 * pulled
				node.scale.x = sc_x
				node.position.x = 0.808 * (1.0 - sc_x)
		elif _is_gniew and (component == "tube" or component == "foregrip") and tube_open > 0.001:
			# GNIEW-4: lufa i chwyt przedni obracają się razem o −42° wokół zawiasu.
			var rot := Basis(Vector3.BACK, deg_to_rad(-42.0) * tube_open)
			node.transform *= Transform3D(rot, GNIEW_HINGE - rot * GNIEW_HINGE)
		elif component == "coils" and fire_t >= 0.0 and fire_t < 0.22:
			var kick := sin(PI * clampf(fire_t / 0.22, 0.0, 1.0))
			node.position.x -= 0.065 * kick
		elif component == "trigger" and fire_t >= 0.0 and fire_t < 0.12:
			var pivot: Vector3 = info.get("trigger", Vector3(0.0, -0.06, 0.0))
			var rotation := Basis(Vector3.BACK, deg_to_rad(-6.0) * (1.0 - fire_t / 0.12))
			node.transform *= Transform3D(rotation, pivot - rotation * pivot)
	if reload_t < 0.0 or kind not in ["mag", "pistol", "cell", "rail"]:
		return
	if variant == 3:
		# Zacięcie (CLEAR): dobicie magazynka płaską dłonią w 0.14..0.34 przed przeładowaniem zamka
		var tap := sin(PI * clampf((reload_t - 0.14) / 0.20, 0.0, 1.0))
		if tap > 0.0:
			for node in _mag:
				node.position.y += 0.014 * tap
		return
	if kind == "pistol":
		var gone := variant == 1 and reload_t >= 0.24 and reload_t < 0.78
		for node in _mag:                                         # wyjęty magazynek pokazuje rekwizyt w dłoni (`p64_mag_out`)
			node.visible = not gone and not p64_mag_out(reload_t, variant)
		if gone and reload_t < NEW_MAG and not _mag_dropped:
			_mag_dropped = true
			mag_dropped_seq += 1
			mag_drop_xform = _root.transform.translated_local(p64_seat(Transform3D.IDENTITY).basis.y * -P64_SLIP)
		return
	var palm_loc := _root.transform.affine_inverse() * palm
	var hold: Vector3 = MAG_PALM.get(_gun_key, Vector3.ZERO)
	if variant == 1:
		if reload_t >= 0.10 and reload_t < 0.24:
			var drop_u := smoothstep(0.10, 0.24, reload_t)
			for i in _mag.size():
				var node := _mag[i]
				var piv: Vector3 = _mag_center[i] + Vector3(0.04, 0.07, 0.0)
				var rock := Basis(Vector3.BACK, deg_to_rad(-18.0) * drop_u)
				node.transform = node.transform * Transform3D(rock, piv - rock * piv)
				node.position.y -= 0.082 * drop_u
		elif reload_t >= 0.24 and reload_t < NEW_MAG:
			if not _mag_dropped and not _mag.is_empty():
				_mag_dropped = true
				mag_dropped_seq += 1
				var piv: Vector3 = _mag_center[0] + Vector3(0.04, 0.07, 0.0)          # ostatnia chwila wysuwania (jak wyżej przy drop_u = 1)
				var rock := Basis(Vector3.BACK, deg_to_rad(-18.0))
				mag_drop_xform = _root.transform * Transform3D(rock, piv - rock * piv + Vector3(0.0, -0.082, 0.0))
			for node in _mag:
				node.visible = false
		elif reload_t >= NEW_MAG and reload_t < 0.78:
			# Magazynek AK wchodzi przednim zaczepem, z dołem wychylonym do przodu o 22°.
			var carry_in := 1.0 - smoothstep(0.66, 0.76, reload_t)
			var is_ak := _gun_key == "m83" or _gun_key == "sokol6"
			for i in _mag.size():
				var node := _mag[i]
				var rest_xf := node.transform
				var rock_b := rest_xf.basis * (Basis(Vector3.BACK, deg_to_rad(-22.0) * carry_in) if is_ak else Basis.IDENTITY)
				var dest_xf := Transform3D(rock_b, palm_loc - rock_b * (_mag_center[i] + hold))
				node.transform = rest_xf.interpolate_with(dest_xf, carry_in)
		return
	var carry := smoothstep(0.14, 0.28, reload_t) * (1.0 - smoothstep(0.64, 0.76, reload_t))
	for i in _mag.size():
		var node := _mag[i]
		var rest_xf := node.transform
		var dest_xf := Transform3D(rest_xf.basis, palm_loc - rest_xf.basis * (_mag_center[i] + hold))
		node.transform = rest_xf.interpolate_with(dest_xf, carry)
	if _hkm9_hose != null and is_instance_valid(_hkm9_hose) and carry > 0.0 and not _mag.is_empty():
		# Wąż biegnie łukiem po zewnętrznej (+z) od zaworu do tylnego króćca na boku zbiornika; łuk rośnie, gdy zbiornik odchodzi od gniazda.
		var bow := smoothstep(0.0, 0.3, carry)
		var p0 := Vector3(0.240, 0.074, 0.056)
		var p3 := _mag[0].transform * Vector3(0.245, 0.095, _tank_side)
		var c1 := p0.lerp(p3, 0.30) + Vector3(-0.070, -0.015, 0.076) * bow
		var c2 := p0.lerp(p3, 0.70) + Vector3(-0.050, -0.045, 0.074) * bow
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
