extends RefCounted
## Ruch Pijawki na szkielecie (raport Pijawka-AAA etapy 2 i 3b). Kręgosłup nie ma klipów: poza to krzywa ciała zadana kątami od pionu, od tafli do
## paszczy, a kości układają się wzdłuż niej. Ciało wysuwa się z wody i chowa wzdłuż własnej osi (`up` — ile metrów ponad taflą), więc podstawa stoi
## w jednym miejscu basenu, a pod taflę nie wchodzi nic, czego tam nie było. Ogon to osobna siatka: pokazuje się tylko w chwycie i owija ofiarę.
## Klucze poz idą klatkami animacji z leech.gd (te same zegary co obrażenia); każde przejście gaśnie z różnicy pozy, więc nic nie skacze.

const PX := 1.8 / 22.0                        ## m na piksel symulacji (level3d.gd PX)
const LAYER_ACTORS := 2                       ## warstwa graczy (view3d.gd): zwój z przodu zasłania ofiarę, zwój z tyłu chowa się za nią
const HEAD_LEN := 4.7                         ## m ciała od paszczy, na których leżą kąty `t0`–`t3` (0, 1/3, 2/3 i 1)

## Poza: `up` m ciała nad taflą, `bx` / `bz` m podstawy w przód i do kamery, `t0`–`t3` ° od pionu w przód, `yaw` ° obrotu podstawy do kamery, `turn` °
## szyi do kamery, `jaw` −1 zaciśnięta … 1 rozwarta, `pulse` ułamek grubości w fali skurczów, `sway` ° kołysania w bok, `long` rozciągnięcie,
## `gulp` zgrubienie i `gulp_at` jego miejsce (0 tafla … 1 pysk), `coil` 0…1 owinięcie ofiary, `shake` ° drżenia, `reach` 0…1 pysk
## w miejscu ofiary (`aim`), a nie tam, gdzie wypada z samej pozy, `sink` m zanurzenia całego ciała (leżące tonie w dół, nie cofa się w głąb wody),
## `side` 0 zwrócona w prawo … 1 w lewo: w połowie obrotu patrzy w kamerę. Tylko `bx` jest w układzie modelu (w prawo), reszta w zwrocie Pijawki.
const KEYS := ["up", "bx", "bz", "t0", "t1", "t2", "t3", "yaw", "turn", "jaw", "pulse", "sway", "long", "gulp", "gulp_at", "coil", "shake", "reach", "sink", "side"]
const BASE := {"up": 4.55, "bx": -0.35, "bz": -0.6, "t0": -4.0, "t1": -14.0, "t2": 14.0, "t3": 78.0, "yaw": 8.0, "turn": 46.0, "jaw": 0.15,
	"pulse": 0.035, "sway": 2.5, "long": 1.0, "gulp": 0.0, "gulp_at": 0.2, "coil": 0.0, "shake": 0.0, "reach": 0.0, "sink": 0.0, "side": 0.0}
