extends SceneTree
## Zmiana broni, broń i kilof na plecach (char3d.gd, prawdziwa kolejność z weapon_view.gd `Draw`), wszystkie modele graczy, 60 kl./s:
##  1. dobycie: w żadnej zamianie dłoń nie przeskakuje (najwyżej HAND_STEP na klatkę) i obraca się płynnie (HAND_TURN) — także gdy dobywanej
##     broni nie widać na plecach, bo wisi tam inna, i gdy poprzedniej broni już nie ma (koniec broni mocy: dobycie od razu w drugiej fazie);
##     lewe przedramię też obraca się płynnie (FORE_TURN), ramię nie skręca się wokół własnej osi (ARM_TWIST: dalej rękaw zwęża się jak papierek
##     od cukierka), oś lufy mija kości lewej ręki (BARREL_GAP), a prawy łokieć nie wchodzi w klatkę piersiową (CHEST); broń biała także przy
##     celu w dół (DOWN_AIM): prawe ramię nie skręca się o więcej niż RIGHT_TWIST, a przy sięganiu po nią z pistoletem w dłoni, w czasie
##     dobycia z gry, prawe przedramię obraca się płynnie (RIGHT_FORE);
##  2. każda broń długa i kilof na plecach mają co najmniej jedną taśmę, a broń odłożona na czas pracy rąk — także na wierzchu drugiej;
##  3. kilof przy upadku i wstawaniu: koniec trzonka bez przeskoku (TOOL_STEP) i nie pod ziemią;
##  4. strzał w trakcie podciągania na pomost: lufa na linii celowania;
##  5. zamiany broni nie zostawiają osieroconych węzłów;
##  6. każda broń długa na plecy i z powrotem, na stojąco: łokieć lewej ręki najwyżej ELBOW_UP nad barkiem, a pustej ręki (po odłożeniu i przed
##     chwyceniem) co najmniej ELBOW_LOW pod nim; dłoń trzyma broń aż do puszczenia (LONG_LET), a nie powietrze: wnętrze dłoni leży na siatce
##     broni (PALM_OFF), z bronią po wewnętrznej stronie. Pionowy chwyt GNIEW-4 (oś z gun_gniew4.json) siedzi w pięści: GRIP_AXIS od wnętrza dłoni, w poprzek palców;
##  7. broń biała w spokojnym trzymaniu, w obu zwrotach i przy celu HOLD_AIMS: prawej dłoni z rękojeścią nie zasłania z kamery gry tułów
##     z kamizelką i ładownicami (HAND_SEEN; liczone z siatek postaci), prawe ramię skręca się najwyżej o HOLD_TWIST, a łokieć wisi pod
##     barkiem (ELBOW_LOW) i nie wychodzi przed niego (ELBOW_FWD). W ciosie kilofem, w obu zwrotach i przy celu CHOP_AIMS, obie dłonie
##     zostają na trzonku (HAFT_OFF), a przedramiona obracają się płynnie (CHOP_FORE);
##  8. szybki cios bronią białą, gdy w dłoniach jest inna broń (model zmienia się bez dobycia, QUICK): na początku i na końcu dłonie dochodzą do nowej
##     broni w kilku klatkach (QUICK_STEP), broń nie wychodzi z prawej dłoni (QUICK_OFF), a strzał zaraz po ciosie idzie z lufy na linii celowania;
##  9. kilof na plecach w biegu w przód i tyłem, przy celu w górę (HAFT_AIM): trzonek nie wchodzi w mundur na pośladkach głębiej niż HAFT_IN
##     (liczone z siatki postaci);
##  10. stanowisko warsztatu, od podejścia do odejścia (AT_TABLE): w każdej klatce gracz ma przy sobie dokładnie jeden egzemplarz każdej broni,
##     której nie ma na stole, także gdy na karcie ogląda kolejne. Broń z rąk idzie na plecy albo do kabury i wraca bez przeskoku (GUN_STEP),
##     a odłożona ma taśmy. Tułów przechodzi między pozą z bronią i bez niej płynnie (BODY_TURN), a stopy stoją (FOOT_STEP). Kto czeka na swoją
##     kolej, stoi prosto: biodra ma nad stopami (STAND_HIPS), a kolana prawie wyprostowane (STAND_KNEE). Strzał w chwili odejścia od stołu ma
##     broń od razu w dłoniach, a wylot na linii pocisku (LEAVE_SHOT).
## godot --headless --path prototype -s tools/test_draw.gd      → ma wypisać [DRAW] PASS
const Char3D := preload("res://scripts/char3d.gd")
const Weapons := preload("res://scripts/weapons.gd")
const DT := 1.0 / 60.0
const LOOKS := ["male_scav", "female_scav", "male_hazmat", "female_hazmat", "male_medic", "female_medic"]
const LONG := ["m83", "spread12", "srut8", "sokol6", "hkm9", "lr7", "gniew4", "widmo1", "ciegno6"]
const HAND_STEP := 0.32                      ## m na klatkę: najszybszy ruch dłoni przy zwykłym dobyciu z pleców to ok. 0,28
const TOOL_STEP := 0.35                      ## m na klatkę: koniec trzonka kilofa względem klatki piersiowej (najwięcej 0,31, gdy przy upadku ślizga się po ziemi)
const DRAW_SECS := 0.45
const ELBOW_UP := 0.02                       ## m: przy broni przed sobą łokieć dochodzi prawie do wysokości barku
const ELBOW_LOW := 0.10                      ## m
const HAND_TURN := 60.0                      ## ° na klatkę: najszybszy obrót dłoni na torze broni to ok. 50
const FORE_TURN := 60.0                      ## ° na klatkę: lewe przedramię, najszybciej ok. 45
const ARM_TWIST := 90.0                      ## ° od spoczynku: lewe ramię wokół własnej osi, najwięcej ok. 75
const DOWN_AIM := -50.0                      ## °
const RIGHT_TWIST := 120.0                   ## ° od spoczynku: prawe ramię, najwięcej ok. 100
const RIGHT_FORE := 90.0                     ## ° na klatkę przy dobyciu w 0,2–0,3 s: najwięcej ok. 75
const HOLD_AIMS := [-60.0, 0.0, 60.0]        ## °
const HAND_SEEN := 0.9                       ## część punktów dłoni i rękojeści widocznych z kamery
const HOLD_TWIST := 105.0                    ## ° od spoczynku: najwięcej ok. 60
const ELBOW_FWD := 0.12                      ## m: przy celu w górę bark cofa się z tułowiem, na kilofie najwięcej ok. 0,10
const CHOP_AIMS := [-20.0, 0.0, 20.0]        ## °
const HAFT_OFF := 0.06                       ## m: nasada palców w poprzek trzonka od miejsca, które ma w gardzie (wzdłuż dłoń się przesuwa), najwięcej ok. 0,045
const CHOP_FORE := 75.0                      ## ° na klatkę: najszybciej ok. 60
const QUICK := [["m83", "maczeta"], ["p64", "maczeta"], ["spread12", "kilof"]]
const QUICK_STEP := 0.25                     ## m na klatkę
const QUICK_OFF := 0.02                      ## m: rękojeść względem prawej dłoni w porównaniu ze spokojnym trzymaniem
const SWING_AIMS := [-35.0, 0.0, 35.0]       ## °
const SWING_HEAD := 0.175                    ## m: dłonie, przedramiona i broń od środka głowy w całym ciosie (hełm ma ok. 0,15), najbliżej ok. 0,19
const SWING_WRIST := {"maczeta": 65.0, "kilof": 75.0}      ## °: prawy nadgarstek w ciosie, najwięcej ok. 58 i 70; granica `_set_hand` to 85
const SWING_PACK := 0.0                      ## m: wolna lewa dłoń przed płaszczyzną pleców klatki, najbliżej ok. 0,02
const MAG_GAP := 0.007                       ## m: kości lewej dłoni od pudełka magazynka w powrocie na łoże, najbliżej ok. 0,01 (bęben SOKÓŁ-6); na wprost 0
const HAFT_AIM := 35.0                       ## °
const HAFT_IN := 0.02                        ## m: najwięcej ok. 0,016; bez odsuwania trzonka do 0,05
const HAFT_R := 0.018                        ## m: promień trzonka
const TORSO := ["Hips", "Spine", "Spine1", "Spine2", "Neck"]      ## kości, na których leżą kamizelka i ładownice
const BARREL_GAP := 0.07                     ## m: oś lufy od kości lewego ramienia i przedramienia, najbliżej ok. 9 cm
const PALM_OFF := 0.018                      ## m: środek wnętrza dłoni od najbliższego punktu siatki broni (najwięcej ok. 1,6 cm w zwężeniu łoża WIDMO-1)
const GRIP_AXIS := [0.015, 0.035]            ## m: oś chwytu (Ø 4,2–4,8 cm) od wnętrza dłoni
const GRIP_LEAN := 25.0                      ## °: palce od prostopadłej do osi chwytu
const CHEST := Vector3(0.10, 0.15, 0.10)     ## m: pół środka klatki piersiowej (układ Spine2); z prawym łokciem w środku ręka od strony kamery niknie
const CELL := 0.025                          ## m: komórka siatki punktów broni
const GUN_STEP := 0.15                       ## m na klatkę: koniec broni w drodze z rąk na plecy i z powrotem, najszybciej ok. 0,12
const BODY_TURN := 5.0                       ## ° na klatkę: klatka piersiowa, najszybciej ok. 3
const FOOT_STEP := 0.005                     ## m na klatkę
const STAND_HIPS := 0.015                    ## m: biodra czekającego od środka stóp; z bronią w rękach są 5 cm za nim
const STAND_KNEE := 15.0                     ## °: zgięcie kolan czekającego, najwięcej ok. 12; z bronią w rękach do 25
const LEAVE_SHOT := 1.5                      ## px: najwięcej ok. 0,3
## broń w dłoniach, a dalej po kolei: [broń na stole stanowiska ("" — żadna: gracz czeka na swoją kolej), broń, którą ma wtedy przy sobie]
const AT_TABLE := [
	["m83", ["", ["kilof", "m83", "p64", "spread12"]]],
	["m83", ["m83", ["kilof", "p64", "spread12"]], ["p64", ["kilof", "m83", "spread12"]], ["kilof", ["m83", "p64", "spread12"]], ["spread12", ["kilof", "m83", "p64"]]],
	["m83", ["spread12", ["kilof", "m83", "p64"]], ["m83", ["kilof", "p64", "spread12"]]],
	["p64", ["", ["kilof", "m83", "p64"]]],
	["p64", ["m83", ["kilof", "p64", "spread12"]], ["p64", ["kilof", "m83"]]],
	["kilof", ["", ["kilof", "m83", "p64"]], ["kilof", ["m83", "p64"]]]]
