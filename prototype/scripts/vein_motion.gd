extends RefCounted
## Ruch Żyły (boss misji 1.3 „Gniazdo”) na jej własnym szkielecie z `tools/rig_vein.py` (raport Zyla-AAA.md, Etap 2–3).
##
## Zasady:
## - Faza ruchu wynika wprost z zegarów walki (`phase_of`): zamach kończy się dokładnie w chwili ciosu serwera, a powrót liczy się
##   od niej. Ataków nie wygładza żaden filtr, bo spóźniałby uderzenie. Bez czasu w `info` (stanowiska zrzutów) stoi poza zapowiedzi.
## - Każda klatka liczy się od pozy spoczynkowej: faza składa `_raw` (obroty kości i parametry macek), a każda kość jest zapisywana raz.
## - Przy zmianie fazy różnica między ostatnią a nową pozą gaśnie w `BLEND` s, więc nic nie przeskakuje.
## - Obroty to wektory w stopniach w układzie modelu: +X prawo, +Y góra, +Z przód (do kamery). rx > 0 pochyla przód w dół,
##   ry > 0 skręca przód w prawo, rz > 0 unosi prawą stronę.
## - Macki wiszą na `Root`. Gdy tułów się rusza, ich nasady idą z nim, a stopy zostają na podłodze (`_chain`).
## - Fazy fal są całkowane (`_wave`, `_breath`), więc zmiana tempa nie przeskakuje pozy.

enum Ph { DORMANT, WAIT, IDLE, TURN, COIL, SWING, IMPACT, OPEN, STUN, ROAR, SINK, UNDER, EMERGE, DEAD }

const FACE_YAW := 35.0           ## °: największy obrót bryły do celu (paszcza zostaje czytelna dla kamery); limit ściany hali w rig_vein.py
const LASH := 1                  ## = boss.gd Atk.LASH
const SPIT := 2                  ## = boss.gd Atk.SPIT
const SWEEP := 3                 ## = boss.gd Atk.SWEEP
const ACTIONS := {"lash": LASH, "spit": SPIT, "sweep": SWEEP}
const SWING_T := {LASH: 0.18, SPIT: 0.12, SWEEP: 0.16}      ## s: tyle przed ciosem rusza zamach; wcześniej poza zapowiedzi stoi i jest czytelna
const HOLD_T := 0.06             ## s po ciosie: poza uderzenia trzyma
const RECOVER_T := 0.42          ## s po ciosie: koniec powrotu do otwartej paszczy
const BURST_T := 0.12            ## s przed końcem zapowiedzi wynurzenia: kolce i szpony przebijają podłogę
const BURST_RISE := 0.17         ## o tyle wtedy podskakuje (układ modelu)
const WAKE_T := 1.1              ## s: przebudzenie — wstaje i pręży się. W hali budzi się rykiem (`Ph.ROAR`, paszcza otwarta), a tu zostaje jego wygaszenie
const HIT_T := 0.32              ## s: odruch po trafieniu
const FOLD_T := 0.22             ## s: macki kurczą się pod podłogą i odrastają przy wynurzeniu
const FOLDED := 0.12             ## skala zwiniętych macek i ogona: przed czołem gruntu (z = 1,1 m) nic nie wisi
const HUMP_BACK := 0.225         ## garb cofnięty w głąb (układ modelu): dolne płyty nie wychodzą przed czoło gruntu
const BACK_SINK := Vector2(0.64, 0.78)      ## cofa się na tej głębokości (`sink`)…
const BACK_DIVE := Vector2(0.80, 0.94)      ## …a schodząca później, gdy łeb jest już pod podłogą: wyżej wszedłby w ścianę
const BACK_T := 0.12             ## s: najszybsze cofnięcie i powrót; bez tego zabita pod podłogą skakała o metr
const SINK_FOLD := 0.06          ## postęp zanurzenia, od którego macki się kurczą
const CLEAR_SINK := 0.04          ## płycej (`sink`) wypływające macki mogą się już rozkładać
const TAIL_FOLD_T := 0.40        ## s: ogon jest dłuższy od macek, więc kurczy się i odrasta wolniej
const JAW_SHUT := -14.0          ## °: szczęka uśpionej
## s: wygaszanie różnicy pozy po wejściu w fazę (`IMPACT` krótko: poza uderzenia jest ciągiem dalszym zamachu)
const BLEND := {Ph.DORMANT: 0.6, Ph.WAIT: 0.6, Ph.IDLE: 0.35, Ph.TURN: 0.26, Ph.COIL: 0.24, Ph.SWING: 0.05, Ph.IMPACT: 0.05, Ph.OPEN: 0.2,
	Ph.STUN: 0.36, Ph.ROAR: 0.4, Ph.SINK: 0.3, Ph.UNDER: 0.35, Ph.EMERGE: 0.3, Ph.DEAD: 0.55}
const FLIP_T := 0.36             ## s: tyle gaśnie różnica pozy, gdy w środku zapowiedzi zmienia się strona ciosu (cel pod osią, głowa w obrocie)
const AWAY_FRAMES := 12          ## tyle klatek gry bez pozy = była poza kadrem: pierwsza widoczna klatka od razu w bieżącej fazie

## Macka → [liczba kości, zakres fali]: leżące na podłodze pełzają, nogi-łuki tylko przenoszą ciężar.
const TENTS := {
	"Tent_A": [4, 1.0], "Tent_B": [4, 0.9], "Tent_C": [3, 1.0], "Tent_D": [4, 1.0], "Tent_E": [4, 0.7],
	"Tent_F": [3, 0.16], "Tent_G": [2, 0.16], "Tent_H": [2, 0.2], "Tent_I": [3, 0.14], "Tent_J": [2, 0.2], "Tent_K": [3, 0.16],
}
const TAIL := 6
const BODY := ["Root", "Torso", "Spine", "Head", "Jaw", "Arm_L", "ForeArm_L", "Claw_L", "Arm_R", "ForeArm_R", "Claw_R"]
## Miejsca w tablicy pozy: kości `BODY` (obroty [°]) i parametry
const TORSO := 1
const SPINE := 2
const HEAD := 3
const JAW := 4
const ARM_L := 5
const ARM_R := 8
const SHIFT := 11                ## przesunięcie tułowia (stopy stoją)
const RISE := 12                 ## przesunięcie całego ciała razem z mackami
const TAILP := 13                ## ogon: uniesienie [°], wymach w bok [°], zawinięcie nad grzbiet 0–1
const TENTP := 14                ## macki: zwinięcie do ciała 0–1, żywość fali 0–2, zwiotczenie 0–1
const WHIP_L := 15               ## cios w lewo / w prawo: udział macki 0–1, jej rozwinięcie 0–1, wydłużenie ręki 0–1
const WHIP_R := 16
const SLOTS := 17