const POSES := {
	"idle": [{}],
	"peek": [{"up": 0.95, "bx": 0.0, "t0": 0.0, "t1": 0.0, "t2": 0.0, "t3": 4.0, "turn": 20.0, "jaw": -0.8, "pulse": 0.02, "sway": 1.0}],
	"strike": [
		{"up": 1.6, "bx": -0.1, "t1": -10.0, "t2": -14.0, "t3": 0.0, "turn": 15.0, "jaw": -0.4, "long": 1.05},
		{"up": 4.3, "bx": -0.2, "t0": -6.0, "t1": -16.0, "t2": 4.0, "t3": 66.0, "turn": 20.0, "jaw": 0.8, "long": 1.08, "reach": 0.35},
		{"up": 5.0, "bx": -0.75, "t0": 2.0, "t1": 10.0, "t2": 76.0, "t3": 138.0, "turn": 22.0, "jaw": 1.0, "long": 1.06, "reach": 1.0},
		{"up": 5.0, "bx": -0.75, "t0": 2.0, "t1": 12.0, "t2": 80.0, "t3": 142.0, "turn": 24.0, "jaw": -0.7, "long": 1.0, "reach": 1.0},
		{"up": 4.8, "bx": -0.4, "t0": 0.0, "t1": 2.0, "t2": 60.0, "t3": 118.0, "turn": 32.0, "jaw": -0.3, "gulp": 0.10, "gulp_at": 0.8, "reach": 0.3},
		{"up": 4.6, "t1": -8.0, "t2": 28.0, "t3": 92.0, "turn": 42.0, "jaw": 0.0, "gulp": 0.08, "gulp_at": 0.5}],
	"grab": [{"up": 4.75, "bx": -1.15, "t0": -8.0, "t1": 8.0, "t2": 70.0, "t3": 128.0, "yaw": 6.0, "turn": 16.0, "jaw": 0.35, "pulse": 0.05, "sway": 1.5, "coil": 1.0, "reach": 1.0}],
	"spit": [
		{"up": 2.2, "bx": 0.0, "t2": -8.0, "t3": 6.0, "turn": 20.0, "jaw": -0.8, "gulp": 0.05},
		{"up": 3.55, "bx": -0.2, "bz": -0.63, "t0": -8.0, "t1": -30.0, "t2": -12.0, "t3": 40.0, "yaw": 3.0, "turn": 14.0, "jaw": -1.0, "gulp": 0.20, "gulp_at": 0.45},
		{"up": 3.85, "bx": -0.3, "t0": -10.0, "t1": -36.0, "t2": -8.0, "t3": 54.0, "yaw": 3.0, "turn": 14.0, "jaw": -0.9, "gulp": 0.24, "gulp_at": 0.72, "long": 0.96},
		{"up": 4.9, "bx": -0.2, "t0": 2.0, "t1": 2.0, "t2": 50.0, "t3": 92.0, "turn": 26.0, "jaw": 1.0, "gulp": 0.12, "gulp_at": 0.95, "long": 1.06},
		{"up": 4.8, "t0": 0.0, "t1": -4.0, "t2": 34.0, "t3": 88.0, "turn": 34.0, "jaw": 0.7},
		{"t1": -10.0, "t2": 20.0, "t3": 82.0, "jaw": 0.35}],
	"hurt": [{"t1": -22.0, "t2": -4.0, "t3": 52.0, "jaw": 0.8, "long": 0.95, "shake": 5.0}, {"t1": -17.0, "t2": 6.0, "t3": 68.0, "jaw": 0.4, "shake": 2.0}],
	"dive": [
		{"up": 4.3, "t2": 8.0, "t3": 60.0, "jaw": -0.2},
		{"up": 3.0, "bx": -0.2, "t1": -8.0, "t2": -6.0, "t3": 30.0, "turn": 36.0, "jaw": -0.7},
		{"up": 1.5, "bx": -0.1, "t1": 0.0, "t2": 0.0, "t3": 10.0, "turn": 26.0, "jaw": -0.9},
		{"up": 0.4, "bx": 0.0, "t1": 0.0, "t2": 0.0, "t3": 4.0, "turn": 20.0, "jaw": -1.0},
		{"up": -0.9, "bx": 0.0, "t1": 0.0, "t2": 0.0, "t3": 0.0, "turn": 20.0, "jaw": -1.0}],
	"death": [
		{"up": 4.0, "t1": -28.0, "t2": -20.0, "t3": 30.0, "yaw": 4.0, "turn": 28.0, "jaw": 1.0, "shake": 5.0, "long": 1.05},
		{"up": 4.3, "t1": 6.0, "t2": 40.0, "t3": 104.0, "jaw": 0.4, "shake": 5.0},
		{"up": 4.0, "t1": -20.0, "t2": -6.0, "t3": 50.0, "jaw": 1.0, "shake": 5.0, "long": 1.04},
		{"up": 4.5, "t0": 4.0, "t1": 10.0, "t2": 46.0, "t3": 100.0, "jaw": 0.8, "shake": 5.0},
		{"up": 4.3, "t0": 14.0, "t1": 36.0, "t2": 72.0, "t3": 112.0, "yaw": 0.0, "turn": 24.0, "jaw": 0.6, "shake": 2.0},
		{"up": 4.0, "t0": 40.0, "t1": 78.0, "t2": 98.0, "t3": 112.0, "bz": -0.65, "yaw": -4.0, "turn": 10.0, "jaw": 0.5},
		{"up": 3.9, "t0": 58.0, "t1": 88.0, "t2": 94.0, "t3": 98.0, "bz": -0.65, "yaw": 0.0, "turn": 4.0, "jaw": 0.4, "sink": 1.1},
		{"up": 3.9, "t0": 66.0, "t1": 90.0, "t2": 92.0, "t3": 90.0, "bz": -0.65, "yaw": 0.0, "turn": 4.0, "jaw": 0.3, "sink": 3.0}],
	# zwrócona do brzegu tuż przy nim nie ma gdzie paść w przód (beton): przegina się i wali na wznak, w stronę basenu
	"death_back": [
		{"up": 4.0, "t1": -28.0, "t2": -20.0, "t3": 30.0, "yaw": 4.0, "turn": 28.0, "jaw": 1.0, "shake": 5.0, "long": 1.05},
		{"up": 4.2, "t1": 2.0, "t2": 26.0, "t3": 80.0, "jaw": 0.4, "shake": 5.0},
		{"up": 4.0, "t1": -20.0, "t2": -16.0, "t3": 30.0, "turn": 30.0, "jaw": 1.0, "shake": 5.0, "long": 1.04},
		{"up": 4.3, "t0": -6.0, "t1": -14.0, "t2": -4.0, "t3": 40.0, "yaw": 0.0, "turn": 16.0, "jaw": 0.8, "shake": 5.0},
		{"up": 4.2, "t0": -16.0, "t1": -33.0, "t2": -46.0, "t3": -34.0, "yaw": 0.0, "turn": -8.0, "jaw": 0.9, "shake": 2.0},
		{"up": 4.0, "t0": -33.0, "t1": -52.0, "t2": -67.0, "t3": -70.0, "bz": -0.65, "yaw": 0.0, "turn": -8.0, "jaw": 0.8},
		{"up": 3.9, "t0": -44.0, "t1": -60.0, "t2": -72.0, "t3": -74.0, "bz": -0.65, "yaw": 0.0, "turn": -4.0, "jaw": 0.6, "sink": 1.1},
		{"up": 3.9, "t0": -50.0, "t1": -65.0, "t2": -76.0, "t3": -77.0, "bz": -0.65, "yaw": 0.0, "turn": -4.0, "jaw": 0.4, "sink": 3.0}],
}
## Czas gaśnięcia różnicy po zmianie animacji (s): wyrzut od razu, powroty miękko.
const EASE := {"strike": 0.07, "spit": 0.10, "hurt": 0.06, "grab": 0.16, "death": 0.06, "death_back": 0.06, "peek": 0.12}
const EASE_DEF := 0.24
const FALL_ROOM := 5.6                        ## m basenu przed Pijawką: przy mniejszym zabita pada na wznak (`death_back`)
const TURN_S := 0.20                          ## obrót w drugą stronę: najkrótsze gaśnięcie różnicy póz
const TURN_DIP := 0.55                        ## m: tyle ciało przysiada w połowie obrotu, żeby wyprostowane nie sięgnęło wysokiej kładki…
const TURN_TUCK := 0.45                       ## …i o taki ułamek prostuje kark, żeby głowa nie zataczała łuku daleko przed gracza
const TURN_FRONT := 0.12                      ## m: …i wysuwa się ku kamerze, bo grzbietem do ściany sięga w tył najdalej
const LOW := 1.3                              ## m nad taflą: niżej wystaje sam czubek i obraca się od razu
const WAVE := Vector2(1.25, 4.4)              ## fala skurczów: długości fali na ciało i rad/s
const JAW_OPEN := 34.0                        ## ° odchylenia płatów paszczy przy `jaw` = 1
const JAW_SHUT := 48.0
const HIT_BEND := Vector3(-10.0, -18.0, -34.0)      ## ° na t1, t2, t3 w szczycie szarpnięcia od trafienia…
const HIT_DROP := 0.4                         ## …i o tyle m ciało się kurczy
const CREST := 4.55                           ## m (55,6 px): najwyższy punkt grzbietu; wyższą pozę całą zanurza, bo wysoka kładka wisi na 64 px
## m: promień ciała przy początku każdej kości kręgosłupa i przy paszczy (90% wierzchołków `leech.glb` mieści się bliżej osi)
static var BODY_R := PackedFloat32Array([0.69, 0.80, 0.90, 0.99, 1.07, 1.13, 1.18, 1.17, 1.12, 1.13, 1.12, 1.05, 0.85])
## Ogon w chwycie: krzywa dla ofiary 16 px przed Pijawką, w płaszczyźnie gry (model 0,3 m przed nią); tam, gdzie stoi naprawdę (`aim`), przesuwa ją `ox`.
const VICTIM := Vector3(16.0 * PX, 0.0, -0.3)
const COIL_R := Vector2(0.50, 0.38)           ## m promienia zwoju na dole i u góry
const COIL_Y := Vector2(0.22, 1.16)
## Gdzie ma być środek paszczy względem stóp ofiary (m): ugryzienie spada na barki, w chwycie pysk wisi tuż nad głową i ręce ofiary widać.
const BITE_AT := Vector2(0.0, 1.55)
const HOLD_AT := Vector2(-0.05, 2.30)
const AIM_S := 0.10                           ## s: wejście i zejście z celu
const MOUTH_V := 12.6                         ## m/s: najszybszy ruch paszczy poza wyrzutem. Puszczenie ofiary, śmierć w chwycie i nurek z zamachu zmieniają pozę
const BURST_FR := 3.2                         ## o metry naraz, więc kark nadgania ją w kilku klatkach; ugryzienie i plucie do tej klatki klipu idą bez hamulca
const UP_LIM := Vector2(1.0, 6.5)             ## m ciała nad taflą przy sięganiu
const UNDER := 2.6                            ## m pod taflą: tak głęboko pochylone ciało jest już pionowe (inaczej kładłoby się w beton za plecami)
const BASE_IN := 1.6                          ## m: podstawa najbliżej tak od końca basenu, dalej sięga samo ciało
const COIL_FROM := Vector3(0.35, -1.1, -1.15)       ## wyjście ogona z dna, za ofiarą…
const COIL_EDGE := 0.45                       ## m: …a gdy ofiara stoi na brzegu, tyle przed jego krawędzią: ogon przechodzi po betonie, nie przez niego
const COIL_REST := 0.05                       ## m: tyle odcinek nadmiaru ogona ma jeszcze długości
const COIL_LIE := 0.26                        ## m: tak wysoko nad brzegiem leży oś ogona

