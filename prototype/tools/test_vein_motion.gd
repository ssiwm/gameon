extends SceneTree
## Ruch Żyły na własnym szkielecie (`vein_motion.gd`, model z `rig_vein.py`; raport Zyla-AAA.md, Etap 2–3):
##
##   godot --headless --path prototype -s tools/test_vein_motion.gd [-- --verbose]
##
## Odgrywa zegary walki z `boss.gd: view_info` (zapowiedź z obrotem i bez, trzy trudności, cios, okno paszczy, oślepienie, zanurzenie,
## wynurzenie, śmierć). Sprawdza: fazy idą po kolei i zamach kończy się w chwili ciosu, przerwany atak nie uderza, cios sięga strefy
## obrażeń po właściwej stronie przy 30 / 60 / 144 kl./s, trzy zapowiedzi różnią się od siebie, poza nie skacze (także przy zmianie fazy
## i dołączeniu w trakcie), nic się nie kumuluje. Skóra liczona na procesorze: nic nie wchodzi w tylną ścianę hali ani w pomost nad
## gardzielą, ogon i ręce omijają deski pomostu obok gardzieli, macki nie toną w posadzce, siatka się nie rozrywa, przy zanurzaniu macki zwijają się do ciała, a zwłoki leżą na podłodze
## i znikają w całości. Zanurzając się i wypływając (także martwa) nie ma macek przed czołem gruntu. Wynik: PASS albo FAIL i kod wyjścia.
const Enemy := preload("res://scripts/enemy3d.gd")
const VM := preload("res://scripts/vein_motion.gd")
const DT := 1.0 / 60.0
const PX := 1.8 / 22.0
const ENEMY_Z := 0.30           ## m: płaszczyzna wrogów (view3d.gd)
const WALL_Z := -2.10           ## m: lico tylnej ściany hali (building3d.gd)
const DECK_Y := 61.18 * PX      ## m: spód pomostu r22 nad gardzielami G_W i G_E
const SIDE_DECK := Vector2(29.18, 32.0) ## px nad podłogą: spód i wierzch desek pomostu r24 obok gardzieli G_W (z lewej) i G_E (z prawej)
const SIDE_X := 24.0            ## px od osi gardzieli: tu zaczynają się te deski
const PLANK_Z := 0.648          ## m: pół głębokości pokładu (level3d.gd PLANK_HALF)
const DECK_HELD := 2.5          ## px: tyle najwyżej w deskach, gdy poza stoi
const DECK_FAST := 8.0          ## px: tyle w zamachu, uderzeniu i pierwszych klatkach nowej fazy
const FLOOR_TOL := 0.05         ## m: głębiej macka znika w betonie
const HEAVY_TOL := 0.10         ## m: to samo, gdy uśpiona siedzi na nogach i wstaje, gdy w ciosie przysiada na 0,1 s i gdy zwłoki wgniatają się pod ciężarem
const PASS_FRONT := 1.75        ## m: łeb i szpony przechodzą przez podłogę tak daleko od ściany, jak stoją nad nią; macki i ogon (do 3,3 m) mają być zwinięte
const JUMP := 0.36              ## m na klatkę 60 kl./s: szybciej poza zamachem = skok pozy
const JUMP_SWING := 1.15        ## m na klatkę w zamachu i uderzeniu: koniec bicza macki rusza się najszybciej (ok. 60 m/s)
const JUMP_FLIP := 0.50         ## m na klatkę 60 kl./s, gdy ręce i macki zamieniają się stronami; prawdziwy skok rośnie z liczbą klatek (2 m przy 60, 5 m przy 144)
const CALM := 0.05              ## m na klatkę w spokojnej fazie (falowanie, oddech); więcej = szarpanie
const STRETCH := 0.30           ## m: o tyle najwyżej rośnie krawędź siatki (dłuższe = widoczna błona)
const BONES := 51
const CD := {"EASY": 1.3, "NORMAL": 1.0, "HARD": 0.8}     ## `Difficulty.m("boss_cd")`

var Boss: Dictionary                 ## stałe z boss.gd (skrypt potrzebuje autoloadów, więc wczytany dopiero w `_run`)
var boss_gd: GDScript
var failures := 0
var checks := 0
var verbose := false
var _tris := 0
var _bone := PackedInt32Array()      ## 4 kości na punkt
var _w := PackedFloat32Array()
var _p := PackedVector3Array()
var _bind: Array[Transform3D] = []
var _bind_bone := PackedInt32Array()
var _edges := PackedInt32Array()     ## pary punktów (co któraś krawędź)
var _rest_len := PackedFloat32Array()

func check(label: String, ok: bool) -> void:
	checks += 1
	if not ok:
		failures += 1
		print("FAIL ", label)
	elif verbose:
		print("ok   ", label)

func _initialize() -> void:
	verbose = "--verbose" in OS.get_cmdline_user_args()
	call_deferred("_run")

func _spawn() -> Enemy:
	var e := Enemy.new()
	root.add_child(e)
	e.life_seed = 11
	check("model i szkielet się wczytują", e.setup("vein") and e._vein_rig != null)
	e.position = Vector3(0.0, 0.0, ENEMY_Z)
	return e

func _info(over := {}) -> Dictionary:
	var d := {"state": 1, "phase": 1, "move": 0, "atk": 0, "atk_side": 0.0, "winding": false, "spitting": false, "maw_open": false,
		"stunned": false, "sink": 0.0, "face": 0.0, "hit_seq": 0, "hit_at": Vector2.ZERO, "alive": true, "attack_seq": 0, "attack_action": "",
		"windup_left": 0.0, "windup_dur": 0.0, "windup_turn": 0.0, "strike_t": INF, "strike_side": 0.0, "move_left": 0.0, "move_dur": 0.0,
		"flinch": 0.0, "waiting": false, "deck": 0.0}
	d.merge(over, true)
	return d

func _step(e: Enemy, info: Dictionary, dt := DT) -> void:
	e.motion_context(info)
	e.track_hits(info)
	e.pose(dt, "idle", false, Color.WHITE)

# ---------------------------------------------------------------- zegary walki jak w boss.gd

const NAMES := {1: "lash", 2: "spit", 3: "sweep"}
var WINDUP := {}

func _turn_t(from: float, side: float, cd: float) -> float:
	return absf(side - from) * 0.5 * Boss.TURN_T * cd if side != 0.0 else 0.0

