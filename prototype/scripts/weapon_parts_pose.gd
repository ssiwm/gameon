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
## … i miejsca, w których gumy wchodzą w stalowe zaczepy.
const BAND_KNOTS := {
	"": [Vector3(0.540, 0.139, 0.0325), Vector3(0.540, 0.1125, 0.0325)],
	"c6_bands": [Vector3(0.542, 0.1545, 0.0335), Vector3(0.542, 0.138, 0.0335), Vector3(0.542, 0.1125, 0.0335)],
}
const BAND_BAR := Vector3(0.470, 0.1515, 0.0)    ## poprzeczka naciągu w spoczynku
const BAND_DRAW := 0.255                         ## m — jej cofnięcie do zaczepu
const BAND_REST := 0.80                          ## m — przedni koniec gum (oś ich kurczenia się po strzale)
## Środek lewej dłoni względem środka magazynka, który trzyma (m, układ broni): łukowy magazynek i długi magazynek LR-7 z lewego boku,
## bębny, zbiornik i ogniwa od spodu. Z tego samego punktu idzie poza dłoni (char3d.gd `_left_path`).
const MAG_PALM := {
	"m83": Vector3(0.022, -0.052, -0.014), "lr7": Vector3(-0.088, -0.060, -0.021),
	"sokol6": Vector3(0.025, -0.101, 0.0), "spread12": Vector3(0.024, -0.082, 0.0),
	"hkm9": Vector3(-0.020, -0.059, 0.0), "widmo1": Vector3(0.0, -0.054, 0.0),
}
const HKM_PAINT := Vector2(0.7810, 0.3156)       ## punkt tekstury HKM-9 z czystym lakierem butli
const HKM_GAUGE := Vector3(0.5461, 0.1240, 0.0)  ## środek zegara fabrycznego zbiornika HKM-9
const HKM_TANK_AXIS := 0.0797                    ## wysokość osi butli hkm_tank
const HKM_INLET := Vector3(0.2255, 0.1268, 0.0)  ## gniazdo węża HKM-9 w czole komory
const HKM_NECK := Vector3(0.2450, 0.1165, 0.0)   ## … i na grzbiecie zbiornika
const NEW_MAG := 0.37                            ## faza przeładowania z pustego, w której dłoń wyjmuje z ładownicy pełny magazynek
const P64_SEAT := Vector3(-0.002, 0.050, 0.0)    ## stopka wsuniętego magazynka P-64
const P64_RAKE := -16.0                          ## °: pochylenie magazynka w chwycie P-64
const P64_MAG_UP := 0.0465                       ## m: od stopki (część modelu broni) do środka całego magazynka
const P64_SLIP := 0.082                          ## m: tyle magazynek wysuwa się z chwytu, zanim wypadnie
const BOLT_HOLD := Vector3(0.34, 0.160, 0.014)   ## środek prawej dłoni na bełcie, gdy leży już na łożu (układ broni)
const SPARE_HOLD := Vector3(0.34, 0.076, 0.032)  ## … i na zapasowym, wsuwanym pod łoże z prawego boku
const SPARE_RISE := Vector3(0.0, 0.0615, 0.0)    ## od osi zapasowego do osi bełtu na łożu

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
var _widmo_arcs: Array[Node3D] = []
var bow := Bow.new()                 ## CIĘGNO-6: stan mechanizmu w tej klatce, wspólny dla obu kopii broni (char3d.gd)
var _ciegno_bolt: Node3D             ## bełt z grotem na łożu
var _ciegno_spare: Node3D            ## drugi bełt pod łożem (c6_twin)
var _tip: Node3D                     ## grot, w modelu osobny węzeł
var _bands_part := ""                ## część zamiast fabrycznych gum CIĘGNO-6 (klucz BAND_MOUNTS)
var _band_links: Array[Node3D] = []  ## naciągnięte gumy, po dwie (prawa, lewa) na każdy zaczep z BAND_MOUNTS
var _band_hook: Node3D               ## zaczepy gum z poprzeczką
var _band_rubber: Node3D             ## gumy modelu (zwisające)
var _p64_barrel: Node3D
var _p64_chamber: Node3D
var _p64_empty: MeshInstance3D       ## pusty magazynek P-64 wysuwający się z chwytu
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
	_ciegno_spare = null
	_tip = null
	_bands_part = ""
	_band_links.clear()
	_band_hook = null
	_band_rubber = null
	_p64_barrel = null
	_p64_chamber = null
	_p64_empty = null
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
	if kind == "tip":
		_tip = node
	if kind not in MOVING:
		return
	_parts.append(node)
	_rest.append(node.transform)
	_kind.append(kind)
	if kind in ["mag", "tank"]:
		var box := GunModel.bounds(node)
		_mag.append(node)
		_mag_center.append(box.get_center())
	elif kind == "bands":
		_bands_part = String(node.get_meta("part", ""))