var _sk: Skeleton3D
var _tail_mesh: MeshInstance3D
var _spine: Array[int] = []
var _jaws: Array[int] = []
var _tail: Array[int] = []
var _rest: Array[Transform3D] = []            ## spoczynek w układzie szkieletu, indeks = kość
var _theta: PackedFloat32Array = []           ## ° od pionu w spoczynku
var _s: PackedFloat32Array = []               ## m wzdłuż osi: początki kości i koniec
var _dir: Array[Vector3] = []                 ## odcinek kości w spoczynku
var _jaw_axis: Array[Vector3] = []
var _curve: PackedVector3Array = []           ## ogon: krzywa owinięcia co TAIL_DS m
var _curve_edge := INF                        ## m do brzegu basenu, dla którego ją policzono (INF — ofiara stoi w wodzie)
const TAIL_DS := 0.05
var _tail_ds := 0.3
var _poses := {}                              ## nazwa → Array[PackedFloat32Array]
var _now := PackedFloat32Array()
var _off := PackedFloat32Array()
var _off_t := 1.0
var _off_dur := 0.1
var _anim := ""
var _fr := 0.0
var _t := 0.0
var aim := Vector2.INF                         ## stopy ofiary względem Pijawki: m w przód i w górę (INF — nikogo)
var room := Vector2(-INF, INF)                 ## m od Pijawki do końców basenu: w lewo i w prawo
var _left := false
var _aim := Vector2.INF                        ## cel wygładzony: skok gracza nie szarpie karkiem
var _aim_w := 0.0
var _fix := PackedFloat32Array([0.0, 0.0, 0.0, 0.0, 0.0])          ## poprawka sięgania w jednostkach FIX_UNIT: `up`, `t0`–`t3`
var _last := PackedFloat32Array()             ## poza z poprzedniej klatki po hamulcu
var _last_tip := Vector3.ZERO                 ## …i miejsce paszczy w niej
var _top := 0.0                               ## m: najwyższy punkt grzbietu policzony przez `_tip3`
var _flip := false                            ## właśnie zmieniła zwrot (`face`)
var _dip := 0.0
var _coil_at := INF                           ## m w świecie: tu stała ofiara; puszczone zwoje zsuwają się z niej, a nie odjeżdżają z Pijawką…
var _coil_way := 1.0                          ## …po tej stronie, po której ją trzymała (−1 — z lewej)
var mouth := Vector3.ZERO                     ## środek paszczy w układzie modelu (testy, efekty)
var foot := Vector3.ZERO                      ## …i miejsce, w którym oś ciała przechodzi przez taflę: tam są kręgi, piana i korona wody

