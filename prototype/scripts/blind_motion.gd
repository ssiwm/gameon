extends RefCounted
## Mowa ciała Ślepca w obrazie (raport Slepiec-AAA etap 2, od 1.7.1005). Poza snopem latarki widać prawie tylko jasną czaszkę, więc każdy stan ma
## przede wszystkim jej ruch: w górę — usłyszał cichy dźwięk, w dół — zaraz zaszarżuje, bezruch i skok w bok — nasłuchuje, powolny opad — zgubił ślad.
## Sylwetka mówi to samo w świetle. Obu rąk nad głowę nie podnosi nigdy: to zamach.
##
## Stan przychodzi z enemy_blind.gd (`view_extra`: `mind`, `hear`, `way`, `up`), u klienta razem z pozycją. Nakłada się na pozę dwunożną z enemy3d.gd
## (`_pose_biped`): `body` przed IK, `head` po nim. Symulacji nie dotyka.

## Co ma w głowie: nic, zaraz zaszarżuje, idzie do dźwięku, przeszukuje, nasłuchuje w miejscu, walczy (enemy_blind.gd `mind`).
enum Mind { REST, COIL, GO, SEEK, HARK, FIGHT }

## Zapowiedź szarży: przysiad jak napięta sprężyna. s wejścia i wyjścia; w pozie m w dół, ° pochylenia, m bioder w tył.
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
## Zgubił ślad (enemy_blind.gd `LOST`: stoi wtedy 1,3 s): s całego gestu, ° rozglądania, ° opadu głowy.
const LOST_T := 1.6
const LOST_YAW := 30.0
const LOST_NOD := 24.0
const LOST_OUT := 0.10
## Pobudka: czaszka od razu w górę, a ciało wstaje z kucek przez tyle s. W zapowiedzi szarży nie wstaje wcale: z kucek prosto w przysiad.
const RISE_T := 0.75
const RISE := Vector2(0.30, 16.0)
const BURST := Vector2(0.26, 7.0)              ## zapowiedź prosto ze snu: czaszka jest już nisko, więc zamiast opaść wyrywa w przód (m bioder, ° pochylenia)
const HEAR_YAW := 72.0
const HEAR_PITCH := 34.0

var m                             ## enemy3d.gd
var mind := 0
var way := 1.0                    ## strona źródła w świecie
var up := 0
var coil := 0.0
var _arms := 0.0
var _perk_t := 99.0
var _heeds := false
var _hark := 0.0
var _hark_t := 0.0
var _grope := 0.0
var _grope_t := 0.0
var _lost_t := 99.0
var _lost := 0.0                  ## 0–1: gest zgubionego śladu; nowy dźwięk albo cel gasi go w 0,1 s, żeby nie znosił uniesienia i przysiadu
var _low := 0.0
var _slept := false
var _hear := -1
var _yaw := 0.0                   ## ° bieżący obrót głowy w nasłuchu

func _init(model) -> void:
	m = model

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
		if mind == Mind.REST and was in [Mind.GO, Mind.SEEK, Mind.HARK]:
			_lost_t = 0.0

func step(delta: float, anim: String, dead: bool) -> void:
	var on := 0.0 if dead else 1.0
	coil = move_toward(coil, on if mind == Mind.COIL else 0.0, delta / (COIL_T.x if mind == Mind.COIL else COIL_T.y))
	_arms = move_toward(_arms, on if mind == Mind.COIL else 0.0, delta / (COIL_ARM_T if mind == Mind.COIL else COIL_T.y))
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
		p["drop"] = float(p["drop"]) + COIL.x * (1.0 - asleep) * c2      # śpiący już siedzi: z przysiadem ponad to biodra sunęły po podłodze
		p["lean"] = float(p["lean"]) + (COIL.y + BURST.y * l) * c2
		p["shift"] = float(p["shift"]) + (COIL.z + BURST.x * l) * c2
		p["nod"] = float(p["nod"]) - COIL_CHIN * c2
	var a := smoothstep(0.0, 1.0, _arms) * still
	if a > 0.0:
		for side: String in ["R", "L"]:
			var sg := 1.0 if side == "R" else -1.0
			p["h" + side] = (p["h" + side] as Vector3).lerp(Vector3(x0 + COIL_HAND.x, COIL_HAND.y, COIL_HAND.z * sg), a)

## Twarz: do źródła po usłyszeniu i w zapowiedzi, na boki w nasłuchu.
func head(calm: float) -> void:
	var w := maxf(perk(), smoothstep(0.0, 1.0, coil)) * calm
	if w > 0.0:
		m._turn_head(Vector2(way * 100.0, -60.0 * up), w, HEAR_YAW, HEAR_PITCH)
	if absf(_yaw) > 0.1 and calm > 0.0:
		m._rot_world(m._b["Neck"], Vector3.UP, -deg_to_rad(_yaw) * 0.35 * calm)
		m._rot_world(m._b["Head"], Vector3.UP, -deg_to_rad(_yaw) * 0.65 * calm)
