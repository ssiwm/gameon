extends SceneTree
## Wtórny ruch wrogów (ANIM_QUALITY_PLAN.md A6b–A6c, enemy3d.gd `springs`, `skirt`): łańcuchy Kapłana z `tools/rig_secondary.py`. W marszu czaszka
## i kość wahają się w granicach, dół szaty (łańcuch z bioder) kołysze się blisko pionu i nie schodzi pod podłogę; po zatrzymaniu
## łańcuchy się uspokajają; w niskiej jakości bez sprężyn. `SPRING_OFF=1` — te same łańcuchy bez sprężyn do porównania (sztywne:
## czaszka 10–12°, szata 6–7° od pionu, bez wahań). Rzeźnik v2 (A6c): fartuch to łuk 5 łańcuchów z przodu bioder, 20 pazurów, tasak
## zaciśnięty w prawej dłoni; w marszu dół fartucha nad podłogą, a tasak płazem do kamery (oś ostrza ≤ `death_blade.face` od płaszczyzny x–y,
## inaczej chował się za pięścią). Żerca v2 (A6d): 16 pazurów zginanych z kodu także w pozie pełzacza — w chodzie zgięte, w zapowiedzi
## rozczapierzone (kość pazura obrócona względem spoczynku). Kciuk (1.7.811, `_find_thumbs`) u Kapłana, Rzeźnika i Żercy zgina się ku pięści
## — przy zacisku bliżej jej środka, przy rozczapierzeniu dalej, w dłoni z tasakiem zamknięty na rękojeści. Pozostałe pazury wszystkich
## sześciu wrogów z `--claws` (1.7.831, `_check_bend`) zginają się do wnętrza dłoni, nie w bok. E7 (ENEMY_POLISH_PLAN.md): włosy i przepaska
## Stalkera, uszy Podsłuchacza i łachman na barkach Ślepca (`rig_secondary.py` kind `strands` / `skirt`) — liczba łańcuchów i kapsuł,
## brak wag rąk na łańcuchach, w ruchu odchylenie od spoczynku w granicach, dół przepaski i łachmana nad podłogą, włosy poza plecami
## w garbie; po zatrzymaniu łańcuch rusza się najwyżej o tyle, o ile jego rodzic (Stalker nasłuchuje z przekrzywioną głową). Wołek (raport
## Wolek-AAA A4): przepaska — pierścień 8 łańcuchów `cloth_<i>` z kapsułami ud i goleni, te same pomiary co E7. Stalker ST3
## (STALKER_PLAN.md ST3.5, `rig_secondary.py` LOOSE): czaszka i nasada włosów w całości na kości głowy, włosy oddzielone od ciała siatką,
## dwa kosmyki `lock_<i>` z przodu; w klęku (`_kneel`) mało krawędzi rozciągniętych (dawniej do 463, płachty do 0,54 H), żadnej między
## włosami a ciałem, a włosy kładą się na ziemi (cztery człony; z trzema końce wchodziły w nią na 0,2 H). ST5: pod brodą nic nie idzie za
## głową (kosmyk rozciągał się w zamachu w kreskę).
## Klatki jak w grze (SpringBoneSimulator3D działa przy aktualizacji szkieletu). Pozę po modyfikatorach daje tylko `skeleton_updated`,
## a ten przychodzi dwa razy na klatkę (drzewo klipów `advance(0)` też aktualizuje szkielet) — liczy się ostatni, czyli to, co idzie do renderu.
##   godot --headless --path prototype -s tools/test_enemy_springs.gd
const Enemy3D := preload("res://scripts/enemy3d.gd")
const Char3D := preload("res://scripts/char3d.gd")
## kość: [min. rozrzut wahań w marszu, maks. kąt od pionu] (°); dół szaty to pierścień 8 łańcuchów (`skirt`, A6c) — przód, boki i tył
const CHAINS := {"skull_1": [3.0, 45.0], "bone_1": [3.0, 45.0], "hem_1_1": [3.0, 40.0], "hem_3_1": [3.0, 40.0], "hem_5_1": [2.0, 40.0], "hem_7_1": [3.0, 40.0]}
const SETTINGS := 10                         ## czaszka, kość i 8 łańcuchów szaty
const SETTLE := 1.0                          ## ° zmiany kierunku w ostatnich 0,5 s postoju (po 2,5 s); sam oddech bioder w spoczynku daje ~0,55°
const SPEED := 42.0                          ## px/s — chód Kapłana (enemy_defs.gd)
var _e: Node3D
var _sk: Skeleton3D
var _frame := 0
var _lo := {}                                ## najmniejszy kąt od pionu w marszu
var _hi := {}                                ## największy
var _now := {}
var _still := {}                             ## kierunek na początku okna uspokojenia
var _drift := {}
var _floor := INF                            ## najniższy koniec łańcucha szaty nad podłogą (m świata)
var _finite := true
var _failed := 0
var _r: Node3D                               ## Rzeźnik v2 idący obok Kapłana
var _rsk: Skeleton3D
var _rfloor := INF                           ## najniższy koniec łańcucha fartucha nad podłogą (m świata)
var _rface := 0.0                            ## największa składowa z osi ostrza (układ wroga) w marszu
const R_SPEED := 60.0                        ## px/s — chód Rzeźnika (enemy_defs.gd)
var _z: Node3D                               ## Żerca v2 (pełzacz): pazury w chodzie, potem w zapowiedzi
var _z_walk := 0.0                           ## `_claw_k` Żercy na końcu marszu
var _z_bend := 0.0                           ## kąt (°) pierwszego członu pazura od spoczynku na końcu marszu
const Z_SPEED := 90.0                        ## px/s
## pozostali wrogowie z pazurami (`_check_bend`)
const BEND_KINDS := {"slepiec": "Ślepiec", "podsluchacz": "Podsłuchacz", "stalker": "Stalker"}
const BEND_SIDE := 0.4                       ## ruch czubków w bok najwyżej tyle × ruch w głąb dłoni (Kapłan po poprawce 0,30, przed 0,58)
## E7: rodzaj → [ustawienia sprężyn, kapsuły, {kość: [min. rozrzut odchylenia od spoczynku w ruchu, maks. odchylenie] (°)}, px/s marszu]
## (0 px/s: Podsłuchacz stoi w miejscu — uszy pobudza zwrot w miejscu co 40 klatek, krzyk ma klip ataku)
const E7 := {
	# Stalker: włosy mierzone od głowy, a cel bierze je z grzbietu (`drape`, ST3) — kąt to także skłon głowy względem pleców; trzeci człon
	# łamał się przy sztywności 6 w marszu do 88° (dziś 38–52° zależnie od kroku czasu)
	"stalker": [11, 6, {"hair_1_1": [1.0, 35.0], "hair_2_1": [1.0, 35.0], "hair_3_1": [1.0, 35.0], "hair_3_3": [1.0, 60.0], "lock_1_1": [1.0, 35.0],
		"lock_2_1": [1.0, 35.0], "cloth_1_1": [1.0, 32.0], "cloth_4_1": [1.0, 32.0]}, 88.0],
	"podsluchacz": [2, 0, {"ear_1_1": [0.5, 25.0], "ear_2_1": [0.5, 25.0]}, 0.0],
	# Ślepiec (raport Slepiec-AAA W1, 1.7.990): łachman wisi w pionie, a poza z modelu jest wyprostowana — u zgarbionego odchylenie od niej to głównie garb;
	# kąt od linii pleców i odległość od nich sprawdza test_slepiec_motion.gd
	"slepiec": [5, 3, {"rag_1_1": [1.0, 70.0], "rag_3_1": [1.0, 70.0], "rag_5_1": [1.0, 70.0]}, 70.0],
	# Wołek: przód, lewy bok, tył i prawy bok przepaski; chód 36 px/s (enemy_defs.gd)
	"wolek": [8, 4, {"cloth_1_1": [1.0, 30.0], "cloth_3_1": [1.0, 30.0], "cloth_5_1": [1.0, 30.0], "cloth_7_1": [1.0, 30.0]}, 36.0],
	# Trzosek (raport Trzosek-AAA A7, 1.7.915): ogon w galopie, nasada i środek
	"trzosek": [1, 0, {"bone_31": [1.0, 35.0], "tripo__Tail_1": [1.0, 35.0]}, 88.0],
}
const HAIR_BACK := 0.07                      ## m modelu: kości włosów najbliżej osi pleców (kapsuły `spring_caps` 0,095, skóra pleców ok. 0,09)
var _e7 := {}                                ## rodzaj → stan pomiaru (`_add_e7`)
## Stalker na kolanach (ST3.5): klatka wejścia w COWER i chwile pomiaru (klatki od wejścia): opadanie, kolano na ziemi, głowa w dole, głowa w górze
const KNEEL_FROM := 60
const KNEEL_LOOK := [14, 20, 40, 78]
const STRETCH_MAX := 110                     ## krawędzi dłuższych niż 0,12 H i 2,5 × spoczynek (przód przepaski na udach; najwięcej w opadaniu)
const STRETCH_LEN := 0.32                    ## × H: najdłuższa taka krawędź
const SKULL_FROM := 1.62                     ## m modelu w spoczynku: wyżej jest tylko głowa z nasadą włosów
const CHIN := 1.42                           ## m modelu w spoczynku: niżej są już tylko pasma, klatka i barki
const HEAD_HOLD := 0.15                      ## największa waga głowy niżej (włosy na karku przechodzą z głowy na pasmo: do 0,11)
var _k: Node3D
var _k_info := {}
var _k_now := {}                             ## kość → poza po sprężynach z ostatniej klatki

