extends RefCounted
## Mowa ciała Ślepca w obrazie (raport Slepiec-AAA etap 2, od 1.7.1005). Poza snopem latarki widać prawie tylko jasną czaszkę, więc każdy stan ma
## przede wszystkim jej ruch: w górę — usłyszał cichy dźwięk, w dół — zaraz zaszarżuje, bezruch i skok w bok — nasłuchuje, powolny opad — zgubił ślad.
## Sylwetka mówi to samo w świetle. Obu rąk nad głowę nie podnosi nigdy: to zamach.
##
## Stan przychodzi z enemy_blind.gd (`view_extra`: `mind`, `hear`, `way`, `up`), u klienta razem z pozycją. Nakłada się na pozę dwunożną z enemy3d.gd
## (`_pose_biped`): `body` przed IK, `head` po nim. Symulacji nie dotyka.

## Co ma w głowie: nic, zaraz zaszarżuje, idzie do dźwięku, przeszukuje, nasłuchuje w miejscu, walczy, wyhamowuje szarżę (enemy_blind.gd `mind`).
enum Mind { REST, COIL, GO, SEEK, HARK, FIGHT, SKID }

## Zapowiedź szarży: przysiad jak napięta sprężyna. s wejścia i wyjścia; w pozie m w dół, ° pochylenia, m bioder w tył.
const GATHER := Vector3(0.08, 9.0, 0.60)       ## …i do końca zapowiedzi zbiera się dalej, równym tempem: m niżej, ° głębszy skłon, s (najdłuższa zapowiedź, na łatwym, trwa 0,59)
const COIL_T := Vector2(0.09, 0.12)
const COIL := Vector3(0.36, 24.0, -0.12)
const COIL_ARM_T := 0.15                        ## s: ręce idą w tył wolniej niż głowa w dół
const COIL_HAND := Vector3(-0.42, 0.78, 0.50)   ## m od osi: dłonie z tyłu, przy biodrach
const COIL_CHIN := 26.0                         ## °: twarz dalej w stronę dźwięku
const COIL_TURN := 0.20                         ## s zwrotu do źródła (zwykły trwa 0,30, SPEC `turn_time`)
## Usłyszał cicho: czaszka w górę i przechył do źródła. s wejścia, trzymania i powrotu; m w górę, ° wyprostu.
const PERK_T := Vector3(0.10, 0.32, 0.40)
const PERK := Vector2(0.09, 17.0)
const PERK_ROLL := 20.0
const PERK_CHIN := 9.0
const PERK_GAP := 0.9                           ## s: seria cichych dźwięków nie podrywa głowy co klatkę
const PERK_SLEEP := 1.5                         ## śpiący siedzi z głową przy kolanach: podnosi ją tyle razy wyżej i trzyma, póki nasłuchuje (`heed`)
## Nasłuch w miejscu (Mind.HARK): dłoń przed sobą, głowa skacze z boku na bok i zastyga.
const HARK_T := Vector2(0.14, 0.22)
const HARK_YAW := [34.0, -22.0]                 ## ° w stronę kamery i od niej
const HARK_SNAP := 0.07                         ## s skoku głowy
const HARK_HOLD := 0.36                         ## s bezruchu między skokami
## Macanie drogi: wyciągnięta dłoń (m od osi, wysokość, rozstaw), jej wahania na boki i Hz.
const GROPE_T := Vector2(0.28, 0.20)
const GROPE := Vector3(0.50, 1.02, 0.26)
const GROPE_SWAY := Vector3(0.05, 0.07, 0.17)
const GROPE_HZ := 0.8
## Między ciosami i w pogoni: pazury gotowe przed piersią (m od osi, wysokość, rozstaw), na przemian w górę i w dół; m przysiadu, ° pochylenia i kołysania,
## Hz. Bez tego po ciosie stał ok. 1 s jak manekin (A4).
const READY_T := Vector2(0.20, 0.12)
const READY := Vector3(0.44, 0.96, 0.40)
const READY_BODY := Vector4(0.06, 6.0, 4.0, 1.3)
## Zgubił ślad (enemy_blind.gd `LOST`: stoi wtedy 1,3 s): s całego gestu, ° rozglądania, ° opadu głowy.
const LOST_T := 1.6
const LOST_YAW := 30.0
const LOST_NOD := 24.0
const LOST_OUT := 0.10
## Pobudka: czaszka od razu w górę, a ciało wstaje z kucek przez tyle s. W zapowiedzi szarży nie wstaje wcale: z kucek prosto w przysiad.
const RISE_T := 0.75
const RISE := Vector2(0.30, 16.0)
const BURST := Vector2(0.26, 7.0)              ## zapowiedź prosto ze snu: czaszka jest już nisko, więc zamiast opaść wyrywa w przód (m bioder, ° pochylenia)
## Bieg w szarży (etap 3): prawdziwy bieg z fazą lotu, nie szybki marsz w przysiadzie. Ułamek cyklu, przez który stopa stoi; m modelu: uniesienie
## stopy w przenoszeniu, obniżenie bioder, ich ruch w górę w locie; ułamek prędkości podpory, z którą stopa odrywa się i ląduje.
const RUN_DUTY := 0.36
const RUN := Vector4(0.36, 0.05, 0.035, 0.5)
const RUN_TOES := 0.45
const RUN_FIRST := 0.30                         ## m modelu: uniesienie stopy w pierwszym, krótszym kroku
## Wymach w biegu, przeciwnie do nóg: dłoń w przód i w tył ponad pozę szarży (m modelu), ° barków i miednicy. Bez niego ręce sterczały jak u lunatyka.
const RUN_SWING := Vector3(0.11, 8.0, 5.0)
## Hamowanie: noga przednia zaparta tak daleko przed biodrami, tylna za nimi, biodra w dół i w tył (ułamki wysokości bioder), ° odchylenia. Tylna jest
## w powietrzu (m modelu): z ziemi ściągała biodra w dół, więc klękał, a potem jechała po betonie (runda 1 krytyka etapu 3).
const SKID := Vector4(0.46, -0.05, 0.06, -0.08)
const SKID_LIFT := 0.18
const SKID_LEAN := -16.0
const SKID_BACK := 0.40                        ## ułamek wysokości bioder: tak daleko w tyle stopa może jeszcze stać
const SKID_FOOT := 225.0                       ## px/s względem ciała: najszybszy ruch stopy w hamowaniu (3,75 px w klatce, w biegu robi do 3,6)
## Żuchwa (raport Slepiec-AAA D3, wariant C autora; kość `jaw` z `tools/rig_jaw.py`): w ciszy zamknięta, w zapowiedzi szarży, w szarży i w zamachu
## otwarta jak do wrzasku; cios ją zatrzaskuje, a po śmierci opada. ° otwarcia: cisza i wrzask; s otwierania i zatrzaśnięcia; ° czaszki w górę przy wrzasku.
const JAW := Vector2(-8.0, 44.0)
const JAW_T := Vector2(0.10, 0.055)
const JAW_CHIN := 8.0
const JAW_SHIVER := Vector2(1.6, 18.0)          ## ° i Hz drżenia przy wrzasku (nie u martwego)
const JAW_PIVOT := Vector3(0.033, 0.086, 0.0)   ## m od zawiasu do stawu głowy: żuchwa zsuwa się po łuku wokół niego, bo w miejscu wchodziła w szyję
const HEAR_YAW := 72.0
const HEAR_PITCH := 34.0