## Broń, której nikt nie trzyma (na plecach, w kaburze): ten sam kształt co w dłoniach w spoczynku. Wołać zaraz po GunModel.build. Szczegóły
## widoczne tylko w ruchu są od razu usuwane, bo nikt już nie wywoła dla tej broni `pose`. `rounds` — bełty w CIĘGNO-6; −1: broń na ławie i na
## stole konserwacji. Model kuszy ma już bełt na łożu i luźne gumy, a jego podzespoły zostają całe: grot, gumy i części schodzą osobno.
static func rest(gun: Node3D, key: String, rounds := -1) -> void:
	if key == "ciegno6" and rounds < 0:
		return
	var p := new()
	p.bind(gun, key)
	p.bow.rounds = rounds
	p.bow.rest(1.0 if rounds > 0 else 0.0)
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
	elif _gun_key == "hkm9" and not _mag.is_empty():
		_hkm9_hose = fit_hkm9(_root, _mag[0])
	elif _gun_key == "ciegno6":
		_build_crossbow()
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
		_p64_empty = Props.p64_mag(true)
		_p64_empty.visible = false
		_root.add_child(_p64_empty)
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

## Mechanizm CIĘGNO-6 w czasie. Kusza strzela jednym bełtem (z częścią c6_twin dwoma): póki jest naładowana, gumy stoją na zaczepie i bełt leży na
## łożu; strzał je zwalnia i broń zostaje pusta do przeładowania. Drugi bełt prawa dłoń naciąga w cyklu po strzale. Naciąg w przeładowaniu
## kończy się w tej samej fazie co w FPP (0,56, fp_rig.gd `_pose_crossbow`), ale zaczyna się później: 0,23 zamiast 0,16, bo broń najpierw
## schodzi na biodro. Bełt przychodzi w dłoni.
class Bow:
	const LET := 0.28                    ## s — po przerwanym ładowaniu gumy wracają do spoczynku
	const BACK := 0.36                   ## s — … a broń z biodra do barku: tak samo jak na końcu pełnego ładowania
	const SNAP := 0.035                  ## s — zerwanie z zaczepu przy strzale
	const TAKE := 0.67                   ## faza przeładowania, w której dłoń wyjmuje bełt z kołczana
	const SEAT := 0.82                   ## … i w której bełt leży na łożu
	const SWAP := Vector2(0.67, 0.80)    ## fazy cyklu po strzale: dłoń bierze zapasowy bełt spod łoża i kładzie go na łoże
	var rounds := -1                     ## bełty w broni; −1 — nie wiadomo (podgląd): naładowana, a przeładowanie zaczyna od naciągu
	var pull := -1.0                     ## 0..1 naciąg gum; −1 = broń dopiero wzięta, przyjmuje stan z `rounds`
	var slack := 0.0                     ## skurcz gum po strzale
	var bolt := 1.0                      ## bełt na łożu: 1 — na miejscu, ułamek — w drodze z kołczana, 0 — brak
	var spare := 1.0                     ## zapasowy pod łożem, tak samo
	var swap := 0.0                      ## 0..1 droga zapasowego spod łoża na łoże
	var empty := false                   ## przeładowanie zaczyna od naciągu: kusza pusta albo przeładowywana, zanim po strzale drugi bełt legł na łożu
	var brace := 0.0                     ## 0..1 broń oparta stopką o biodro
	var hand := Vector3.ZERO             ## środek prawej dłoni w układzie broni: w niej jedzie bełt
	var _loading := false

	func rest(drawn: float) -> void:
		pull = drawn
		slack = 0.0
		bolt = 0.0 if rounds == 0 else 1.0
		spare = 1.0 if rounds < 0 or rounds >= 2 else 0.0
		swap = 0.0
		brace = 0.0

	## Naciąganie w cyklu po strzale: jest co ładować, bo w broni został drugi bełt.
	func recocks(cycle_t: float) -> bool:
		return cycle_t >= 0.0 and rounds != 0

	func step(delta: float, reload_t: float, cycle_t: float, fire_t: float) -> void:
		var was := pull if pull >= 0.0 else (0.0 if rounds == 0 else 1.0)
		var low := smoothstep(0.0, 1.0, 0.5 - sin(asin(1.0 - 2.0 * brace) / 3.0) - delta / BACK)      # ta sama krzywa smoothstep, od bieżącego miejsca
		if not _loading:
			empty = rounds <= 0 or bolt < 1.0
		_loading = reload_t >= 0.0
		rest(was)
		brace = low
		if _loading:
			brace = smoothstep(0.0, 0.24, reload_t) * (1.0 - smoothstep(0.76, 1.0, reload_t))
			var load := clampf((reload_t - TAKE) / (SEAT - TAKE), 0.0, 1.0)
			if empty:
				pull = maxf(smoothstep(0.23, 0.56, reload_t), move_toward(was, 0.0, delta / LET))
				bolt = load
			if empty and rounds > 0:
				spare = 1.0
			elif rounds < 2:
				spare = load if rounds > 0 else minf(1.8 * load, 1.0)      # do pustej: dłoń po drodze zostawia go pod łożem i kładzie drugi na łoże
		elif recocks(cycle_t):
			brace = smoothstep(0.07, 0.34, cycle_t) * (1.0 - smoothstep(0.75, 1.0, cycle_t))
			pull = maxf(smoothstep(0.34, 0.55, cycle_t), 1.0 - fire_t / SNAP if fire_t >= 0.0 else 0.0)
			swap = smoothstep(SWAP.x, SWAP.y, cycle_t)
			bolt = swap
			spare = 1.0
		elif fire_t >= 0.0 and fire_t < 0.30:
			pull = clampf(1.0 - fire_t / SNAP, 0.0, 1.0)
			slack = sin(TAU * fire_t / 0.11) * exp(-fire_t * 14.0) if pull <= 0.0 else 0.0
			bolt = 0.0
		else:
			pull = move_toward(was, 0.0 if rounds == 0 else 1.0, delta / LET)

	## Poprzeczka naciągu wzdłuż broni (m).
	func bar_x() -> float:
		return BAND_BAR.x - BAND_DRAW * maxf(pull, 0.0)