func _initialize() -> void:
	# SpringBoneSimulator3D całkuje z prawdziwym krokiem klatki, a test pozuje krokiem 1/60 s: bez limitu (headless 100–300 kl./s) włosy
	# Stalkera wychodziły w marszu na 57° zamiast 39° przy 60 kl./s — wynik zależał od szybkości maszyny. Gra chodzi z synchronizacją 60 Hz.
	Engine.max_fps = 60
	if OS.get_environment("SPRING_OFF") != "":
		Char3D.braid_spring = false                 # porównanie: te same łańcuchy bez sprężyn
	_e = Enemy3D.new()
	root.add_child(_e)
	if not _e.setup("kaplan"):
		_check("setup kaplan", false)
		_finish()
		return
	_sk = _e.get("_sk")
	_sk.skeleton_updated.connect(_capture)
	_check("Kapłan ma węzeł Springs z %d łańcuchami" % SETTINGS, _e.springs != null and _e.springs.get_setting_count() == SETTINGS)
	var caps: Array = _e.springs.find_children("*", "SpringBoneCollisionCapsule3D", false, false) if _e.springs != null else []
	_check("kapsuły nóg odpychają szatę (%d)" % caps.size(), caps.size() == 4)
	_check("ręce i dłonie bez wag łańcuchów (wierzchołki: %d)" % _arm_on_chains(_e), _arm_on_chains(_e) == 0)
	# pazury (A6c, `rig_trellis.py --claws`): 4 palce × 2 człony na dłoń, zginane z kodu (`_curl_claws`)
	var claws: Array = _e.get("_claws")
	_check("pazury: %d kości zginanych z kodu" % claws.size(), claws.size() == 16)
	_check_thumbs(_e, "Kapłan", 4)
	for b in CHAINS:
		_check("kość łańcucha %s w modelu" % b, _sk.find_bone(b) >= 0)
		_lo[b] = INF
		_hi[b] = 0.0
		_drift[b] = 0.0
	# niska jakość: model bez sprężyn
	Char3D.braid_spring = false
	var lo: Node3D = Enemy3D.new()
	root.add_child(lo)
	lo.setup("kaplan")
	_check("niska jakość: bez sprężyn", lo.springs == null)
	lo.free()
	var lo_st: Node3D = Enemy3D.new()
	root.add_child(lo_st)
	lo_st.setup("stalker")
	_check("niska jakość: Stalker bez sprężyn włosów i przepaski", lo_st.springs == null)
	lo_st.free()
	var lo_wo: Node3D = Enemy3D.new()
	root.add_child(lo_wo)
	lo_wo.setup("wolek")
	_check("niska jakość: Wołek bez sprężyn przepaski", lo_wo.springs == null)
	lo_wo.free()
	Char3D.braid_spring = true
	var z := 6.0
	for k in E7:
		_add_e7(k, z)
		z += 3.0
	# Rzeźnik v2: fartuch, kapsuły, pazury, tasak w dłoni
	_r = Enemy3D.new()
	root.add_child(_r)
	if not _r.setup("rzeznik"):
		_check("setup rzeznik", false)
		return
	_r.position.z = 3.0
	_rsk = _r.get("_sk")
	_rsk.skeleton_updated.connect(_capture_apron)
	_check("Rzeźnik ma węzeł Springs z 5 łańcuchami fartucha", _r.springs != null and _r.springs.get_setting_count() == 5)
	var rcaps: Array = _r.springs.find_children("*", "SpringBoneCollisionCapsule3D", false, false) if _r.springs != null else []
	_check("Rzeźnik: kapsuły nóg odpychają fartuch (%d)" % rcaps.size(), rcaps.size() == 4)
	_check("Rzeźnik: ręce, dłonie i pazury bez wag łańcuchów (wierzchołki: %d)" % _arm_on_chains(_r), _arm_on_chains(_r) == 0)
	var rclaws: Array = _r.get("_claws")
	_check("Rzeźnik: pazury: %d kości zginanych z kodu" % rclaws.size(), rclaws.size() == 20)
	_check_thumbs(_r, "Rzeźnik", 5)
	_check_grip(_r, "Rzeźnik")
	var blade: Array = _r.get("_blade")
	_check("Rzeźnik: tasak przypięty do prawej dłoni", not blade.is_empty() and _rsk.get_bone_name(int(blade[0])).ends_with("RightHand"))
	for i in 5:
		_check("Rzeźnik: kość łańcucha apron_%d_1 w modelu" % (i + 1), _rsk.find_bone("apron_%d_1" % (i + 1)) >= 0)
	# Żerca v2 (A6d): pełzacz z pazurami z `rig_trellis.py --claws`
	_z = Enemy3D.new()
	root.add_child(_z)
	if not _z.setup("zerca"):
		_check("setup zerca", false)
		return
	_z.position.z = -3.0
	var zclaws: Array = _z.get("_claws")
	_check("Żerca: pazury: %d kości zginanych z kodu" % zclaws.size(), zclaws.size() == 16)
	_check_thumbs(_z, "Żerca", 4)
	# kierunek zgięcia pazurów u wszystkich wrogów z `rig_trellis.py --claws`
	_check_bend(_e, "Kapłan")
	_check_bend(_r, "Rzeźnik")
	_check_bend(_z, "Żerca")
	_add_kneel(-6.0)
	for k in BEND_KINDS:
		var o: Node3D = Enemy3D.new()
		root.add_child(o)
		if o.setup(k):
			_check_bend(o, String(BEND_KINDS[k]))
		else:
			_check("setup " + k, false)
		o.free()