var m                             ## enemy3d.gd
var mind := 0
var way := 1.0                    ## strona źródła w świecie
var up := 0
var coil := 0.0
var _coil_t := 0.0                              ## s od początku zapowiedzi
var _arms := 0.0
var _perk_t := 99.0
var _heeds := false
var _hark := 0.0
var _hark_t := 0.0
var _grope := 0.0
var _grope_t := 0.0
var _ready := 0.0
var _ready_t := 0.0
var _lost_t := 99.0
var _lost := 0.0                  ## 0–1: gest zgubionego śladu; nowy dźwięk albo cel gasi go w 0,1 s, żeby nie znosił uniesienia i przysiadu
var _low := 0.0
var _slept := false
var _hear := -1
var _yaw := 0.0                   ## ° bieżący obrót głowy w nasłuchu
var lead := "Right"               ## noga, na której hamuje
var _first := ""                  ## noga w pierwszym kroku biegu i ułamek przenoszenia, od którego ruszyła
var _first_s := 0.0
var _run_u := 0.0                 ## ułamek cyklu biegu w ostatniej klatce
var gape := 0.0                   ## 0–1: otwarcie żuchwy
var _gape_t := 0.0
var _jaw := -1

func _init(model) -> void:
	m = model
	_jaw = m._chin