## Kierunki kości ręki (ramię, przedramię, szpon) dla prawej strony; lewa jest lustrem.
const RAISED := [Vector3(0.70, 0.64, -0.10), Vector3(0.24, 0.92, 0.30), Vector3(0.50, 0.42, 0.76)]      ## szpony nad głową
const STRUCK := [Vector3(0.97, 0.10, 0.12), Vector3(0.99, 0.10, 0.06), Vector3(0.98, 0.02, 0.05)]    ## wyprostowana w stronę celu
const POUND := [Vector3(0.72, -0.44, 0.50), Vector3(0.36, -0.78, 0.50), Vector3(0.15, -0.50, 0.85)]     ## szpony wbite w podłogę
## Obok bocznych gardzieli, na wysokości barków, wisi pomost: ręka po jego stronie bije łukiem przed deskami (przez `PAST`), a pod deskami,
## po podłodze, sięga celu sama macka (`WHIP_LONG`).
const PAST := [Vector3(0.45, 0.20, 0.87), Vector3(0.10, 0.25, 0.96), Vector3(0.10, -0.10, 0.99)]
const STRUCK_PAST := [Vector3(0.55, -0.25, 0.80), Vector3(0.75, -0.20, 0.62), Vector3(0.75, -0.20, 0.62)]
const WHIP_LONG := {-1: 0.0, 1: 0.30}
const TIGHT := 0.1               ## przy pomoście ręka rozkłada się tylko o tyle zwykłego ruchu w bok
const MAW_AT := Vector3(0.0, 0.645, 0.185)      ## środek otwartej paszczy w spoczynku (układ modelu)
const CLAW_LEN := 0.13           ## od nadgarstka do końca szponów (układ modelu)
const ARM_REACH := 0.50          ## o tyle wydłużają się ramię i przedramię w samym uderzeniu: szpon ma sięgać strefy ciosu (64 px)
const GIRTH := Vector2(0.17, 0.05)      ## połowa grubości macki u nasady i na końcu: tak nisko nad posadzkę schodzą stawy
const BASE_LOW := 0.215          ## niżej nasada macki nie schodzi z tułowiem: grube mięso u nasady leży wtedy na posadzce
const LOOP := "Tent_E"           ## ta macka jest pętlą zrośniętą końcem z nasadą: nie zwija się i nie bije, bo rwałaby skórę
## Macka bijąca po podłodze razem ze szponem [nazwa, rozciągnięcie w uderzeniu]
const WHIPS := {-1: ["Tent_B", 0.30], 1: ["Tent_D", 0.45]}
const TAIL_ROLL := 28.0          ## °: o tyle każda kość ogona zawiniętego nad grzbiet przekręca się wokół własnej osi — płyty na zewnątrz łuku
const ROOTED := [0.12, 0.75, 1.0, 1.0]      ## udział kolejnych kości macki w zwinięciu i zamachu: nasada prawie stoi, inaczej rwie się skóra między mackami
const WHIP_COIL := [Vector3(0.62, 0.72, 0.30), Vector3(0.30, 0.94, 0.10), Vector3(-0.45, 0.88, 0.05), Vector3(-0.95, 0.20, 0.10)]
const WHIP_OUT := [Vector3(0.96, -0.26, 0.05), Vector3(0.98, -0.18, -0.05), Vector3(0.99, -0.06, -0.08), Vector3(1.0, 0.0, -0.08)]
const TAIL_OVER := [Vector3(0.90, 0.42, -0.10), Vector3(0.66, 0.74, 0.12), Vector3(0.20, 0.95, 0.22), Vector3(-0.45, 0.84, 0.30),
	Vector3(-0.90, 0.30, 0.30), Vector3(-0.85, -0.35, 0.38)]

class Chain:
	var bones := PackedInt32Array()
	var pts := PackedVector3Array()      ## stawy i koniec w spoczynku
	var len := PackedFloat32Array()
	var lift := PackedVector3Array()     ## osie unoszenia
	var tuck := PackedVector3Array()     ## kierunki zwinięcia do ciała
	var amp := 1.0
	var ph := 0.0
	var whip := 0                        ## strona, w którą ta macka bije (0 = nie bije)
	var stretch := 0.0
	var stretched := false
	var tucks := true

var _sk: Skeleton3D
var _b: Dictionary = {}          ## nazwa kości → indeks
var _bi := PackedInt32Array()    ## indeksy kości `BODY`
var _rest_rot: Array[Quaternion] = []
var _rest_pos: Array[Vector3] = []
var _grest: Array[Transform3D] = []
var _gq: Array[Quaternion] = []
var _gqi: Array[Quaternion] = []
var _pre: Array[Quaternion] = []     ## obrót spoczynkowy × odwrócony obrót kości w modelu: jedno mnożenie mniej na kość w klatce
var _chains: Array[Chain] = []
var _tail: Chain
var _rot: Array[Quaternion] = []     ## bufory `_chain`, żeby klatka nie tworzyła tablic
var _tot: Array[Quaternion] = []
var _p := PackedVector3Array()
var _raw := PackedVector3Array()     ## poza tej klatki przed wygładzeniem przejścia
var _out := PackedVector3Array()     ## poza narysowana ostatnio
var _carry := PackedVector3Array()   ## różnica pozy z chwili zmiany fazy
var _fresh := true                   ## pierwsza klatka po wczytaniu albo restarcie: bez wygładzania
var _fold := 0.0                     ## 0–1: macki skurczone, z podłogi wystaje sam grzbiet pancerza (garb)
var _tail_fold := 0.0                ## 0–1: to samo dla ogona
var _back := 0.0                     ## 0–1: cofnięcie garbu w głąb (`HUMP_BACK`)
var _ph: int = Ph.DORMANT
var _ph_t := 0.0                     ## s w tej fazie
var _aim := 0.0                      ## strona zapowiadanego ciosu w ostatniej klatce
var _flip_t := INF                   ## s od zmiany tej strony w środku zapowiedzi
var _drawn := 0                      ## klatka gry ostatniej pozy: przerwa = model był poza kadrem
var _wake := INF                     ## s od przebudzenia
var _wave := 0.0                     ## faza macek [rad]
var _breath := 0.0                   ## faza oddechu [rad]
var _look := 0.0                     ## zegar rozglądania i drżeń [s]
var _side := 1.0                     ## strona ostatniego ataku albo zwrotu: na nią pada po śmierci
var _hit_t := HIT_T
var _hit_k := 0.0                    ## siła ostatniego odruchu 0–1
var _hit_side := 0.0
var _deck := 0.0                     ## strona dolnego pomostu przy tej gardzieli (`view_info` „deck”, −1 / 0 / +1): ogon i ręce nie wchodzą w jego deski
var _whip_yaw := Quaternion.IDENTITY   ## cofa obrót bryły w kierunkach macki bijącej: ma lecieć w bok ekranu, nie w ścianę