static func fits(sk: Skeleton3D) -> bool:
	return sk != null and sk.find_bone("spine_00") >= 0

func _init(sk: Skeleton3D) -> void:
	_sk = sk
	for i in sk.get_bone_count():
		_rest.append(sk.get_bone_global_rest(i))
	for pre in [["spine_", _spine, 2], ["jaw_", _jaws, 1], ["tail_", _tail, 2]]:
		var k := 0
		while true:
			var b := sk.find_bone(String(pre[0]) + str(k).pad_zeros(int(pre[2])))
			if b < 0:
				break
			(pre[1] as Array[int]).append(b)
			k += 1
	var s := 0.0
	for i in _spine.size():
		var a := _rest[_spine[i]].origin
		var d := _rest[_spine[i + 1]].origin - a if i + 1 < _spine.size() else _rest[_spine[i]].basis.y.normalized() * _head_len()
		_dir.append(d)
		_theta.append(rad_to_deg(atan2(d.x, d.y)))
		_s.append(s)
		s += d.length()
	_s.append(s)
	var c := Vector3.ZERO
	for j in _jaws:
		c += _rest[j].origin / float(_jaws.size())
	for j in _jaws:
		var fwd := _rest[j].basis.y.normalized()
		var out := _rest[j].origin - c
		out = (out - fwd * out.dot(fwd)).normalized()
		_jaw_axis.append(_rest[j].basis.orthonormalized().inverse() * fwd.cross(out))
	if _tail.size() > 1:
		_tail_ds = _rest[_tail[0]].origin.distance_to(_rest[_tail[1]].origin)
		_build_curve(INF)
	for m in sk.find_children("*", "MeshInstance3D", true, false):
		if String(m.name).begins_with("tail"):
			_tail_mesh = m
			_tail_mesh.visible = false
	for a in POSES:
		var list: Array[PackedFloat32Array] = []
		for k in POSES[a]:
			var v := PackedFloat32Array()
			for n in KEYS:
				v.append(float((k as Dictionary).get(n, BASE[n])))
			list.append(v)
		_poses[a] = list
	_now = (_poses["idle"][0] as PackedFloat32Array).duplicate()
	_off.resize(KEYS.size())

## Ostatnia kość kończy się w paszczy; glTF nie zapisuje końców, więc bierzemy środek pierścienia szczęk.
func _head_len() -> float:
	var c := Vector3.ZERO
	for j in _jaws:
		c += (_rest[j].origin + _rest[j].basis.y.normalized() * 0.6) / float(_jaws.size())
	return c.distance_to(_rest[_spine[-1]].origin) if not _jaws.is_empty() else 0.6