func info(d: Dictionary) -> void:
	var was := mind
	mind = int(d.get("mind", Mind.REST))
	way = float(d.get("way", 1.0))
	up = int(d.get("up", 0))
	var n := int(d.get("hear", 0))
	if _hear >= 0 and n != _hear and _perk_t > PERK_GAP and mind != Mind.COIL and mind != Mind.FIGHT:
		_perk_t = _perk_in()
	_hear = n
	if was != mind:
		if mind == Mind.HARK:
			_hark_t = 0.0
		if mind == Mind.SKID:
			lead = landing()
			_stand.clear()
		if mind == Mind.REST and was in [Mind.GO, Mind.SEEK, Mind.HARK]:
			_lost_t = 0.0

func step(delta: float, anim: String, dead: bool) -> void:
	var on := 0.0 if dead else 1.0
	coil = move_toward(coil, on if mind == Mind.COIL else 0.0, delta / (COIL_T.x if mind == Mind.COIL else COIL_T.y))
	_coil_t = _coil_t + delta if mind == Mind.COIL else (0.0 if coil <= 0.0 else _coil_t)
	_arms = move_toward(_arms, on if mind == Mind.COIL else 0.0, delta / (COIL_ARM_T if mind == Mind.COIL else COIL_T.y))
	# zęby schodzą się razem z ciosem: zatrzask po nim trwałby przez zwolnienie czasu (Feel.hitstop) i paszcza stałaby półotwarta w najlepiej widocznej klatce
	var bites: bool = anim == "windup" and is_finite(m._motion_remaining) and m._motion_remaining <= JAW_T.y
	var screams := dead or (mind == Mind.COIL or anim == "run" or anim == "windup") and not bites
	gape = move_toward(gape, 1.0 if screams else 0.0, delta / (JAW_T.x if screams else JAW_T.y))
	_gape_t = 0.0 if dead else _gape_t + delta
	_perk_t += delta
	_lost_t += delta
	_lost = move_toward(_lost, on if mind == Mind.REST else 0.0, delta / LOST_OUT)
	var heeds: bool = anim == "sleep" and m.heed.z > 0.5 and not dead
	if heeds:
		_perk_t = minf(_perk_t, PERK_T.x + PERK_T.y) if _heeds else _perk_in()
	_heeds = heeds
	var harks := mind == Mind.HARK
	_hark = move_toward(_hark, on if harks else 0.0, delta / (HARK_T.x if harks else HARK_T.y))
	_hark_t += delta
	var gropes := (mind == Mind.GO or mind == Mind.SEEK) and anim == "walk"
	_grope = move_toward(_grope, on if gropes else 0.0, delta / (GROPE_T.x if gropes else GROPE_T.y))
	_grope_t += delta
	var fights := mind == Mind.FIGHT and (anim == "idle" or anim == "walk")
	_ready = move_toward(_ready, on if fights else 0.0, delta / (READY_T.x if fights else READY_T.y))
	_ready_t += delta
	if anim == "sleep":
		_slept = true
		_low = 0.0
	elif _slept:
		_slept = false
		_low = 1.0
	else:
		_low = move_toward(_low, 0.0, delta / RISE_T * (1.0 - coil))
	var side := 0.0
	if _hark > 0.0:
		var k := _hark_t / HARK_HOLD
		var to: float = HARK_YAW[int(k) % 2]
		var from: float = 0.0 if k < 1.0 else HARK_YAW[(int(k) + 1) % 2]
		side = lerpf(from, to, smoothstep(0.0, HARK_SNAP, fposmod(k, 1.0) * HARK_HOLD)) * _hark
	elif _lost_t < LOST_T:
		var u := _lost_t / LOST_T
		side = LOST_YAW * sin(TAU * u) * sin(PI * u) * _lost
	_yaw = side