## Stan w `t` s od początku zapowiedzi ataku `atk` na stronę `side`, gdy patrzyła w `from`.
func _attack_info(atk: int, side: float, from: float, cd: float, t: float) -> Dictionary:
	var turn := _turn_t(from, side, cd)
	var dur: float = WINDUP[atk] * cd + turn
	var face := move_toward(from, side, t * 2.0 / (Boss.TURN_T * cd)) if side != 0.0 else from
	if t < dur:
		return _info({"atk": atk, "atk_side": side, "winding": atk == 1, "spitting": atk == 2, "face": face, "windup_left": dur - t,
			"windup_dur": dur, "windup_turn": turn})
	return _info({"face": face, "strike_t": t - dur, "strike_side": side, "attack_action": NAMES[atk], "attack_seq": 1,
		"maw_open": t - dur < Boss.MAW_WINDOW})

func _attack_len(atk: int, side: float, from: float, cd: float) -> float:
	return WINDUP[atk] * cd + _turn_t(from, side, cd)

## Przebudzenie w hali: od razu ryk z otwartą paszczą (`boss.gd: awaken`), potem walka.
func _wake_info(t: float) -> Dictionary:
	if t < Boss.ROAR_T:
		return _info({"move": 1, "move_left": Boss.ROAR_T - t, "move_dur": Boss.ROAR_T, "maw_open": true})
	return _info()

## Stan w `t` s od końca serii: zanurzenie, przejście, zapowiedź wynurzenia, ryk, walka. `sink` wygładzone jak `_sink_vis`.
func _dive_info(t: float, face: float, cd := 1.0) -> Dictionary:
	var em: float = Boss.EMERGE_T * cd
	var travel := 0.4                               # w grze 1,5–2,5 s; pod podłogą i tak nic nie widać
	var marks := [Boss.SINK_T, Boss.SINK_T + travel, Boss.SINK_T + travel + em, Boss.SINK_T + travel + em + Boss.ROAR_T]
	if t < marks[0]:
		return _info({"move": 2, "move_left": marks[0] - t, "move_dur": Boss.SINK_T, "sink": t / Boss.SINK_T, "face": face})
	if t < marks[1]:
		return _info({"move": 3, "move_left": marks[1] - t, "move_dur": travel, "sink": 1.0})
	if t < marks[2]:
		return _info({"move": 4, "move_left": marks[2] - t, "move_dur": em, "sink": 0.65 + 0.35 * (marks[2] - t) / em})
	var up := maxf(0.0, 0.65 - (t - marks[2]) * Boss.SINK_VIS_RATE)
	if t < marks[3]:
		return _info({"move": 1, "move_left": marks[3] - t, "move_dur": Boss.ROAR_T, "maw_open": true, "sink": up})
	return _info()

func _load_skin(e: Enemy) -> void:
	var mi: MeshInstance3D = null
	for n in e._sk.find_children("*", "MeshInstance3D", true, false):
		if (n as MeshInstance3D).skin != null:
			mi = n
	var skin := mi.skin
	for b in skin.get_bind_count():
		var nm := skin.get_bind_name(b)
		_bind_bone.append(e._sk.find_bone(nm) if nm != &"" else skin.get_bind_bone(b))
		_bind.append(skin.get_bind_pose(b))
	var a := mi.mesh.surface_get_arrays(0)
	var pos: PackedVector3Array = a[Mesh.ARRAY_VERTEX]
	var bones: PackedInt32Array = a[Mesh.ARRAY_BONES]
	var weights: PackedFloat32Array = a[Mesh.ARRAY_WEIGHTS]
	var idx: PackedInt32Array = a[Mesh.ARRAY_INDEX]
	var per := bones.size() / pos.size()
	_tris = idx.size() / 3
	var used := {}
	for t in _tris:                                  # cała skóra: co dziewiąty trójkąt przepuścił mackę 1 cm w ścianie i 13 cm w posadzce
		var tri := PackedInt32Array()
		for k in 3:
			var v := idx[t * 3 + k]
			if not used.has(v):
				used[v] = _p.size()
				_p.append(pos[v])
				for j in 4:
					_bone.append(bones[v * per + j])
					_w.append(weights[v * per + j])
			tri.append(used[v])
		for k in 3:
			_edges.append(tri[k])
			_edges.append(tri[(k + 1) % 3])

## `every` > 1: co któryś punkt, gdy wystarczy zasięg.
func _skin(e: Enemy, every := 1) -> PackedVector3Array:
	var m: Array[Transform3D] = []
	var to := e._sk.global_transform
	for b in _bind.size():
		m.append(to * e._sk.get_bone_global_pose(_bind_bone[b]) * _bind[b])
	var out := PackedVector3Array()
	out.resize((_p.size() + every - 1) / every)
	for i in range(0, _p.size(), every):
		var q := Vector3.ZERO
		for j in range(i * 4, i * 4 + 4):
			if _w[j] > 0.0:
				q += (m[_bone[j]] * _p[i]) * _w[j]
		out[i / every] = q
	return out

## Kość, która najmocniej trzyma punkt skóry `i` (do komunikatów).
func _bone_name(e: Enemy, i: int) -> String:
	var best := i * 4
	for j in range(i * 4, i * 4 + 4):
		if _w[j] > _w[best]:
			best = j
	return e._sk.get_bone_name(_bind_bone[_bone[best]])

## Ułożenie wszystkich kości na świecie: tania miara ruchu między klatkami (skóra co klatkę byłaby za droga).
func _joints(e: Enemy) -> PackedVector3Array:
	var out := PackedVector3Array()
	var to := e._sk.global_transform
	for b in e._sk.get_bone_count():
		var g := to * e._sk.get_bone_global_pose(b)
		out.append(g.origin)
		out.append(g * Vector3(0.0, 0.12, 0.0))      # koniec dźwigni 0,5 m w grze: łapie też sam obrót kości
	return out

var _far_i := 0                      ## numer punktu z `_joints`, który w ostatnim `_far` ruszył się najbardziej

func _far(a: PackedVector3Array, b: PackedVector3Array) -> float:
	var worst := 0.0
	for i in a.size():
		var d := a[i].distance_to(b[i])
		if d > worst:
			worst = d
			_far_i = i
	return worst if is_finite(worst) and b[0].is_finite() else INF      # NaN w pozie to też skok