func setup(sk: Skeleton3D) -> bool:
	_sk = sk
	if _sk == null:
		return false
	var n := _sk.get_bone_count()
	_b.clear()
	_bi.clear()
	_chains.clear()
	_rest_rot.resize(n)
	_rest_pos.resize(n)
	_grest.resize(n)
	_gq.resize(n)
	_gqi.resize(n)
	_pre.resize(n)
	for i in n:
		_b[_sk.get_bone_name(i)] = i
		var rest := _sk.get_bone_rest(i)
		_rest_rot[i] = rest.basis.get_rotation_quaternion()
		_rest_pos[i] = rest.origin
		_grest[i] = _sk.get_bone_global_rest(i)
		_gq[i] = _grest[i].basis.get_rotation_quaternion()
		_gqi[i] = _gq[i].inverse()
		_pre[i] = _rest_rot[i] * _gqi[i]
	for nm: String in BODY:
		if not _b.has(nm):
			return false
		_bi.append(_b[nm])
	for nm: String in TENTS:
		var c := _chain_data(nm, int(TENTS[nm][0]))
		if c == null:
			return false
		c.amp = float(TENTS[nm][1])
		c.ph = float(_chains.size()) * 1.7
		c.tucks = c.pts[0].z > 0.0 and nm != LOOP          # tylne nogi stoją: za nimi jest ściana
		for s: int in WHIPS:
			if WHIPS[s][0] == nm:
				c.whip = s
				c.stretch = WHIPS[s][1]
		_chains.append(c)
	_tail = _chain_data("Tail", TAIL)
	if _tail == null:
		return false
	_rot.resize(TAIL)
	_tot.resize(TAIL)
	_p.resize(TAIL + 1)
	_raw.resize(SLOTS)
	_out.resize(SLOTS)
	_carry.resize(SLOTS)
	reset()
	return true

## Stan uśpionej bestii: po wczytaniu, po śmierci i po restarcie misji.
func reset() -> void:
	_ph = Ph.DORMANT
	_ph_t = 0.0
	_fresh = true
	_wake = INF
	_flip_t = INF
	_side = 1.0
	_hit_t = HIT_T
	if _sk != null:
		_sk.reset_bone_poses()

## Trafienie z pocisku: osobna warstwa, więc nie przerywa ciosu ani zapowiedzi. `strength` 1 = w otwartą paszczę, mniej = w pancerz;
## `side`: z której strony przyszło (−1 lewa, +1 prawa) — ciało odgina się od strzału.
func hit(strength: float, side := 0.0) -> void:
	if _hit_t < HIT_T * 0.5 and strength <= _hit_k:
		return
	_hit_t = 0.0
	_hit_k = clampf(strength, 0.0, 1.0)
	_hit_side = clampf(side, -1.0, 1.0)

## Strona ciosu z kontraktu `view_info`: bez niej ta, w którą patrzy; 0 = w obie (jak `boss.gd: _resolve_attack`).
static func side_of(info: Dictionary, key: String) -> float:
	var s := float(info.get(key, 0.0))
	if absf(s) > 0.1:
		return signf(s)
	var f := float(info.get("face", 0.0))
	return signf(f) if absf(f) > 0.1 else 0.0

## Faza i jej postęp 0–1 z zegarów walki. Bez stanu, więc host, klient i dołączający widzą to samo.
static func phase_of(info: Dictionary, dead := false) -> Array:
	if dead or not bool(info.get("alive", true)):
		return [Ph.DEAD, 0.0]
	if int(info.get("state", 1)) == 0:
		return [Ph.WAIT if bool(info.get("waiting", false)) else Ph.DORMANT, 0.0]
	var move := int(info.get("move", 0))
	var move_u := 1.0 - clampf(float(info.get("move_left", 0.0)) / maxf(float(info.get("move_dur", 0.0)), 0.01), 0.0, 1.0)
	match move:                                   # boss.gd Move { UP, ROAR, SINK, TRAVEL, EMERGE }
		2:
			return [Ph.SINK, move_u]
		3:
			return [Ph.UNDER, move_u]
		4:
			return [Ph.EMERGE, move_u]
	if bool(info.get("stunned", false)):
		return [Ph.STUN, 0.0]
	var atk := int(info.get("atk", 0))
	if atk != 0:
		var dur := float(info.get("windup_dur", 0.0))
		if dur <= 0.0:
			return [Ph.COIL, 0.75]
		var left := float(info.get("windup_left", 0.0))
		var coil := dur - float(info.get("windup_turn", 0.0))
		var swing: float = SWING_T.get(atk, 0.12)
		if left <= swing:
			return [Ph.SWING, 1.0 - clampf(left / swing, 0.0, 1.0)]
		if left > coil:
			return [Ph.TURN, clampf((dur - left) / maxf(dur - coil, 0.01), 0.0, 1.0)]
		return [Ph.COIL, clampf((coil - left) / maxf(coil - swing, 0.01), 0.0, 1.0)]
	var st := float(info.get("strike_t", INF))
	if st < RECOVER_T:
		return [Ph.IMPACT, st / RECOVER_T]
	if move == 1:
		return [Ph.ROAR, move_u]
	return [Ph.OPEN, 0.0] if bool(info.get("maw_open", false)) else [Ph.IDLE, 0.0]

func phase() -> int:
	return _ph

## Punkty dla efektów w układzie szkieletu: gardło (za zębami) oraz końce szponów i nadgarstki [`maw`, `claw_l`, `wrist_l`, `claw_r`, `wrist_r`].
func points() -> Dictionary:
	var out := {"maw": _sk.get_bone_global_pose(_bi[HEAD]) * (_grest[_bi[HEAD]].affine_inverse() * MAW_AT)}
	for k in 2:
		var claw := _sk.get_bone_global_pose(_bi[(ARM_L if k == 0 else ARM_R) + 2])
		out["wrist_" + "lr"[k]] = claw.origin
		out["claw_" + "lr"[k]] = claw * Vector3(0.0, CLAW_LEN, 0.0)
	return out

