extends RefCounted
## Masa i mowa ciała Trzoska w obrazie (raport Trzosek-AAA A4–A7 i S1, od 1.7.915). Symulacja (enemy_pack.gd) rozpędza wilka, hamuje go w poślizgu,
## każe mu przysiąść przed skokiem, przewraca po ciężkim trafieniu i stawia przy deskach; tu są pozy, które to pokazują, do tego pysk, uszy, ogon i łapy, które słychać.
## Nakłada się na pozę z klipów (enemy3d.gd `_pose_quad`). Pozy stałe (POSES) powstają raz na grę z pozy `idle`; lot, lądowanie i leżenie to
## chwile klipów `jump`, `land` i `death`. Czysty obraz: symulacji nie dotyka, a poza kadrem liczy tylko zegary i kroki.

enum Mass { EVEN, LAUNCH, SKID, CRINGE }      ## enemy_pack.gd `Mass`
const PX := 1.8 / 22.0                        ## m na piksel symulacji (level3d.gd PX)

## Pozy stałe w układzie szkieletu (m; ° wokół osi poprzecznej, + nos w górę, + ogon w dół). Tułów: `pitch`, `drop` w dół, `fwd` w przód, `arch` — łuk
## grzbietu (− garb). Głowa: `neck`, `head`. Łapy na ziemi: `front` i `rear` — o ile w przód od miejsca w pozie `idle`, `wide` — o ile szerzej.
const POSES := {
	"coil": {"pitch": -5.0, "drop": 0.27, "fwd": -0.06, "arch": -6.0, "neck": 6.0, "head": 12.0, "tail": -14.0, "front": -0.02, "rear": 0.15, "wide": 0.02},
	"skid": {"pitch": 17.0, "drop": 0.20, "fwd": -0.14, "arch": -9.0, "neck": -14.0, "head": -4.0, "tail": -30.0, "front": 0.27, "rear": 0.24, "wide": 0.03},
	"cringe": {"pitch": 4.0, "drop": 0.21, "fwd": -0.08, "arch": -14.0, "neck": -18.0, "head": 2.0, "tail": 48.0, "front": 0.05, "rear": 0.12, "wide": 0.03},
	"claw": {"pitch": 33.0, "drop": -0.02, "fwd": 0.20, "arch": 6.0, "neck": -10.0, "head": -18.0, "tail": -16.0, "front": 0.30, "rear": -0.04, "wide": 0.05},
	"dig": {"pitch": -17.0, "drop": 0.15, "fwd": 0.08, "arch": -7.0, "neck": -16.0, "head": 6.0, "tail": -32.0, "front": 0.20, "rear": 0.06, "wide": 0.05},
}
const LIE_U := 0.50                           ## ułamek klipu `death`: leży na boku
const TOUCH_U := 0.76                         ## ułamek klipu `land`: przednie łapy na ziemi, zad jeszcze w górze
## Przysiad w biegu: łapy zebrane pod brzuchem nad ziemią (ułamek klipu `gallop`), tułów niżej o m i nosem w dół o °. Ta z POSES stoi na łapach, więc
## w biegu sunęłyby po podłodze.
const GATHER := Vector3(0.40, 0.10, -5.0)