func _run() -> void:
	boss_gd = load("res://scripts/boss.gd")
	Boss = boss_gd.get_script_constant_map()
	WINDUP = {1: Boss.LASH_WINDUP, 2: Boss.SPIT_WINDUP, 3: Boss.SWEEP_WINDUP}
	_phases()
	var e := _spawn()
	_load_skin(e)
	check("szkielet ma %d kości, w tym ogon (jest %d)" % [BONES, e._sk.get_bone_count()],
		e._sk.get_bone_count() == BONES and e._sk.find_bone("Tail_5") >= 0 and e._sk.find_bone("Tent_K_2") >= 0)
	check("budżet siatki: 32 tys. trójkątów (jest %d)" % _tris, _tris <= 32000 and _tris > 28000)
	_step(e, _info({"state": 0}))
	e._vein_rig.reset()                              # wzorzec długości krawędzi: poza spoczynkowa z modelu
	var rest := _skin(e)
	for i in range(0, _edges.size(), 2):
		_rest_len.append(rest[_edges[i]].distance_to(rest[_edges[i + 1]]))
	_strikes(e)
	_poses(e)
	_decks(e)
	_jumps(e)
	_flips(e)
	_late_view(e)
	_hits(e)
	_under(e)
	_restart(e)
	_death(e)
	_through_floor(e)
	e.free()
	print("%s vein motion (%d sprawdzeń, %d błędów)" % ["PASS" if failures == 0 else "FAIL", checks, failures])
	quit(1 if failures > 0 else 0)

# ---------------------------------------------------------------- fazy (bez modelu)

func _phases() -> void:
	check("numery ataków i ruchu zgodne z boss.gd", VM.LASH == int(Boss.Atk.LASH) and VM.SPIT == int(Boss.Atk.SPIT) and VM.SWEEP == int(Boss.Atk.SWEEP)
		and int(Boss.Move.ROAR) == 1 and int(Boss.Move.SINK) == 2 and int(Boss.Move.TRAVEL) == 3 and int(Boss.Move.EMERGE) == 4)
	var bad := ""
	var swing_end := 1.0
	for cd: float in CD.values():
		for atk: int in WINDUP:
			for from: float in [-1.0, 0.0, 1.0]:
				var seen: Array[int] = []
				var u0 := 0.0
				var dur := _attack_len(atk, 1.0, from, cd)
				var last := [0, 0.0]
				var t := 0.0
				while t < dur + 0.8:
					var pu: Array = VM.phase_of(_attack_info(atk, 1.0, from, cd, t))
					if seen.is_empty() or seen[-1] != int(pu[0]):
						seen.append(int(pu[0]))
						u0 = -0.001
					if float(pu[1]) < u0:
						bad = "postęp cofa się w fazie %d" % int(pu[0])
					u0 = float(pu[1])
					if t < dur:
						last = pu
					t += 0.001
				if int(last[0]) != VM.Ph.SWING:
					bad = "ostatnia faza przed ciosem to %d" % int(last[0])
				swing_end = minf(swing_end, float(last[1]))
				var want: Array[int] = [VM.Ph.COIL, VM.Ph.SWING, VM.Ph.IMPACT, VM.Ph.OPEN]
				if from != 1.0:
					want.push_front(VM.Ph.TURN)
				if seen != want:
					bad = "kolejność %s, a ma być %s (atak %d, trudność ×%.1f, zwrot %.0f)" % [str(seen), str(want), atk, cd, from]
	check("fazy ataku idą po kolei i bez cofania na każdej trudności, z obrotem i bez %s" % bad, bad == "")
	check("zamach kończy się dokładnie w chwili ciosu (postęp %.3f)" % swing_end, swing_end > 0.98)
	var mid := _attack_info(1, 1.0, 1.0, 1.0, 0.5)
	mid["stunned"] = true
	mid["maw_open"] = true
	var stun: int = VM.phase_of(mid)[0]
	var gone: int = VM.phase_of(_info({"maw_open": false}))[0]
	check("przerwany atak nie uderza: oślepienie i ból bez fazy ciosu", stun == VM.Ph.STUN and gone == VM.Ph.IDLE)
	check("dołączający bez zdarzenia ciosu nie widzi uderzenia", VM.phase_of(_info({"attack_seq": 4, "attack_action": "lash", "maw_open": true}))[0] == VM.Ph.OPEN)
	check("sen, czekanie w hali, przejście i śmierć mają swoje fazy", VM.phase_of(_info({"state": 0}))[0] == VM.Ph.DORMANT
		and VM.phase_of(_info({"state": 0, "waiting": true}))[0] == VM.Ph.WAIT and VM.phase_of(_dive_info(0.1, 0.0))[0] == VM.Ph.SINK
		and VM.phase_of(_dive_info(0.9, 0.0))[0] == VM.Ph.UNDER and VM.phase_of(_dive_info(1.8, 0.0))[0] == VM.Ph.EMERGE
		and VM.phase_of(_dive_info(2.5, 0.0))[0] == VM.Ph.ROAR and VM.phase_of(_info({"alive": false}))[0] == VM.Ph.DEAD)

# ---------------------------------------------------------------- cios

## Najdalszy punkt skóry po stronie `side` [px od osi].
func _reach(e: Enemy, side: float) -> float:
	var far := 0.0
	for v in _skin(e, 9):
		far = maxf(far, v.x * side)
	return far / PX

func _strikes(e: Enemy) -> void:
	for hz: float in [30.0, 60.0, 144.0, -60.0]:         # ujemne: przy gardzieli z pomostem po stronie ciosu
		var deck := hz < 0.0
		hz = absf(hz)
		for side: float in [-1.0, 1.0]:
			_step(e, _info({"state": 0}))
			e._vein_rig.reset()
			var dur := _attack_len(1, side, -side, 1.0)
			var before := 0.0
			var at := 0.0
			var best := 0.0
			var best_t := 0.0
			var t := 0.0
			while t < dur + 0.5:
				var info := _attack_info(1, side, -side, 1.0, t)
				info["deck"] = side if deck else 0.0
				_step(e, info, 1.0 / hz)
				if t > dur - 0.35:
					var r := _reach(e, side)
					if t < dur - VM.SWING_T[1] - 0.02:
						before = maxf(before, r)
					if absf(t - dur) <= 0.5 / hz + 0.0001:
						at = maxf(at, r)
					if r > best:
						best = r
						best_t = t - dur
				t += 1.0 / hz
			var nm := "macka %s%s, %.0f kl./s" % ["w lewo" if side < 0.0 else "w prawo", " przy pomoście" if deck else "", hz]
			if verbose:
				print("     %s: przed zamachem %.1f px, w chwili ciosu %.1f, najdalej %.1f px w %+.3f s" % [nm, before, at, best, best_t])
			check("%s: sięga strefy ciosu (%.0f px, strefa %.0f)" % [nm, best, Boss.LASH_RANGE_X], best >= 60.0)
			check("%s: najdalej w chwili ciosu (%+.0f ms)" % [nm, best_t * 1000.0], absf(best_t) <= 1.0 / hz + VM.HOLD_T)
			check("%s: zapowiedź cofa się przed uderzeniem (%.0f px)" % [nm, before], before <= 52.0)
	# trzy ataki różnią się już w połowie zapowiedzi
	var mids: Array[PackedVector3Array] = []
	for atk: int in WINDUP:
		_step(e, _info({"state": 0}))
		e._vein_rig.reset()
		var t := 0.0
		while t < WINDUP[atk] * 0.5:
			_step(e, _attack_info(atk, 1.0, 1.0, 1.0, t))
			t += DT
		mids.append(_joints(e))
	var least := minf(_far(mids[0], mids[1]), minf(_far(mids[0], mids[2]), _far(mids[1], mids[2])))
	check("zapowiedzi macki, plucia i fali różnią się w połowie okna (najmniej o %.2f m)" % least, least > 0.6)