## Droga ciała na cykl biegu (px); `step` — pół drogi stopy w podporze (m modelu).
func run_cycle(step: float) -> float:
	return 2.0 * step / RUN_DUTY * m._scale / m.PX

## Najdalej w podporze zaczyna odpychająca się noga (ułamek kroku za biodrem). Ze snu tak daleko w tyle są obie stopy: przy późniejszej fazie druga miała dwie klatki,
## żeby przejść w przód, więc szorowała po ziemi, a obie zostawały 8 px za biodrami (runda 2 krytyka etapu 3).
const START_BACK := -0.25

## Faza, od której zaczyna bieg: stopa bardziej z tyłu stoi dokładnie tam, gdzie stała, i odpycha się; druga od razu idzie w przód.
func run_start(step: float, push := "") -> float:
	var x := {}
	for side: String in ["Right", "Left"]:
		x[side] = m._gp(m._b[side + "Foot"]).origin.x - m._gp(m._b[side + "UpLeg"]).origin.x
	if push == "":
		push = "Right" if float(x["Right"]) < float(x["Left"]) else "Left"
	var back := START_BACK if _low > 0.2 else -0.6                      # `_low`: jeszcze nie wstał
	var k := 1.0 - RUN_DUTY + RUN_DUTY * (1.0 - clampf(float(x[push]) / step, back, 0.6)) * 0.5
	_first = "Left" if push == "Right" else "Right"
	_first_s = clampf(fposmod(k + 0.5, 1.0) / (1.0 - RUN_DUTY), 0.0, 0.9)
	return TAU * fposmod(k + (0.0 if push == "Right" else 0.5), 1.0)

## Stopy i biodra w biegu: podpora liniowa (stopa stoi), przenoszenie z piętą w górę zaraz po wybiciu, biodra wyżej w locie.
func run(p: Dictionary, ph: float, step: float) -> void:
	var u := fposmod(ph / TAU, 1.0)
	_run_u = u
	p["drop"] = RUN.y
	p["bob"] = RUN.z * cos(2.0 * TAU * (u - (0.5 - RUN_DUTY) * 0.5))
	var swing := cos(ph)
	p["chest_yaw"] = float(p.get("chest_yaw", 0.0)) + RUN_SWING.y * swing
	p["pelvis_yaw"] = float(p.get("pelvis_yaw", 0.0)) - RUN_SWING.z * swing
	p["hR"] = (p["hR"] as Vector3) + Vector3(RUN_SWING.x * swing, 0.0, 0.0)
	p["hL"] = (p["hL"] as Vector3) - Vector3(RUN_SWING.x * swing, 0.0, 0.0)
	for side: String in ["Right", "Left"]:
		var k := fposmod(u + (0.0 if side == "Right" else 0.5), 1.0)
		var at := Vector3.ZERO
		if k < 1.0 - RUN_DUTY:
			var s := k / (1.0 - RUN_DUTY)
			var slope := -2.0 * step * (1.0 - RUN_DUTY) / RUN_DUTY * RUN.w
			at.x = step * (6.0 * s * s - 4.0 * s * s * s - 1.0) + slope * (s - 3.0 * s * s + 2.0 * s * s * s)
			at.y = RUN.x * sin(PI * pow(s, 0.65))
			if side == _first:                                              # pierwszy krok zaczyna z ziemi w połowie łuku: ma własny, inaczej szorował po niej
				at.y = RUN_FIRST * sin(PI * clampf((s - _first_s) / (1.0 - _first_s), 0.0, 1.0))
			p["toe" + side.left(1)] = -RUN_TOES * smoothstep(0.45, 0.85, s)      # palce w górę przed lądowaniem
		else:
			at.x = step * (1.0 - 2.0 * (k - 1.0 + RUN_DUTY) / RUN_DUTY)
			if side == _first:
				_first = ""
		at.x += m._sk.get_bone_global_rest(m._b[side + "UpLeg"]).origin.x - m._sk.get_bone_global_rest(m._b[side + "Foot"]).origin.x
		p["f" + side.left(1)] = at