## Droga ogona z wody do zwojów wokół ofiary; `edge` — m do końca basenu przed Pijawką.
func _build_curve(edge: float) -> void:
	_curve_edge = edge
	_curve.clear()
	var raw := PackedVector3Array()
	var start := VICTIM + Vector3(-0.25, 0.02, -COIL_R.x - 0.12)      # zza pleców ofiary, z wody
	if edge < start.x + COIL_EDGE:
		var x := minf(COIL_FROM.x, edge - COIL_EDGE)
		start.y = COIL_LIE
		for i in 8:
			raw.append(Vector3(x, lerpf(COIL_FROM.y, COIL_LIE + 0.06, float(i) / 8.0), COIL_FROM.z))
		for i in 8:
			raw.append(Vector3(x, COIL_LIE + 0.06, COIL_FROM.z).lerp(start, float(i) / 8.0))
	else:
		for i in 12:
			raw.append(COIL_FROM.lerp(start, float(i) / 12.0))
	for i in 80:
		var u := float(i) / 79.0
		var a := deg_to_rad(-120.0 - 560.0 * u)
		var r := lerpf(COIL_R.x, COIL_R.y, u)
		raw.append(VICTIM + Vector3(cos(a) * r, lerpf(COIL_Y.x, COIL_Y.y, smoothstep(0.0, 1.0, u)), sin(a) * r))
	for _k in 6:                                                    # wygładź wejście w zwój
		for i in range(1, raw.size() - 1):
			raw[i] = raw[i - 1] * 0.25 + raw[i] * 0.5 + raw[i + 1] * 0.25
	_curve.append(raw[0])
	var left := TAIL_DS
	for i in range(1, raw.size()):
		var a := raw[i - 1]
		var b := raw[i]
		while a.distance_to(b) >= left:
			a = a.move_toward(b, left)
			_curve.append(a)
			left = TAIL_DS
		left -= a.distance_to(b)

## Nadmiar ogona czeka zwinięty u wyjścia z dna: głębiej wystawałby spod chodnika na pierwszym planie, bo warstwa graczy rysuje się na nim.
func _on_curve(s: float) -> Vector3:
	var f := s / TAIL_DS
	if f <= 0.0:
		return _curve[0] + (_curve[0] - _curve[1]).normalized() * minf(-s, COIL_REST)
	var i := mini(int(f), _curve.size() - 2)
	return _curve[i].lerp(_curve[i + 1], f - float(i))

func _key(a: String, fr: float, loop: bool, out: PackedFloat32Array) -> void:
	var list: Array = _poses.get(a, _poses["idle"])
	var n := list.size()
	var i := int(floor(fr))
	var k := fr - float(i)
	var p: PackedFloat32Array = list[posmod(i, n) if loop else clampi(i, 0, n - 1)]
	var q: PackedFloat32Array = list[posmod(i + 1, n) if loop else clampi(i + 1, 0, n - 1)]
	for j in out.size():
		out[j] = lerpf(p[j], q[j], k)

func pose(delta: float, anim: String, fr: float, loop: bool, hit: float) -> void:
	_t += delta
	if anim == "death" and (_anim == "death_back" or (_anim != "death" and _ahead() < FALL_ROOM)):
		anim = "death_back"
	var goal := PackedFloat32Array()
	goal.resize(KEYS.size())
	_key(anim, fr if (_poses.get(anim, []) as Array).size() > 1 else 0.0, loop, goal)
	goal[1] *= _way()
	goal[19] = float(_left)
	if anim != _anim or _flip or (not loop and fr < _fr - 0.5):
		_off_dur = maxf(float(EASE.get(anim, EASE_DEF)), TURN_S if _flip else TURN_S * absf(_now[19] - goal[19]) if _anim != "" else 0.0)      # zaczęty obrót kończy w swoim tempie
		_off_t = 0.0 if _anim != "" else 1e6
		_dip = TURN_DIP if _flip else 0.0
		_flip = false
		for j in goal.size():
			_off[j] = _now[j] - goal[j]
		_anim = anim
	else:
		_off_t += delta
	_fr = fr
	if aim.is_finite():
		_aim = aim if _aim_w < 0.02 else _aim.lerp(aim, 1.0 - exp(-delta * 14.0))
	_aim_w = move_toward(_aim_w, 1.0 if aim.is_finite() else 0.0, delta / AIM_S)
	var w := pow(1.0 - clampf(_off_t / (_off_dur * 2.2), 0.0, 1.0), 3.0)
	for j in goal.size():
		_now[j] = goal[j] + _off[j] * w
	_now[0] -= _dip * 4.0 * w * (1.0 - w)
	_apply(hit, delta)

## Zwrot: model nie jest odbijany lustrem, tylko obraca się wokół pionu przodem do kamery, więc widać drugi bok, a nie ten sam odwrócony.
## Sam czubek nad taflą obraca się od razu: nie ma czego przeginać, a wyrzut poszedłby w złą stronę.
func face(left: bool) -> void:
	if left == _left:
		return
	_left = left
	_aim_w = 0.0
	_fix.fill(0.0)
	if _now[0] >= LOW and _anim != "":
		_flip = true
		return
	for v: PackedFloat32Array in [_now, _last]:
		if v.size() == KEYS.size():
			v[1] = -v[1]
			v[19] = float(left)
	_off[1] = -_off[1]
	_off[19] = 0.0
	if not _last.is_empty():
		_last_tip = _tip3(_last)

func _way() -> float:
	return -1.0 if _left else 1.0

## m basenu przed Pijawką.
func _ahead() -> float:
	return -room.x if _left else room.y

## Kierunek ciała od +X ku kamerze (rad) przy odchyleniu `psi` (°) w zwrocie w prawo: w lewo to samo z drugiej strony, pomiędzy — przez kamerę.
static func _heading(psi: float, side: float) -> float:
	return deg_to_rad(psi + (180.0 - 2.0 * psi) * side)