# ---------------------------------------------------------------- geometria skóry

func _poses(e: Enemy) -> void:
	var runs: Array = [["sen", 0.0, 3.0, 14, func(_t: float, _f: float) -> Dictionary: return _info({"state": 0})]]
	for f: float in [-1.0, 0.0, 1.0]:
		runs.append(["spokój", f, 3.0, 8, func(_t: float, face: float) -> Dictionary: return _info({"face": face})])
		runs.append(["oślepiona", f, 3.0, 12, func(_t: float, face: float) -> Dictionary: return _info({"face": face, "stunned": true, "maw_open": true})])
		runs.append(["zanurzenie", f, Boss.SINK_T * 0.6, 8, func(t: float, face: float) -> Dictionary: return _dive_info(t, face)])
		for atk: int in WINDUP:
			for side: float in ([f] if f != 0.0 else [0.0]):
				runs.append(["atak %s" % NAMES[atk], f, WINDUP[atk] + 1.0, 26, func(t: float, face: float) -> Dictionary: return _attack_info(atk, side, face, 1.0, t)])
	runs.append(["przebudzenie w hali", 0.0, 1.6, 48, func(t: float, _f: float) -> Dictionary: return _wake_info(t)])
	runs.append(["wynurzenie i ryk", 0.0, 1.4, 20, func(t: float, _f: float) -> Dictionary: return _dive_info(2.1 + t, 0.0)])
	for r: Array in runs:
		var face: float = r[1]
		var make: Callable = r[4]
		var name := "%s zwrot %.0f" % [r[0], face]
		var warm: Dictionary = _info({"face": face})
		if r[0] == "sen" or r[0] == "przebudzenie w hali":
			warm = _info({"state": 0, "waiting": r[0] != "sen"})
		for i in 60:
			_step(e, warm)
		var frames := int(float(r[2]) / DT)
		var every := maxi(1, frames / int(r[3]))
		var back := INF
		var back_at := ""
		var low := INF
		var low_at := ""
		var top := -INF
		var top_at := ""
		var grow := 0.0
		var grow_at := ""
		for i in frames:
			var info: Dictionary = make.call(float(i) * DT, face)
			_step(e, info)
			if i % every != 0:
				continue
			var drop: float = boss_gd.view_depth(float(info["sink"])) * PX       # view3d.gd: cały model schodzi z węzłem `Body`
			var q := _skin(e)
			for k in q.size():
				var v := q[k] - Vector3(0.0, drop, 0.0)
				if v.z < back and (drop == 0.0 or v.y > 0.0):      # pod podłogą nie ma ściany, w którą dałoby się wejść
					back = v.z
					back_at = "%s %.2f s" % [_bone_name(e, k), float(i) * DT]
				if v.y > top:
					top = v.y
					top_at = "%s %.2f s" % [_bone_name(e, k), float(i) * DT]
				if drop == 0.0 and v.y < low:
					low = v.y
					low_at = "%s %s po %.2f s" % [_bone_name(e, k), str(v.snappedf(0.01)), float(i) * DT]
			for k in range(0, _edges.size(), 2):
				var d := q[_edges[k]].distance_to(q[_edges[k + 1]]) - _rest_len[k / 2]
				if d > grow:
					grow = d
					grow_at = "%s–%s %.2f s" % [_bone_name(e, _edges[k]), _bone_name(e, _edges[k + 1]), float(i) * DT]
		if verbose:
			print("     %s: tył %.3f m (%s), dół %.3f (%s), góra %.3f (%s), rozciągnięcie %.3f (%s)" % [name, back, back_at, low, low_at, top, top_at, grow, grow_at])
		check("%s: przed ścianą hali (tył %.3f m, ściana %.2f)" % [name, back, WALL_Z], back >= WALL_Z)
		if low < INF:
			check("%s: macki nie toną w posadzce (%.3f m)" % [name, low], low >= (-HEAVY_TOL if r[0] == "sen" or r[0] == "przebudzenie w hali" or String(r[0]).begins_with("atak") else -FLOOR_TOL))
		check("%s: pod pomostem (%.2f z %.2f m)" % [name, top, DECK_Y], top <= DECK_Y)
		check("%s: siatka cała (najdłuższe rozciągnięcie %.2f m, %s)" % [name, grow, grow_at], grow <= STRETCH)
	# zanurzenie: po 0,35 s macki są zwinięte przy ciele, bo przed krawędzią gruntu (z = 1,1 m) wisiałyby w powietrzu
	for face: float in [-1.0, 0.0, 1.0]:
		var t := 0.0
		for i in 30:
			_step(e, _info({"face": face}))
		var wide := 0.0
		for v in _skin(e):
			wide = maxf(wide, v.z)
		while t < 0.36:
			_step(e, _dive_info(t, face))
			t += DT
		var front := 0.0
		for v in _skin(e):
			front = maxf(front, v.z)
		check("zanurzenie zwrot %.0f: macki zwinięte do ciała (przód %.2f m, przedtem %.2f)" % [face, front, wide], front < wide - 0.5)