## Deski (L10): `claw` — przednie łapy na deskach, `dig` — pysk i łapy pod nimi (enemy_pack.gd `Boards`). Przednie łapy drapią na zmianę: pociągnięcie
## w dół, powrót w powietrzu; w zapowiedzi faza tak przyspiesza albo zwalnia, żeby pazury wbiły się dokładnie w chwili ciosu. Miejsca łap: m nad
## ziemią i m od lica desek na początku i na końcu pociągnięcia, kąt łapy w ° (0 — płasko na ziemi, 90 — płasko na ścianie), `wide` — × rozstaw barków.
## Kopiący robi to seriami od zapowiedzi do DIG_T s po ciosie, a między nimi stoi na łapach (`rest`) i węszy.
enum Boards { NONE, HIGH, LOW }
const BOARD_PAWS := ["tripo__0_Left", "tripo__0_Right"]
const BOARD_M := Vector2(1.55, 1.20)          ## m od osi wilka do desek: stąd sięga po nie łapami, stąd już na nich stoi
const BOARD_T := Vector2(0.12, 0.20)          ## s wejścia i wyjścia
const RAKE_HZ := Vector2(1.5, 2.4)            ## pociągnięć jednej łapy na sekundę: drapie, kopie
const DIG_T := 0.42
const RAKE_LEAD := 0.30                       ## cyklu: najkrótszy zamach przed ciosem
const RAKE_DOWN := 0.55                       ## cyklu: pazury w desce
const RAKE := {
	"claw": {"from": Vector3(1.02, 0.03, 82.0), "to": Vector3(0.56, 0.04, 46.0), "out": 0.15, "up": 0.02, "big": 0.12, "wide": 1.15},
	"dig": {"from": Vector3(0.36, 0.03, 62.0), "to": Vector3(0.05, 0.24, 14.0), "out": 0.08, "up": 0.06, "big": 0.06, "wide": 1.5, "rest": Vector3(0.05, 0.26, 0.0)},
}
## Poślizg i skulenie: s wejścia i wyjścia z pozy.
const SKID_T := Vector2(0.06, 0.12)
const CRINGE_T := Vector2(0.05, 0.22)
const COIL_T := Vector2(0.05, 0.06)
## Wybicie w biegu: pierwszy sus zaczyna się od odbicia tylnych łap (ułamek cyklu galopu), tułów unosi się o LAUNCH_PITCH ° i gaśnie po LAUNCH_T s.
const LAUNCH_PHASE := 0.60
const LAUNCH_PITCH := 8.0
const LAUNCH_T := 0.24
const LAUNCH_IN := 11.0                       ## 1/s: w wybiciu bieg wchodzi w 0,09 s zamiast 0,22 s
## Lot: klip `jump` od odbicia (wznosi się najszybciej) do wyciągnięcia przed lądowaniem, z prędkości w pionie; tułów idzie za torem, razem do 25°.
const FLIGHT := Vector2(0.50, 0.97)
const FLIGHT_V := 550.0                       ## px/s: cały zakres prędkości w pionie
const FLIGHT_PITCH := 10.0                    ## ° dokładane do pochylenia z klipu
const FLIGHT_TUCK := 0.8                      ## klip sam leci do pół metra nad ziemią, a wysokość liczy już symulacja: tyle z tego zdejmujemy
const LAND_PHASE := 0.18                      ## ułamek cyklu galopu, w którym stają przednie łapy: z lądowania od razu biegnie
## Przewrócony: s upadku, chwila, w której zaczyna się zrywać, i czas zrywania. Serwer trzyma go 0,58 s (enemy_pack.gd DOWN_T).
const DOWN_T := 0.58
const FALL_T := 0.12
const RISE := Vector2(0.38, 0.22)
const KICK := Vector2(16.0, 5.5)              ## ° i Hz: leżąc, przebiera łapami
## Szarpnięcie od kuli (sprężyna `_hr_x` z enemy3d.gd: °, m, m, m): tułów ° na °, m w dół na m, m w tył na m, przechył ° na °. Z przodu bark staje
## i nurkuje, z tyłu siada zad.
const HIT := Vector4(0.75, 1.6, 3.2, 0.45)
const HIT_HEAD := Vector2(130.0, 95.0)        ## łeb: ° w górę i ° w bok na m sprężyny
const SWAY := 0.10                            ## m: skulony odsuwa tułów w bok, łapy zostają
## Pysk za ofiarą: ° w bok i w pionie od osi tułowia, s wejścia. Biegnąc na skos w głąb sceny (`lane_step`) wilk patrzy na gracza, nie przed siebie.
const LOOK_MAX := Vector2(40.0, 35.0)
const LOOK_T := 0.18
## Uszy (° od pozy modelu; + po sobie, − w przód) i ogon (° dodane do pozy; + pod brzuch) w kolejnych stanach.
const EARS := {"rest": 8.0, "hark": -14.0, "alert": -8.0, "run": 34.0, "guard": 62.0, "bite": 74.0, "hurt": 78.0}
const EAR_RATE := 16.0
const TAIL_PANIC := 58.0
## Ogon na sprężynie (SPEC `springs`): `influence` — w biegu cały, w postawie i kłapnięciu sztywny.
const TAIL_LOOSE := 1.0
const TAIL_STIFF := 0.25
## Kontakty łap w cyklu klipu: przednia para, tylna para (galop); w stępie te same chwile, ciszej.
const PAWS := Vector2(0.20, 0.58)
const PAWS_PX := 7.0                          ## px od środka ciała do pary łap
const FX_GAP := 0.28                          ## s: najwyżej tak często zgrzyt pazurów

static var _poses := {}                       ## model → {nazwa: próbka}: wspólne dla całej watahy

var _m: Node3D                                ## model (enemy3d.gd)
var _mass := Mass.EVEN
var _coil := false
var _down := false
var _look := Vector3.ZERO
var _panic := false
var _hark := false
var _alert := false