## Które trójkąty korpusu CIĘGNO-6 są bełtem (1), które łożem (0); −1 — metaliczne resztki bełtu na drewnie. Jedna funkcja dla widoku z boku
## i z oczu, bo `GunModel.cut` pamięta wynik dla siatki.
static func bolt_cut(c: Vector3) -> int:
	var az := absf(c.z)
	if c.x > (0.812 if az < 0.0078 and c.y > 0.1445 else 0.823):      # przed czołem łoża jest już tylko bełt
		return 1
	if c.x > 0.200:
		return 1 if c.y > 0.1468 and c.y < 0.1562 and az < 0.0078 else 0
	if c.x > 0.108:
		return 1 if c.y > 0.1467 and az < 0.0150 else -1 if c.y > 0.1458 and az < 0.0150 else 0
	return 1 if c.x > 0.070 and c.y > 0.1467 and az < 0.0095 else 0

## Tak samo c6_twin: uchwyt pod łożem (0) i zapasowy bełt (1).
static func spare_cut(c: Vector3) -> int:
	return 0 if c.x > 0.277 and c.x < 0.298 else 1

## … i gum: spód łoża z linką kołowrotka (0), stalowe zaczepy (1) i zwisające gumy (2).
static func band_cut(c: Vector3) -> int:
	return 0 if absf(c.z) < 0.0205 else 1 if c.x < 0.545 else 2

## Część siatki `mi` jako osobny węzeł w układzie broni, z jej materiałami i warstwą.
func _cut_piece(mi: MeshInstance3D, mesh: Mesh) -> MeshInstance3D:
	var out := MeshInstance3D.new()
	out.mesh = mesh
	out.transform = GunModel._xf_in(mi, _root)
	out.layers = mi.layers
	out.material_override = mi.material_override
	for si in mesh.get_surface_count():
		out.set_surface_override_material(si, mi.get_surface_override_material(si))
	return out

static func _rod(radius: float, length: float, col: Color, metallic: float, rough: float) -> MeshInstance3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = col
	m.metallic = metallic
	m.roughness = rough
	var cyl := CylinderMesh.new()
	cyl.top_radius = radius
	cyl.bottom_radius = radius
	cyl.height = length
	cyl.radial_segments = 16
	cyl.rings = 1
	cyl.material = m
	var mi := MeshInstance3D.new()
	mi.mesh = cyl
	return mi