## Migawka z widoku (`leech.gd` view_info): kogo dosięga pysk i ile basenu jest z lewej i z prawej, w px. Schowana pod wodą czeka w pozie
## tuż pod taflą, więc następne wynurzenie zaczyna się od niej, a nie od pozy sprzed zanurzenia.
func info(d: Dictionary) -> void:
	if bool(d.get("hidden", false)) and _anim != "hidden":
		_anim = "hidden"
		_now = (_poses["dive"][-1] as PackedFloat32Array).duplicate()
		_now[1] *= _way()
		_now[19] = float(_left)
		_aim_w = 0.0
		_last = _now.duplicate()
		_last_tip = _tip3(_last)
		if _tail_mesh != null:
			_tail_mesh.visible = false
	var a: Vector2 = d.get("aim", Vector2.INF)
	aim = a * PX if a.is_finite() else a
	room = (d.get("room", Vector2(-INF, INF)) as Vector2) * PX

func value(key: String) -> float:
	return _now[KEYS.find(key)]

## Sięganie: najmniejsza zmiana długości i kątów, przy której paszcza trafia w cel (tłumione najmniejsze kwadraty). Zaczyna od poprawki z poprzedniej
## klatki, więc przy stojącej ofierze wystarcza jeden krok; kąt przy tafli (`t0`) zmienia najmniej — pochyla się cała dopiero do ofiary na brzegu.
const FIX_UNIT := [0.45, 9.0, 14.0, 20.0, 12.0]   ## m i ° jednej jednostki poprawki: `up`, `t0`–`t3`
const FIX_LIM := 5.0
const TIP_N := 10                             ## odcinków osi od tafli do paszczy

func _solve(v: PackedFloat32Array, goal: Vector2) -> void:
	var u0 := deg_to_rad(FIX_UNIT[1])
	var u1 := deg_to_rad(FIX_UNIT[2])
	var u2 := deg_to_rad(FIX_UNIT[3])
	var u3 := deg_to_rad(FIX_UNIT[4])
	for _it in 6:
		var up := clampf(v[0] + _fix[0] * FIX_UNIT[0], UP_LIM.x, UP_LIM.y)
		var a0 := deg_to_rad(v[3]) + _fix[1] * u0
		var a1 := deg_to_rad(v[4]) + _fix[2] * u1
		var a2 := deg_to_rad(v[5]) + _fix[3] * u2
		var a3 := deg_to_rad(v[6]) + _fix[4] * u3
		var seg := up / float(TIP_N) * v[12]
		var p := Vector2(v[1] * _way(), 0.0)
		var j0 := Vector2.ZERO
		var j1 := Vector2.ZERO
		var j2 := Vector2.ZERO
		var j3 := Vector2.ZERO
		var low := 0.0
		for i in TIP_N:
			var u := 1.0 - up * (1.0 - (float(i) + 0.5) / float(TIP_N)) / HEAD_LEN
			var w0 := 1.0                                           # udziały kątów w tym miejscu osi (ten sam splajn co `_theta_at`)
			var w1 := 0.0
			var w2 := 0.0
			var w3 := 0.0
			if u > 0.0:
				var f := u * 3.0
				var k := mini(int(f), 2)
				f -= float(k)
				var c0 := 0.5 * f * (f * (2.0 - f) - 1.0)
				var c1 := 0.5 * (f * f * (3.0 * f - 5.0) + 2.0)
				var c2 := 0.5 * f * (f * (4.0 - 3.0 * f) + 1.0)
				var c3 := 0.5 * f * f * (f - 1.0)
				if k == 0:
					w0 = c0 + c1
					w1 = c2
					w2 = c3
				elif k == 1:
					w0 = c0
					w1 = c1
					w2 = c2
					w3 = c3
				else:
					w0 = 0.0
					w1 = c0
					w2 = c1
					w3 = c2 + c3
			var th := a0 * w0 + a1 * w1 + a2 * w2 + a3 * w3
			if i == 0:
				low = th
			var s := sin(th) * seg
			var c := cos(th) * seg
			p.x += s
			p.y += c
			j0 += Vector2(c, -s) * w0
			j1 += Vector2(c, -s) * w1
			j2 += Vector2(c, -s) * w2
			j3 += Vector2(c, -s) * w3
		var err := goal - p
		if err.length() < 0.02:
			break
		var jac: Array[Vector2] = [Vector2(sin(low), cos(low)) * v[12] * FIX_UNIT[0], j0 * u0, j1 * u1, j2 * u2, j3 * u3]
		var a := 0.02
		var b := 0.0
		var d := 0.02
		for j in jac:
			a += j.x * j.x
			b += j.x * j.y
			d += j.y * j.y
		var l := Vector2(d * err.x - b * err.y, a * err.y - b * err.x) / (a * d - b * b)
		for i in 5:
			_fix[i] = clampf(_fix[i] + jac[i].dot(l), -FIX_LIM, FIX_LIM)

## Miejsce paszczy dla całej pozy, z szyją skręconą do kamery (układ modelu; pod taflą ciało schodzi pionowo). Przy okazji `_top`: najwyższy
## punkt grzbietu, czyli osi z promieniem ciała.
func _tip3(v: PackedFloat32Array) -> Vector3:
	var up := maxf(v[0], 0.0)
	var p := Vector3(v[1], minf(v[0], 0.0) - v[18], v[2])
	var ds := up / float(TIP_N)
	var t := [v[3], v[4], v[5], v[6]]
	var total := _s[_s.size() - 1]
	_top = -INF
	for i in TIP_N:
		var left := up - ds * (float(i) + 0.5)
		var u := 1.0 - left / HEAD_LEN
		var a := deg_to_rad(_theta_at(t, u))
		var psi := _heading(v[7] + v[8] * smoothstep(0.30, 1.0, u), v[19])
		p += Vector3(sin(a) * cos(psi), cos(a), sin(a) * sin(psi)) * ds * v[12]
		_top = maxf(_top, p.y + absf(sin(a)) * BODY_R[clampi(int((total - left) / total * 12.0), 0, 12)])
	return p