var coil_w := 0.0
var skid_w := 0.0
var cringe_w := 0.0
var lie_w := 0.0                              ## 0..1: leży na boku
var touch_w := 0.0                            ## 0..1: dopiero dotknął ziemi i nie biegnie dalej
var fallen := 0.0                             ## ułamek klipu `death`, od którego zaczyna się śmierć leżącego
var _down_t := INF                            ## s od przewrócenia
var _fell := false                            ## upadek już słychać
var board_w := 0.0                            ## 0..1: stoi przy deskach
var low_w := 0.0                              ## 0..1: kopie pod nimi
var dig_w := 0.0                              ## 0..1: kopie (0 — węszy)
var _hit_t := INF                             ## s od ciosu w deski
var big_w := 0.0                              ## 0..1: zamach i cios, który liczy serwer
var _boards := Boards.NONE
var _wall := INF                              ## m od osi wilka do lica desek
var _rake := 0.0                              ## cykle drapania: lewa łapa wbija się w całych, prawa w połówkach
var _rake_to := NAN                           ## faza, w której wypada cios
var _rake_n := 0
var _clock := 0.0
var _stand := {}                              ## przednia łapa → [baza śródstopia, baza palców, nadgarstek → palce] w pozie stojącej
var _launch_t := INF
var _still_t := INF                           ## s bez ruchu
var _air := false
var _look_w := 0.0
var _look_dir := Vector3.RIGHT                ## w świecie 3D
var _ear := 8.0
var _tail := 0.0
var _side := 1.0                              ## strona przechyłu i skrętu łba: na przemian
var _fx_t := 0.0
var _beat := 0
var _beat_seen := false
var _bones := {}                              ## nazwa → indeks

func _init(model: Node3D) -> void:
	_m = model

## Kontrakt widoku (enemy_pack.gd `view_extra`).
func info(d: Dictionary) -> void:
	_mass = int(d.get("mass", 0)) as Mass
	_coil = bool(d.get("coil", false))
	var down := bool(d.get("down", false))
	if down and not _down:
		_down_t = 0.0
		_fell = false
	_down = down
	_look = d.get("look", Vector3.ZERO)
	_boards = int(d.get("boards", 0)) as Boards
	_wall = float(d.get("wall", INF)) * PX
	var ai := int(d.get("ai", -1))
	_panic = ai == 10                         # enemy.gd Ai.PANIC
	_alert = bool(d.get("alert", false))
	_hark = ai == 3 or ai == 5 or ai == 6      # LISTEN, INVESTIGATE, SEARCH

## Trafienie (enemy3d.gd `hit`): kolejne szarpnięcie w drugą stronę; ciężkie w leżącego kładzie go od nowa.
func struck(heavy: bool) -> void:
	_side = -_side
	if heavy and _down_t > FALL_T and _down_t < INF and _down:
		_down_t = FALL_T

## Co klatkę, także poza kadrem: wagi póz i zdarzenia efektów. `moving` — wilk idzie albo biegnie, `vy` — px/s w dół w chwili lądowania.
func step(dt: float, moving: bool, airborne: bool, vy: float) -> void:
	_fx_t = maxf(0.0, _fx_t - dt)
	var dead: bool = _m._dead
	var biting: bool = _m._clip == "attack" or _m._prev_anim == "windup" or _m._hop_t >= 0.0
	var free := not dead and not airborne and not biting
	coil_w = move_toward(coil_w, 1.0 if _coil and not dead and not airborne else 0.0, dt / (COIL_T.x if _coil and not airborne else COIL_T.y))
	var skid := free and _mass == Mass.SKID
	if skid and skid_w <= 0.0 and _fx_t <= 0.0:
		_fx_t = FX_GAP
		_m._push_fx({"ev": "scrape", "way": _m._lane_way})
	skid_w = move_toward(skid_w, 1.0 if skid else 0.0, dt / (SKID_T.x if skid else SKID_T.y))
	var cringe := free and _mass == Mass.CRINGE
	cringe_w = move_toward(cringe_w, 1.0 if cringe else 0.0, dt / (CRINGE_T.x if cringe else CRINGE_T.y))
	if _down_t < INF:
		_down_t += dt
		if not _fell and _down_t >= FALL_T * 0.8 and not airborne:
			_fell = true
			_m._push_fx({"ev": "thud"})
		if _down and _down_t > DOWN_T + 0.1:
			_down_t = minf(_down_t, RISE.x)       # serwer trzyma go dłużej (przewrócony w locie): leży, dopóki nie puści
		elif _down_t > RISE.x + RISE.y:
			_down_t = INF
	lie_w = 0.0 if _down_t == INF else smoothstep(0.0, FALL_T, _down_t) * (1.0 - smoothstep(RISE.x, RISE.x + RISE.y, _down_t))
	_launch_t += dt
	if moving and not dead:
		if _still_t > 0.1 and not airborne and not _m._backing():
			_start_run()
		_still_t = 0.0
	else:
		_still_t += dt
	if _air and not airborne and not dead:
		if moving:
			_gallop_from(LAND_PHASE)
		else:
			touch_w = 1.0
		if vy > 120.0:
			_m._push_fx({"ev": "land", "k": clampf(vy / 380.0, 0.2, 1.0)})
	elif airborne and not _air and not dead and _m._air_vy < -60.0:
		_paws(true, 0, true)                      # wybicie z tylnych łap
	_air = airborne
	touch_w = move_toward(touch_w, 0.0, dt / 0.2)
	_board_step(dt, dead, airborne)
	_look_step(dt, dead, biting)
	_paw_beats(moving and not airborne and skid_w < 0.5 and lie_w < 0.1)