## E7: model z łańcuchami `strands` / `skirt` obok Kapłana (oś z), liczba ustawień i kapsuł, łańcuchy bez wag rąk, kierunki spoczynkowe.
func _add_e7(k: String, z: float) -> void:
	var e: Node3D = Enemy3D.new()
	root.add_child(e)
	if not e.setup(k):
		_check("setup " + k, false)
		e.free()
		return
	e.position.z = z
	var sk: Skeleton3D = e.get("_sk")
	var spec: Array = E7[k]
	_check("%s: węzeł Springs z %d łańcuchami" % [k, int(spec[0])], e.springs != null and e.springs.get_setting_count() == int(spec[0]))
	var caps: Array = e.springs.find_children("*", "SpringBoneCollisionCapsule3D", false, false) if e.springs != null else []
	_check("%s: kapsuły tułowia i nóg (%d)" % [k, caps.size()], caps.size() == int(spec[1]))
	var arm := _arm_on_chains(e)
	_check("%s: ręce, dłonie i pazury bez wag łańcuchów (wierzchołki: %d)" % [k, arm], arm == 0)
	var st := {"e": e, "sk": sk, "rest": {}, "now": {}, "lo": {}, "hi": {}, "still": {}, "drift": {}, "floor": INF, "back": INF}
	for b in spec[2]:
		var bi := sk.find_bone(b)
		var ni := sk.find_bone(_next_bone(b))
		_check("%s: kość łańcucha %s w modelu" % [k, b], bi >= 0 and ni >= 0)
		if bi < 0 or ni < 0:
			continue
		var pa := sk.get_bone_parent(bi)
		st["rest"][b] = (sk.get_bone_global_rest(pa).basis.inverse() * (sk.get_bone_global_rest(ni).origin - sk.get_bone_global_rest(bi).origin)).normalized()
		st["lo"][b] = INF
		st["hi"][b] = 0.0
		st["drift"][b] = 0.0
	_e7[k] = st
	sk.skeleton_updated.connect(_capture_e7.bind(k))

## Następna kość łańcucha: `hair_1_1` → `hair_1_2`.
func _next_bone(b: String) -> String:
	var i := b.rfind("_")
	return b.left(i + 1) + str(int(b.substr(i + 1)) + 1)

## E7, ostatnie wywołanie w klatce: odchylenie kości od kierunku spoczynkowego w układzie rodzica, kierunek w świecie i obrót rodzica,
## najniższa głowa kości dołu przepaski i łachmana, najmniejsza odległość kości włosów od osi pleców (biodra → Spine1 → szyja).
func _capture_e7(k: String) -> void:
	var st: Dictionary = _e7[k]
	var sk: Skeleton3D = st["sk"]
	var g := sk.global_transform
	for b in st["rest"]:
		var bi := sk.find_bone(b)
		var ni := sk.find_bone(_next_bone(b))
		var pa := sk.get_bone_parent(bi)
		var d := sk.get_bone_global_pose(ni).origin - sk.get_bone_global_pose(bi).origin
		var local := (sk.get_bone_global_pose(pa).basis.orthonormalized().inverse() * d).normalized()
		st["now"][b] = [rad_to_deg(local.angle_to(st["rest"][b])), (g.basis * d).normalized(), (g.basis * sk.get_bone_global_pose(pa).basis).get_rotation_quaternion()]
	if _frame <= 20 or _frame >= 150:
		return
	for i in sk.get_bone_count():
		var n := sk.get_bone_name(i)
		if n.begins_with("cloth_") or n.begins_with("rag_"):
			st["floor"] = minf(float(st["floor"]), (g * sk.get_bone_global_pose(i).origin).y)
		elif n.begins_with("hair_") and not n.ends_with("_1"):
			var p := sk.get_bone_global_pose(i).origin
			var axis := [Enemy3D.PRE + "Hips", Enemy3D.PRE + "Spine1", Enemy3D.PRE + "Neck"]
			for j in 2:
				var a := sk.get_bone_global_pose(sk.find_bone(axis[j])).origin
				var c := sk.get_bone_global_pose(sk.find_bone(axis[j + 1])).origin
				var t := clampf((p - a).dot(c - a) / maxf((c - a).length_squared(), 0.000001), 0.0, 1.0)
				st["back"] = minf(float(st["back"]), p.distance_to(a + (c - a) * t))

## E7: pomiar z poprzedniej klatki — rozrzut odchylenia w ruchu (klatki 21–149), potem zmiana kierunku łańcucha w świecie wobec obrotu rodzica.
func _measure_e7() -> void:
	for k in _e7:
		var st: Dictionary = _e7[k]
		for b in st["now"]:
			var now: Array = st["now"][b]
			if not (now[1] as Vector3).is_finite():
				_finite = false
				continue
			if _frame > 20 and _frame < 150:
				st["lo"][b] = minf(float(st["lo"][b]), float(now[0]))
				st["hi"][b] = maxf(float(st["hi"][b]), float(now[0]))
			if _frame == 270:
				st["still"][b] = [now[1], now[2]]
			elif _frame > 270 and (st["still"] as Dictionary).has(b):
				var was: Array = st["still"][b]
				var turn := rad_to_deg((was[1] as Quaternion).angle_to(now[2] as Quaternion))
				st["drift"][b] = maxf(float(st["drift"][b]), rad_to_deg((now[1] as Vector3).angle_to(was[0] as Vector3)) - turn)