## Jedna klatka. `info` z boss.gd (`view_info`), `face` −1…1 już wygładzone przez bossa. Zwraca ruch całej bryły dla `enemy3d.gd`:
## drżenie w bok [m], obrót wokół pionu [rad] i skalę wysokości.
func step(delta: float, face: float, info: Dictionary, dead: bool, dead_t: float) -> Dictionary:
	# schodzi i wychodzi przodem do kamery: obrócona wysuwałaby uniesioną rękę daleko przed czoło gruntu
	var sink := float(info.get("sink", 0.0))
	face = clampf(face, -1.0, 1.0) * (1.0 - smoothstep(0.2, 0.6, sink))
	_deck = float(info.get("deck", 0.0))
	var frame := Engine.get_process_frames()
	if frame - _drawn > AWAY_FRAMES:
		_fresh = true
		_wake = INF
	_drawn = frame
	var pu := phase_of(info, dead)
	var ph: int = pu[0]
	var asleep := ph == Ph.DORMANT or ph == Ph.WAIT
	_look += delta
	_hit_t += delta
	_wake += delta
	var rage := 1.0 if int(info.get("phase", 1)) >= 2 else 0.0
	if ph != Ph.DEAD:
		_breath += delta * (1.2 if asleep else lerpf(2.6, 3.6, rage))
		_wave += delta * (0.8 if asleep else (3.8 if ph == Ph.COIL or ph == Ph.TURN else lerpf(2.2, 3.0, rage)))
	if not asleep and ph != Ph.DEAD:
		var aim := side_of(info, "atk_side" if int(info.get("atk", 0)) != 0 else "strike_side")
		if aim != 0.0:
			_side = aim
	var changed := ph != _ph
	if changed:
		if (_ph == Ph.DORMANT or _ph == Ph.WAIT) and not asleep and ph != Ph.DEAD and not _fresh:
			_wake = 0.0                          # kto widzi ją dopiero w walce, nie ogląda przebudzenia, którego inni nie widzą
		if not (asleep and (_ph == Ph.DORMANT or _ph == Ph.WAIT)):
			_ph_t = 0.0
	_ph = ph
	_ph_t += delta
	# cel pod osią: strona idzie za głową, która w zapowiedzi może jeszcze kończyć obrót
	var aim_now := side_of(info, "atk_side") if ph == Ph.TURN or ph == Ph.COIL or ph == Ph.SWING else _aim
	var flipped := not changed and aim_now != _aim
	_aim = aim_now
	_flip_t = 0.0 if flipped else (INF if changed else _flip_t)
	_flip_t += delta
	_compose(ph, float(pu[1]), face, info, dead_t)
	# macki i ogon odrastają dopiero nad podłogą: wypływająca (ryk, śmierć w przejściu) miałaby je przed czołem gruntu
	var deep := ph != Ph.SINK and sink > CLEAR_SINK
	var fold := 1.0 if ph == Ph.UNDER or ph == Ph.EMERGE or deep or ph == Ph.SINK and float(pu[1]) > SINK_FOLD else 0.0
	_fold = fold if _fresh else move_toward(_fold, fold, delta / FOLD_T)
	_tail_fold = fold if _fresh else move_toward(_tail_fold, fold, delta / TAIL_FOLD_T)
	var lane := BACK_DIVE if ph == Ph.SINK else BACK_SINK
	var back := 0.0 if ph == Ph.DEAD else smoothstep(lane.x, lane.y, sink)
	_back = back if _fresh else move_toward(_back, back, delta / BACK_T)
	if _fresh:
		_carry.fill(Vector3.ZERO)
	elif changed or flipped:
		for i in SLOTS:
			_carry[i] = _out[i] - _raw[i]
	_fresh = false
	var k := 1.0 - minf(smoothstep(0.0, float(BLEND[ph]), _ph_t), smoothstep(0.0, FLIP_T, _flip_t))
	if k > 0.0:
		for i in SLOTS:
			_out[i] = _raw[i] + _carry[i] * k
	else:
		for i in SLOTS:
			_out[i] = _raw[i]
	# wyskok przy wynurzaniu gaśnie razem z głębokością, bo wyżej głowa weszłaby w pomost nad gardzielą
	_out[RISE].y = minf(_out[RISE].y, BURST_RISE * clampf(sink / 0.4, 0.0, 1.0))
	var hit := _hit_now() * (1.0 - smoothstep(0.0, 0.3, dead_t) if dead else 1.0)
	_write(hit, float(info.get("flinch", 0.0)) if asleep else 0.0, HUMP_BACK * _back)
	return {
		"shake": sin(_hit_t * 60.0) * 0.05 * hit,
		"yaw": deg_to_rad(FACE_YAW) * face * (1.0 - 0.12 * _fall(dead_t) if dead else 1.0),      # padając, odwraca się o 4° od tylnej ściany: ugięte nogi potrzebują miejsca
		"squash": 1.0 - 0.13 * _fall(dead_t) - _thud(dead_t) if dead else 1.0,     # od posadzki: ciężar rozpłaszcza zwłoki, nic nie wchodzi w beton
	}

func _hit_now() -> float:
	if _hit_t >= HIT_T:
		return 0.0
	var u := _hit_t / HIT_T
	return _hit_k * sin(PI * minf(u * 1.35, 1.0)) * (1.0 - u)

# ---------------------------------------------------------------- pozy (dodają do `_raw`, `w` = udział 0–1)

func _compose(ph: int, u: float, face: float, info: Dictionary, dead_t: float) -> void:
	_raw.fill(Vector3.ZERO)
	var yaw := FACE_YAW * face
	_whip_yaw = Quaternion(Vector3.UP, deg_to_rad(-yaw))
	match ph:
		Ph.DORMANT, Ph.WAIT:
			_idle(0.45, 0.0)
			_asleep()
		Ph.IDLE:
			_idle(1.0, 1.0)
		Ph.TURN, Ph.COIL:
			# najpierw szybko w pozę zapowiedzi, potem stoi i napina się coraz mocniej; w obrocie dopiero ją zaczyna
			var c := 0.4 * smoothstep(0.0, 1.0, u) if ph == Ph.TURN else 0.92 * smoothstep(0.0, 0.5, u) + 0.08 * u
			if ph == Ph.COIL and float(info.get("windup_turn", 0.0)) > 0.0:
				c = lerpf(0.4, 1.0, c)
			_idle(1.0 - 0.7 * c, 1.0)
			_attack(int(info.get("atk", 0)), c, 0.0, side_of(info, "atk_side"), yaw)
			_strain(c * u if ph == Ph.COIL else 0.0)
		Ph.SWING:
			_idle(0.3, 1.0)
			_attack(int(info.get("atk", 0)), 1.0, pow(u, 1.45), side_of(info, "atk_side"), yaw)
		Ph.IMPACT:
			var t := u * RECOVER_T
			var r := smoothstep(HOLD_T, RECOVER_T, t)
			_idle(lerpf(0.3, 1.0, r), 1.0)
			_attack(int(ACTIONS.get(String(info.get("attack_action", "")), LASH)), 1.0 - r, 1.0 - r, side_of(info, "strike_side"), yaw, 1.0 - r)
			if bool(info.get("maw_open", true)):
				_open(r)
		Ph.OPEN:
			_idle(1.0, 1.0)
			_open(1.0)
		Ph.STUN:
			_stunned()
		Ph.ROAR:
			_idle(0.4, 1.0)
			_open(1.0)
			_roar(smoothstep(0.0, 0.3, u), 1.0, smoothstep(0.0, 0.55, _wake))      # po wynurzeniu ogon jest już w górze
		Ph.SINK:
			_idle(1.0 - 0.8 * u, 0.6)
			_dive(smoothstep(0.0, 0.6, u))
		Ph.UNDER, Ph.EMERGE:
			_hump(ph == Ph.EMERGE)
			var left := float(info.get("move_left", 1.0)) if ph == Ph.EMERGE else 1.0
			_raw[RISE] += Vector3(0.0, BURST_RISE * (1.0 - smoothstep(0.0, BURST_T, left)), 0.0)
		Ph.DEAD:
			_dying(dead_t, face, float(info.get("sink", 0.0)))
	if _wake < WAKE_T and ph == Ph.IDLE:          # w `Ph.ROAR` byłby drugi ryk na pierwszym: tylna macka tonęła 10 cm w posadzce
		_roar(smoothstep(0.1, 0.4, _wake) * (1.0 - smoothstep(0.65, WAKE_T, _wake)), 0.0)
	if _deck > 0.0:                               # ogon (prawa strona) wisi tuż pod deskami: nie unosi się i nie idzie nad grzbiet
		_raw[TAILP] = Vector3(minf(_raw[TAILP].x, 0.0), _raw[TAILP].y, 0.0)