## Noga, która wyląduje pierwsza: na niej hamuje. Ta, która właśnie stoi, zostaje w tyle i nie zdążyłaby przejść w przód.
func landing() -> String:
	var r := _run_u / (1.0 - RUN_DUTY)
	var l := fposmod(_run_u + 0.5, 1.0) / (1.0 - RUN_DUTY)
	return "Right" if l >= 1.0 or r < 1.0 and r > l else "Left"

## Wyhamowanie szarży: zapiera się jedną nogą, tułów zostaje z tyłu, dłonie szukają przed sobą oparcia.
func skid(p: Dictionary) -> void:
	var h: float = m._sk.get_bone_global_rest(m._b["Hips"]).origin.y
	p["lean"] = SKID_LEAN
	p["drop"] = SKID.z * h
	p["shift"] = SKID.w * h
	p["hk"] = 0.4
	for side: String in ["Right", "Left"]:
		var sg := 1.0 if side == "Right" else -1.0
		var braced := side == lead
		var off: float = m._sk.get_bone_global_rest(m._b[side + "UpLeg"]).origin.x - m._sk.get_bone_global_rest(m._b[side + "Foot"]).origin.x
		p["f" + side.left(1)] = Vector3(off + (SKID.x if braced else SKID.y) * h, 0.0 if braced else SKID_LIFT, 0.04 * sg)
		p["h" + side.left(1)] = Vector3(m._x0 + (0.44 if braced else 0.62) * h, (0.92 if braced else 1.12) * h, 0.52 * h * sg)

var _stand := {}                               ## strona → miejsce w świecie, w którym stopa stoi w hamowaniu

## Stopy w hamowaniu, z miejsc `was` z poprzedniej klatki (układ szkieletu): dopóki zaparta nie wyląduje, stojąca zostaje na ziemi, a dopiero potem się
## odrywa. Ze zwykłego przejścia póz stopa przeskakiwała o 6 px w pierwszej klatce, a potem przez 4 klatki obie były w powietrzu (runda 2 krytyka etapu 3).
func skid_feet(p: Dictionary, was: Dictionary, delta: float) -> void:
	var goal := {}
	skid(goal)
	var h: float = m._sk.get_bone_global_rest(m._b["Hips"]).origin.y
	var far: float = SKID_FOOT * m.PX / m._scale * delta
	for side: String in ["Right", "Left"]:
		var rest: Vector3 = m._sk.get_bone_global_rest(m._b[side + "Foot"]).origin
		var at: Vector3 = (was[side] as Vector3) - rest
		var to: Vector3 = goal["f" + side.left(1)]
		if m._foot_locks.has(side):
			_stand[side] = m._foot_locks[side]
		if m._foot_locks.has(side) and side == lead or _stand.has(side) and not m._foot_locks.has(lead):
			at = m._sk.global_transform.affine_inverse() * (_stand[side] as Vector3) - rest      # stoi w świecie, ciało jedzie dalej
			if side == lead or at.x > -SKID_BACK * h:                    # dalej w tyle stopa ściągałaby biodra: odrywa się
				p["f" + side.left(1)] = Vector3(at.x, 0.0, at.z)
				continue
		_stand.erase(side)
		if side == lead:
			var x := move_toward(at.x, to.x, far)
			var up := minf(absf(to.x - x) * 0.4, SKID_LIFT)      # schodzi na ziemię dopiero nad miejscem, w którym się zaprze
			p["f" + side.left(1)] = Vector3(x, move_toward(at.y, up, far * 0.5), move_toward(at.z, to.z, far))
		else:                                                     # odrywa się najpierw w górę, inaczej szorowała po ziemi
			p["f" + side.left(1)] = Vector3(move_toward(at.x, to.x, far * smoothstep(0.0, 0.5 * SKID_LIFT, at.y)), move_toward(at.y, to.y, far * 0.7), to.z)