const AT_FRAMES := 40                        ## klatek na każdą broń na stole i na odejście; przejście trwa 21
## [broń w dłoniach, dobywana, broń trzymana jeszcze wcześniej (wisi na plecach)]
const SWAPS := [["m83", "p64", ""], ["p64", "m83", "m83"], ["p64", "spread12", "m83"], ["m83", "spread12", ""], ["maczeta", "spread12", "m83"],
	["hkm9", "m83", "m83"], ["p64", "hkm9", "m83"], ["spread12", "maczeta", ""],
	["m83", "gniew4", "gniew4"], ["spread12", "gniew4", ""], ["gniew4", "m83", "m83"], ["p64", "maczeta", ""], ["maczeta", "p64", ""],
	["p64", "ciegno6", ""]]

class Hero extends Node:
	var weapon := 0
	var kit := Vector3i.ZERO
	var w_state := 0
	var notches := 0

var _fail := 0
var _ran := false
var _c: Node2D
var _view: GDScript
var _draw_state := 0
var _cells := {}                             ## klucz broni → {komórka: punkty siatki} w układzie broni
var _hold := Vector3.ZERO                    ## punkt na osi pionowego chwytu GNIEW-4 (układ broni)
var _body := []                              ## siatki tułowia bieżącej postaci: {bones, binds, at, of, w, faces}

func check(label: String, ok: bool) -> void:
	if not ok:
		_fail += 1
	print("[DRAW] %s  %s" % ["PASS" if ok else "FAIL", label])

func _id(key: String) -> int:
	for w in 64:
		if Weapons.is_valid(w) and String(Weapons.def(w).key) == key:
			return w
	return -1

func _hand(side: String) -> Transform3D:
	return _c._gp(_c._b[side + "Hand"]).orthonormalized()

## Jedna klatka postaci sterowana tak jak w weapon_view.gd `_update_gun3d`. `busy` — pracuje przy stanowisku, więc ręce ma puste (player.gd),
## a na stole leży broń `table` (−1 — żadna).
func _frame(d: RefCounted, p: Hero, aim := Vector2.RIGHT, secs := DRAW_SECS, busy := false, table := -1) -> void:
	d.step(p, secs, DT)
	_c.set_gun(String(Weapons.def(d.held).key))
	_c.draw_to = String(Weapons.def(p.weapon).key) if d.stowing() else ""
	_c.sidearm_away = table == Weapons.START_SIDEARM
	_c.tool_away = table == Weapons.TOOL
	_c.gun_slung = table != d.held
	var stow: int = d.stowed(p.kit, table)
	_c.set_stowed_gun(String(Weapons.def(stow).key) if stow >= 0 else "")
	_c.draw_t = d.t
	_c.update(DT, "idle", 1.0, aim, 0.0, not busy)