## CIĘGNO-6: bełt jest w modelu zrośnięty z łożem, a gumy zwisają. Bełt z grotem i zapasowy spod łoża przechodzą do osobnych węzłów, w drewnie
## zostaje po nim stalowy rowek. Zaczepy gum jeżdżą razem z poprzeczką, a zwisające gumy modelu zastępują po naciągnięciu proste odcinki.
func _build_crossbow() -> void:
	for mi: MeshInstance3D in _root.find_children("gun_ciegno6", "MeshInstance3D", true, false):
		var cut := GunModel.cut(mi.mesh, 2, bolt_cut)
		_ciegno_bolt = Node3D.new()
		_ciegno_bolt.add_child(_cut_piece(mi, cut[1]))
		mi.mesh = cut[0]
		var half := _rod(0.0056, 0.794, Color(0.60, 0.62, 0.64), 0.92, 0.30)       # dolna połowa pręta, w modelu wtopiona w łoże
		half.transform = Transform3D(Basis(Vector3.BACK, PI * 0.5), Vector3(0.473, 0.1494, 0.0))
		_ciegno_bolt.add_child(half)
		if _tip != null:
			var at := GunModel._xf_in(_tip, _root)
			_tip.owner = null
			_tip.get_parent().remove_child(_tip)
			_ciegno_bolt.add_child(_tip)
			_tip.transform = at
		_root.add_child(_ciegno_bolt)
		for bed: Array in [[Vector3(0.748, 0.0030, 0.0128), Vector3(0.4440, 0.1460, 0.0), Color(0.30, 0.30, 0.31), 0.45, 0.42],
				[Vector3(0.106, 0.0040, 0.0305), Vector3(0.154, 0.1446, 0.0), Color(0.38, 0.262, 0.186), 0.0, 0.34]]:      # rowek i łata w kolorze łoża
			var m := StandardMaterial3D.new()
			m.albedo_color = bed[2]
			m.metallic = bed[3]
			m.roughness = bed[4]
			var box := BoxMesh.new()
			box.size = bed[0]
			box.material = m
			var slab := MeshInstance3D.new()
			slab.mesh = box
			slab.position = bed[1]
			_root.add_child(slab)
	for n in _root.get_children():
		if String(n.get_meta("part", "")) == "c6_twin":
			var twin := n.find_children("*", "MeshInstance3D", true, false)[0] as MeshInstance3D
			var halves := GunModel.cut(twin.mesh, 2, spare_cut)
			_ciegno_spare = Node3D.new()
			_ciegno_spare.add_child(_cut_piece(twin, halves[1]))
			twin.mesh = halves[0]
			_root.add_child(_ciegno_spare)
	_band_hook = Node3D.new()
	for si in 2 * (BAND_MOUNTS[_bands_part] as Array).size():
		var lnk := _rod(0.0060, 1.0, Color(0.68, 0.45, 0.23), 0.0, 0.36)           # kolor z tekstury gum modelu
		lnk.name = "DrawStr_%d" % si
		_root.add_child(lnk)
		_band_links.append(lnk)
		var tie := _rod(0.0084, 0.013, Color(0.16, 0.13, 0.10), 0.0, 0.85)         # oplot, którym guma jest związana z zaczepem
		tie.rotation.z = PI * 0.5
		tie.position = (BAND_KNOTS[_bands_part][si / 2] as Vector3) * Vector3(1.0, 1.0, 1.0 if si % 2 == 0 else -1.0) + Vector3(0.004, 0.0, 0.0)
		_band_hook.add_child(tie)
	_band_rubber = Node3D.new()
	for i in _parts.size():
		if _kind[i] != "bands":
			continue
		var bands := _parts[i].find_children("*", "MeshInstance3D", true, false)
		if _parts[i] is MeshInstance3D:
			bands.append(_parts[i])
		var strips := GunModel.cut(bands[0].mesh, 3, band_cut)
		_band_hook.add_child(_cut_piece(bands[0], strips[1]))
		_band_rubber.add_child(_cut_piece(bands[0], strips[2]))
		bands[0].mesh = strips[0]
	for rod in [[BAND_BAR + Vector3(0.0, 0.0, -0.024), BAND_BAR + Vector3(0.0, 0.0, 0.024)],
			[Vector3(0.470, 0.1520, 0.0235), Vector3(0.464, 0.1290, 0.0300)], [Vector3(0.470, 0.1520, -0.0235), Vector3(0.464, 0.1290, -0.0300)]]:
		var bar := _rod(0.0024, 1.0, Color(0.60, 0.62, 0.64), 0.92, 0.30)
		bar.transform = Props.span(rod[0], rod[1])
		_band_hook.add_child(bar)
	_root.add_child(_band_hook)
	_root.add_child(_band_rubber)

## Ustawia bełt `node` na drodze z kołczana na miejsce (`way` jak w `Bow.bolt`): jedzie w prawej dłoni, która trzyma go w `hold`, wysuwając się
## z niej zaraz po wyjęciu.
func _pose_bolt(node: Node3D, way: float, hold: Vector3) -> void:
	node.visible = way > 0.0
	var out := smoothstep(0.0, 0.35, way)
	var off := (bow.hand - hold) * (1.0 - smoothstep(0.85, 1.0, way))
	node.transform = Transform3D(Basis.from_scale(Vector3(maxf(out, 0.05), 1.0, 1.0)), off + Vector3(hold.x * (1.0 - out), 0.0, 0.0))

## Zapasowy bełt `spare` na drodze `way` spod łoża na łoże, odsunięty o `off`. W połowie drogi przechodzi w bełt z łoża `bolt`, dłuższy
## o lotki: ten zaczyna ściągnięty do długości zapasowego.
static func swap_bolt(bolt: Node3D, spare: Node3D, way: float, off: Vector3) -> void:
	var grow := smoothstep(0.5, 1.0, way)
	spare.visible = way < 0.5
	spare.position = off + SPARE_RISE * way
	bolt.visible = way >= 0.5
	bolt.transform = Transform3D(Basis.from_scale(Vector3(lerpf(0.813, 1.0, grow), 1.0, 1.0)), off - SPARE_RISE * (1.0 - way) + Vector3(0.151 * (1.0 - grow), 0.0, 0.0))

## Środek lewej dłoni na wsuniętym magazynku (układ broni).
func mag_palm() -> Vector3:
	if _gun_key == "p64":
		return P64_SEAT
	return _mag_center[0] + (MAG_PALM.get(_gun_key, Vector3.ZERO) as Vector3) if not _mag_center.is_empty() else Vector3(0.19, -0.035, -0.014)

## Broń bez magazynka (czyszczenie).
func hide_mag() -> void:
	for node in _mag:
		node.visible = false