## Ile razy szybciej niż zwykle poza przechodzi w bieżącą: w napięcie zapowiedzi i w hamowanie, które trwa ledwie 0,12 s.
func haste() -> float:
	return 3.0 if mind == Mind.SKID else 1.0 + 1.5 * coil

## 0–1: poderwana głowa.
func perk() -> float:
	var t := _perk_t
	return smoothstep(0.0, PERK_T.x, t) * (1.0 - smoothstep(PERK_T.x + PERK_T.y, PERK_T.x + PERK_T.y + PERK_T.z, t)) * (1.0 - coil)

## Chwila wejścia, w której głowa jest już tak wysoko jak teraz: następny dźwięk w trakcie powrotu podnosi ją stamtąd, a nie od zera.
func _perk_in() -> float:
	var k := smoothstep(0.0, PERK_T.x, _perk_t) * (1.0 - smoothstep(PERK_T.x + PERK_T.y, PERK_T.x + PERK_T.y + PERK_T.z, _perk_t))
	return PERK_T.x * (0.5 - sin(asin(1.0 - 2.0 * k) / 3.0))

## 0–1: opuszczona głowa po zgubieniu śladu.
func _droop() -> float:
	var u := _lost_t / LOST_T
	return smoothstep(0.2, 0.7, u) * (1.0 - smoothstep(0.85, 1.6, u)) * _lost