func _pose_e7(d: float) -> void:
	for k in _e7:
		var m: Node3D = _e7[k]["e"]
		var v := float(E7[k][3])
		if _frame < 150 and v > 0.0:
			m.position.x += v * Enemy3D.PX * d
			m.pose(d, "walk", false, Color.WHITE, 0.0, 1, true, 0.0, 0, false, v)
		elif _frame < 150:
			m.pose(d, "idle", (_frame / 40) % 2 == 1, Color.WHITE, 0.0, 1, true, 0.0, 0, false, 0.0)
		else:
			m.pose(d, "idle", false, Color.WHITE, 0.0, 1, true, 0.0, 0, false, 0.0)

func _report_e7() -> void:
	for k in _e7:
		var st: Dictionary = _e7[k]
		var lim: Dictionary = E7[k][2]
		for b in st["rest"]:
			var l: Array = lim[b]
			_check("%s %s: w ruchu %.1f–%.1f° od spoczynku (rozrzut ≥ %.1f°, maks. %.0f°)" % [k, b, float(st["lo"][b]), float(st["hi"][b]), float(l[0]), float(l[1])],
				float(st["hi"][b]) - float(st["lo"][b]) >= float(l[0]) and float(st["hi"][b]) <= float(l[1]))
			_check("%s %s: po 2,5 s postoju zmiana w 0,5 s ponad obrót rodzica %.2f° < %.1f°" % [k, b, float(st["drift"][b]), SETTLE], float(st["drift"][b]) < SETTLE)
		if float(st["floor"]) < INF:
			_check("%s: dół łańcuchów nad podłogą w marszu (najniżej %.3f m)" % [k, float(st["floor"])], float(st["floor"]) > 0.0)
		if float(st["back"]) < INF:
			_check("%s: włosy poza plecami w marszu (najbliżej osi pleców %.3f ≥ %.2f m modelu)" % [k, float(st["back"]), HAIR_BACK], float(st["back"]) >= HAIR_BACK)

## ST3: drugi Stalker, który od klatki KNEEL_FROM klęczy (stan COWER z serwera, jak w grze przez `motion_context`), i wagi czaszki.
func _add_kneel(z: float) -> void:
	_k = Enemy3D.new()
	root.add_child(_k)
	if not _k.setup("stalker"):
		_check("setup stalker (klęk)", false)
		_k = null
		return
	_k.position.z = z
	_k_info = {"kind": "stalker", "alive": true, "winding": false, "grounded": true, "eye_a": 1.0, "st": 2, "lit_seq": 0, "bait_seq": 0, "hit_seq": 0,
		"hit_at": Vector2(2, -32), "hit_from": 1, "slow": false, "pressed": false, "look": Vector3(80, -14, 1)}
	var sk: Skeleton3D = _k.get("_sk")
	var mi: MeshInstance3D = _k.get("_mesh")
	var rest := _skin_now(mi, sk, {})
	var loose := 0
	var skull := 0
	for v in (rest["pos"] as PackedVector3Array).size():
		if rest["pos"][v].y < SKULL_FROM:
			continue
		skull += 1
		if float(rest["head"][v]) < 0.99:
			loose += 1
	_check("stalker: czaszka z nasadą włosów w całości na głowie (%d z %d wierzchołków powyżej %.2f m poza nią)" % [loose, skull, SKULL_FROM],
		skull > 500 and loose == 0)
	# ST5: kosmyk pod brodą w połowie na głowie ciągnął w zamachu poziomą kreskę do klatki, a odłamek końca włosów wisiał na obu łydkach
	var on_head := _weights_of(mi, sk, Enemy3D.PRE + "Head")
	var feet := [_weights_of(mi, sk, Enemy3D.PRE + "LeftFoot"), _weights_of(mi, sk, Enemy3D.PRE + "RightFoot")]
	var below := 0
	var astride := 0
	for v in on_head.size():
		below += int(rest["pos"][v].y < CHIN and on_head[v] > HEAD_HOLD)
		astride += int(feet[0][v] > 0.05 and feet[1][v] > 0.05)
	_check("stalker: pod brodą (niżej niż %.2f m) nic nie idzie za głową (%d), nic nie wisi na obu stopach (%d)" % [CHIN, below, astride], below == 0 and astride == 0)
	sk.skeleton_updated.connect(func() -> void:
		for i in sk.get_bone_count():
			_k_now[i] = sk.get_bone_global_pose(i))

## Klęk: poza z bieżącej klatki, pomiar po sprężynach w klatkach KNEEL_LOOK (poza z poprzedniej klatki).
func _kneel(d: float) -> void:
	if _k == null:
		return
	var f := _frame - 1 - KNEEL_FROM
	if f in KNEEL_LOOK:
		_check_stretch(f)
	if _frame >= KNEEL_FROM:
		_k_info["st"] = int(Enemy3D.STALKER_COWER)
	_k.motion_context(_k_info)
	_k.track_hits(_k_info)
	_k.pose(d, "idle", false, Color.WHITE)

func _check_stretch(f: int) -> void:
	var sk: Skeleton3D = _k.get("_sk")
	var mi: MeshInstance3D = _k.get("_mesh")
	var h := sk.get_bone_global_rest(sk.find_bone(Enemy3D.PRE + "Hips")).origin.y
	var rest := _skin_now(mi, sk, {})
	var now := _skin_now(mi, sk, _k_now)
	var ix: PackedInt32Array = mi.mesh.surface_get_arrays(0)[Mesh.ARRAY_INDEX]
	var p0: PackedVector3Array = rest["pos"]
	var p1: PackedVector3Array = now["pos"]
	var hair: PackedFloat32Array = rest["hair"]
	var head: PackedFloat32Array = rest["head"]
	var long := 0
	var torn := 0
	var top := 0.0
	var under := 0
	var strands := 0
	for tr in ix.size() / 3:
		for j in 3:
			var a := ix[tr * 3 + j]
			var b := ix[tr * 3 + (j + 1) % 3]
			var l := p1[a].distance_to(p1[b])
			if l > 0.12 * h and l > 2.5 * p0[a].distance_to(p0[b]):
				long += 1
				top = maxf(top, l / h)
				if (hair[a] >= 0.5 and head[b] < 0.5) or (hair[b] >= 0.5 and head[a] < 0.5):
					torn += 1
	for v in p1.size():
		if hair[v] >= 0.5:
			strands += 1
			if p1[v].y < -0.02 * h:
				under += 1
	_check("stalker na kolanach %.2f s: rozciągnięte krawędzie %d ≤ %d, najdłuższa %.2f ≤ %.2f H" % [f / 60.0, long, STRETCH_MAX, top, STRETCH_LEN],
		long <= STRETCH_MAX and top <= STRETCH_LEN)
	_check("stalker na kolanach %.2f s: żadnej między włosami a ciałem (%d)" % [f / 60.0, torn], torn == 0)
	_check("stalker na kolanach %.2f s: włosy na ziemi, nie pod nią (%d z %d wierzchołków niżej niż −0,02 H)" % [f / 60.0, under, strands],
		strands > 4000 and under <= strands / 50)