## P-64: model ma tylko stopkę magazynka, więc wyjęty magazynek jest osobnym rekwizytem (char_props.gd `p64_mag`). Kiedy widać go w dłoni:
## w taktycznym wyjmuje stary i wsuwa nowy, z pustego tylko nowy (pusty wysuwa się sam, `_p64_empty`).
static func p64_mag_out(u: float, variant: int) -> bool:
	if variant == 1:
		return u >= NEW_MAG and u < 0.78
	return variant != 3 and u >= 0.14 and u < 0.78

## Cały magazynek P-64 wsunięty w chwyt broni stojącej w `gx`.
static func p64_seat(gx: Transform3D) -> Transform3D:
	var tilt := Basis(Vector3.BACK, deg_to_rad(P64_RAKE))
	return Transform3D(gx.basis * tilt, gx * (Vector3(0.0, 0.057, 0.0) + tilt.y * P64_MAG_UP))

## Cały pusty magazynek P-64 do upuszczenia, jak z GunModel.loose_mag: środek w zerze, meta `at` = miejsce w broni.
static func p64_loose_mag() -> Node3D:
	var seat := p64_seat(Transform3D.IDENTITY)
	var root := Node3D.new()
	var mag := Props.p64_mag(true)
	mag.transform.basis = seat.basis
	root.add_child(mag)
	root.set_meta("at", seat.origin)
	root.set_meta("ext", GunModel.bounds(root).size * 0.5)
	return root

## Położenie tego magazynka: `seat` — wsunięty, `in_palm` — w lewej dłoni.
static func p64_mag_xf(u: float, variant: int, seat: Transform3D, in_palm: Transform3D) -> Transform3D:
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
		var drawn := bow.pull > 0.0
		_pose_bolt(_ciegno_bolt, bow.bolt, BOLT_HOLD)
		if _ciegno_spare != null:
			_pose_bolt(_ciegno_spare, bow.spare, SPARE_HOLD)
			if bow.swap > 0.0:                                    # jedzie w prawej dłoni
				var off := (bow.hand - SPARE_HOLD.lerp(BOLT_HOLD, bow.swap)) * smoothstep(0.0, 0.15, bow.swap) * (1.0 - smoothstep(0.85, 1.0, bow.swap))
				swap_bolt(_ciegno_bolt, _ciegno_spare, bow.swap, off)
		var sc := 1.0 - 0.16 * bow.slack
		var back := bow.bar_x() - BAND_BAR.x if drawn else (BAND_REST - 0.54) * (1.0 - sc)
		_band_hook.position.x = back
		_band_rubber.visible = not drawn
		_band_rubber.transform = Transform3D(Basis.from_scale(Vector3(sc, 1.0, 1.0)), Vector3(BAND_REST * (1.0 - sc), 0.0, 0.0))
		for si in _band_links.size():
			_band_links[si].visible = drawn
			if drawn:
				var side := Vector3(1.0, 1.0, 1.0 if si % 2 == 0 else -1.0)
				_band_links[si].transform = Props.span((BAND_MOUNTS[_bands_part][si / 2] as Vector3) * side,
						(BAND_KNOTS[_bands_part][si / 2] as Vector3) * side + Vector3(back, 0.0, 0.0))
	if _p64_barrel != null and is_instance_valid(_p64_barrel):
		_p64_barrel.visible = slide > 0.25
	if _p64_chamber != null and is_instance_valid(_p64_chamber):
		_p64_chamber.visible = slide > 0.25
	if _p64_empty != null and is_instance_valid(_p64_empty):
		_p64_empty.visible = false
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
		var gone := variant == 1 and reload_t >= 0.10 and reload_t < 0.78
		for node in _mag:                                         # wyjęty magazynek pokazuje rekwizyt w dłoni (`p64_mag_out`)
			node.visible = not gone and not p64_mag_out(reload_t, variant)
		if _p64_empty != null and gone and reload_t < 0.24:
			var seat := p64_seat(Transform3D.IDENTITY)
			_p64_empty.visible = true
			_p64_empty.transform = seat.translated(seat.basis.y * -P64_SLIP * smoothstep(0.10, 0.24, reload_t))
		if gone and reload_t >= 0.24 and reload_t < NEW_MAG and not _mag_dropped:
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
		pose_hose(_hkm9_hose, _mag[0].transform)

## Siatka fabrycznego zbiornika HKM-9 z kawałkami, które do niego nie należą: narożnik komory (1) i spód osłony lufy (2). Na butli po narożniku
## zostaje ślad w teksturze, malowany lakierem (3). Zegar jest zrośnięty ze spodem osłony: zostają jego tarcze z obręczami (4), a wyszczerbiony
## walec między nimi i czerwony zaciek na dole obręczy (−1) uzupełnia `fit_hkm9`.
static func tank_cut(c: Vector3) -> int:
	if c.x > 0.5:
		var gauge := Vector2(c.x - HKM_GAUGE.x, c.y - HKM_GAUGE.y).length()
		var sleeve := Vector2(c.y - 0.1597, c.z).length()
		if gauge > 0.0212 or absf(c.z) > 0.0171:
			return 2 if sleeve < 0.0245 else 0
		if sleeve < 0.0245:
			return 2 if sleeve < 0.0238 else -1
		return 4 if absf(c.z) > 0.0145 and (c.y > 0.1075 or gauge < 0.0165) else -1
	if c.x > 0.2345:
		return 0
	if c.x < 0.2235 and c.y > 0.117:
		return 1
	return 3 if c.y > 0.1105 and absf(c.z) < 0.022 else 0