## Hamulec: paszcza nie przesuwa się szybciej niż `MOUTH_V`. Skraca krok całej pozy, więc ciało zostaje spójne.
func _brake(v: PackedFloat32Array, delta: float) -> void:
	var to := _tip3(v)
	if _last.size() == v.size() and not (_anim in ["strike", "spit"] and _fr < BURST_FR):
		for _it in 3:                                              # droga paszczy nie jest prosta względem kątów: skracaj, aż krok się zmieści
			var d := to.distance_to(_last_tip)
			if d <= MOUTH_V * delta:
				break
			var k := MOUTH_V * delta / d
			for j in v.size():
				if j != 15:                                       # ogon ma własny czas
					v[j] = lerpf(_last[j], v[j], k)
			to = _tip3(v)
	_last = v.duplicate()
	_last_tip = to

## Podstawa ciała stoi w basenie, a nie w betonie brzegu.
func _in_pool(bx: float) -> float:
	return clampf(bx, room.x + BASE_IN, room.y - BASE_IN) if room.y - room.x > 2.0 * BASE_IN else bx

func _apply(hit: float, delta: float) -> void:
	var v := _now.duplicate()
	v[1] = _in_pool(v[1])
	v[17] *= smoothstep(0.0, 1.0, _aim_w)
	if v[17] > 0.01:
		_solve(v, _aim + (HOLD_AT if _anim == "grab" else BITE_AT))
		v[0] = clampf(v[0] + _fix[0] * FIX_UNIT[0] * v[17], -2.0, UP_LIM.y)
		for i in 4:
			v[3 + i] += _fix[1 + i] * FIX_UNIT[1 + i] * v[17]
	else:
		_fix.fill(0.0)
	if hit > 0.0:                                                  # szarpnięcie też idzie przez hamulec i pod wysoką kładką
		v[0] -= HIT_DROP * hit
		v[4] += HIT_BEND.x * hit
		v[5] += HIT_BEND.y * hit
		v[6] += HIT_BEND.z * hit
	var mid_turn := 4.0 * v[19] * (1.0 - v[19])
	for i in [4, 5, 6]:                                            # odchylona w tył weszłaby w połowie obrotu w ścianę (zabita przegina tak cały grzbiet)
		v[i] *= maxf(1.0 - 1.5 * mid_turn, 0.0) if v[i] < 0.0 else 1.0 - mid_turn * (1.0 if i == 4 else TURN_TUCK)
	v[2] += TURN_FRONT * mid_turn
	if v[0] > LOW:
		_tip3(v)
		v[18] += maxf(_top - CREST, 0.0)
	_brake(v, delta)
	v[1] = _in_pool(v[1])
	var up := v[0]
	var t := [v[3], v[4], v[5], v[6]]
	var total := _s[_s.size() - 1]
	var water := total - maxf(up, 0.0)                            # m osi od tyłu do tafli; schowana całkiem schodzi pionowo w dół
	var n := _spine.size()
	var glob: Array[Transform3D] = []
	glob.resize(n)
	var at := Vector3.ZERO
	var cross_at := Vector3.ZERO
	var crossed := false
	var last := Basis.IDENTITY
	for i in n:
		var mid := 0.5 * (_s[i] + _s[i + 1])
		var u := 1.0 - (total - mid) / HEAD_LEN
		var th := _theta_at(t, u) * (1.0 - smoothstep(0.0, UNDER, water - mid))
		var wav := TAU * WAVE.x * u - _t * WAVE.y
		var side := v[11] * sin(wav * 0.6 + 1.0) * smoothstep(-0.1, 1.0, u) + v[16] * sin(_t * 43.0 + u * 7.0) * clampf(u, 0.0, 1.0)
		var psi := _heading(v[7] + v[8] * smoothstep(0.30, 1.0, u), v[19])
		last = Basis(Vector3.RIGHT, deg_to_rad(side)) * Basis(Vector3.UP, -psi) * Basis(Vector3.BACK, deg_to_rad(_theta[i] - th + v[11] * 0.7 * sin(wav * 0.6)))
		var g := exp(-pow((u - v[14]) / 0.16, 2.0)) * v[13]
		var fat := 1.0 + v[10] * sin(wav) * clampf(1.2 - u, 0.0, 1.0) + g
		glob[i] = Transform3D(last * _rest[_spine[i]].basis * Basis.from_scale(Vector3.ONE * fat), at)
		var seg := last * _dir[i] * v[12]
		if not crossed and (_s[i + 1] >= water or i == n - 1):
			crossed = true
			cross_at = at + seg * ((water - _s[i]) / maxf(_s[i + 1] - _s[i], 0.01))
		at += seg
	var shift := Vector3(v[1], minf(up, 0.0) - v[18], v[2]) - cross_at
	mouth = at + shift
	# tonące leży: kręgi i piana idą od podstawy pod środek leżącego ciała
	foot = Vector3(lerpf(v[1], 0.5 * (v[1] + mouth.x), smoothstep(0.0, 0.8, v[18]) * float(_anim.begins_with("death"))), 0.0, v[2])
	var prev := _sk.get_bone_global_pose(_sk.get_bone_parent(_spine[0])) if _sk.get_bone_parent(_spine[0]) >= 0 else Transform3D.IDENTITY
	for i in n:
		glob[i].origin += shift
		_sk.set_bone_pose(_spine[i], prev.affine_inverse() * glob[i])
		prev = glob[i]
	var open := v[9] + 0.55 * hit
	var head_rest := _rest[_spine[n - 1]].affine_inverse()
	for j in _jaws.size():
		var a := (JAW_OPEN if open > 0.0 else JAW_SHUT) * open * (1.0 + 0.12 * sin(_t * 5.3 + float(j) * 2.1)) + 2.0 * sin(_t * 3.1 + float(j) * 1.7)
		var rest := head_rest * _rest[_jaws[j]]
		_sk.set_bone_pose(_jaws[j], Transform3D(rest.basis * Basis(_jaw_axis[j], deg_to_rad(a)), rest.origin))
	_apply_tail(v[15])