## Waga kości `bone` (pełna nazwa) w każdym wierzchołku.
func _weights_of(mi: MeshInstance3D, sk: Skeleton3D, bone: String) -> PackedFloat32Array:
	var arr := mi.mesh.surface_get_arrays(0)
	var bs: PackedInt32Array = arr[Mesh.ARRAY_BONES]
	var ws: PackedFloat32Array = arr[Mesh.ARRAY_WEIGHTS]
	var n := (arr[Mesh.ARRAY_VERTEX] as PackedVector3Array).size()
	var per := bs.size() / n
	var mine := {}
	for k in mi.skin.get_bind_count():
		var b := sk.find_bone(mi.skin.get_bind_name(k)) if mi.skin.get_bind_name(k) != &"" else mi.skin.get_bind_bone(k)
		if b >= 0 and sk.get_bone_name(b) == bone:
			mine[k] = true
	var out := PackedFloat32Array()
	out.resize(n)
	for i in bs.size():
		if mine.has(bs[i]):
			out[i / per] += ws[i]
	return out

## Siatka po skinningu w układzie szkieletu: `poses` — kość → poza (puste: spoczynek); `head`, `hair` — waga głowy z włosami i samych włosów.
func _skin_now(mi: MeshInstance3D, sk: Skeleton3D, poses: Dictionary) -> Dictionary:
	var arr := mi.mesh.surface_get_arrays(0)
	var vs: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
	var bs: PackedInt32Array = arr[Mesh.ARRAY_BONES]
	var ws: PackedFloat32Array = arr[Mesh.ARRAY_WEIGHTS]
	var per := bs.size() / vs.size()
	var mats: Array[Transform3D] = []
	var is_hair: Array[bool] = []
	var is_head: Array[bool] = []
	for k in mi.skin.get_bind_count():
		var n := String(mi.skin.get_bind_name(k))
		var b := sk.find_bone(n) if n != "" else mi.skin.get_bind_bone(k)
		n = sk.get_bone_name(b)
		mats.append((poses.get(b, sk.get_bone_global_rest(b)) as Transform3D) * mi.skin.get_bind_pose(k))
		is_hair.append(n.begins_with("hair_") or n.begins_with("lock_"))
		is_head.append(is_hair[-1] or n == Enemy3D.PRE + "Head")
	var pos := PackedVector3Array()
	var head := PackedFloat32Array()
	var hair := PackedFloat32Array()
	for v in vs.size():
		var p := Vector3.ZERO
		var wh := 0.0
		var wr := 0.0
		for k in per:
			var w := ws[v * per + k]
			if w <= 0.0:
				continue
			var b := bs[v * per + k]
			p += (mats[b] * vs[v]) * w
			if is_head[b]: wh += w
			if is_hair[b]: wr += w
		pos.append(p)
		head.append(wh)
		hair.append(wr)
	return {"pos": pos, "head": head, "hair": hair}

## Kierunek zgięcia pazurów (1.7.831, `rig_trellis.py` `claw_palm`): przy zacisku (CLAW_DEAD) czubki palców poza kciukiem schodzą
## z płaszczyzny dłoni (normalna z PCA stawów i czubków przy prostych pazurach) ku jej wnętrzu — po stronie nasady kciuka — a w bok
## najwyżej BEND_SIDE tego, co w głąb. Dawniej oś zginania stała u Stalkera prostopadle do dłoni (pazury wygięte w siatce w bok jak
## wachlarz): przy zacisku palce rozjeżdżały się na boki i krzyżowały (w bok 0,10–0,24 m, w głąb 0,00–0,02 m); u Podsłuchacza w bok szło
## 1,5× więcej niż w głąb, u Kapłana 0,58×. Dłoń z rękojeścią (`grip`) sprawdza `_check_grip`.
func _check_bend(e: Node3D, label: String) -> void:
	var sk: Skeleton3D = e.get("_sk")
	var claws: Array = e.get("_claws")
	var grip := String((e.get("_spec") as Dictionary).get("grip", ""))
	for side in [1.0, -1.0]:
		var hand := "Left" if side > 0.0 else "Right"
		if grip == hand:
			continue
		e.set("_claw_k", 0.0)
		e.call("_curl_claws", 0.0, 0.0, 0.0, 0.0, 0.0)
		var pts: Array = []
		var base := {}                                  # palec → nasada
		var tip := {}                                   # kość drugiego członu → czubek przy prostych pazurach
		var thumb := Vector3.ZERO
		var has_thumb := false
		for c in claws:
			if float(c[4]) != side:
				continue
			var g := _pose_g(sk, int(c[0]))
			if bool(c[7]):
				if int(c[3]) == 1:
					thumb = g.origin
					has_thumb = true
				continue
			pts.append(g.origin)
			if int(c[3]) == 1:
				base[int(c[2])] = g.origin
			else:
				tip[int(c[0])] = _claw_tip(sk, int(c[0]))
				pts.append(tip[int(c[0])])
		if pts.size() < 6 or not has_thumb:
			_check("%s: %s — pazury i kciuk do pomiaru zgięcia (%d punktów)" % [label, hand, pts.size()], false)
			continue
		var n := _plane_normal(pts)
		var knuckles := Vector3.ZERO
		for f in base:
			knuckles += base[f]
		if (thumb - knuckles / float(base.size())).dot(n) < 0.0:
			n = -n
		e.set("_claw_k", Enemy3D.CLAW_DEAD)
		e.call("_curl_claws", 0.0, 0.0, 0.0, 0.0, 0.0)
		var inward := 0.0
		var sideways := 0.0
		var all_in := true
		for c in claws:
			if float(c[4]) != side or bool(c[7]) or int(c[3]) != 2:
				continue
			var t0: Vector3 = tip[int(c[0])]
			var d := _claw_tip(sk, int(c[0])) - t0
			var s := n.cross((t0 - (base[int(c[2])] as Vector3)).normalized()).normalized()
			inward += d.dot(n)
			sideways += absf(d.dot(s))
			all_in = all_in and d.dot(n) > 0.0
		e.set("_claw_k", Enemy3D.CLAW_REST)
		e.call("_curl_claws", 0.0, 0.0, 0.0, 0.0, 0.0)
		_check("%s: %s — pazury przy zacisku do wnętrza dłoni (w głąb %.3f, w bok %.3f ≤ %.1f×)" % [label, hand, inward, sideways, BEND_SIDE],
			all_in and inward > 0.0 and sideways <= BEND_SIDE * inward)

## Czubek pazura: koniec drugiego członu (jego oś Y przedłużona o długość pierwszego, jak `_thumb_gap`), z lokalnych póz od korzenia.
func _claw_tip(sk: Skeleton3D, bi: int) -> Vector3:
	var a := _pose_g(sk, sk.get_bone_parent(bi)).origin
	var b := _pose_g(sk, bi)
	return b.origin + b.basis.y.normalized() * (b.origin - a).length()