## Zbiornik hkm_tank bez spodu obcej osłony z połową zegara i bez resztek narożnika komory we wnęce butli.
static func big_tank_cut(c: Vector3) -> int:
	if c.x > 0.5:
		return -1 if Vector2(c.y - 0.1597, c.z).length() < 0.0245 or c.x > 0.55 and c.y > 0.1005 else 0
	return -1 if c.x < 0.2412 and c.y > 0.12 and absf(c.z) < 0.0160 else 0

## Przód HKM-9 z rusznikarni `part` ma w siatce koniec obcego zbiornika z drugim zegarem (−1).
static func front_cut(c: Vector3, part: String) -> int:
	if c.x < 0.5649:                                             # obca komora: w hkm_gel strzępy (uszy celownika zostają), w hkm_nozzle cały koniec z celownikiem
		if part == "hkm_nozzle":
			return -1 if c.x < 0.2960 else 0
		return -1 if c.x < 0.2400 and (c.y < 0.172 or Vector2(c.y - 0.1597, c.z).length() < 0.0243) else 0
	if part == "hkm_nozzle":
		return -1 if c.x < 0.628 and c.y < (0.1463 if c.x < 0.624 else 0.1335) else 0
	if absf(c.x - 0.568) < 0.0003 and c.y < 0.147:               # czarna przegroda pod osłoną
		return -1
	return -1 if Vector2(c.y - 0.1597, c.z).length() > 0.0235 and (Vector2(c.x - 0.568, c.y - 0.1235).length() < 0.0215 or c.x < 0.592 and c.y < 0.108) else 0

## Kawałki fabrycznego przodu HKM-9 dla przodów z rusznikarni: szyjka z celownikiem (0) i dno rury palnika (1).
static func factory_front_cut(c: Vector3) -> int:
	return 0 if c.x < 0.2342 else 1 if c.x < 0.585 and c.y < 0.108 else -1