## Boczne gardziele: obok, dwa kafle nad podłogą, wisi pomost, na którym stoją gracze (G_W z lewej, G_E z prawej).
func _decks(e: Enemy) -> void:
	for deck: float in [-1.0, 1.0]:
		_deck_death(e, deck)
		var worst := {false: 0.0, true: 0.0}
		var where := {false: "", true: ""}
		var runs: Array = [["wynurzenie, ryk i spokój", 0.0, 2.6, func(t: float, _f: float) -> Dictionary: return _dive_info(1.9 + t, 0.0)]]
		for f: float in [-1.0, 0.0, 1.0]:
			runs.append(["oślepiona", f, 1.2, func(_t: float, face: float) -> Dictionary: return _info({"face": face, "stunned": true, "maw_open": true})])
			runs.append(["zanurzenie", f, Boss.SINK_T, func(t: float, face: float) -> Dictionary: return _dive_info(t, face)])
			for atk: int in WINDUP:
				var from := f if f != 0.0 else -1.0
				runs.append(["atak %s" % NAMES[atk], f, _attack_len(atk, f, from, 1.0) + 1.0, func(t: float, face: float) -> Dictionary: return _attack_info(atk, face, from, 1.0, t)])
		for r: Array in runs:
			var make: Callable = r[3]
			for i in 40:
				_step(e, _info({"face": r[1], "deck": deck}))
			var seen := {}
			var last := -1
			var ph_t := 0.0
			for i in int(float(r[2]) / DT):
				var info: Dictionary = make.call(float(i) * DT, r[1])
				info["deck"] = deck
				_step(e, info)
				var ph: int = e._vein_rig.phase()
				ph_t = 0.0 if ph != last else ph_t + DT
				last = ph
				var fast := ph == VM.Ph.SWING or ph == VM.Ph.IMPACT or ph == VM.Ph.SINK or ph_t < 0.3
				if i % (3 if fast else 9) != 0:
					continue
				var drop: float = boss_gd.view_depth(float(info["sink"])) * PX
				var q := _skin(e)
				for k in q.size():
					var d := _in_deck(q[k], drop, deck)
					if d <= 0.0:
						continue
					var at := "%s zwrot %.0f, faza %d, %s" % [r[0], r[1], ph, _bone_name(e, k)]
					if d > float(seen.get(at, [0.0])[0]):
						seen[at] = [d, float(i) * DT]
					if d > float(worst[fast]):
						worst[fast] = d
						where[fast] = "%s, %.2f s" % [at, float(i) * DT]
			if verbose:
				for at: String in seen:
					print("     pomost %+.0f: %s: %.1f px (%.2f s)" % [deck, at, seen[at][0], seen[at][1]])
		var nm := "pomost %s" % ("z lewej (G_W)" if deck < 0.0 else "z prawej (G_E)")
		check("%s: gdy poza stoi, nic nie tkwi w deskach (%.1f px: %s)" % [nm, worst[false], where[false]], float(worst[false]) <= DECK_HELD)
		check("%s: w ruchu najwyżej muska deski (%.1f px: %s)" % [nm, worst[true], where[true]], float(worst[true]) <= DECK_FAST)

## O ile px punkt skóry `v` tkwi w deskach obok gardzieli; `drop` [m]: zanurzenie aktora.
func _in_deck(v: Vector3, drop: float, deck: float) -> float:
	var y := (v.y - drop) / PX
	if y <= SIDE_DECK.x or y >= SIDE_DECK.y or absf(v.z) >= PLANK_Z:
		return 0.0
	return maxf(0.0, v.x * deck / PX - SIDE_X)

## Konająca zrywa się i rozrzuca ręce: przy pomoście też mają zostać przed deskami.
func _deck_death(e: Enemy, deck: float) -> void:
	var worst := 0.0
	var where := ""
	for start: Array in [["spokój w lewo", _info({"face": -1.0})], ["spokój", _info()], ["spokój w prawo", _info({"face": 1.0})],
			["zapowiedź macki ku pomostowi", _attack_info(1, deck, deck, 1.0, 0.5)], ["macka w zamachu", _attack_info(1, deck, deck, 1.0, 0.7)],
			["fala", _attack_info(3, deck, deck, 1.0, 0.85)], ["oślepiona", _info({"stunned": true, "maw_open": true})],
			["zanurzenie 0,45", _dive_info(Boss.SINK_T * 0.45, deck)], ["zanurzenie 0,7", _dive_info(Boss.SINK_T * 0.7, 0.0)], ["zanurzenie 0,9", _dive_info(Boss.SINK_T * 0.9, deck)]]:
		var info: Dictionary = (start[1] as Dictionary).duplicate()
		info["deck"] = deck
		for i in 40:
			_step(e, info)
		info["alive"] = false
		var here := 0.0
		e.corpse_hold = Enemy.CORPSE_HOLD
		e.die(1.0)
		for i in int(1.3 / DT):
			info["sink"] = maxf(0.0, float(info["sink"]) - DT * Boss.CORPSE_VIS_RATE)
			_step(e, info)
			if i % 3 != 0:
				continue
			var drop: float = boss_gd.view_depth(float(info["sink"])) * PX
			var q := _skin(e)
			for k in q.size():
				var d := _in_deck(q[k], drop, deck)
				here = maxf(here, d)
				if d > worst:
					worst = d
					where = "%s, %s po %.2f s" % [start[0], _bone_name(e, k), float(i + 1) * DT]
		if verbose:
			print("     konając przy pomoście %+.0f (%s): %.1f px" % [deck, start[0], here])
		e.revive()
		_step(e, _info())
	check("pomost %s: konając nie wbija rąk w deski (%.1f px: %s)" % ["z lewej (G_W)" if deck < 0.0 else "z prawej (G_E)", worst, where], worst <= DECK_FAST)

# ---------------------------------------------------------------- ciągłość

## Kolejność z prawdziwej walki: [stan w `t` s, ile trwa, czy to zamach]
func _fight() -> Array:
	return [
		[func(_t: float) -> Dictionary: return _info({"state": 0, "waiting": true}), 0.6],
		[func(t: float) -> Dictionary: return _wake_info(t), 2.1],
		[func(t: float) -> Dictionary: return _attack_info(1, 1.0, 0.0, 1.0, t), _attack_len(1, 1.0, 0.0, 1.0) + 1.2],
		[func(_t: float) -> Dictionary: return _info({"face": 1.0}), 0.4],
		[func(t: float) -> Dictionary: return _attack_info(2, -1.0, 1.0, 1.0, t), _attack_len(2, -1.0, 1.0, 1.0) + 1.2],
		[func(t: float) -> Dictionary: return _attack_info(3, -1.0, -1.0, 1.0, t), _attack_len(3, -1.0, -1.0, 1.0) + 0.7],
		[func(t: float) -> Dictionary: return _dive_info(t, -1.0), 3.6],
		[func(t: float) -> Dictionary: return _attack_info(1, -1.0, 0.0, 1.0, t), 0.6],
		[func(_t: float) -> Dictionary: return _info({"face": -1.0, "stunned": true, "maw_open": true}), 1.2],
		[func(_t: float) -> Dictionary: return _info({"face": -1.0}), 0.5],
	]