func _board_step(dt: float, dead: bool, airborne: bool) -> void:
	_clock += dt
	var want := 0.0
	if _boards != Boards.NONE and not dead and not airborne and lie_w < 0.1:
		want = 1.0 - smoothstep(BOARD_M.y, BOARD_M.x, _wall)
	board_w = move_toward(board_w, want, dt / (BOARD_T.x if want > board_w else BOARD_T.y))
	if board_w <= 0.0:
		low_w = 1.0 if _boards == Boards.LOW else 0.0
		big_w = 0.0
		_rake_to = NAN
		return
	low_w = move_toward(low_w, 1.0 if _boards == Boards.LOW else 0.0, dt / 0.3)
	var left: float = _m._motion_remaining
	var wind: bool = _m._prev_anim == "windup" and _m._clip != "attack" and is_finite(left)
	big_w = move_toward(big_w, 1.0 if wind else 0.0, dt / (0.10 if wind else 0.35))
	_hit_t += dt
	dig_w = move_toward(dig_w, 1.0 if wind or _hit_t < DIG_T else 0.0, dt / 0.12)
	if wind:
		if is_nan(_rake_to):
			_rake_to = ceilf((_rake + RAKE_LEAD) * 2.0) * 0.5
		_rake = minf(_rake + (_rake_to - _rake) * minf(dt / maxf(left, 0.001), 1.0), _rake_to - 0.01)
	else:
		_rake_to = NAN
		_rake += dt * lerpf(RAKE_HZ.x, RAKE_HZ.y * dig_w, low_w)
	var n := int(floorf(_rake * 2.0))
	if n != _rake_n:
		_rake_n = n
		if board_w > 0.6 and (_boards == Boards.HIGH or dig_w > 0.5):
			_scratch(false)

## Cios serwera w deski (enemy3d.gd `trigger`): pazury łapy, na którą czekała zapowiedź, wbijają się teraz.
func rake_hit() -> void:
	_rake = _rake_to if not is_nan(_rake_to) else ceilf(_rake * 2.0) * 0.5
	_rake_to = NAN
	_rake_n = int(roundf(_rake * 2.0))
	big_w = 1.0
	_hit_t = 0.0
	_scratch(true)

func _scratch(big: bool) -> void:
	if not is_finite(_wall):
		return
	var low := _boards == Boards.LOW
	var from: Vector3 = RAKE["dig" if low else "claw"]["from"]
	_m._push_fx({"ev": "rake", "big": big, "low": low, "at": Vector2(_wall / PX * _m._face_goal, -(from.x - 0.1) / PX)})

## Pierwszy sus z postoju zaczyna się od zadnich łap i jest od razu galopem: stęp na 0,15 s przejścia wyglądał jak dreptanie w miejscu.
func _start_run() -> void:
	if _mass == Mass.LAUNCH:
		_launch_t = 0.0
		_gallop_from(LAUNCH_PHASE)
		_paws(true, 0, true)

## Rusza albo wylądował w biegu: galop, choć prędkość z okna 0,1 s (`GaitSpeed`) jeszcze nie nadążyła.
func sprints() -> bool:
	return _launch_t < LAUNCH_T

## Ile cyklu galopu na tej samej drodze: w poślizgu łapy stoją w miejscu i suną z ciałem.
func stride() -> float:
	return maxf(1.0 - skid_w, 0.02)

func die() -> void:
	fallen = LIE_U if lie_w > 0.5 else 0.0

func _gallop_from(at: float) -> void:
	_m._phase = TAU * (floorf(_m._phase / TAU) + at)
	_m._gallop_on = true
	_m._gallop_w = 1.0
	_beat_seen = false

## Kontakty łap (S1) z fazy kroku, więc dźwięk idzie dokładnie z ruchem, także poza kadrem i u obserwatora w sieci. `dx`: pod którą parą łap (px).
func _paw_beats(on: bool) -> void:
	var u: float = _m._phase / TAU
	var c := floorf(u)
	var n := 2 * int(c) + int(u - c >= PAWS.x) + int(u - c >= PAWS.y)
	if on and _beat_seen and n != _beat:
		_paws(n & 1 == 0, n, _m._gallop_on)
	_beat_seen = on
	_beat = n