## Normalna płaszczyzny najlepiej dopasowanej do punktów: dwie główne osie kowariancji iteracją potęgową, potem iloczyn wektorowy.
func _plane_normal(pts: Array) -> Vector3:
	var m := Vector3.ZERO
	for p in pts:
		m += p
	m /= float(pts.size())
	var cov := Basis(Vector3.ZERO, Vector3.ZERO, Vector3.ZERO)
	for p in pts:
		var d: Vector3 = p - m
		cov.x += d * d.x
		cov.y += d * d.y
		cov.z += d * d.z
	var v1 := Vector3(1.0, 0.3, 0.2).normalized()
	for i in 60:
		v1 = (cov * v1).normalized()
	var v2 := v1.cross(Vector3(0.2, 1.0, 0.3)).normalized()
	for i in 60:
		v2 = cov * v2
		v2 = (v2 - v1 * v2.dot(v1)).normalized()
	return v1.cross(v2).normalized()

## Kciuk (enemy3d.gd `_find_thumbs`): w każdej dłoni jeden palec — ten o nasadzie odsuniętej od reszty — zgina się ku pięści, nie wokół
## osi X kości jak pazury (wyginał się w bok albo hakiem na zewnątrz). Przy zacisku czubek bliżej środka pięści niż luźno, przy
## rozczapierzeniu dalej; dłoń z rękojeścią (`grip`) zamyka kciuk na niej — bliżej pięści niż prosty kciuk.
func _check_thumbs(e: Node3D, label: String, finger: int) -> void:
	var sk: Skeleton3D = e.get("_sk")
	var claws: Array = e.get("_claws")
	var grip := String((e.get("_spec") as Dictionary).get("grip", ""))
	for side in [1.0, -1.0]:
		var hand := "Left" if side > 0.0 else "Right"
		var th: Array = claws.filter(func(c: Array) -> bool: return float(c[4]) == side and bool(c[7]))
		_check("%s: %s — kciuk to palec %d (%s)" % [label, hand, finger, ", ".join(th.map(func(c: Array) -> String: return "%d_%d" % [c[2], c[3]]))],
			th.size() == 2 and int(th[0][2]) == finger and int(th[1][2]) == finger)
		if th.size() != 2:
			continue
		var gap := {}
		for st in [["rest", Enemy3D.CLAW_REST], ["clench", Enemy3D.CLAW_DEAD], ["spread", Enemy3D.CLAW_SPREAD]]:
			e.set("_claw_k", float(st[1]))
			e.call("_curl_claws", 0.0, 0.0, 0.0, 0.0, 0.0)
			gap[st[0]] = _thumb_gap(sk, claws, side)
		for c in th:
			sk.set_bone_pose_rotation(int(c[0]), c[1] as Quaternion)
		gap["open"] = _thumb_gap(sk, claws, side)
		e.set("_claw_k", Enemy3D.CLAW_REST)
		if grip == hand:
			_check("%s: %s z rękojeścią — kciuk zamknięty na niej (%.3f < 0,8 × %.3f prosty)" % [label, hand, gap["rest"], gap["open"]],
				float(gap["rest"]) < 0.8 * float(gap["open"]))
		else:
			_check("%s: %s — kciuk przy zacisku ku pięści (%.3f < 0,8 × %.3f luźno), rozczapierzony od niej (%.3f > %.3f)" % [label, hand,
				gap["clench"], gap["rest"], gap["spread"], gap["rest"]], float(gap["clench"]) < 0.8 * float(gap["rest"]) and float(gap["spread"]) > float(gap["rest"]))

## Chwyt tasaka (1.7.811, `rig_trellis.py --attach` + enemy3d.gd `_fit_grip`, `_aim_blade`): kość `RightGrip` (dziecko dłoni) leży na osi
## rękojeści, każdy pazur prawej dłoni ma zgięcie dopasowane do rękojeści; w pozie chwytu skóra pazurów nie wchodzi w rękojeść, palce
## poza kciukiem jej dotykają, wnętrze dłoni nie przechodzi przez nią. Dawniej rękojeść leżała o 35° ukośnie i 4 cm od kanału pięści:
## dwa palce przechodziły przez nią, dwa zamykały się obok. Ostrze w spoczynku po stałym obrocie dłoni idzie w `death_blade.rest_dir`.
func _check_grip(e: Node3D, label: String) -> void:
	var sk: Skeleton3D = e.get("_sk")
	var hand := sk.find_bone(Enemy3D.PRE + "RightHand")
	var gb := sk.find_bone(Enemy3D.PRE + "RightGrip")
	_check("%s: kość RightGrip w prawej dłoni" % label, gb >= 0 and sk.get_bone_parent(gb) == hand)
	if gb < 0:
		return
	var claws: Array = e.get("_claws")
	var right: Array = claws.filter(func(c: Array) -> bool: return float(c[4]) < 0.0)
	var fitted: Array = right.filter(func(c: Array) -> bool: return float(c[8]) >= 0.0)
	_check("%s: zgięcie dopasowane do rękojeści — %d z %d pazurów" % [label, fitted.size(), right.size()], fitted.size() == right.size() and right.size() > 0)
	var blade: Array = e.get("_blade")
	var spec_dir: Array = (e.get("_spec") as Dictionary)["death_blade"]["rest_dir"]
	var rest_blade := (sk.get_bone_global_rest(hand).basis.orthonormalized() * (e.get("_blade_fix") as Basis) * (blade[1] as Vector3)).normalized()
	var want := Vector3(float(spec_dir[0]), float(spec_dir[1]), float(spec_dir[2])).normalized()
	_check("%s: ostrze w spoczynku w kierunku rest_dir (%.1f°)" % [label, rad_to_deg(rest_blade.angle_to(want))], rest_blade.angle_to(want) < deg_to_rad(1.0))
	e.call("_curl_claws", 0.0, 0.0, 0.0, 0.0, 0.0)
	var poses := {}
	for i in sk.get_bone_count():
		poses[i] = _pose_g(sk, i)
	var hi: Transform3D = (poses[hand] as Transform3D).affine_inverse()
	var g: Transform3D = hi * (poses[gb] as Transform3D)
	var o := g.origin
	var a := g.basis.y.normalized()
	var mi: MeshInstance3D = e.get("_mesh")
	var model: Node3D = e.get("_model")
	var xf: Transform3D = (e.call("_transform_under", sk, model) as Transform3D).affine_inverse() * (e.call("_transform_under", mi, model) as Transform3D)
	var bind_bone := PackedInt32Array()
	for b in mi.skin.get_bind_count():
		var bone := mi.skin.get_bind_bone(b)
		bind_bone.append(bone if bone >= 0 else sk.find_bone(mi.skin.get_bind_name(b)))
	var claw_of := {}                                    # kość pazura prawej dłoni → wpis
	for c in right:
		claw_of[int(c[0])] = c
	var span := Vector2(INF, -INF)                       # kłykcie palców (bez kciuka) wzdłuż osi rękojeści
	for c in right:
		if int(c[3]) == 1 and not bool(c[7]):
			var t := ((hi * (poses[int(c[0])] as Transform3D)).origin - o).dot(a)
			span = Vector2(minf(span.x, t), maxf(span.y, t))
	# rękojeść: wierzchołki broni w zasięgu kłykci — mediana odległości od osi (promień) i średnie przesunięcie od osi
	var blade_surface := int((e.get("_spec") as Dictionary)["death_blade"]["surface"])
	var radii := PackedFloat32Array()
	var offset := Vector3.ZERO
	for p in _skinned(mi, blade_surface, bind_bone, poses, hi, xf, -1, {}):
		var q: Vector3 = p[0] - o
		var t := q.dot(a)
		if t >= span.x and t <= span.y:
			radii.append((q - a * t).length())
			offset += q - a * t
	radii.sort()
	var hr := radii[radii.size() / 2] if radii.size() > 0 else 0.0
	offset /= maxf(radii.size(), 1)
	_check("%s: rękojeść na osi RightGrip (promień %.4f, środek %.4f od osi)" % [label, hr, offset.length()], hr > 0.01 and offset.length() < 0.15 * hr)
	# skóra: pazury (dominująca waga) i wnętrze dłoni (bez wag pazurów) w zasięgu rękojeści
	var deepest := 0.0
	var palm_deepest := 0.0
	var gap := {}                                        # palec (bez kciuka) → najmniejsza odległość skóry od powierzchni rękojeści
	for p in _skinned(mi, -blade_surface - 1, bind_bone, poses, hi, xf, hand, claw_of):
		var q: Vector3 = p[0] - o
		var t := q.dot(a)
		if t < span.x - 0.03 or t > span.y + 0.03:
			continue
		var depth: float = hr - (q - a * t).length()
		var c = p[1]
		if c == null:
			palm_deepest = maxf(palm_deepest, depth)
			continue
		deepest = maxf(deepest, depth)
		if not bool(c[7]):
			gap[int(c[2])] = minf(float(gap.get(int(c[2]), INF)), -depth)
	_check("%s: pazury nie wchodzą w rękojeść (najgłębiej %.4f ≤ 0,0015)" % [label, deepest], deepest <= 0.0015)
	_check("%s: wnętrze dłoni nie przechodzi przez rękojeść (najgłębiej %.4f ≤ 0,003)" % [label, palm_deepest], palm_deepest <= 0.003)
	var far := INF if gap.is_empty() else -INF
	for v in gap.values():
		far = maxf(far, float(v))
	_check("%s: palce dotykają rękojeści (palców: %d, największa szczelina %.4f ≤ 0,006)" % [label, gap.size(), far], gap.size() >= 3 and far <= 0.006)