## Odstęp osi lufy (od 12 cm przed dłonią do wylotu) od kości lewej ręki bez 6 cm przy nadgarstku.
func _barrel_gap() -> float:
	var out := INF
	var hand := _hand("Left").origin
	var elbow: Vector3 = _c._gp(_c._b["LeftForeArm"]).origin
	for g in [[_c._gun_key, _c._gun], [_c._stowed_key, _c._stowed]]:
		if g[1] == null or not g[1].visible or not Char3D._long_gun(g[0]):
			continue
		var xf: Transform3D = g[1].transform
		var tip: Vector3 = Char3D.gun_info(g[0])["muzzle"]
		var x := (xf.affine_inverse() * hand).x + 0.12
		if x >= tip.x:
			continue
		for bone in [[_c._gp(_c._b["LeftArm"]).origin, elbow], [elbow, hand.move_toward(elbow, 0.06)]]:
			var near := Geometry3D.get_closest_points_between_segments(xf * Vector3(x, tip.y, 0.0), xf * tip, bone[0], bone[1])
			out = minf(out, near[0].distance_to(near[1]))
	return out

## Zamiana broni po `wait` klatkach postoju: {najdłuższy krok dłoni i jego miejsce, największy obrót dłoni i lewego przedramienia na klatkę,
## w pierwszej fazie prawego przedramienia, skręt lewego ramienia, a w drugiej fazie prawego, odstęp lufy, klatki z prawym łokciem w klatce piersiowej}.
func _swap(s: Array, wait := 50, aim := Vector2.RIGHT, secs := DRAW_SECS) -> Dictionary:
	var d: RefCounted = _view.Draw.new()
	var p := Hero.new()
	p.kit = Vector3i(_id("m83"), _id("spread12"), _id("p64"))
	p.w_state = 0
	if String(s[2]) != "":
		p.weapon = _id(String(s[2]))
		_frame(d, p, aim)
	p.weapon = _id(String(s[0]))
	for i in wait:
		_frame(d, p, aim)
	p.weapon = _id(String(s[1]))
	p.w_state = _draw_state
	var last := {"Left": _hand("Left"), "Right": _hand("Right")}
	var fore: Basis = _c._gp(_c._b["LeftForeArm"]).basis
	var reach: Basis = _c._gp(_c._b["RightForeArm"]).basis
	var worst := {"step": 0.0, "at": "", "turn": 0.0, "fore": 0.0, "reach": 0.0, "twist": 0.0, "right": 0.0, "gap": INF, "chest": 0}
	for i in 45:
		_frame(d, p, aim, secs)
		if d.t < 0.0:
			p.w_state = 0
		for side in last:
			var at := _hand(side)
			var step: float = at.origin.distance_to(last[side].origin)
			if step > worst.step:
				worst.step = step
				worst.at = "%s t=%.2f" % [side, d.t]
			worst.turn = maxf(worst.turn, _turn(at.basis, last[side].basis))
			last[side] = at
		var was := fore
		fore = _c._gp(_c._b["LeftForeArm"]).basis
		worst.fore = maxf(worst.fore, _turn(fore, was))
		was = reach
		reach = _c._gp(_c._b["RightForeArm"]).basis
		if d.stowing():
			worst.reach = maxf(worst.reach, _turn(reach, was))
		worst.twist = maxf(worst.twist, rad_to_deg(absf(_c._bone_twist(_c._b["LeftArm"], false))))
		if d.t > 0.46 or d.t < 0.0:
			worst.right = maxf(worst.right, rad_to_deg(absf(_c._bone_twist(_c._b["RightArm"], false))))
		worst.gap = minf(worst.gap, _barrel_gap())
		var elbow: Vector3 = _c._gp(_c._b["Spine2"]).affine_inverse() * _c._gp(_c._b["RightForeArm"]).origin
		worst.chest += int(AABB(-CHEST, CHEST * 2.0).has_point(elbow))
	p.free()
	return worst

func _turn(a: Basis, b: Basis) -> float:
	return rad_to_deg(a.get_rotation_quaternion().angle_to(b.get_rotation_quaternion()))

func _straps(gun: Node3D) -> int:
	var lash := gun.get_node_or_null("Lash") as MeshInstance3D if gun != null else null
	return 0 if lash == null or not lash.visible or lash.mesh == null else lash.mesh.get_surface_count()

func _rest(anim := "idle", frames := 30) -> void:
	for i in frames:
		_c.update(DT, anim, 1.0, Vector2.RIGHT, 0.0)