func _jumps(e: Enemy) -> void:
	for hz: float in [30.0, 60.0, 144.0]:
		e._vein_rig.reset()
		var worst := {false: 0.0, true: 0.0}
		var where := {false: "", true: ""}
		var calm := 0.0
		var prev := PackedVector3Array()
		var prev_ph := -1
		var ph_t := 0.0
		for part: Array in _fight():
			var make: Callable = part[0]
			for f in int(float(part[1]) * hz):
				var info: Dictionary = make.call(float(f) / hz)
				var face := float(info["face"])
				info["face"] = 0.0                          # obrót całej bryły sprawdza osobny warunek niżej
				_step(e, info, 1.0 / hz)
				var ph: int = e._vein_rig.phase()
				ph_t = 0.0 if ph != prev_ph else ph_t + 1.0 / hz
				prev_ph = ph
				var j := _joints(e)
				if not prev.is_empty():
					var d := _far(prev, j) * hz / 60.0
					var fast := ph == VM.Ph.SWING or ph == VM.Ph.IMPACT and ph_t < VM.HOLD_T
					if d > float(worst[fast]):
						worst[fast] = d
						where[fast] = "faza %d po %.2f s, %s" % [ph, ph_t, e._sk.get_bone_name(_far_i / 2)]
					if (ph == VM.Ph.IDLE or ph == VM.Ph.OPEN or ph == VM.Ph.WAIT) and ph_t > 0.7 and e._vein_rig._wake > VM.WAKE_T:
						calm = maxf(calm, d)
				prev = j
		if verbose:
			print("     %.0f kl./s: poza zamachem %.3f m (%s), w zamachu %.3f m (%s), spokojnie %.3f m" % [hz, worst[false], where[false], worst[true], where[true], calm])
		check("poza nie skacze przy %.0f kl./s (najwięcej %.3f m na 1/60 s: %s)" % [hz, worst[false], where[false]], worst[false] <= JUMP)
		check("zamach przy %.0f kl./s ma drogę, nie teleport (%.3f m na 1/60 s: %s)" % [hz, worst[true], where[true]], worst[true] <= JUMP_SWING)
		check("spokojne fazy przy %.0f kl./s są płynne (najwięcej %.3f m)" % [hz, calm], calm <= CALM)

## Cel pod osią (`atk_side` 0): strona idzie za głową. Gdy ta kończy obrót w środku zapowiedzi, ręce mają się zamienić, a nie przeskoczyć.
func _flips(e: Enemy) -> void:
	for hz: float in [30.0, 60.0, 144.0]:
		e._vein_rig.reset()
		var worst := 0.0
		var where := ""
		var prev := PackedVector3Array()
		for f in int(0.6 * hz):
			var t := float(f) / hz
			var info := _attack_info(1, 0.0, 0.0, 1.0, t)
			info["face"] = clampf(1.0 - t * 2.0 / Boss.TURN_T, -1.0, 1.0)      # najpóźniejszy obrót: cel zmienił się tuż przed zapowiedzią
			_step(e, info, 1.0 / hz)
			var j := _joints(e)
			for i in j.size():                        # bez obrotu całej bryły: ten jest ciągły i sprawdzany osobno
				j[i] = (e._sk.global_transform.affine_inverse() * j[i]) * e._sk.global_basis.get_scale().x
			if not prev.is_empty():
				var d := _far(prev, j) * hz / 60.0
				if d > worst:
					worst = d
					where = "%.2f s, %s" % [t, e._sk.get_bone_name(_far_i / 2)]
			prev = j
		check("zmiana strony w środku zapowiedzi przy %.0f kl./s nie przeskakuje (%.3f m na 1/60 s: %s)" % [hz, worst, where], worst <= JUMP_FLIP)
	e._vein_rig.reset()

## Kto widzi ją pierwszy raz w środku walki albo wraca w kadr, nie ogląda przebudzenia, którego inni już nie widzą.
func _late_view(e: Enemy) -> void:
	var worst := {}
	for case: String in ["dołączający", "wraca w kadr", "budzi się na oczach"]:
		var twin := _spawn()
		var seen := _spawn()
		for r: VM in [twin._vein_rig, seen._vein_rig]:
			r.reset()
			r._look = 0.0
			r._breath = 0.0
			r._wave = 0.0
		if case != "dołączający":
			_step(seen, _info({"state": 0}), 0.0001)
		if case == "wraca w kadr":
			seen._vein_rig._drawn = Engine.get_process_frames() - 60      # bez pozy przez sekundę
		worst[case] = 0.0
		for f in 70:
			_step(twin, _info())
			twin._vein_rig._wake = INF                 # wzorzec: patrzy na nią od początku walki
			_step(seen, _info())
			worst[case] = maxf(worst[case], _far(_joints(twin), _joints(seen)))
		twin.free()
		seen.free()
	check("kto widzi walczącą pierwszy raz albo wraca w kadr, nie ogląda przebudzenia (różnica %.3f i %.3f m); na oczach widać je dalej (%.2f m)"
		% [worst["dołączający"], worst["wraca w kadr"], worst["budzi się na oczach"]],
		worst["dołączający"] < 0.02 and worst["wraca w kadr"] < 0.02 and worst["budzi się na oczach"] > 0.3)

func _hits(e: Enemy) -> void:
	var t := 0.3
	for f in 20:
		_step(e, _attack_info(1, 1.0, 1.0, 1.0, t))
	var twin := _joints(e)
	var moved := 0.0
	var jump := 0.0
	var prev := twin
	var seq := 0
	for f in 24:
		if f == 0 or f == 3 or f == 6 or f == 9:
			seq += 1
		var info := _attack_info(1, 1.0, 1.0, 1.0, t)
		info["hit_seq"] = seq
		info["hit_at"] = Vector2(-12, -30)
		info["maw_open"] = true
		_step(e, info)
		var j := _joints(e)
		moved = maxf(moved, _far(twin, j))
		jump = maxf(jump, _far(prev, j))
		prev = j
	check("trafienie w trakcie zapowiedzi widać (%.3f m), bez skoku pozy (%.3f m na klatkę) i bez przerwania" % [moved, jump],
		moved > 0.05 and jump <= JUMP and e._vein_rig.phase() == VM.Ph.COIL)
	for f in 60:
		_step(e, _info({"hit_seq": seq}))