func _paws(hind: bool, n: int, run: bool) -> void:
	_m._push_fx({"ev": "paws", "run": run, "hind": hind, "n": n, "dx": (-PAWS_PX if hind else PAWS_PX) * _m._face_goal})

func _look_step(dt: float, dead: bool, biting: bool) -> void:
	var w := 0.0
	if _look.z > 0.5 and not dead and lie_w < 0.1:
		w = 1.0
		if biting:
			w = 0.6 if _m._prev_anim == "windup" and _m._bite_left() > 0.1 else 0.0      # w wypadzie pysk prowadzi klip
		elif _m._prev_anim == "run" or _m._prev_anim == "walk":
			w = 0.6
		w *= (1.0 - 0.7 * cringe_w) * (1.0 - lerpf(0.5, 1.0, low_w) * board_w) * (1.0 - 0.5 * absf(_m._face_goal - _m._face))       # w zwrocie łeb prowadzi `_quad_turn`
		var to := Vector3(_look.x * PX, -_look.y * PX, -_m.position.z)
		if to.length() > 0.1:
			_look_dir = to.normalized() if _look_w < 0.01 else _look_dir.lerp(to.normalized(), 1.0 - exp(-12.0 * dt)).normalized()
	_look_w = move_toward(_look_w, w, dt / LOOK_T)
	var ear: float = EARS["rest"]
	if cringe_w > 0.3 or lie_w > 0.3 or _m._hr_x.x != 0.0 and absf(_m._hr_x.x) > 2.0:
		ear = EARS["hurt"]
	elif board_w > 0.3:
		ear = EARS["hark" if _boards == Boards.LOW else "guard"]
	elif biting:
		ear = EARS["bite"]
	elif _panic:
		ear = EARS["hurt"]
	elif _alert:
		ear = EARS["alert"]
	elif _hark or _m._heed_w > 0.3:
		ear = EARS["hark"]
	elif _m._prev_anim == "run" or _m._prev_anim == "walk" and _m._gallop_on:
		ear = EARS["run"]
	elif _m._qguard > 0.5:
		ear = EARS["guard"]
	_ear = lerpf(_ear, ear, 1.0 - exp(-EAR_RATE * dt))
	_tail = move_toward(_tail, TAIL_PANIC if _panic and not dead else 0.0, dt * 260.0)

func _bone(n: String) -> int:
	if not _bones.has(n):
		_bones[n] = _m._sk.find_bone(n)
	return _bones[n]

## Próbka stałej pozy; pierwszy wilk w grze buduje wszystkie. Budowa przestawia szkielet, więc tylko przed składaniem pozy klatki (`begin`).
func _pose(n: String) -> Array:
	return (_poses[_m.kind] as Dictionary).get(n, [])

## Na początku `_pose_quad`: pozy stałe, gdy jeszcze ich nie ma.
func begin() -> void:
	if _poses.has(_m.kind) or not _m._qsamp.has("idle"):
		return
	_m._mix_quad(_m._qsamp["idle"], 1.0)
	var all := {}
	var stand := {}
	for key in BOARD_PAWS:
		var c: Array = _m._q_limbs[key]
		stand[key] = [_m._gp(c[2]).basis.orthonormalized(), _m._gp(c[3]).basis.orthonormalized(), _m._gp(c[4]).origin - _m._gp(c[2]).origin]
	all["stand"] = stand
	for n in POSES:
		all[n] = _build(POSES[n])
	all["lie"] = _m._sample_quad(LIE_U * _m._qlen("death"), "death") if _m._qhas("death") else []
	all["touch"] = _m._sample_quad(TOUCH_U * _m._qlen("land"), "land") if _m._qhas("land") else []
	if _m._qhas("gallop"):
		_m._mix_quad(_m._sample_quad(GATHER.x * _m._qlen("gallop"), "gallop"), 1.0)
		var mid := _girdles()
		_m._rot_world(0, Vector3.RIGHT, deg_to_rad(GATHER.z))
		_m._sk.set_bone_pose_position(0, _m._sk.get_bone_pose_position(0) + mid - _girdles() - Vector3(0.0, GATHER.y, 0.0))
		all["gather"] = _m._quad_snapshot()
	_poses[_m.kind] = all