func _look(look: String) -> void:
	var other: bool = look != _c._char_name
	_c.draw_t = -1.0
	_c.set_gun("p64")
	_rest("idle", 3)
	_c.set_look(look)
	if other:
		_c.set_gun("m83")
		_rest("idle", 1)
		check("%s: nowy model postaci razem z nową bronią nie zaczyna przejścia rąk ze starego szkieletu" % look, _c._arm_snap_t < 0.0)
	_c.set_back_tool("kilof")
	_c.set_sidearm()
	_c.draw_t = -1.0
	_c.draw_to = ""
	# 1. dobycie
	var runs := SWAPS.map(func(s: Array) -> Array: return [s, 50])
	for wait in [50, 65, 80]:                                     # kilof mieści się w rękach w dwóch miejscach; które wypadnie, zależy od fazy oddechu
		runs.append([["m83", "kilof", ""], wait])
	for r in runs:
		var s: Array = r[0]
		var w := _swap(s, r[1])
		check("%s: %s → %s, dłoń bez przeskoku (%.2f m na klatkę, %s; obrót %.0f°, przedramię %.0f°), ramię skręcone o %.0f°, lufa %.1f cm od ręki, prawy łokieć w piersi %d kl."
				% [look, s[0], s[1], w.step, w.at, w.turn, w.fore, w.twist, w.gap * 100.0, w.chest],
				w.step <= HAND_STEP and w.turn <= HAND_TURN and w.fore <= FORE_TURN and w.twist <= ARM_TWIST and w.gap >= BARREL_GAP and w.chest == 0)
	for to in ["maczeta", "kilof"]:
		var w := _swap(["p64", to, ""], 50, Vector2.from_angle(-deg_to_rad(DOWN_AIM)))
		check("%s: p64 → %s przy celu %.0f°, prawe ramię skręcone o %.0f°" % [look, to, DOWN_AIM, w.right], w.right <= RIGHT_TWIST)
		var secs: float = Weapons.def(_id(to)).draw_time
		w = _swap(["p64", to, ""], 50, Vector2.RIGHT, secs)
		check("%s: p64 → %s w %.1f s, prawe przedramię przy sięganiu %.0f° na klatkę" % [look, to, secs, w.reach], w.reach <= RIGHT_FORE)
	_c.draw_t = -1.0
	_c.draw_to = ""
	# 7. broń biała w spokojnym trzymaniu
	_load_body()
	for key in ["maczeta", "kilof"]:
		_c.set_gun(key)
		var seen := 1.0
		var twist := 0.0
		var out := Vector2(-INF, -INF)                             # łokieć względem barku: najbardziej w przód i najwyżej
		for face in [1.0, -1.0]:
			for aim: float in HOLD_AIMS:
				for i in 40:
					_c.update(DT, "idle", face, Vector2(face, 0.0).rotated(-face * deg_to_rad(aim)), 0.0)
				seen = minf(seen, _hand_seen())
				twist = maxf(twist, rad_to_deg(absf(_c._bone_twist(_c._b["RightArm"], false))))
				var elbow: Vector3 = _c._gp(_c._b["RightForeArm"]).origin - _c._gp(_c._b["RightArm"]).origin
				out = out.max(Vector2(elbow.x, elbow.y))
		check("%s: %s w spokojnym trzymaniu — dłoń z rękojeścią widoczna w %.0f%%, prawe ramię skręcone o %.0f°, łokieć %+.2f m przed barkiem i %+.2f m nad nim"
				% [look, key, seen * 100.0, twist, out.x, out.y], seen >= HAND_SEEN and twist <= HOLD_TWIST and out.x <= ELBOW_FWD and out.y <= -ELBOW_LOW)
	for side in ["Left", "Right"]:
		var w := _chop(side)
		check("%s: cios kilofem — %s dłoń schodzi z trzonka o %.1f cm (%s), przedramię obraca się o %.0f° na klatkę"
				% [look, "lewa" if side == "Left" else "prawa", w.off * 100.0, w.at, w.fore], w.off <= HAFT_OFF and w.fore <= CHOP_FORE)
	for key in ["maczeta", "kilof"]:
		var w := _swing(key)
		check("%s: cios %s mija głowę o %.0f cm (%s), nadgarstek %.0f° (%s), lewa dłoń %+.0f cm przed plecami"
				% [look, key, w.head * 100.0, w.head_at, w.wrist, w.wrist_at, w.pack * 100.0],
				w.head >= SWING_HEAD and w.wrist <= SWING_WRIST[key] and (key == "kilof" or w.pack >= SWING_PACK))
	# 8. szybki cios
	for pair in QUICK:
		var w := _quick(pair[0], pair[1])
		check("%s: szybki cios %s z %s w dłoniach — dłoń %.2f m na klatkę (%s), rękojeść %.1f cm od dłoni, strzał po ciosie %.1f px od linii"
				% [look, pair[1], pair[0], w.step, w.at, w.off * 100.0, w.shot], w.step <= QUICK_STEP and w.off <= QUICK_OFF and w.shot <= 2.0)
	for key in ["m83", "sokol6"]:
		var gap := _back_to(key)
		check("%s: po szybkim ciosie lewa dłoń mija magazynek %s o %.0f mm" % [look, key, gap * 1000.0], gap >= MAG_GAP)
	_rest()
	# 6. broń długa w drodze na plecy i z powrotem
	var worst := [-INF, -INF]
	var bad := []
	for key in LONG:
		var w := _carry(key)
		if w[0] > ELBOW_UP or w[1] > -ELBOW_LOW or String(w[2]) != "":
			bad.append("%s %s" % [key, w[2]])
		for i in 2:
			worst[i] = maxf(worst[i], w[i])
	check("%s: broń długa w drodze — łokieć %+.2f m od barku (pusta ręka %+.2f m), broń w dłoni (źle: %s)" % [look, worst[0], worst[1], bad], bad.is_empty())
	# 2. taśmy
	var bare := []
	_c.set_gun("p64")
	for key in LONG:
		_c.set_stowed_gun(key)
		_rest("idle", 3)
		if _straps(_c._stowed) == 0:
			bare.append(key)
	if _straps(_c._tool) == 0:
		bare.append("kilof")
	check("%s: broń i kilof na plecach mają taśmy (bez: %s)" % [look, bare], bare.is_empty())
	bare.clear()
	for pair in [["m83", "spread12"], ["spread12", "m83"], ["sokol6", "m83"], ["srut8", "m83"], ["m83", ""]]:
		_c.set_gun(pair[0])
		_c.set_stowed_gun(pair[1])
		_c.work_kind = "self_heal"
		_rest("work", 60)
		if _straps(_c._gun) == 0:
			bare.append("%s na %s" % pair)
		_c.work_kind = ""
		_rest("idle", 40)
	check("%s: broń odłożona na czas pracy ma taśmy (bez: %s)" % [look, bare], bare.is_empty())
	# 9. trzonek przy pośladkach
	var deep := _haft_in()
	check("%s: trzonek kilofa na plecach w biegu przy celu %.0f° wchodzi w mundur na %.1f cm (%s)" % [look, HAFT_AIM, deep.off * 100.0, deep.at], deep.off <= HAFT_IN)
	# 10. stanowisko warsztatu
	for row in AT_TABLE:
		var w := _at_table(row)
		check("%s: %s w dłoniach, przy stanowisku na stole %s, reszta broni przy sobie; z rąk na plecy i z powrotem %.2f m na klatkę, tułów %.1f°, stopy %.1f cm%s"
				% [look, row[0], " → ".join(row.slice(1).map(func(e: Array) -> String: return e[0] if e[0] != "" else "nic")), w.step, w.turn, w.foot * 100.0, w.bad],
				w.bad == "" and w.step <= GUN_STEP and w.turn <= BODY_TURN and w.foot <= FOOT_STEP)
	for gun in ["m83", "p64"]:
		var off := _leave_shot(gun)
		check("%s: %s, strzał przy odejściu od stołu — broń w dłoniach, wylot %.1f px od linii pocisku" % [look, gun, off], off <= LEAVE_SHOT)
	# 3. kilof przy upadku i wstawaniu
	_c.set_gun("m83")
	_c.set_stowed_gun("spread12")
	_rest()
	var last := Vector3.INF
	var step := 0.0
	var low := INF
	for i in 300:
		_c.update(DT, "down" if i < 180 else "idle", 1.0, Vector2.RIGHT, 0.0)
		var end: Vector3 = _c._tool.transform * Vector3(-0.15, 0.085, 0.0)
		low = minf(low, end.y)
		var rel: Vector3 = _c._gp(_c._b["Spine2"]).affine_inverse() * end
		if last.is_finite():
			step = maxf(step, rel.distance_to(last))
		last = rel
	check("%s: kilof przy upadku i wstawaniu bez przeskoku (%.2f m na klatkę), nad ziemią (%.3f m)" % [look, step, low], step <= TOOL_STEP and low >= 0.0)