## Garb: w przejściu i w zapowiedzi wynurzenia nad podłogą jest sam grzbiet pancerza, a przed czołem gruntu (z = 1,1 m) nic nie wisi.
## Po wynurzeniu macki odrastają, zanim skończy się ryk.
func _under(e: Enemy) -> void:
	var size: Vector2 = Boss.HUMP_SIZE
	for case: Array in [["przejście", 3, 1.0, 1.0], ["zapowiedź wynurzenia", 4, 0.8, 1.0]]:
		for f in 50:
			_step(e, _info({"move": case[1], "sink": case[2], "move_left": case[3], "move_dur": 1.2}))
		var drop: float = boss_gd.view_depth(case[2]) * PX
		var top := INF
		var high := -INF
		var wide := 0.0
		var slim := INF
		var front := -INF
		var front_at := ""
		var face := -INF
		var back := INF
		for f in 72:                                  # cały cykl kołysania: najgorsza chwila, nie przypadkowa
			_step(e, _info({"move": case[1], "sink": case[2], "move_left": case[3], "move_dur": 1.2}))
			if f % 4 != 0:
				continue
			var q := _skin(e)
			var peak := -INF
			var span := 0.0
			for k in q.size():
				var v := q[k] - Vector3(0.0, drop, 0.0)
				peak = maxf(peak, v.y)
				if v.y > 0.0:
					span = maxf(span, absf(v.x))
					back = minf(back, v.z)
					if _bone_name(e, k) == "Jaw":
						face = maxf(face, v.y)
				elif v.z > front:
					front = v.z
					front_at = _bone_name(e, k)
			top = minf(top, peak)
			high = maxf(high, peak)
			slim = minf(slim, span)
			wide = maxf(wide, span)
		var nm: String = "garb (%s)" % case[0]
		if verbose:
			print("     %s: wystaje %.1f–%.1f px, szeroki %.1f–%.1f px, przód pod podłogą %.3f m (%s)" % [nm, top / PX, high / PX, slim * 2.0 / PX, wide * 2.0 / PX, front, front_at])
		check("%s: grzbiet wystaje tyle, ile ma strefa trafień (%.1f–%.1f px, strefa %.0f)" % [nm, top / PX, high / PX, size.y], top / PX >= size.y - 3.0 and high / PX <= size.y + 12.0)
		check("%s: szerokość jak strefa trafień (%.1f–%.1f px, strefa %.0f)" % [nm, slim * 2.0 / PX, wide * 2.0 / PX, size.x], slim * 2.0 / PX >= size.x - 6.0 and wide * 2.0 / PX <= size.x + 14.0)
		check("%s: paszcza jest pod podłogą" % nm, face == -INF)
		check("%s: grzbiet nie wchodzi w ścianę (tył %.2f m)" % [nm, back], back >= WALL_Z)
		check("%s: przed czołem gruntu nic nie wisi (przód %.2f m, %s)" % [nm, front, front_at], front <= 1.1)
	for f in int(Boss.ROAR_T * 60.0):
		var t := float(f) * DT
		_step(e, _info({"move": 1, "move_left": Boss.ROAR_T - t, "move_dur": Boss.ROAR_T, "sink": maxf(0.0, 0.65 - t * Boss.SINK_VIS_RATE), "maw_open": true}))
	check("po wynurzeniu macki są całe (skala %.2f)" % (e._sk.get_bone_pose_scale(e._sk.find_bone("Tent_A_0")).x),
		absf(e._sk.get_bone_pose_scale(e._sk.find_bone("Tent_A_0")).x - 1.0) < 0.001)

## Restart, dołączenie w trakcie i brak kumulacji: po długiej walce pierwsza klatka po `reset` jest taka jak w świeżym modelu.
func _restart(e: Enemy) -> void:
	for round in 6:
		for part: Array in _fight():
			for f in int(float(part[1]) * 60.0):
				_step(e, (part[0] as Callable).call(float(f) * DT))
	var worst := 0.0
	var where := ""
	for case: Array in [["sen", _info({"state": 0})], ["zapowiedź macki", _attack_info(1, 1.0, 1.0, 1.0, 0.4)], ["zapowiedź fali", _attack_info(3, 0.0, 0.0, 1.0, 0.5)],
			["okno paszczy", _info({"maw_open": true})], ["oślepienie", _info({"stunned": true, "maw_open": true})], ["zanurzenie", _dive_info(0.3, 0.0)]]:
		var fresh := _spawn()
		_step(e, _info({"face": 1.0}))
		_step(e, _info({"state": 0}))                 # restart misji: motion_context woła `reset`
		for r: VM in [e._vein_rig, fresh._vein_rig]:
			r.reset()
			r._look = 0.0
			r._breath = 0.0
			r._wave = 0.0
			r._wake = INF
		_step(e, case[1])
		_step(fresh, case[1])
		var d := _far(_joints(e), _joints(fresh))
		if d > worst:
			worst = d
			where = case[0]
		fresh.free()
	check("po 6 rundach walki, restarcie i dołączeniu w dowolnej fazie poza jest właściwa od pierwszej klatki (różnica %.4f m %s)" % [worst, where], worst < 0.001)

# ---------------------------------------------------------------- śmierć