## Wierzchołki siatki po skinningu z póz `poses`, w przestrzeni dłoni (`hi`): powierzchnia `surface` (≥ 0) albo wszystkie poza −surface−1.
## Z `hand` ≥ 0 tylko wierzchołki z wagą dłoni i pazurów (`claws`: kość → wpis) ≥ ½, z wpisem pazura o największej wadze, gdy pazury
## mają ≥ ½ (inaczej null — wnętrze dłoni). Zwraca [[punkt, wpis pazura albo null], ...].
func _skinned(mi: MeshInstance3D, surface: int, bind_bone: PackedInt32Array, poses: Dictionary, hi: Transform3D, xf: Transform3D,
		hand: int, claws: Dictionary) -> Array:
	var out := []
	for s in mi.mesh.get_surface_count():
		if (surface >= 0 and s != surface) or (surface < 0 and s == -surface - 1):
			continue
		var arr := mi.mesh.surface_get_arrays(s)
		var vs: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
		var bs: PackedInt32Array = arr[Mesh.ARRAY_BONES]
		var ws: PackedFloat32Array = arr[Mesh.ARRAY_WEIGHTS]
		var per := bs.size() / vs.size()
		for vi in vs.size():
			var claw = null
			if hand >= 0:
				var own := 0.0
				var clawed := 0.0
				var top := 0.0
				for k in per:
					var w := ws[vi * per + k]
					var bone := bind_bone[bs[vi * per + k]]
					if bone == hand:
						own += w
					elif claws.has(bone):
						own += w
						clawed += w
						if w > top:
							top = w
							claw = claws[bone]
				if own < 0.5:
					continue
				if clawed < 0.5:
					claw = null
			var p := Vector3.ZERO
			for k in per:
				var w := ws[vi * per + k]
				if w <= 0.0:
					continue
				var b := bs[vi * per + k]
				p += w * ((poses[bind_bone[b]] as Transform3D) * (mi.skin.get_bind_pose(b) * (xf * vs[vi])))
			out.append([hi * p, claw])
	return out

## Odległość czubka kciuka (drugi człon przedłużony o długość pierwszego) od środka pięści — średniej drugich stawów pozostałych palców.
## Pozycje z lokalnych póz od korzenia (`_pose_g`): przed pierwszą klatką `get_bone_global_pose` zwraca jeszcze stare pozy.
func _thumb_gap(sk: Skeleton3D, claws: Array, side: float) -> float:
	var t := [-1, -1]
	var fist := Vector3.ZERO
	var n := 0
	for c in claws:
		if float(c[4]) != side:
			continue
		if bool(c[7]):
			t[int(c[3]) - 1] = int(c[0])
		elif int(c[3]) == 2:
			fist += _pose_g(sk, int(c[0])).origin
			n += 1
	var a := _pose_g(sk, int(t[0])).origin
	var b := _pose_g(sk, int(t[1]))
	var tip := b.origin + b.basis.y.normalized() * (b.origin - a).length()
	return (tip - fist / maxf(n, 1)).length()

func _pose_g(sk: Skeleton3D, i: int) -> Transform3D:
	var t := sk.get_bone_pose(i)
	var p := sk.get_bone_parent(i)
	while p >= 0:
		t = sk.get_bone_pose(p) * t
		p = sk.get_bone_parent(p)
	return t

## Wierzchołki z wagą ręki albo dłoni i jednocześnie łańcucha: palce wiszące przy szacie przeszły kiedyś na dół szaty i kołysały się z nią.
func _arm_on_chains(e: Node3D) -> int:
	var bad := 0
	for node in e.find_children("*", "MeshInstance3D", true, false):
		var mi := node as MeshInstance3D
		if mi.skin == null or mi.mesh == null:
			continue
		for surface in mi.mesh.get_surface_count():
			var arrays := mi.mesh.surface_get_arrays(surface)
			if arrays[Mesh.ARRAY_BONES] == null:
				continue
			var bones: PackedInt32Array = arrays[Mesh.ARRAY_BONES]
			var weights: PackedFloat32Array = arrays[Mesh.ARRAY_WEIGHTS]
			var per := bones.size() / (arrays[Mesh.ARRAY_VERTEX] as PackedVector3Array).size()
			for v in bones.size() / per:
				var arm := false
				var chain := false
				for slot in per:
					if weights[v * per + slot] < 0.01:
						continue
					var name := String(mi.skin.get_bind_name(bones[v * per + slot]))
					arm = arm or name.ends_with("Hand") or name.ends_with("Arm") or name.contains("Claw")
					chain = chain or name.begins_with("hem_") or name.begins_with("skull_") or name.begins_with("bone_") or name.begins_with("apron_") \
							or name.begins_with("hair_") or name.begins_with("lock_") or name.begins_with("cloth_") or name.begins_with("ear_") or name.begins_with("rag_")
				if arm and chain:
					bad += 1
	return bad