## Oddech, rozglądanie i pełzanie macek. `awake` 0 = tylko oddech.
func _idle(w: float, awake: float) -> void:
	var br := sin(_breath)
	_raw[TORSO] += Vector3(1.1 * br, 0.0, 0.0) * w
	_raw[SPINE] += Vector3(1.4 * br, awake * 2.0 * sin(_look * 0.53), awake * 1.2 * sin(_look * 0.71)) * w
	_raw[HEAD] += Vector3(1.5 * sin(_breath - 0.8), awake * 4.0 * sin(_look * 0.83), awake * 2.0 * sin(_look * 0.61)) * w
	_raw[JAW] += Vector3(-8.0 + 2.5 * br, 0.0, 0.0)
	_raw[SHIFT] += Vector3(0.0, 0.010 * br, 0.0) * w
	_raw[TENTP] += Vector3(0.0, w, 0.0)
	for s: float in [-1.0, 1.0]:
		var a := ARM_L if s < 0.0 else ARM_R
		var sway := awake * 2.2 * sin(_breath - 0.5 - 0.4 * s) * w
		_raw[a].z += s * sway
		_raw[a + 1].z += s * 0.8 * sway

## Uśpiona: tułów osiada na nogach, głowa i ręce zwieszone pod pancerzem.
func _asleep() -> void:
	_raw[SPINE].x += 15.0
	_raw[HEAD].x += 20.0
	_raw[JAW].x += JAW_SHUT + 8.0
	_raw[SHIFT] += Vector3(0.0, -0.075, 0.085)
	for s: float in [-1.0, 1.0]:
		var a := ARM_L if s < 0.0 else ARM_R
		_raw[a] += Vector3(12.0, 0.0, s * -9.0)
		_raw[a + 1].x += 10.0
		_raw[a + 2].x += 14.0

## Zapowiedź i cios: `c` = napięcie 0–1, `v` = zamach 0–1 (1 = kontakt), `side` −1 / +1 / 0 (w obie), `keep` = udział pozy uderzenia w powrocie.
func _attack(atk: int, c: float, v: float, side: float, yaw: float, keep := -1.0) -> void:
	var hold := c * (1.0 - v) if keep < 0.0 else 0.0       # ile zostało z napięcia
	var blow := v if keep < 0.0 else keep                  # ile jest z uderzenia
	match atk:
		SPIT:
			# głowa w tył i nabiera; wyrzut całym karkiem
			_raw[TORSO].x += -3.0 * hold + 4.0 * blow
			_raw[SPINE] += Vector3(-8.0 * hold + 10.0 * blow, 0.0, 0.0)
			_raw[HEAD] += Vector3(-15.0 * hold + 12.0 * blow, side * 5.0 * (hold + blow), 0.0)
			_raw[JAW].x += 13.0 * hold + 36.0 * blow
			_raw[SHIFT] += Vector3(0.0, 0.015 * hold - 0.02 * blow, 0.045 * hold + 0.075 * blow)
			_raw[TAILP].x += 6.0 * hold
			for s: float in [-1.0, 1.0]:
				var a := ARM_L if s < 0.0 else ARM_R
				_raw[a] += Vector3(-8.0 * hold + 10.0 * blow, s * 8.0 * hold * _room(s), s * (10.0 * hold * _room(s) - 6.0 * blow))
				_raw[a + 1].x += -8.0 * hold + 12.0 * blow
		SWEEP:
			# oba szpony i ogon nad głową, potem wszystko naraz w posadzkę: fala idzie w obie strony
			_raw[TORSO].x += -4.0 * hold + 5.0 * blow
			_raw[SPINE].x += -8.0 * hold + 19.0 * blow
			_raw[HEAD].x += -4.0 * hold - 13.0 * blow
			_raw[JAW].x += 14.0 * hold + 24.0 * blow
			_raw[SHIFT] += Vector3(0.0, 0.03 * hold - 0.045 * blow, 0.05 * hold + 0.10 * blow)
			_raw[TAILP] += Vector3(-7.0 * blow, 0.0, 0.6 * hold)
			_raw[TENTP].y += 0.8 * (hold + blow)
			for s: float in [-1.0, 1.0]:
				_swing_arm(s, POUND, POUND, hold, blow, yaw, 0.0)
		_:
			# odchyla się od celu z uniesionym szponem i macką, potem bije nimi w bok całym ciężarem
			var both := side == 0.0
			var turn := yaw + (0.0 if both else side * 14.0 * blow)
			var away := hold * _room(-side)      # odchyla się od celu, więc ku pomostowi mniej
			_raw[TORSO] += Vector3(3.0 * blow, 0.0, side * (4.0 * away - 7.0 * blow))
			_raw[SPINE] += Vector3(-5.0 * hold + (16.0 if both else 9.0) * blow, side * (-11.0 * hold + 14.0 * blow), side * (6.0 * away - 14.0 * blow))
			_raw[HEAD] += Vector3(-2.0 * hold - 6.0 * blow, side * (10.0 * hold - 4.0 * blow), side * (-5.0 * hold + 12.0 * blow))
			_raw[JAW].x += 15.0 * hold + 22.0 * blow
			_raw[SHIFT] += Vector3(0.0, 0.015 * hold - 0.03 * blow, 0.045 * hold) + Basis(Vector3.UP, deg_to_rad(-yaw)) * Vector3(side * (-0.035 * away + 0.14 * blow), 0.0, 0.0)
			_raw[TAILP].x += 8.0 * hold
			for s: float in [-1.0, 1.0]:
				if both or s == side:
					_swing_arm(s, STRUCK, STRUCK_PAST, hold, blow, yaw, turn)
					_raw[WHIP_L if s < 0.0 else WHIP_R] += Vector3(0.88 * hold + blow, blow / maxf(hold + blow, 0.001), blow)      # pełne zwinięcie rwało skórę sąsiedniej macki
				else:
					var a := ARM_L if s < 0.0 else ARM_R
					_raw[a] += Vector3(8.0, 0.0, s * -6.0) * (hold + blow)
					_raw[a + 1].x += 10.0 * (hold + blow)

## Drżenie napiętych mięśni, coraz mocniejsze do samego zamachu.
func _strain(w: float) -> void:
	var j := sin(_look * 43.0) * 0.9 * w
	_raw[SPINE].z += j
	_raw[HEAD].z -= j
	_raw[ARM_L].x += j
	_raw[ARM_R].x -= j

## Otwarta paszcza po ataku („strzelaj w miękkie”): łeb do przodu, ręce rozwarte.
func _open(w: float) -> void:
	_raw[HEAD].x -= 5.0 * w
	_raw[JAW].x += (31.0 + 3.0 * sin(_look * 8.0)) * w
	_raw[SHIFT].z += 0.01 * w
	_raw[TAILP].x += 4.0 * w
	for s: float in [-1.0, 1.0]:
		var a := ARM_L if s < 0.0 else ARM_R
		_raw[a] += Vector3(-4.0, s * 8.0, s * 13.0 * _room(s)) * w
		_raw[a + 1] += Vector3(-4.0, s * 7.0, 0.0) * w
		_raw[a + 2].x -= 6.0 * w