## Tułów i dłonie w parametrach pozy, przed IK. `calm` — waga postoju i marszu (0 w ciosie, locie i ogłuszeniu), `asleep` — waga snu.
func body(p: Dictionary, calm: float, asleep := 0.0) -> void:
	var x0: float = m._x0
	var g := _grope * calm
	if g > 0.0:
		var s := sin(TAU * GROPE_HZ * _grope_t)
		var c := cos(TAU * GROPE_HZ * 2.0 * _grope_t)
		var to := Vector3(x0 + GROPE.x + GROPE_SWAY.x * c, GROPE.y + GROPE_SWAY.y * c, GROPE.z + GROPE_SWAY.z * s)
		p["hR"] = (p["hR"] as Vector3).lerp(to, g)
	var r := smoothstep(0.0, 1.0, _ready) * calm
	if r > 0.0:
		var w1 := sin(TAU * READY_BODY.w * _ready_t)
		p["drop"] = float(p["drop"]) + READY_BODY.x * r
		p["lean"] = float(p["lean"]) + (READY_BODY.y + 2.0 * w1) * r
		p["head_roll"] = float(p["head_roll"]) + READY_BODY.z * 2.0 * sin(TAU * READY_BODY.w * 0.5 * _ready_t) * r
		p["chest_yaw"] = float(p["chest_yaw"]) + READY_BODY.z * w1 * r
		p["hR"] = (p["hR"] as Vector3).lerp(Vector3(x0 + READY.x + 0.05 * w1, READY.y + 0.10 * w1, READY.z), r)
		p["hL"] = (p["hL"] as Vector3).lerp(Vector3(x0 + READY.x - 0.05 * w1, READY.y - 0.10 * w1, -READY.z), r)
	var h := _hark * calm
	if h > 0.0:
		p["drop"] = float(p["drop"]) + 0.05 * h
		p["hR"] = (p["hR"] as Vector3).lerp(Vector3(x0 + GROPE.x, GROPE.y + 0.04, GROPE.z), h)
	var k := perk() * (calm + asleep * PERK_SLEEP)
	if k > 0.0:
		p["drop"] = float(p["drop"]) - PERK.x * k
		p["lean"] = float(p["lean"]) - PERK.y * k
		p["head_roll"] = float(p["head_roll"]) + PERK_ROLL * k
		p["nod"] = float(p["nod"]) - PERK_CHIN * k
	var d := _droop() * calm
	if d > 0.0:
		p["nod"] = float(p["nod"]) + LOST_NOD * d
		p["lean"] = float(p["lean"]) + 11.0 * d
		p["drop"] = float(p["drop"]) + 0.10 * d
	var w := smoothstep(0.0, 1.0, _low) * calm * (1.0 - coil)
	if w > 0.0:
		p["drop"] = float(p["drop"]) + RISE.x * w
		p["lean"] = float(p["lean"]) + RISE.y * w
	var still := clampf(calm + asleep, 0.0, 1.0)         # przerwana zapowiedź (cios, ogłuszenie, upadek) i start szarży gaszą ją razem ze swoją pozą
	var c2 := smoothstep(0.0, 1.0, coil) * still
	if c2 > 0.0:
		var l := smoothstep(0.0, 1.0, _low)
		var tight := clampf(inverse_lerp(COIL_T.x, GATHER.z, _coil_t), 0.0, 1.0)
		p["lean"] = float(p["lean"]) + GATHER.y * tight * c2
		p["drop"] = float(p["drop"]) + (COIL.x + GATHER.x * tight) * (1.0 - asleep) * c2      # śpiący już siedzi: z przysiadem ponad to biodra sunęły po podłodze
		p["lean"] = float(p["lean"]) + (COIL.y + BURST.y * l) * c2
		p["shift"] = float(p["shift"]) + (COIL.z + BURST.x * l) * c2
		p["nod"] = float(p["nod"]) - COIL_CHIN * c2
	var a := smoothstep(0.0, 1.0, _arms) * still
	if a > 0.0:
		for side: String in ["R", "L"]:
			var sg := 1.0 if side == "R" else -1.0
			p["h" + side] = (p["h" + side] as Vector3).lerp(Vector3(x0 + COIL_HAND.x, COIL_HAND.y, COIL_HAND.z * sg), a)

## Żuchwa i uniesienie czaszki, po wszystkich obrotach głowy.
func jaw() -> void:
	if _jaw < 0:
		return
	var k := smoothstep(0.0, 1.0, gape)
	var turn := deg_to_rad(lerpf(JAW.x, JAW.y, k) + JAW_SHIVER.x * sin(TAU * JAW_SHIVER.y * _gape_t) * k)
	var sk: Skeleton3D = m._sk
	sk.set_bone_pose_rotation(_jaw, Quaternion(Vector3.FORWARD, turn))
	sk.set_bone_pose_position(_jaw, sk.get_bone_rest(_jaw).origin + JAW_PIVOT.rotated(Vector3.FORWARD, maxf(turn, 0.0)) - JAW_PIVOT)
	var skull: int = m._b["Head"]
	sk.set_bone_pose_rotation(skull, sk.get_bone_pose_rotation(skull) * Quaternion(Vector3.BACK, deg_to_rad(JAW_CHIN) * k))

## Twarz: do źródła po usłyszeniu i w zapowiedzi, na boki w nasłuchu.
func head(calm: float) -> void:
	var w := maxf(perk(), smoothstep(0.0, 1.0, coil)) * calm
	if w > 0.0:
		m._turn_head(Vector2(way * 100.0, -60.0 * up), w, HEAR_YAW, HEAR_PITCH)
	if absf(_yaw) > 0.1 and calm > 0.0:
		m._rot_world(m._b["Neck"], Vector3.UP, -deg_to_rad(_yaw) * 0.35 * calm)
		m._rot_world(m._b["Head"], Vector3.UP, -deg_to_rad(_yaw) * 0.65 * calm)