## Cios kilofem: {największe odejście nasady palców `side` w poprzek trzonka i jego miejsce, największy obrót przedramienia na klatkę}.
func _chop(side: String) -> Dictionary:
	var knuckle := _bone(side + "HandMiddle1")
	var worst := {"off": 0.0, "at": "", "fore": 0.0}
	for face in [1.0, -1.0]:
		for aim: float in CHOP_AIMS:
			var dir := Vector2(face, 0.0).rotated(-face * deg_to_rad(aim))
			for i in 40:
				_c.update(DT, "idle", face, dir, 0.0)
			var held: Vector3 = _c._gun.transform.affine_inverse() * _c._gp(knuckle).origin
			var fore: Basis = _c._gp(_c._b[side + "ForeArm"]).basis
			_c.swing_t = 0.0
			while _c.swing_t < 1.0:
				_c.update(DT, "idle", face, dir, 0.0)
				var off: float = (_c._gun.transform.affine_inverse() * _c._gp(knuckle).origin - held).slide(Vector3.RIGHT).length()
				if off > worst.off:
					worst.off = off
					worst.at = "zwrot %+.0f, cel %.0f°, faza %.2f" % [face, aim, _c.swing_t]
				var was := fore
				fore = _c._gp(_c._b[side + "ForeArm"]).basis
				worst.fore = maxf(worst.fore, _turn(fore, was))
				_c.swing_t += DT / float(Weapons.def(_id("kilof")).cooldown)
			_c.swing_t = -1.0
	return worst

## Cały cios w obie strony i pod trzema kątami: {najbliższe zbliżenie rąk i broni do środka głowy, największe zgięcie prawego nadgarstka,
## najdalej cofnięta lewa dłoń względem klatki piersiowej, miejsca}.
func _swing(key: String) -> Dictionary:
	var worst := {"head": INF, "head_at": "", "wrist": 0.0, "wrist_at": "", "pack": INF}
	_c.set_gun(key)
	for face in [1.0, -1.0]:
		for aim: float in SWING_AIMS:
			var dir := Vector2(face, 0.0).rotated(-face * deg_to_rad(aim))
			for i in 40:
				_c.update(DT, "idle", face, dir, 0.0)
			_c.swing_t = 0.0
			while _c.swing_t < 1.0:
				_c.update(DT, "idle", face, dir, 0.0)
				var at := "zwrot %+.0f, cel %.0f°, faza %.2f" % [face, aim, _c.swing_t]
				var head: Vector3 = _c._gp(_c._b["Head"]) * Vector3(0.0, 0.11, 0.02)
				var gun: Transform3D = _c._gun.transform
				var lines := [[gun * (_c._gun_info["grip"] as Vector3), gun * (_c._gun_info["muzzle"] as Vector3)]]
				for side in ["Left", "Right"]:
					var hand := _hand(side)
					var elbow: Vector3 = _c._gp(_c._b[side + "ForeArm"]).origin
					var fingers: Vector3 = (hand.basis * (_c._hand[side]["fix"] as Basis).inverse()).x
					lines.append([elbow, hand.origin + fingers * 0.08])
					if side == "Right":
						var bend := rad_to_deg((hand.origin - elbow).angle_to(fingers))
						if bend > worst.wrist:
							worst.wrist = bend
							worst.wrist_at = at
				for l: Array in lines:
					var d := head.distance_to(Geometry3D.get_closest_point_to_segment(head, l[0], l[1]))
					if d < worst.head:
						worst.head = d
						worst.head_at = at
				if _c.swing_t > 0.15 and _c.swing_t < 0.8:
					var back: Array = _c._pack_frame()
					worst.pack = minf(worst.pack, ((back[1] as Basis).inverse() * (_hand("Left").origin - (back[0] as Vector3))).x)
				_c.swing_t += DT / float(Weapons.def(_id(key)).cooldown)
			_c.swing_t = -1.0
	return worst

## Najmniejszy odstęp lewej dłoni od magazynka broni `gun` w powrocie z szybkiego ciosu maczetą (m).
func _back_to(gun: String) -> float:
	var gap := INF
	for face in [1.0, -1.0]:
		for aim: float in SWING_AIMS:
			var dir := Vector2(face, 0.0).rotated(-face * deg_to_rad(aim))
			_c.set_gun("maczeta")
			for i in 27:
				_c.swing_t = i / 26.0
				_c.update(DT, "idle", face, dir, 0.0)
			_c.swing_t = -1.0
			_c.set_gun(gun)
			var mags: Array = _c._gun.find_children("*__mag", "MeshInstance3D", true, false)
			if mags.is_empty():
				return -INF
			for i in 8:
				_c.update(DT, "idle", face, dir, 0.0)
				var points := [_hand("Left").origin]
				for finger in ["LeftHandIndex2", "LeftHandMiddle1", "LeftHandMiddle2", "LeftHandPinky2"]:
					points.append(_c._gp(_bone(finger)).origin)
				for mag: MeshInstance3D in mags:
					var box := mag.mesh.get_aabb()
					var to_mag: Transform3D = mag.transform.affine_inverse() * _c._gun.transform.affine_inverse()
					for p: Vector3 in points:
						var q: Vector3 = to_mag * p
						gap = minf(gap, q.distance_to(q.clamp(box.position, box.end)))
	return gap