## Oślepiona: siada, ręce zwisają, głowa kołysze się bezwładnie z rozdziawioną paszczą, przez ciało idą dreszcze.
func _stunned() -> void:
	var t := _look
	var shiver := sin(t * 47.0) * (0.6 + 0.4 * sin(t * 5.1))
	_raw[TORSO] += Vector3(-2.0, 0.0, 2.5 * sin(t * 2.6))
	_raw[SPINE] += Vector3(1.0 + 1.5 * sin(t * 3.4), 3.0 * sin(t * 2.6 + 0.6), 5.0 * sin(t * 2.6) + 0.6 * shiver)
	_raw[HEAD] += Vector3(-5.0 + 3.0 * sin(t * 5.2), 7.0 * sin(t * 2.6 + 1.1), 12.0 * sin(t * 2.6 + 0.8) + 0.9 * shiver)
	_raw[JAW].x += 25.0 + 4.0 * sin(t * 5.2 + 0.7)
	_raw[SHIFT] += Vector3(0.0, -0.05, 0.045)
	_raw[TAILP] += Vector3(-3.0, 0.0, 0.0)
	_raw[TENTP] += Vector3(0.0, 0.5, 0.5)
	for s: float in [-1.0, 1.0]:
		var a := ARM_L if s < 0.0 else ARM_R
		_raw[a] += Vector3(3.0 * sin(t * 2.6 + s) + 0.8 * shiver, 0.0, s * -10.0)
		_raw[a + 1] += Vector3(12.0, 0.0, s * -6.0)
		_raw[a + 2].x += 16.0 + 4.0 * sin(t * 5.2 + s)

## Ryk: wyprężona, ręce na boki, ogon w górze. `jaw` 0 = z zamkniętą paszczą (gasnące przebudzenie); `rise` 0–1: ile ogona i wychylenia
## już jest (śpiąca wstaje z ziemi wolniej, niż ryczy).
func _roar(w: float, jaw: float, rise := 1.0) -> void:
	var tr := sin(_look * 34.0) * w
	_raw[SPINE] += Vector3(-8.0 * w, 0.0, 0.8 * tr)
	_raw[HEAD] += Vector3(-9.0 * w, 0.0, 1.8 * tr)
	_raw[JAW].x += (9.0 * w + 2.0 * tr) * jaw
	_raw[SHIFT] += Vector3(0.0, 0.015, 0.06 * rise) * w
	_raw[TAILP] += Vector3(12.0, 0.0, 0.25) * w * rise
	_raw[TENTP].y += 0.9 * w
	for s: float in [-1.0, 1.0]:
		var a := ARM_L if s < 0.0 else ARM_R
		_raw[a] += Vector3(-10.0, s * 6.0, s * 24.0 * _room(s)) * w
		_raw[a + 1] += Vector3(-14.0, s * 8.0, s * 10.0 * _room(s)) * w
		_raw[a + 2].x -= 12.0 * w

## Pod podłogę i spod niej: macki zwinięte do ciała (przed krawędzią gruntu nic nie wisi), ręce nad głową, łeb schowany pod pancerz.
func _dive(w: float) -> void:
	_raw[SPINE].x += 4.0 * w
	_raw[HEAD].x += 4.0 * w
	_raw[JAW].x += (JAW_SHUT if _ph == Ph.SINK else -4.0) * w + 8.0 * w
	_raw[SHIFT] += Vector3(0.0, 0.0, -0.03) * w
	_raw[TAILP].z += 0.6 * w
	_raw[TENTP].x += w
	for s: float in [-1.0, 1.0]:
		var by_deck := _deck * s > 0.0                  # po stronie pomostu ręka schodzi przed deskami
		_aim_arm(s, PAST if by_deck else RAISED, (0.4 if by_deck else 0.9) * w, 0.0)

## Garb w przejściu i w zapowiedzi wynurzenia: nad podłogą jest sam grzbiet pancerza, więc łeb, ręce i ogon chowają się niżej. Kołysze się
## przy drążeniu, a przed wynurzeniem dygocze.
func _hump(heave: bool) -> void:
	_raw[TORSO].z += 2.5 * sin(_look * 6.3)
	_raw[SPINE] += Vector3(8.0 + 0.8 * sin(_look * 8.1), 0.0, 3.0 * sin(_look * 6.3 - 0.6))
	_raw[HEAD].x += 10.0
	_raw[JAW].x += JAW_SHUT + 8.0
	_raw[TAILP] += Vector3(12.0, 0.0, 0.25)      # tak jak w ryku: po wynurzeniu ogon tylko odrasta
	_raw[TENTP].x += 1.0
	if heave:
		_raw[TORSO].z += 1.4 * sin(_look * 31.0)
		_raw[SPINE].x += 1.2 * sin(_look * 37.0)
	for s: float in [-1.0, 1.0]:
		var a := ARM_L if s < 0.0 else ARM_R
		_raw[a] += Vector3(14.0, 0.0, s * -12.0)
		_raw[a + 1].x += 12.0

## Śmierć: 0,25 s wyprostu z rykiem, potem ciężar ciała siada na nogach (kolana rozchodzą się same, bo stopy stoją), głowa i ręce opadają.
func _dying(t: float, face: float, sink := 0.0) -> void:
	var rear := smoothstep(0.0, 0.24, t) * (1.0 - smoothstep(0.26, 0.66, t)) * (1.0 - smoothstep(0.1, 0.5, sink))     # pod podłogą się nie pręży: wypływa bezwładna
	var fall := _fall(t)
	var limp := smoothstep(0.42, 1.25, t)
	var spasm := sin(t * 27.0) * (1.0 - smoothstep(0.1, 0.7, t)) * 3.5 + sin(t * 41.0) * 2.2 * _pulse(t, 1.28, 0.16)
	var lean := _lean_side(face, _side) * 9.0                      # kładzie się ku kamerze: za plecami ma ścianę
	_raw[SHIFT] += Vector3(-0.04 * _deck * rear, 0.03 * rear - 0.105 * fall, 0.05 * rear + 0.125 * fall)
	_raw[TORSO] += Vector3(-5.0 * rear + 5.0 * fall, 0.0, lean * 0.3 * fall)
	_raw[SPINE] += Vector3(-9.0 * rear + 17.0 * fall + spasm * 0.5, 0.0, lean * 0.8 * fall)
	_raw[HEAD] += Vector3(-12.0 * rear + 18.0 * limp + spasm, -lean * 0.6 * limp, lean * limp)
	_raw[JAW].x += 22.0 * rear + 9.0 * limp
	_raw[TAILP] += Vector3(9.0 * rear - 5.0 * limp, 0.0, 0.0)
	_raw[TENTP] += Vector3(0.0, rear, limp)
	for s: float in [-1.0, 1.0]:
		var a := ARM_L if s < 0.0 else ARM_R
		if _deck * s > 0.0:                          # po stronie pomostu ręka zrywa się przed deskami, a tułów odsuwa się od nich (`SHIFT`)
			_aim_arm(s, PAST, 0.3 * rear, 0.0)
		else:
			_aim_arm(s, RAISED, 0.45 * rear, 0.0)
		_raw[a] += Vector3(12.0 * limp + spasm * 0.6, 0.0, s * -8.0 * limp)
		_raw[a + 1].x += 14.0 * limp                  # szpony podwinięte: leżą na betonie, nie wbijają się w niego
		_raw[a + 2].x += 24.0 * limp