## Droga przez podłogę: schodząca zwija macki od razu, wypływająca (ryk, śmierć w przejściu) rozkłada je dopiero na górze. Inaczej wisiałyby
## w powietrzu przed czołem gruntu. Nad podłogą nic nie wchodzi w ścianę.
func _through_floor(e: Enemy) -> void:
	for face: float in [-1.0, 0.0, 1.0]:                # zanurzenie: macki mają się zwinąć, zanim zejdą przed czoło gruntu
		for f in 40:
			_step(e, _info({"face": face}))
		var deep := -INF
		var deep_at := ""
		var wall := INF
		var wall_at := ""
		for f in int(Boss.SINK_T / DT) + 1:
			var info := _dive_info(float(f) * DT, face)
			_step(e, info)
			var drop: float = boss_gd.view_depth(float(info["sink"])) * PX
			var q := _skin(e)
			for k in q.size():
				if q[k].y - drop < -HEAVY_TOL and q[k].z > deep:
					deep = q[k].z
					deep_at = "%s po %.2f s" % [_bone_name(e, k), float(f) * DT]
				if q[k].y > drop and q[k].z < wall:
					wall = q[k].z
					wall_at = "%s po %.2f s" % [_bone_name(e, k), float(f) * DT]
		if verbose:
			print("     zanurza się zwrot %.0f: przód pod podłogą %.3f m (%s), tył nad nią %.3f m (%s)" % [face, deep, deep_at, wall, wall_at])
		check("zanurzenie zwrot %.0f: macki zwinięte, zanim zejdą przed czoło gruntu (przód %.2f m, %s)" % [face, deep, deep_at], deep <= PASS_FRONT)
		check("zanurzenie zwrot %.0f: do końca przed ścianą (tył %.2f m, %s)" % [face, wall, wall_at], wall >= WALL_Z)
	for case: Array in [["przejście", _info({"move": 3, "sink": 1.0, "move_left": 0.8, "move_dur": 2.0})], ["zapowiedź wynurzenia", _info({"move": 4, "sink": 0.8, "move_left": 0.5, "move_dur": 1.2})],
			["koniec zapowiedzi wynurzenia", _info({"move": 4, "sink": 0.67, "move_left": 0.07, "move_dur": 1.2})],
			["ryk po wynurzeniu", _info({"move": 4, "sink": 0.65, "move_left": 0.0, "move_dur": 1.2})]]:
		var info: Dictionary = (case[1] as Dictionary).duplicate()
		for f in 50:
			_step(e, info)
		var dies: bool = case[0] != "ryk po wynurzeniu"
		if dies:
			info["alive"] = false
			e.corpse_hold = Enemy.CORPSE_HOLD
			e.die(1.0)
		else:
			info = _info({"move": 1, "move_left": Boss.ROAR_T, "move_dur": Boss.ROAR_T, "maw_open": true, "sink": info["sink"]})
		var front := -INF
		var front_at := ""
		var back := INF
		var prev := _joints(e)
		var jump := 0.0
		var jump_at := ""
		for f in 42:
			info["sink"] = maxf(0.0, float(info["sink"]) - DT * (Boss.CORPSE_VIS_RATE if dies else Boss.SINK_VIS_RATE))
			info["move_left"] = maxf(0.0, float(info["move_left"]) - DT)
			_step(e, info)
			var j := _joints(e)
			var d := _far(prev, j)
			if d > jump:
				jump = d
				jump_at = "%s po %.2f s" % [e._sk.get_bone_name(_far_i / 2), float(f + 1) * DT]
			prev = j
			var drop: float = boss_gd.view_depth(float(info["sink"])) * PX
			var q := _skin(e)
			for k in q.size():
				var v := q[k] - Vector3(0.0, drop, 0.0)
				if v.y > 0.0:
					back = minf(back, v.z)
				elif v.y < -HEAVY_TOL and v.z > front:
					front = v.z
					front_at = "%s po %.2f s" % [_bone_name(e, k), float(f + 1) * DT]
		if verbose:
			print("     wypływa (%s): przód pod podłogą %.3f m (%s), tył %.3f m, skok %.3f m (%s)" % [case[0], front, front_at, back, jump, jump_at])
		check("wypływa spod podłogi (%s): macki odrastają dopiero nad podłogą (przód %.2f m, %s)" % [case[0], front, front_at], front <= PASS_FRONT)
		check("wypływa spod podłogi (%s): nie wchodzi w ścianę (tył %.2f m)" % [case[0], back], back >= WALL_Z)
		check("wypływa spod podłogi (%s): bez skoku pozy (%.3f m na klatkę, %s)" % [case[0], jump, jump_at], jump <= JUMP)
		if dies:
			e.revive()
		_step(e, _info())

func _death(e: Enemy) -> void:
	for start: Array in [["fala", _attack_info(3, 1.0, 1.0, 1.0, 0.85)], ["macka w zamachu", _attack_info(1, -1.0, -1.0, 1.0, 0.7)], ["spokój", _info({"face": -1.0})],
			["oślepiona", _info({"stunned": true, "maw_open": true})], ["zanurzenie", _dive_info(0.45, 0.0)],
			["zanurzenie bokiem", _dive_info(Boss.SINK_T * 0.45, 1.0)], ["koniec zanurzenia", _dive_info(Boss.SINK_T * 0.9, 1.0)],
			["zwrot w prawo", _info({"atk": 1, "atk_side": 1.0, "winding": true, "windup_left": 0.7, "windup_dur": 0.9, "windup_turn": 0.3, "face": -1.0})],
			["zwrot w lewo", _info({"atk": 1, "atk_side": -1.0, "winding": true, "windup_left": 0.7, "windup_dur": 0.9, "windup_turn": 0.3, "face": 1.0})]]:
		for f in 40:
			_step(e, start[1])
		var info: Dictionary = (start[1] as Dictionary).duplicate()
		info["alive"] = false
		var prev := _joints(e)
		var jump := 0.0
		var jump_at := ""
		var low := INF
		var low_at := ""
		var back := INF
		var top := 0.0
		var grow := 0.0
		e.corpse_hold = Enemy.CORPSE_HOLD
		e.die(1.0)
		var frames := 0
		while not e.finished and frames < 600:
			info["sink"] = maxf(0.0, float(info["sink"]) - DT * Boss.CORPSE_VIS_RATE)      # zabita w zanurzaniu wypływa (boss.gd)
			_step(e, info)
			frames += 1
			var j := _joints(e)
			var d := _far(prev, j)
			if d > jump:
				jump = d
				jump_at = "%s po %.2f s" % [e._sk.get_bone_name(_far_i / 2), float(frames) * DT]
			prev = j
			if (frames % 6 == 0 or float(info["sink"]) > 0.0) and e._sink_y == 0.0:
				var drop: float = boss_gd.view_depth(float(info["sink"])) * PX
				var q := _skin(e)
				top = -INF
				for k in q.size():
					var v := q[k]
					if drop == 0.0 and v.y < low:
						low = v.y
						low_at = "%s po %.2f s" % [_bone_name(e, k), float(frames) * DT]
					if v.y > drop:
						back = minf(back, v.z)
					top = maxf(top, v.y)
				for i in range(0, _edges.size(), 2):
					grow = maxf(grow, q[_edges[i]].distance_to(q[_edges[i + 1]]) - _rest_len[i / 2])
		var last := -INF
		for v in _skin(e):
			last = maxf(last, v.y)
		var nm := "śmierć (%s)" % start[0]
		if verbose:
			print("     %s: dół %.3f, tył %.3f, wierzch zwłok %.2f, rozciągnięcie %.3f, skok %.3f, koniec po %d klatkach na %.2f m" % [nm, low, back, top, grow, jump, frames, last])
		check("%s: zwłoki leżą na posadzce (dół %.3f m, %s)" % [nm, low, low_at], low >= -HEAVY_TOL)
		check("%s: przed ścianą (tył %.3f m)" % [nm, back], back >= WALL_Z)
		check("%s: bestia osiada (wierzch %.2f m)" % [nm, top], top < 4.1)
		check("%s: siatka cała (%.2f m)" % [nm, grow], grow <= STRETCH * 1.3)
		check("%s: zaczyna się od zastanej pozy, bez skoku (%.3f m na klatkę, %s)" % [nm, jump, jump_at], jump <= JUMP)
		check("%s: znika w całości pod podłogą (wierzch %.2f m)" % [nm, last], e.finished and last < 0.0)
		e.revive()
		_step(e, _info())
		check("%s: po wskrzeszeniu stoi" % nm, not e._dead and not e.finished and e._pivot.visible and e._sink_y == 0.0)
	check("własny szkielet nie miesza się z klipami Mixamo: bez palców i bez gestów (%d, „%s”)" % [e._claws.size(), e._motion_name],
		e._claws.is_empty() and e._motion_name == "" and e._clip == "")