## Szybki cios `melee` z bronią `gun` w dłoniach: {najdłuższy krok dłoni przy zmianie modelu i jego miejsce, odejście broni od prawej dłoni,
## wylot od linii celowania przy strzale zaraz po ciosie (px)}.
func _quick(gun: String, melee: String) -> Dictionary:
	var worst := {"step": 0.0, "at": "", "off": 0.0, "shot": 0.0}
	for face in [1.0, -1.0]:
		var dir := Vector2(face, 0.0)
		var held := {}
		for key: String in [melee, gun]:
			_c.set_gun(key)
			for i in 40:
				_c.update(DT, "idle", face, dir, 0.0)
			held[key] = _in_hand()
		var last := {"Left": _hand("Left").origin, "Right": _hand("Right").origin}
		var step_t := DT / float(Weapons.def(_id(melee)).cooldown)
		var n := ceili(1.0 / step_t)
		for i in n + 12:
			var now := melee if i < n else gun
			_c.set_gun(now)
			_c.swing_t = i * step_t if i < n else -1.0
			_c.update(DT, "idle", face, dir, 0.0)
			for side in last:
				var at := _hand(side).origin
				var step: float = at.distance_to(last[side])
				if (i < 5 or i >= n) and step > worst.step:
					worst.step = step
					worst.at = "%s, zwrot %+.0f, klatka %d z %d" % [side, face, i, n]
				last[side] = at
			if i < 3 or i >= n:                                   # dalej w zamachu dłoń obraca się na rękojeści
				worst.off = maxf(worst.off, _in_hand().distance_to(held[now]))
		_c.set_gun(melee)
		_c.swing_t = 0.95
		_c.update(DT, "idle", face, dir, 0.0)
		_c.set_gun(gun)
		_c.swing_t = -1.0
		_c.shot_fired()
		_c.fire_t = 0.0
		_c.update(DT, "idle", face, dir, 0.0)
		var line: Array = _c.aim_points(dir, face, false, gun)
		worst.shot = maxf(worst.shot, absf(_c.muzzle_px.y - (line[1] as Vector2).y))
		_c.fire_t = -1.0
	return worst

## Rękojeść w układzie prawej dłoni.
func _in_hand() -> Vector3:
	return _hand("Right").affine_inverse() * (_c._gun.transform * (_c._gun_info["grip"] as Vector3))

## Broń widoczna na postaci, po jednym kluczu na egzemplarz.
func _worn() -> Array:
	var out := []
	for g in [[_c._gun_key, _c._gun], [_c._stowed_key, _c._stowed], ["p64", _c._sidearm], [_c._tool_key, _c._tool]]:
		if g[1] != null and g[1].visible:
			out.append(g[0])
	out.sort()
	return out

## Obrót klatki piersiowej i miejsca stóp.
func _stance() -> Array:
	return [_c._gp(_c._b["Spine2"]).basis, _c._gp(_c._b["LeftFoot"]).origin, _c._gp(_c._b["RightFoot"]).origin]

## Gracz staje przy stanowisku i od niego odchodzi (wiersz z AT_TABLE): {najszybszy koniec broni z dłoni w drodze na plecy i z powrotem, najszybszy
## obrót klatki piersiowej i krok stopy, pierwsza wada}. Kto ma coś na stole, trzyma dłonie na blacie; czekający stoi prosto.
func _at_table(row: Array) -> Dictionary:
	var d: RefCounted = _view.Draw.new()
	var p := Hero.new()
	p.kit = Vector3i(_id("m83"), _id("spread12"), _id("p64"))
	p.weapon = _id(row[0])
	for i in 50:
		_frame(d, p)
	var out := {"step": 0.0, "turn": 0.0, "foot": 0.0, "bad": ""}
	var was := []
	var body := _stance()
	_c.work_hand = Vector3(0.42, 0.95, -0.5)
	for e: Array in row.slice(1) + [["od stołu", _worn()]]:
		var busy: bool = e[0] != "od stołu"
		_c.work = float(busy and e[0] != "")
		_c.waits = busy and e[0] == ""
		for i in AT_FRAMES:
			_frame(d, p, Vector2.RIGHT, DRAW_SECS, busy, _id(e[0]) if busy else -1)
			var at := [_c._gun.transform * _c._gun_box.position, _c._gun.transform * _c._gun_box.end] if _c._gun.visible else []
			if not at.is_empty() and not was.is_empty():
				out.step = maxf(out.step, maxf(at[0].distance_to(was[0]), at[1].distance_to(was[1])))
			was = at
			var now := _stance()
			out.turn = maxf(out.turn, _turn(now[0], body[0]))
			out.foot = maxf(out.foot, maxf(now[1].distance_to(body[1]), now[2].distance_to(body[2])))
			body = now
			if out.bad == "" and _worn() != e[1]:
				out.bad = "; źle: „%s”, klatka %d — przy sobie %s zamiast %s" % [e[0], i, _worn(), e[1]]
		if out.bad == "" and busy and _c._gun.visible and _straps(_c._gun) == 0:
			out.bad = "; źle: „%s” — broń na plecach bez taśm" % e[0]
		if out.bad == "" and e[0] == "":
			out.bad = _slouch()
	if out.bad == "" and not _c._gun.transform.is_equal_approx(_c._gun_hold_xf):
		out.bad = "; źle: po odejściu broń nie wróciła do rąk"
	p.free()
	return out

## Strzał z broni `gun` w klatce odejścia od stołu, przy którym wisiała na plecach: wylot od linii pocisku (px), INF — broń poza dłońmi.
func _leave_shot(gun: String) -> float:
	_c.set_gun(gun)
	_rest()
	_c.gun_slung = true
	_c.work_hand = Vector3(0.42, 0.95, -0.5)
	_c.work = 1.0
	for i in AT_FRAMES:
		_c.update(DT, "idle", 1.0, Vector2.RIGHT, 0.0, false)
	_c.work = 0.0
	_c.shot_fired()
	_c.fire_t = 0.0
	_c.update(DT, "idle", 1.0, Vector2.RIGHT, 0.0)
	_c.fire_t = -1.0
	_c.gun_slung = false
	if not _c._gun.visible or not _c._gun.transform.is_equal_approx(_c._gun_hold_xf):
		return INF
	return (_c.muzzle_px as Vector2).distance_to(_c.aim_points(Vector2.RIGHT, 1.0, false, gun)[1])

## Postawa czekającego na swoją kolej: „”, gdy stoi prosto, inaczej co jest nie tak.
func _slouch() -> String:
	var at := {}
	for b in ["Hips", "LeftUpLeg", "LeftLeg", "LeftFoot", "RightUpLeg", "RightLeg", "RightFoot"]:
		at[b] = _c._gp(_c._b[b]).origin
	var off: float = at.Hips.x - 0.5 * (at.LeftFoot.x + at.RightFoot.x)
	var knee := 0.0
	for side in ["Left", "Right"]:
		knee = maxf(knee, rad_to_deg((at[side + "Leg"] - at[side + "UpLeg"]).angle_to(at[side + "Foot"] - at[side + "Leg"])))
	return "" if absf(off) <= STAND_HIPS and knee <= STAND_KNEE else "; źle: czekający ma biodra %.1f cm od środka stóp, a kolano zgięte o %.0f°" % [off * 100.0, knee]