static func _pulse(t: float, at: float, width: float) -> float:
	return maxf(0.0, 1.0 - absf(t - at) / width)

## Strona, na którą pada zwłoka: tam, gdzie patrzyła. Zabita w trakcie zwrotu patrzy jeszcze w starą stronę, a przechył w nową wypychał tylną
## mackę 4 cm w ścianę.
func _lean_side(face: float, side: float) -> float:
	return lerpf(side, signf(face), smoothstep(0.1, 0.4, absf(face)))

## Opadanie zwłok 0–1: przyspiesza jak ciało, nie jak winda.
func _fall(t: float) -> float:
	var k := smoothstep(0.24, 0.86, t)
	return k * k

## Uderzenie bryły o posadzkę: krótki, gasnący przysiad całego modelu.
func _thud(t: float) -> float:
	return 0.05 * exp(-(t - 0.84) * 7.0) * maxf(0.0, cos((t - 0.84) * 16.0)) if t > 0.84 else 0.05 * smoothstep(0.74, 0.84, t)

## Ręka po stronie `s` w kierunkach `dirs` (prawa strona, w układzie tułowia); `turn` [°]: o tyle ciało jest już obrócone, więc kierunki
## liczone są od świata, nie od bryły.
func _aim_arm(s: float, dirs: Array, w: float, turn: float) -> void:
	if w <= 0.0:
		return
	var a := ARM_L if s < 0.0 else ARM_R
	var back := Quaternion(Vector3.UP, deg_to_rad(-turn))
	var up := Quaternion.IDENTITY
	for i in 3:
		var bone := _bi[a + i]
		var rest := (_grest[_bi[a + i + 1]].origin - _grest[bone].origin).normalized() if i < 2 else _grest[bone].basis.y.normalized()
		var d: Vector3 = dirs[i]
		var g := Quaternion(rest, (back * Vector3(d.x * s, d.y, d.z)).normalized())
		_raw[a + i] += _rv(up.inverse() * g) * w
		up = g

## Zamach ręki znad głowy do `to`; po stronie pomostu łukiem przed deskami do `past`.
func _swing_arm(s: float, to: Array, past: Array, hold: float, blow: float, turn_hold: float, turn: float) -> void:
	if _deck * s <= 0.0:
		_aim_arm(s, RAISED, hold, turn_hold)
		_aim_arm(s, to, blow, turn)
		return
	_aim_arm(s, RAISED, hold * (1.0 - blow), turn_hold)
	_aim_arm(s, PAST, 2.0 * hold * blow, turn_hold)
	_aim_arm(s, past, blow * blow, turn)

func _room(s: float) -> float:
	return TIGHT if _deck * s > 0.0 else 1.0

static func _rv(q: Quaternion) -> Vector3:
	if q.w < 0.0:
		q = -q
	return q.get_axis() * rad_to_deg(q.get_angle()) if q.w < 0.99999 else Vector3.ZERO

# ---------------------------------------------------------------- zapis kości

static func _q(v: Vector3) -> Quaternion:
	var a := v.length()
	return Quaternion(v / a, deg_to_rad(a)) if a > 0.0001 else Quaternion.IDENTITY

## Zapis kości: obrót `q` w układzie modelu, względem ustawionego już rodzica.
func _turn(i: int, q: Quaternion) -> void:
	_sk.set_bone_pose_rotation(i, _pre[i] * q * _gq[i])

func _write(hit: float, flinch: float, back: float) -> void:
	var tremor := sin(_look * 44.0) * minf(flinch * 2.0, 1.0)      # zniszczone gniazdo albo ryk z dna: śpiącą przechodzi dreszcz
	for k in BODY.size():
		var v := _out[k]
		match k:
			SPINE:
				v += Vector3(-3.0 * hit, 0.0, _hit_side * 5.0 * hit + 1.2 * tremor)
			HEAD:
				v += Vector3(-5.0 * hit, _hit_side * -6.0 * hit, _hit_side * 6.0 * hit - 1.6 * tremor)
			JAW:
				v.x += 7.0 * hit
		_turn(_bi[k], _q(v))
	for s in 2:                                   # wydłużenie bijącej ręki
		var a := ARM_L if s == 0 else ARM_R
		var long := 1.0 + ARM_REACH * clampf(_out[WHIP_L + s].z, 0.0, 1.0)
		for k in [a + 1, a + 2]:
			_sk.set_bone_pose_position(_bi[k], _rest_pos[_bi[k]] * long)
	var root := _bi[0]
	var torso := _bi[TORSO]
	var shift := _out[SHIFT]
	_sk.set_bone_pose_position(root, _rest_pos[root] + _gqi[root] * (_out[RISE] + Vector3(0.0, 0.0, -back)))
	_sk.set_bone_pose_position(torso, _rest_pos[torso] + _gqi[root] * shift)
	var tq := _q(_out[TORSO])
	var hub := _grest[torso].origin
	var tuck := clampf(_out[TENTP].x, 0.0, 1.0)
	var amp := clampf(_out[TENTP].y, 0.0, 2.0) + 0.35 * absf(tremor)
	var limp := clampf(_out[TENTP].z, 0.0, 1.0)
	var small := Vector3.ONE * lerpf(1.0, FOLDED, smoothstep(0.0, 1.0, _fold))
	for c in _chains:
		var n := c.bones.size()
		var a := c.amp * amp
		var splay := 7.0 * limp * c.amp * signf(sin(c.ph + 0.5)) if limp > 0.0 else 0.0
		var whip := Vector3.ZERO if c.whip == 0 else _out[WHIP_L if c.whip < 0 else WHIP_R]
		for i in n:
			var w := float(i + 1) / float(n)
			var ph := _wave + c.ph - 1.1 * float(i)
			# w bok po podłodze, w pionie tylko w górę; zwiotczała rozjeżdża się na boki
			_rot[i] = _q(Vector3.UP * (10.0 * a * w * sin(ph) + splay * w)
					+ c.lift[i] * (4.5 * a * w * (0.5 + 0.5 * sin(ph * 0.63))))
		_chain(c, hub + shift + tq * (c.pts[0] - hub), Quaternion.IDENTITY, tuck if c.tucks else 0.0, whip)
		_sk.set_bone_pose_scale(c.bones[0], small)
	# ogon wisi na tułowiu; kołysze się tylko od rantu ku przodowi, bo za nim jest ściana hali
	var tp := _out[TAILP]
	for i in TAIL:
		var w := float(i + 1) / float(TAIL)
		var sway := 1.6 * amp * w * (1.0 + sin(_wave * 0.6 - 0.7 * float(i))) - tp.y
		var heave := 2.2 * amp * w * sin(_wave * 0.8 - 0.8 * float(i)) + tp.x * (1.0 - 0.45 * w)
		_rot[i] = _q(Vector3.UP * -sway + _tail.lift[i] * heave)
	_chain(_tail, hub + shift + tq * (_tail.pts[0] - hub), tq, clampf(tp.z, 0.0, 1.0), Vector3.ZERO)
	_sk.set_bone_pose_scale(_tail.bones[0], Vector3.ONE * lerpf(1.0, FOLDED, smoothstep(0.0, 1.0, _tail_fold)))