func _build(s: Dictionary) -> Array:
	var sk: Skeleton3D = _m._sk
	_m._mix_quad(_m._qsamp["idle"], 1.0)
	var legs := {}
	for key in _m._q_limbs:
		var c: Array = _m._q_limbs[key]
		var g: Array = []
		for i in 5:
			g.append(_m._gp(c[i]))
		legs[key] = g
	var mid := _girdles()
	_m._rot_world(0, Vector3.RIGHT, deg_to_rad(float(s["pitch"])))
	for bi in _m._spine:
		_m._rot_world(bi, Vector3.RIGHT, deg_to_rad(float(s["arch"])) / float(_m._spine.size()))
	sk.set_bone_pose_position(0, sk.get_bone_pose_position(0) + mid - _girdles() + Vector3(0.0, -float(s["drop"]), -float(s["fwd"])))
	for part in [["tripo__Spine_4", "neck"], ["tripo__Head_0", "head"], ["bone_31", "tail"]]:
		var bi := _bone(part[0])
		if bi >= 0:
			_m._rot_world(bi, Vector3.RIGHT, deg_to_rad(float(s[part[1]])))
	for key in legs:
		var front := String(key).begins_with("tripo__0")
		var g: Array = legs[key]
		var toe: Vector3 = (g[4] as Transform3D).origin
		_plant(_m._q_limbs[key], g, toe + Vector3(signf(toe.x) * float(s["wide"]), 0.0, -float(s["front" if front else "rear"])))
	return _m._quad_snapshot()

## Środek między barkami i biodrami.
func _girdles() -> Vector3:
	var sum := Vector3.ZERO
	for key in _m._q_limbs:
		sum += _m._gp(_m._q_limbs[key][0]).origin
	return sum / float(maxi(_m._q_limbs.size(), 1))

## Łapa `c` palcami w `at`, śródstopie i palce obrócone jak w pozie `g` (stojącej).
func _plant(c: Array, g: Array, at: Vector3) -> void:
	var wrist: Vector3 = at - ((g[4] as Transform3D).origin - (g[2] as Transform3D).origin)
	var a: Vector3 = _m._gp(c[0]).origin
	var mid: Vector3 = _m._gp(c[1]).origin
	var end: Vector3 = _m._gp(c[2]).origin
	_m._two_bone(c[0], c[1], c[2], a.distance_to(mid), mid.distance_to(end), wrist, (mid - (a + end) * 0.5).normalized())
	_m._set_global_basis(c[2], (g[2] as Transform3D).basis)
	_m._set_global_basis(c[3], (g[3] as Transform3D).basis)

## Pozy na biegu i postawie, pod lotem i kłapnięciem.
func ground_layers() -> void:
	if not _poses.has(_m.kind):
		return
	# w zwrocie tułów patrzy na kamerę: przednie łapy nie hamują już tam, dokąd wilk sunie
	var skid := _ease(skid_w) * absf(_m._cam_c)
	if skid > 0.001:
		_m._mix_quad(_pose("skid"), skid)
	if board_w > 0.001:
		_m._mix_quad(_pose("claw"), _ease(board_w))
		if low_w > 0.001:
			_m._mix_quad(_pose("dig"), _ease(board_w) * _ease(low_w))
	if cringe_w > 0.001:
		_m._mix_quad(_pose("cringe"), 0.9 * _ease(cringe_w))
	if touch_w > 0.001 and not _pose("touch").is_empty():
		_m._mix_quad(_pose("touch"), _ease(touch_w))
	if coil_w > 0.001:
		var run: float = _m._qw if not _pose("gather").is_empty() else 0.0
		if run < 0.999:
			_m._mix_quad(_pose("coil"), _ease(coil_w))
		if run > 0.001:
			_m._mix_quad(_pose("gather"), _ease(coil_w) * run)

## Na wszystkim poza śmiercią: leżący po ciężkim trafieniu przebiera łapami.
func lie_layer() -> void:
	if lie_w < 0.001 or not _poses.has(_m.kind) or _pose("lie").is_empty():
		return
	_m._mix_quad(_pose("lie"), lie_w)
	var k := smoothstep(0.7, 1.0, lie_w)
	if k < 0.01:
		return
	var i := 0
	for key in _m._q_limbs:
		_m._rot_world(_m._q_limbs[key][0], _m._gp(0).basis.orthonormalized() * _m._sk.get_bone_global_rest(0).basis.orthonormalized().inverse() * Vector3.RIGHT,
				deg_to_rad(KICK.x) * k * sin(TAU * KICK.y * _down_t + float(i) * 1.9))
		i += 1