## Osprzęt HKM-9 spoza siatek modelu; zwraca wąż (`pose_hose`). Zbiornik ma rurę syfonową z korkiem z tyłu, obejmę zaworu i boczny zawór
## napełniania — schodzą razem z nim. Rura palnika należy do przodu, który ma jej uchwyt, a gniazdo węża do czoła komory.
static func fit_hkm9(gun: Node3D, tank: Node3D) -> Node3D:
	var steel := _metal(Color(0.25, 0.27, 0.29), 0.88, 0.34)
	var brass := _metal(Color(0.84, 0.68, 0.26), 0.92, 0.26)
	var dark := _metal(Color(0.02, 0.02, 0.025), 0.0, 0.95)
	var base := _metal(Color(0.21, 0.215, 0.22), 0.25, 0.55)         # tyły zbiorników i czoło komory: goły metal zwrócony do gracza byłby czarny
	var big := String(tank.get_meta("part", "")) == "hkm_tank"
	var along := Basis(Vector3.BACK, -PI * 0.5)
	var front: Node3D
	for n in gun.get_children():
		if String(n.name).ends_with("__front") or "front" in n.get_meta("replaces", []):
			front = n
	var part := String(front.get_meta("part", ""))
	var body := gun.find_child("gun_hkm9", true, false) as MeshInstance3D
	var specs := [
		[tank, Props._cyl(0.014, 0.351, -1.0, 24), Transform3D(along, Vector3(0.3905, 0.094, 0.0)), base],
		[tank, Props._cyl(0.024, 0.020, -1.0, 28), Transform3D(along, Vector3(0.24, 0.088, 0.0)), steel],
		[tank, Props._cyl(0.024, 0.020, -1.0, 28), Transform3D(along, Vector3(0.56, 0.088, 0.0)), steel],
		[front, Props._cyl(0.014, 0.141, -1.0, 24), Transform3D(along, Vector3(0.6445, 0.094, 0.0)), steel],
		[gun, Props._box(Vector3(0.0100, 0.0168, 0.0346)), Transform3D(Basis.IDENTITY, Vector3(0.2174, 0.1268, 0.0)), base],
		[gun, Props._cyl(0.0125, 0.0040, -1.0, 24), Transform3D(along, HKM_INLET - Vector3(0.0020, 0.0, 0.0)), steel],
		[gun, Props._cyl(0.0088, 0.0016, -1.0, 20), Transform3D(along, HKM_INLET), dark]]
	if part != "":
		var jacket := front.find_children("*", "MeshInstance3D", true, false)[0] as MeshInstance3D
		var factory := GunModel.cut(_factory_mesh(gun, "front"), 2, factory_front_cut, true)
		var plug := GunModel.piece(body, factory[1])
		plug.transform = Transform3D(Basis.from_scale(Vector3(1.0, 1.15, 1.15)), Vector3(0.0, 0.094 - 0.0875 * 1.15, 0.0))
		front.add_child(plug)
		# Zamiast obcej komory fabryczna szyjka z celownikiem i ścięty z tyłu początek osłony: [promień z tyłu, z przodu, x od, do].
		front.add_child(GunModel.piece(body, factory[0]))
		var nozzle := part == "hkm_nozzle"
		var sleeve := [[0.0225, 0.0238, 0.2341, 0.2366], [0.0238, 0.0238, 0.2366, 0.2553], [0.0238, 0.0238, 0.2553, 0.2765], [0.0238, 0.0238, 0.2765, 0.2977]] if nozzle \
			else [[0.0225, 0.0249, 0.2341, 0.2366], [0.0249, 0.0249, 0.2366, 0.2428]]
		for s in sleeve:
			_add_skinned(front, Props._cyl(s[0], s[3] - s[2], s[1], 48), Transform3D(along, Vector3((s[2] + s[3]) * 0.5, 0.1597, 0.0)), jacket,
				func(p: Vector3, uv: Vector2) -> Vector2:
					var around := pingpong(uv.x * 6.0, 1.0)
					if nozzle:
						return Vector2(lerpf(0.364, 0.412, around), 0.985 - pingpong(p.x - 0.2341, 0.0212) * 1.894)
					return Vector2(lerpf(0.370, 0.432, around), 0.326 + (p.x - 0.2341) * 1.98))
		jacket.mesh = GunModel.cut(jacket.mesh, 1, front_cut.bind(part), true)[0]
	var shell := (tank if tank is MeshInstance3D else tank.find_children("*", "MeshInstance3D", true, false)[0]) as MeshInstance3D
	var stock := shell.mesh
	var gauge := HKM_GAUGE
	if big:
		# Butla hkm_tank kończy się z tyłu czarnym przekrojem, a u góry ma czarną wnękę po komorze. Dostaje wypukłe dno z obręczą taką jak
		# obejmy, a we wnęce spłaszczony walec, który u góry ma krzywiznę butli, a z boków chowa się pod jej ścianką. Jego tekstura to odbicie
		# tej przed wnęką, więc pas gołej stali biegnie dalej. Zegar, narożnik komory i spód osłony są z fabrycznego zbiornika.
		var dome := SphereMesh.new()
		dome.is_hemisphere = true
		dome.radius = 0.0500
		dome.height = 0.0150
		dome.radial_segments = 40
		dome.rings = 10
		_add_skinned(tank, Props._cyl(0.0525, 0.0080, -1.0, 40), Transform3D(along, Vector3(0.2115, HKM_TANK_AXIS, 0.0)), shell,
			func(p: Vector3, uv: Vector2) -> Vector2: return Vector2(lerpf(0.283, 0.462, pingpong(uv.x * 4.0, 1.0)), 0.4035 + (p.x - 0.2115) * 5.0))
		_add_skinned(tank, dome, Transform3D(Basis(Vector3.BACK, PI * 0.5), Vector3(0.2076, HKM_TANK_AXIS, 0.0)), shell,
			func(p: Vector3, _uv: Vector2) -> Vector2: return Vector2(0.285 + p.z * 1.2, 0.121 + (p.y - HKM_TANK_AXIS) * 1.2))
		_add_skinned(tank, Props._cyl(0.0322, 0.0320, -1.0, 48), Transform3D(Basis.from_scale(Vector3(1.0, 0.62, 1.0)) * along, Vector3(0.2275, 0.1115, 0.0)), shell,
			func(p: Vector3, _uv: Vector2) -> Vector2:
				return Vector2(0.0893 - rad_to_deg(atan2(p.z, p.y - HKM_TANK_AXIS)) * 0.00201, 0.2600 + (0.2435 - p.x) * 2.49))
		shell.mesh = GunModel.cut(shell.mesh, 1, big_tank_cut, true)[0]
		stock = _factory_mesh(gun, "tank")
		gauge = Vector3(0.5615, 0.1262, 0.0)
	var cut := GunModel.cut(stock, 5, tank_cut, true, {3: HKM_PAINT})
	if not big:
		shell.mesh = cut[0]
		tank.add_child(GunModel.piece(shell, cut[3]))
	gun.add_child(GunModel.piece(body, cut[1]))
	if part == "":                                               # przody z rusznikarni mają całą osłonę
		front.add_child(GunModel.piece(body, cut[2]))
	# Zegar: tarcze, ich obrócona kopia, która uzupełnia braki w obręczach u góry i na dole, i cały walec obudowy.
	var dials := GunModel.piece(body, cut[4])
	dials.position = gauge - HKM_GAUGE
	tank.add_child(dials)
	var rims := GunModel.piece(body, cut[4])
	rims.transform = Transform3D(Basis(Vector3.BACK, PI * 0.5).scaled(Vector3.ONE * 0.985), gauge) * Transform3D(Basis.IDENTITY, -HKM_GAUGE)
	tank.add_child(rims)
	var barrel := Props._cyl(0.0203, 0.0300, -1.0, 32)
	barrel.cap_top = false
	barrel.cap_bottom = false
	_add_skinned(tank, barrel, Transform3D(Basis(Vector3.RIGHT, -PI * 0.5), gauge), body,
		func(p: Vector3, uv: Vector2) -> Vector2: return Vector2(0.9396 + p.z * 1.355, lerpf(0.3575, 0.3940, pingpong(uv.x * 4.0, 1.0))))
	for spec in specs:
		_add_mesh(spec[0], spec[1], spec[2], spec[3])
	_add_mesh(tank, Props._cyl(0.014, 0.052, 0.017, 24), Transform3D(Basis(Vector3.RIGHT, deg_to_rad(72.0)), Vector3(0.240, 0.072, 0.036)), brass).set_meta("knob", true)
	# Wąż Ø28 mm w stalowym oplocie: 5 odcinków z pierścieniami, na końcach mosiężne nakrętki.
	var braid := _metal(Color(0.46, 0.49, 0.52), 0.88, 0.30)
	var ring := _metal(Color(0.14, 0.15, 0.17), 0.72, 0.44)
	var hose := Node3D.new()
	for i in 5:
		var seg := Node3D.new()
		for y in [NAN, -0.28, 0.0, 0.28]:
			var mi := MeshInstance3D.new()
			mi.mesh = Props._cyl(0.014, 1.0, -1.0, 20) if is_nan(y) else Props._cyl(0.016, 0.14, -1.0, 20)
			mi.mesh.material = braid if is_nan(y) else brass if i == 0 and y < 0.0 or i == 4 and y > 0.0 else ring
			mi.position.y = 0.0 if is_nan(y) else y
			seg.add_child(mi)
		hose.add_child(seg)
	hose.visible = false
	gun.add_child(hose)
	return hose