## Najgłębsze wejście trzonka kilofa z pleców w mundur w biegu: {off (m, ujemne = prześwit), at}.
func _haft_in() -> Dictionary:
	var sk: Skeleton3D = _c._sk
	var suit := sk.find_child("outfit", true, false) as MeshInstance3D
	var skin := {}                                               # kość → [punkty w jej układzie, numery punktów, wagi]
	for s in suit.mesh.get_surface_count():
		var arr: Array = suit.mesh.surface_get_arrays(s)
		var at: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
		var of: PackedInt32Array = arr[Mesh.ARRAY_BONES]
		var weights: PackedFloat32Array = arr[Mesh.ARRAY_WEIGHTS]
		var n := of.size() / at.size()
		for i in at.size():
			if at[i].x > 0.0 or at[i].y < 0.6 or at[i].y > 1.1 or absf(at[i].z) > 0.25:
				continue
			for k in n:
				var w := weights[i * n + k]
				if w < 0.01:
					continue
				var bind := of[i * n + k]
				var b := suit.skin.get_bind_bone(bind)
				if b < 0:
					b = sk.find_bone(suit.skin.get_bind_name(bind))
				var part: Array = skin.get_or_add(b, [PackedVector3Array(), PackedInt32Array(), PackedFloat32Array()])
				part[0].append(suit.skin.get_bind_pose(bind) * at[i])
				part[1].append(s * 100000 + i)
				part[2].append(w)
	_c.set_gun("m83")
	_c.set_stowed_gun("")
	var worst := {"off": -INF, "at": ""}
	for back in [false, true]:
		_c.back_run = back
		for face in [1.0, -1.0]:
			for i in 70:
				_c.update(DT, "run", face, Vector2(face, 0.0).rotated(-face * deg_to_rad(HAFT_AIM)), 75.0 if back else 95.0)
				if i < 28 or i % 6 != 0:
					continue
				var haft: Transform3D = _c._tool.transform
				var pts := {}
				for b: int in skin:
					var part: Array = skin[b]
					var moved: PackedVector3Array = (haft.affine_inverse() * _c._gp(b)) * (part[0] as PackedVector3Array)
					for k in moved.size():
						pts[part[1][k]] = pts.get(part[1][k], Vector3.ZERO) + moved[k] * part[2][k]
				var out: Vector3 = haft.basis.inverse() * -(_c._gp(_c._b["Spine2"]).basis.orthonormalized() * _c._sk.get_bone_global_rest(_c._b["Spine2"]).basis.orthonormalized().inverse()).x
				for p: Vector3 in pts.values():
					if p.x < -0.15 or p.x > 0.2:
						continue
					var from := p - Vector3(p.x, 0.085, 0.0)
					var up := from.dot(out)
					var aside := (from - out * up).length()
					if aside < HAFT_R and up + sqrt(HAFT_R * HAFT_R - aside * aside) > worst.off:
						worst.off = up + sqrt(HAFT_R * HAFT_R - aside * aside)
						worst.at = "%s, zwrot %+.0f" % ["tyłem" if back else "w przód", face]
	_c.back_run = false
	_rest()
	return worst

func _bone(part: String) -> int:
	for b in _c._sk.get_bone_count():
		if String(_c._sk.get_bone_name(b)).ends_with(part):
			return b
	return -1

## Siatki postaci leżące na kościach TORSO (trójkąt liczy się po najcięższej kości pierwszego wierzchołka).
func _load_body() -> void:
	_body.clear()
	var sk: Skeleton3D = _c._sk
	var torso := TORSO.map(func(n: String) -> int: return _c._b[n])
	for m in sk.get_children():
		if not m is MeshInstance3D or not m.visible or m.skin == null or m.layers == 2:
			continue
		var part := {"bones": [], "binds": [], "at": PackedVector3Array(), "of": PackedInt32Array(), "w": PackedFloat32Array(), "faces": PackedInt32Array()}
		for i in m.skin.get_bind_count():
			var b: int = m.skin.get_bind_bone(i)
			part.bones.append(b if b >= 0 else sk.find_bone(m.skin.get_bind_name(i)))
			part.binds.append(m.skin.get_bind_pose(i))
		for s in m.mesh.get_surface_count():
			var arr: Array = m.mesh.surface_get_arrays(s)
			var at: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
			var of: PackedInt32Array = arr[Mesh.ARRAY_BONES]
			var w: PackedFloat32Array = arr[Mesh.ARRAY_WEIGHTS]
			var idx: PackedInt32Array = arr[Mesh.ARRAY_INDEX]
			var n := of.size() / at.size()
			var kept := {}                                        # wierzchołek siatki → numer w `part`
			for f in range(0, idx.size(), 3):
				var top := 0
				for k in n:
					if w[idx[f] * n + k] > w[idx[f] * n + top]:
						top = k
				if not part.bones[of[idx[f] * n + top]] in torso:
					continue
				for c in 3:
					var v := idx[f + c]
					if not kept.has(v):
						kept[v] = part.at.size()
						part.at.append(at[v])
						for k in 4:
							part.of.append(of[v * n + k])
							part.w.append(w[v * n + k])
					part.faces.append(kept[v])
		_body.append(part)

## Część punktów prawej dłoni (stawy palców) i rękojeści, których z kamery gry nie zasłania tułów z wyposażeniem.
func _hand_seen() -> float:
	var tri := PackedVector3Array()
	for part: Dictionary in _body:
		var bones := []
		for i in part.bones.size():
			bones.append(_c._gp(part.bones[i]) * (part.binds[i] as Transform3D))
		var at := PackedVector3Array()
		for v in part.at.size():
			var p := Vector3.ZERO
			for k in range(v * 4, v * 4 + 4):
				if part.w[k] > 0.0:
					p += (bones[part.of[k]] as Transform3D) * part.at[v] * part.w[k]
			at.append(p)
		for f in part.faces:
			tri.append(at[f])
	var body := TriangleMesh.new()
	body.create_from_faces(tri)
	var points := PackedVector3Array()
	for b in _c._sk.get_bone_count():
		if String(_c._sk.get_bone_name(b)).contains("RightHand"):
			points.append(_c._gp(b).origin)
	var grip: Vector3 = _c._gun_info["grip"]
	for x in [-0.05, -0.025, 0.0, 0.025, 0.05]:
		points.append(_c._gun.transform * (grip + Vector3(x, 0.0, 0.0)))
	var camera: Vector3 = Vector3.BACK.rotated(Vector3.UP, -_c.model_yaw)
	var seen := 0
	for p in points:
		seen += int(body.intersect_ray(p, camera).is_empty())
	return float(seen) / points.size()