func _chain_data(prefix: String, n: int) -> Chain:
	var c := Chain.new()
	for i in n:
		var idx: int = _b.get("%s_%d" % [prefix, i], -1)
		if idx < 0:
			return null
		c.bones.append(idx)
		c.pts.append(_grest[idx].origin)
	c.pts.append(_tip(c.bones, c.pts))
	var out := Vector3(c.pts[0].x, 0.0, c.pts[0].z).normalized()
	for i in n:
		c.len.append(c.pts[i].distance_to(c.pts[i + 1]))
		var d := (c.pts[i + 1] - c.pts[i]).normalized()
		var side := Vector3(d.x, 0.0, d.z)
		if side.length() < 0.35:                  # odcinek prawie pionowy: „w górę” znaczy na zewnątrz od ciała
			side = Vector3(c.pts[i].x, 0.0, c.pts[i].z)
		c.lift.append(side.normalized().cross(Vector3.UP))
		if prefix == "Tail":
			c.tuck.append((TAIL_OVER[i] as Vector3).normalized())
		else:                                     # płatki pąka: od nasady w górę, końce do środka
			var w := float(i) / float(maxi(n - 1, 1))
			c.tuck.append((out * lerpf(0.30, -0.75, w) + Vector3.UP * lerpf(0.95, 0.60, w)).normalized())
	return c

## Koniec ostatniej kości: glTF nie niesie długości kości, więc bierze go z kierunku ostatniej kości (oś Y) i długości poprzedniej.
func _tip(bones: PackedInt32Array, pts: PackedVector3Array) -> Vector3:
	var last := bones[bones.size() - 1]
	return pts[pts.size() - 1] + _grest[last].basis.y.normalized() * pts[pts.size() - 1].distance_to(pts[pts.size() - 2])

## Kierunek odcinka `i` macki bijącej: `v` 0 = zwinięta w górze, 1 = strzeliła w bok (koniec rozwija się ostatni, jak bicz).
func _whip_dir(i: int, s: int, v: float) -> Vector3:
	var k := clampf(v * 1.45 - 0.15 * float(i), 0.0, 1.0)
	var d := (WHIP_COIL[i] as Vector3).normalized().slerp((WHIP_OUT[i] as Vector3).normalized(), k)
	return _whip_yaw * Vector3(d.x * float(s), d.y, d.z)

## Ustawia łańcuch kości: `base` to nowe miejsce nasady, `_rot` obroty kolejnych kości od pozy spoczynkowej, `parent` obrót rodzica.
## Macka (nie ogon) stoi: koniec zostaje tam, gdzie byłby bez ruchu nasady (zginają się stawy), chyba że jest zwinięta (`tuck`) albo
## bije (`whip`: udział, rozwinięcie). Żaden staw nie schodzi pod podłogę niżej niż w spoczynku.
func _chain(c: Chain, base: Vector3, parent: Quaternion, tuck: float, whip: Vector3) -> void:
	var rest := c.pts
	var n := c.bones.size()
	if c != _tail:
		base.y = maxf(base.y, minf(rest[0].y, BASE_LOW))
	var q := parent
	_p[0] = base
	var hit := clampf(whip.x, 0.0, 1.0)
	var long := 1.0 + (c.stretch + (float(WHIP_LONG[c.whip]) if _deck * c.whip > 0.0 else 0.0)) * clampf(whip.y, 0.0, 1.0) * hit
	for i in n:
		q = q * _rot[i]
		var seg := q * (rest[i + 1] - rest[i])
		if tuck > 0.001 or hit > 0.001:
			var d := seg / c.len[i]
			var to := d
			if tuck > 0.001:
				to = to.slerp(c.tuck[i], tuck * (float(ROOTED[i]) if c != _tail else 1.0))
			if hit > 0.001:
				to = to.slerp(_whip_dir(i, c.whip, clampf(whip.y, 0.0, 1.0)), hit * float(ROOTED[i]))
			q = Quaternion(d.normalized(), to.normalized()) * q
			seg = to.normalized() * c.len[i]
		_tot[i] = q
		_p[i + 1] = _p[i] + seg * long
	var solved := false
	var planted := (1.0 - tuck) * (1.0 - hit) if c != _tail else 0.0
	if planted > 0.001 and base.distance_squared_to(rest[0]) > 0.000001:
		solved = true
		var m := n - 1 if n > 2 else n                # od trzech kości stoi cała stopa (ostatnia kość bez obrotu), nie sam jej czubek
		var foot := _p[n] - _p[m]
		var goal := _p[m] - (base - rest[0]) * planted
		for _pass in 4:
			if _p[m].distance_squared_to(goal) < 0.000001:
				break
			_p[m] = goal
			for i in range(m - 1, 0, -1):
				_p[i] = _p[i + 1] + (_p[i] - _p[i + 1]).normalized() * c.len[i] * long
			for i in m:
				_p[i + 1] = _p[i] + (_p[i + 1] - _p[i]).normalized() * c.len[i] * long
		_p[n] = _p[m] + foot
	for i in n:
		var low := minf(rest[i + 1].y, lerpf(GIRTH.x, GIRTH.y, float(i + 1) / float(n)))
		if _p[i + 1].y < low:
			var len := c.len[i] * long
			var flat := Vector3(_p[i + 1].x - _p[i].x, 0.0, _p[i + 1].z - _p[i].z)
			if flat.length_squared() < 0.000001:           # odcinek pionowy: kładzie się na zewnątrz od ciała
				flat = Vector3(rest[i + 1].x, 0.0, rest[i + 1].z)
			var drop := clampf(low - _p[i].y, -len, len)
			var moved := _p[i] + flat.normalized() * sqrt(maxf(len * len - drop * drop, 0.0)) + Vector3(0.0, drop, 0.0)
			var push := moved - _p[i + 1]
			for j in range(i + 1, n + 1):
				_p[j] += push
			solved = true
	var up := parent
	for i in n:
		var t := _tot[i]
		if solved:
			var want := (_p[i + 1] - _p[i]).normalized()
			var have := (t * (rest[i + 1] - rest[i])).normalized()
			if have.dot(want) < 0.999999:
				t = Quaternion(have, want) * t
		if c == _tail and tuck > 0.001:
			t = Quaternion((_p[i + 1] - _p[i]).normalized(), deg_to_rad(TAIL_ROLL) * float(i + 1) * tuck) * t
		var b := c.bones[i]
		_sk.set_bone_pose_rotation(b, _pre[b] * (up.inverse() * t) * _gq[b])
		up = t
	if long > 1.0001 or c.stretched:
		c.stretched = long > 1.0001
		for i in range(1, n):
			_sk.set_bone_pose_position(c.bones[i], _rest_pos[c.bones[i]] * long)
	if c != _tail:                                # nasada macki; ogon wisi na tułowiu, więc jego nasada idzie z nim sama
		var first := c.bones[0]
		_sk.set_bone_pose_position(first, _rest_pos[first] + _gqi[_bi[0]] * (base - rest[0]))