## Po podparciu tylnych łap: przednie na deskach, w układzie modelu (x — w stronę desek, y — w górę od ziemi), więc sięgają ich przy każdej skali wilka.
func paws_on_boards() -> void:
	if board_w < 0.001 or not _poses.has(_m.kind) or not is_finite(_wall):
		return
	var sk: Skeleton3D = _m._sk
	var inv: Transform3D = sk.global_transform.affine_inverse() * _m.global_transform
	var w := _ease(board_w)
	for i in 2:
		var c: Array = _m._q_limbs[BOARD_PAWS[i]]
		var st: Array = _poses[_m.kind]["stand"][BOARD_PAWS[i]]
		var keep: Array = []
		for j in 4:
			keep.append(sk.get_bone_pose_rotation(c[j]))
		var at := _paw_at("claw", i)
		if low_w > 0.001:
			at = at.lerp(_paw_at("dig", i), _ease(low_w))
		var a: Vector3 = _m._gp(c[0]).origin
		var z: float = (inv.affine_inverse() * a).z * lerpf(RAKE["claw"]["wide"], RAKE["dig"]["wide"], low_w)
		var turn := Basis(Vector3.RIGHT, deg_to_rad(at.z))
		var wrist: Vector3 = inv * Vector3(at.x, at.y, z) - turn * (st[2] as Vector3)
		var mid: Vector3 = _m._gp(c[1]).origin
		_m._two_bone(c[0], c[1], c[2], a.distance_to(mid), mid.distance_to(_m._gp(c[2]).origin), wrist, Vector3(signf(a.x) * 0.35, -0.6, 1.0).normalized())
		_m._set_global_basis(c[2], turn * (st[0] as Basis))
		_m._set_global_basis(c[3], turn * (st[1] as Basis))
		if w < 0.999:
			for j in 4:
				sk.set_bone_pose_rotation(c[j], (keep[j] as Quaternion).slerp(sk.get_bone_pose_rotation(c[j]), w))

## Łapa `i` w pociągnięciu: x — m od osi wilka, y — m nad ziemią, z — kąt łapy w °.
func _paw_at(how: String, i: int) -> Vector3:
	var r: Dictionary = RAKE[how]
	var from: Vector3 = r["from"]
	var to: Vector3 = r["to"]
	var u := fposmod(_rake + 0.5 * float(i), 1.0)
	var s := 0.0
	var off := 0.0
	if u < RAKE_DOWN:
		var t := u / RAKE_DOWN
		s = t + 0.035 * sin(TAU * 3.0 * t)             # pazury haczą i puszczają
	else:
		var t := (u - RAKE_DOWN) / (1.0 - RAKE_DOWN)
		s = 1.0 - smoothstep(0.0, 0.85, t)
		off = sin(PI * t)
	var p := from.lerp(to, s)
	var big: float = big_w * off
	var at := Vector3(_wall - p.y - (float(r["out"]) + float(r["big"]) * big) * off, p.x + float(r["up"]) * off + float(r["big"]) * big_w * (1.0 - s), p.z)
	if dig_w < 1.0 and r.has("rest"):
		var q: Vector3 = r["rest"]
		at = Vector3(_wall - q.y - 0.06 * float(i), q.x, q.z).lerp(at, _ease(dig_w))
	return at

static func _ease(w: float) -> float:
	return w * w * (3.0 - 2.0 * w)

func flight_u(vy: float) -> float:
	return lerpf(FLIGHT.x, FLIGHT.y, clampf(0.5 + vy / FLIGHT_V, 0.0, 1.0))

## Nakładka na cały tułów: x — rad nosa w górę, y — rad przechyłu, z — m w przód, w — m w górę.
func body() -> Vector4:
	var o := Vector4.ZERO
	var x: Vector4 = _m._hr_x
	if x != Vector4.ZERO:
		var k := 1.0 - lie_w
		o += Vector4(-deg_to_rad(x.x * HIT.x), deg_to_rad(absf(x.x) * HIT.w) * _side, -x.w * HIT.z, -absf(x.y) * HIT.y) * k
	if board_w > 0.001:
		# ciężar idzie za łapą, która ciągnie; w zamachu tułów wspina się, w ciosie opada
		var hi := board_w * (1.0 - low_w)
		o.y += deg_to_rad(3.5) * sin(TAU * _rake) * hi
		o.w -= 0.018 * (0.5 - 0.5 * cos(2.0 * TAU * _rake)) * board_w
		var nose := _ease(board_w) * _ease(low_w) * (1.0 - _ease(dig_w))
		o += Vector4(-deg_to_rad(4.0), 0.0, 0.05, -0.03) * nose                 # węszy: pysk do samej szpary
		if not is_nan(_rake_to):
			o.x += deg_to_rad(5.0) * big_w * hi
	if _launch_t < LAUNCH_T:
		o.x += deg_to_rad(LAUNCH_PITCH) * smoothstep(0.0, 0.05, _launch_t) * (1.0 - smoothstep(0.1, LAUNCH_T, _launch_t)) * (1.0 - _m._air_w)
	if _m._air_w > 0.002:
		var up: float = deg_to_rad(FLIGHT_PITCH) * clampf(-_m._air_vy / 220.0, -1.0, 1.0)
		var low := _lowest_paw(up)
		o.x += up * _m._air_w
		o.w -= (low * FLIGHT_TUCK if low > 0.0 else low) * _m._air_w
	return o