func _theta_at(t: Array, u: float) -> float:
	if u <= 0.0:
		return t[0]
	var f := minf(u, 1.0) * 3.0
	var i := mini(int(f), 2)
	return cubic_interpolate(t[i], t[i + 1], t[maxi(i - 1, 0)], t[mini(i + 2, 3)], f - float(i))

func _apply_tail(w: float) -> void:
	if _tail_mesh == null:
		return
	var on := w > 0.02
	if _tail_mesh.visible != on:
		_tail_mesh.visible = on
		_tail_mesh.layers = LAYER_ACTORS      # przy każdym pokazaniu: view3d.gd `_set_layer` po budowie modelu przenosi wszystkie siatki do warstwy świata
	if not on:
		_coil_at = INF
		return
	# zwój trzyma się ofiary: puszczony zostaje przy niej w świecie, gdy Pijawka już się cofa; brzeg liczy się od miejsca chwytu
	var held := _anim in ["grab", "strike"]
	var ox := aim.x - VICTIM.x if held and aim.is_finite() else 0.0
	if held or not is_finite(_coil_at):
		_coil_way = _way()
		_coil_at = (_sk.global_transform * Vector3((VICTIM.x + ox) * _coil_way, 0.0, 0.0)).x
	else:
		ox = (_sk.global_transform.affine_inverse() * Vector3(_coil_at, 0.0, 0.0)).x * _coil_way - VICTIM.x
	var edge := _ahead() - ox if _ahead() < VICTIM.x + ox + 0.5 else INF
	if held and edge != _curve_edge and (not is_finite(edge) or not is_finite(_curve_edge) or absf(edge - _curve_edge) > 0.02):
		_build_curve(edge)
	var n := _tail.size()
	var full := float(n) * _tail_ds
	var slide := (1.0 - w) * full + full - float(_curve.size() - 1) * TAIL_DS      # koniec ogona zawsze zamyka zwój; nadmiar zostaje pod wodą
	var prev := _sk.get_bone_global_pose(_sk.get_bone_parent(_tail[0])) if _sk.get_bone_parent(_tail[0]) >= 0 else Transform3D.IDENTITY
	var pull := 1.0 + 0.10 * (1.0 - w) + 0.025 * sin(_t * 6.0)     # zwoje ściskają w rytmie ssania
	var b := _squeeze(_on_curve(-slide), pull, ox)
	for i in n:
		var a := b
		b = _squeeze(_on_curve(float(i + 1) * _tail_ds - slide), pull, ox)
		var y := (b - a).normalized() if b.distance_squared_to(a) > 1e-6 else ((_curve[1] - _curve[0]) * Vector3(_coil_way, 1.0, 1.0)).normalized()
		var out := a - (VICTIM + Vector3(ox, 0.0, 0.0)) * Vector3(_coil_way, 1.0, 1.0)
		out.y = 0.0
		out = (out - y * out.dot(y)).normalized() if out.length() > 0.01 else Vector3.UP
		var frame := Basis(y.cross(out), y, out)
		var r := _rest[_tail[i]].basis.orthonormalized()
		var rest_y := r.y
		var rest_frame := Basis(rest_y.cross(Vector3.UP), rest_y, Vector3.UP)
		var g := Transform3D(frame * rest_frame.inverse() * r, a)
		_sk.set_bone_pose(_tail[i], prev.affine_inverse() * g)
		prev = g

## Zwój ściśnięty wokół osi ofiary i przesunięty o `ox` (ofiara została, Pijawka już nie), w układzie modelu: z lewej jest odbiciem tego z prawej.
func _squeeze(p: Vector3, k: float, ox: float) -> Vector3:
	var q := Vector3(VICTIM.x + ox + (p.x - VICTIM.x) * k, p.y, VICTIM.z + (p.z - VICTIM.z) * k) if p.y > 0.0 else p + Vector3(ox, 0.0, 0.0)
	return q * Vector3(_coil_way, 1.0, 1.0)