## Punkty siatki broni `node` (bez taśm i magazynka) najwyżej co ok. 4 mm, w komórkach CELL.
func _sample(node: Node, xf: Transform3D, out: Dictionary) -> void:
	if node.name == "Lash" or String(node.name).contains("__mag"):
		return
	if node is Node3D:
		xf *= (node as Node3D).transform
	if node is MeshInstance3D and (node as MeshInstance3D).mesh != null:
		var tri: PackedVector3Array = xf * (node as MeshInstance3D).mesh.get_faces()
		for i in range(0, tri.size(), 3):
			var u := tri[i + 1] - tri[i]
			var v := tri[i + 2] - tri[i]
			var n := maxi(ceili(maxf(u.length(), v.length()) / 0.004), 1)
			for a in n:
				for b in n - a:
					var p := tri[i] + (u * (a + 0.33) + v * (b + 0.33)) / n
					var cell := Vector3i((p / CELL).floor())
					if not out.has(cell):
						out[cell] = {}
					out[cell][Vector3i((p / 0.004).round())] = p
	for ch in node.get_children():
		_sample(ch, xf, out)

## Co jest nie tak z bronią `gun` w lewej dłoni ("" = nic). Liczone z siatki broni i pomiaru dłoni, bez toru dobycia.
func _grip_fault(key: String, gun: Node3D) -> String:
	var hand := gun.transform.affine_inverse() * _hand("Left")
	var hd: Dictionary = _c._hand["Left"]
	var axes := hand.basis * (hd["fix"] as Basis).inverse()       # x palce, y grzbiet
	var palm := hand.origin + axes.x * (float(hd["len"]) * Char3D.PALM_AT) - axes.y * float(hd["thick"])
	if key == "gniew4":
		var to := (_hold - palm).slide(Vector3.UP)
		var depth := -to.dot(axes.y)
		var lean := rad_to_deg(absf(asin(clampf(axes.x.y, -1.0, 1.0))))
		if depth < GRIP_AXIS[0] or depth > GRIP_AXIS[1] or lean > GRIP_LEAN:
			return "oś chwytu %.3f m, palce %.0f°" % [depth, lean]
		return ""
	if not _cells.has(key):
		_cells[key] = {}
		for ch in gun.get_children():
			_sample(ch, Transform3D.IDENTITY, _cells[key])
	var near := INF
	var side := 0.0                                           # średnie położenie broni przy dłoni: ujemne po stronie wnętrza
	var n := 0
	var at := Vector3i((palm / CELL).floor())
	for x in [-1, 0, 1]:
		for y in [-1, 0, 1]:
			for z in [-1, 0, 1]:
				for p: Vector3 in (_cells[key] as Dictionary).get(at + Vector3i(x, y, z), {}).values():
					near = minf(near, p.distance_to(palm))
					side += (p - palm).dot(axes.y)
					n += 1
	side /= maxi(n, 1)
	return "" if near <= PALM_OFF and side < PALM_OFF * 0.5 else "siatka %.3f m, strona %+.3f m" % [near, side]

## Odłożenie broni `key` i dobycie jej z powrotem: [łokieć nad barkiem, łokieć pustej ręki, pierwsza wada chwytu]. 30 kl./s.
func _carry(key: String) -> Array:
	var out := [-INF, -INF, ""]
	var at: Array = Char3D.LONG_T[0]
	for stow in [true, false]:
		var t := -0.4
		while t < 1.0:
			var held: bool = stow == (t < 0.44)
			_c.set_gun(key if held else "p64")
			_c.set_stowed_gun("" if held else key)
			_c.draw_to = ("p64" if stow else key) if t >= 0.0 and t < 0.44 else ""
			_c.draw_t = t if t >= 0.0 else -1.0
			_c.update(2.0 * DT, "idle", 1.0, Vector2.RIGHT, 0.0)
			if t >= 0.0:
				var up: float = _c._gp(_c._b["LeftForeArm"]).origin.y - _c._gp(_c._b["LeftArm"]).origin.y
				out[0] = maxf(out[0], up)
				if t > 0.68 if stow else t < 0.24:
					out[1] = maxf(out[1], up)
				elif (t > 0.14 and t < lerpf(at[0], at[1], Char3D.LONG_LET)) if stow else (t > lerpf(at[3], at[2], Char3D.LONG_LET) and t < 0.76):
					var fault := _grip_fault(key, _c._gun if held else _c._stowed)
					if fault != "" and out[2] == "":
						out[2] = "%s t=%.2f: %s" % ["na plecy" if stow else "z pleców", t, fault]
			t += 2.0 * DT / DRAW_SECS
	_c.draw_t = -1.0
	_c.draw_to = ""
	return out

func _mantle_fire() -> void:
	_c.set_look("male_scav")
	for key in ["m83", "spread12", "lr7"]:
		_c.set_gun(key)
		_rest()
		var worst := 0.0
		for i in 24:
			_c.mantle_h = 1.5 - 0.06 * i
			_c.fire_t = 0.0
			_c.update(DT, "jump", 1.0, Vector2.RIGHT, 0.0)
			if i > 6:
				var x: Vector3 = _c._gun.transform.basis.x.normalized()
				worst = maxf(worst, absf(rad_to_deg(asin(clampf(x.y, -1.0, 1.0)))))
		_c.mantle_h = NAN
		_c.fire_t = -1.0
		check("%s: strzał przy podciąganiu na linii celowania (lufa %.1f° od poziomu)" % [key, worst], worst < 6.0)

func _orphans() -> void:
	var swaps := [["m83", "spread12", ""], ["spread12", "m83", ""]]
	for s in swaps:
		_swap(s)
	var before := int(Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT))
	for i in 10:
		for s in swaps:
			_swap(s)
	var more := int(Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT)) - before
	check("20 zamian broni nie zostawia osieroconych węzłów (%+d)" % more, more <= 0)

func _process(_dt: float) -> bool:
	if _ran:
		return true
	_ran = true
	_view = load("res://scripts/weapon_view.gd")
	_draw_state = int((load("res://scripts/weapon_controller.gd") as GDScript).State.DRAW)
	var hold: Array = JSON.parse_string(FileAccess.get_file_as_string("res://art/char3d/gun_gniew4.json"))["hold"]
	_hold = Vector3(hold[0], hold[2], hold[1])
	_c = Char3D.new()
	_c.life_seed = 7
	root.add_child(_c)
	if not _c.setup("male_scav", "m83"):
		print("[DRAW] FAIL: brak modelu postaci")
		quit(1)
		return true
	_c._set_on_screen(true)
	for look in LOOKS:
		_look(look)
	_mantle_fire()
	_orphans()
	print("[DRAW] ", "PASS" if _fail == 0 else "FAIL (%d)" % _fail)
	quit(0 if _fail == 0 else 1)
	return true