## m nad ziemią najniższej łapy bieżącej pozy przy tułowiu pochylonym o `pitch` rad.
func _lowest_paw(pitch: float) -> float:
	var low := INF
	for key in _m._q_limbs:
		var toe := int(_m._q_limbs[key][4])
		var at: Vector3 = _m._gp(toe).origin
		low = minf(low, at.y * cos(pitch) - at.z * sin(pitch) - _m._sk.get_bone_global_rest(toe).origin.y)
	return low * _m._scale if is_finite(low) else 0.0

## Szyja i łeb od osi tułowia ku ofierze, na boki i w pionie osobno ograniczone (LOOK_MAX).
func _aim_head(w: float) -> void:
	var f: Vector3 = _m.global_transform.basis * Vector3.RIGHT
	f = Vector3(f.x, 0.0, f.z).normalized()
	var flat := Vector3(_look_dir.x, 0.0, _look_dir.z)
	if f == Vector3.ZERO or flat.length() < 0.01:
		return
	var yaw := clampf(f.signed_angle_to(flat, Vector3.UP), -deg_to_rad(LOOK_MAX.x), deg_to_rad(LOOK_MAX.x)) * w
	var pitch := clampf(atan2(_look_dir.y, flat.length()), -deg_to_rad(LOOK_MAX.y), deg_to_rad(LOOK_MAX.y)) * w
	var inv: Basis = _m._sk.global_transform.basis.orthonormalized().inverse()
	var up := inv * Vector3.UP
	var side := inv * f.cross(Vector3.UP)
	for part in [["tripo__Spine_4", 0.35], ["tripo__Head_0", 0.65]]:
		var bi := _bone(part[0])
		if bi >= 0:
			_m._rot_world(bi, side, pitch * float(part[1]))
			_m._rot_world(bi, up, yaw * float(part[1]))

## m w głąb sceny: skulony odsuwa tułów od toru kul, łapy zostają na miejscu.
func sway() -> float:
	return SWAY * _side * _ease(cringe_w) * (1.0 - lie_w)

## Po pozie tułowia: łeb szarpnięty kulą, pysk za ofiarą, uszy i ogon.
func head() -> void:
	var x: float = _m._hr_x.z
	if absf(x) > 0.002:
		for n in ["tripo__Spine_4", "tripo__Head_0"]:
			var bi := _bone(n)
			if bi >= 0:
				_m._rot_world(bi, Vector3.RIGHT, deg_to_rad(HIT_HEAD.x * absf(x)) * 0.5)
				_m._rot_world(bi, Vector3.UP, deg_to_rad(HIT_HEAD.y * x) * _side * 0.5)
	if _look_w > 0.001:
		_aim_head(_ease(_look_w))
	if board_w > 0.001:
		# kopiący węszy wzdłuż szpary pod deskami: szybkie wciągnięcia powietrza i powolny ruch pyska w bok; drapiący szarpie łbem w ciosie
		var sniff := _ease(board_w) * _ease(low_w) * (1.0 - 0.8 * _ease(dig_w))
		var nod := deg_to_rad(5.0 * sin(TAU * 4.2 * _clock)) * sniff - deg_to_rad(9.0) * big_w * board_w * (1.0 - low_w) * float(is_nan(_rake_to))
		var side := deg_to_rad(15.0 * sin(TAU * 0.4 * _clock)) * sniff
		for n in ["tripo__Spine_4", "tripo__Head_0"]:
			var bi := _bone(n)
			if bi >= 0:
				_m._rot_world(bi, Vector3.RIGHT, nod * 0.5)
				_m._rot_world(bi, Vector3.UP, side * 0.5)
	for n in ["bone_10", "bone_11"]:
		var bi := _bone(n)
		if bi >= 0:
			var axis: Vector3 = (_m._sk.get_bone_global_rest(bi).basis.orthonormalized().inverse() * Vector3.RIGHT).normalized()
			_m._sk.set_bone_pose_rotation(bi, _m._sk.get_bone_rest(bi).basis.get_rotation_quaternion() * Quaternion(axis, deg_to_rad(_ear)))
	if absf(_tail) > 0.5 and _bone("bone_31") >= 0:
		_m._rot_world(_bone("bone_31"), Vector3.RIGHT, deg_to_rad(_tail))
	if _m.springs != null:
		var stiff: bool = _m._prev_anim == "windup" or _m._qguard > 0.5 and _m._qw < 0.3
		_m.springs.influence = move_toward(_m.springs.influence, TAIL_STIFF if stiff else TAIL_LOOSE, _m._pose_dt * 5.0)