## Siatka fabrycznego podzespołu, także gdy część z rusznikarni go zastąpiła.
static func _factory_mesh(gun: Node3D, component: String) -> Mesh:
	var model := GunModel.scene(gun.scene_file_path).instantiate()
	var mesh := (model.find_child("*__" + component, true, false) as MeshInstance3D).mesh
	model.free()
	return mesh

static var _skinned := {}                        ## [materiał z modelu, położenie w układzie broni] → siatka z `_add_skinned` (liczona raz, dopóki model jest w pamięci)

## Po GunModel.release_unused: dobudowane kawałki zwolnionych modeli trzymałyby ich tekstury.
static func release_unused() -> void:
	for key: Array in _skinned.keys():
		if not GunModel.in_use(key[0]):
			_skinned.erase(key)

## Dobudowany kawałek w teksturze modelu `like`: `uv_of` (punkt w układzie broni, UV kształtu) wskazuje miejsce w tej teksturze.
static func _add_skinned(to: Node3D, shape: PrimitiveMesh, at: Transform3D, like: MeshInstance3D, uv_of: Callable) -> void:
	var key := [like.mesh.surface_get_material(0), at]
	if not _skinned.has(key):
		var arr := shape.get_mesh_arrays()
		var pos: PackedVector3Array = at * (arr[Mesh.ARRAY_VERTEX] as PackedVector3Array)
		var uv: PackedVector2Array = arr[Mesh.ARRAY_TEX_UV]
		for i in uv.size():
			uv[i] = uv_of.call(pos[i], uv[i])
		arr[Mesh.ARRAY_TEX_UV] = uv
		var st := SurfaceTool.new()
		st.create_from_arrays(arr)
		st.generate_tangents()
		st.set_material(key[0])
		_skinned[key] = st.commit()
	var mi := GunModel.piece(like, _skinned[key])
	mi.transform = at
	to.add_child(mi)

static func _add_mesh(to: Node3D, mesh: PrimitiveMesh, at: Transform3D, mat: Material) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mesh.material = mat
	mi.transform = at
	to.add_child(mi)
	return mi

static func _metal(col: Color, metallic: float, rough: float) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = col
	m.metallic = metallic
	m.roughness = rough
	return m

## Wąż HKM-9 z gniazda w czole komory do grzbietu zbiornika stojącego w `tank` (układ broni): wychodzi ze szczeliny między nimi, im dalej, tym
## większym łukiem do przodu i na prawo.
static func pose_hose(hose: Node3D, tank: Transform3D) -> void:
	var a := HKM_INLET
	var d := tank * HKM_NECK
	var away := a.distance_to(d) - a.distance_to(HKM_NECK)
	hose.visible = away > 0.001
	var bow := smoothstep(0.0, 0.07, away)
	var thick := smoothstep(0.0, 0.012, away)
	var b := a + Vector3(0.050, -0.004, 0.012) * bow
	var c := d + Vector3(0.026, 0.042, 0.036) * bow
	var prev := a
	for i in 5:
		var at := a.bezier_interpolate(b, c, d, float(i + 1) / 5.0)
		(hose.get_child(i) as Node3D).transform = Props.span(prev, at) * Transform3D(Basis.from_scale(Vector3(thick, 1.0, thick)), Vector3.ZERO)
		prev = at