## Kierunek pierwszej kości łańcucha (głowa → głowa drugiej) w świecie i wysokość końca łańcucha (z przedłużeniem) — ostatnie wywołanie
## w klatce nadpisuje poprzednie.
func _capture() -> void:
	var g := _sk.global_transform
	for b in CHAINS:
		var head := g * _sk.get_bone_global_pose(_sk.find_bone(b)).origin
		var tip := g * _sk.get_bone_global_pose(_sk.find_bone(b.left(-1) + "2")).origin
		var dir := tip - head
		_now[b] = [dir, (tip + dir.normalized() * 0.22 * g.basis.get_scale().x).y]

## Najniższy koniec łańcucha fartucha (z przedłużeniem jak w `_capture`) — ostatnie wywołanie w klatce.
func _capture_apron() -> void:
	if _frame <= 20 or _frame >= 150:
		return
	var g := _rsk.global_transform
	for i in 5:
		var head := g * _rsk.get_bone_global_pose(_rsk.find_bone("apron_%d_1" % (i + 1))).origin
		var tip := g * _rsk.get_bone_global_pose(_rsk.find_bone("apron_%d_2" % (i + 1))).origin
		_rfloor = minf(_rfloor, (tip + (tip - head).normalized() * 0.2 * g.basis.get_scale().x).y)

## Oś ostrza w układzie wroga (+z strona kamery) po pozie z kodu.
func _blade_axis() -> Vector3:
	var blade: Array = _r.get("_blade")
	var basis := _rsk.get_bone_global_pose(int(blade[0])).basis
	return ((_r.global_transform.basis.orthonormalized().inverse() * _rsk.global_transform.basis.orthonormalized()) * (basis * (blade[1] as Vector3))).normalized()

## Kąt od pionu w dół (°) z pozy poprzedniej klatki.
func _measure() -> void:
	for b in _now:
		var dir: Vector3 = _now[b][0]
		if not dir.is_finite():
			_finite = false
			continue
		var ang := rad_to_deg(dir.angle_to(Vector3.DOWN))
		if _frame > 20 and _frame < 150:
			_lo[b] = minf(float(_lo[b]), ang)
			_hi[b] = maxf(float(_hi[b]), ang)
			if b.begins_with("hem"):
				_floor = minf(_floor, float(_now[b][1]))
		if _frame == 270:
			_still[b] = dir
		elif _frame > 270 and _still.has(b):
			_drift[b] = maxf(float(_drift[b]), rad_to_deg(dir.angle_to(_still[b])))

func _process(dt: float) -> bool:
	if _e == null or _sk == null:
		return false
	if _frame > 0:
		_measure()                                 # poza z poprzedniej klatki, po sprężynach
		_measure_e7()
	_frame += 1
	var d := 1.0 / 60.0
	_pose_e7(d)
	_kneel(d)
	if _frame < 150:
		_e.position.x += SPEED * Enemy3D.PX * d
		_e.pose(d, "walk", false, Color.WHITE, 0.0, 1, true, 0.0, 0, false, SPEED)
		if _r != null:
			_r.position.x += R_SPEED * Enemy3D.PX * d
			_r.pose(d, "walk", false, Color.WHITE, 0.0, 1, true, 0.0, 0, false, R_SPEED)
			if _frame > 20:
				_rface = maxf(_rface, absf(_blade_axis().z))
		if _z != null:
			_z.position.x += Z_SPEED * Enemy3D.PX * d
			_z.pose(d, "walk", false, Color.WHITE, 0.0, 1, true, 0.0, 0, false, Z_SPEED)
			if _frame == 149:
				_z_walk = float(_z.get("_claw_k"))
				_z_bend = _claw_bend(_z)
	else:
		_e.pose(d, "idle", false, Color.WHITE)
		if _r != null:
			_r.pose(d, "idle", false, Color.WHITE)
		if _z != null:
			_z.pose(d, "windup", false, Color.WHITE)
	if _frame == 300:
		for b in CHAINS:
			var lim: Array = CHAINS[b]
			_check("%s: w marszu %.1f–%.1f° od pionu (rozrzut ≥ %.0f°, maks. %.0f°)" % [b, float(_lo[b]), float(_hi[b]), float(lim[0]), float(lim[1])],
				float(_hi[b]) - float(_lo[b]) >= float(lim[0]) and float(_hi[b]) <= float(lim[1]))
			_check("%s: po 2,5 s postoju zmiana w 0,5 s %.2f° < %.1f°" % [b, float(_drift[b]), SETTLE], float(_drift[b]) < SETTLE)
		_check("koniec szaty nad podłogą w marszu (najniżej %.3f m)" % _floor, _floor > 0.0)
		_report_e7()
		_check("pozy skończone", _finite)
		if _r != null:
			_check("Rzeźnik: koniec fartucha nad podłogą w marszu (najniżej %.3f m)" % _rfloor, _rfloor > 0.0 and _rfloor < INF)
			var face := float(_r.get("_spec")["death_blade"]["face"])
			_check("Rzeźnik: tasak płazem do kamery w marszu (|oś z| najwyżej %.2f ≤ %.2f)" % [_rface, face], _rface <= face + 0.02)
		if _z != null:
			var rest_k := float(Enemy3D.CLAW_REST)
			_check("Żerca: w marszu pazury zgięte (%.2f > %.2f rad, człon %.1f° od spoczynku)" % [_z_walk, rest_k, _z_bend], _z_walk > rest_k + 0.05 and _z_bend > 5.0)
			var wind_k := float(_z.get("_claw_k"))
			_check("Żerca: w zapowiedzi pazury rozczapierzone (%.2f < 0)" % wind_k, wind_k < 0.0)
		_finish()
	return false

## Kąt (°) pierwszej kości pazura od jej obrotu spoczynkowego — czy zgięcie z kodu dociera do szkieletu.
func _claw_bend(e: Node3D) -> float:
	var c: Array = (e.get("_claws") as Array)[0]
	var sk: Skeleton3D = e.get("_sk")
	return rad_to_deg(sk.get_bone_pose_rotation(int(c[0])).angle_to(c[1] as Quaternion))

func _check(label: String, ok: bool) -> void:
	print("[ENEMY-SPRINGS] %s  %s" % ["PASS" if ok else "FAIL", label])
	if not ok:
		_failed += 1

func _finish() -> void:
	print("[ENEMY-SPRINGS] %s" % ("PASS" if _failed == 0 else "FAIL (%d)" % _failed))
	quit(0 if _failed == 0 else 1)
