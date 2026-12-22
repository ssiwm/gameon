extends SceneTree
## Ruch Żyły na własnym szkielecie (`vein_motion.gd`, model z `rig_vein.py`; raport Zyla-AAA.md, Etap 2):
##
##   godot --headless --path prototype -s tools/test_vein_motion.gd [-- --verbose]
##
## Skóra liczona na procesorze w pozach z gry: każda animacja × zwrot w lewo / na wprost / w prawo, zapowiedzi macki, fali i plucia,
## oślepienie i seria trafień. Sprawdza: nic nie wchodzi w tylną ścianę hali ani w pomost nad gardzielą, macki nie toną w posadzce,
## siatka się nie rozrywa, poza nie skacze między klatkami (także przy zmianie animacji i przy 30 / 144 kl./s), trafienie nie przerywa
## zapowiedzi, pod podłogą model jest ukryty, restart wraca do pozy snu, a zwłoki leżą na podłodze i znikają w całości.
## Wynik: PASS albo FAIL i kod wyjścia.
const Enemy := preload("res://scripts/enemy3d.gd")
const DT := 1.0 / 60.0
const ENEMY_Z := 0.30           ## m: płaszczyzna wrogów (view3d.gd)
const WALL_Z := -2.10           ## m: lico tylnej ściany hali (building3d.gd)
const DECK_Y := 61.18 * 1.8 / 22.0    ## m: spód pomostu r22 nad gardzielami G_W i G_E
const FLOOR_TOL := 0.05         ## m: głębiej macka znika w betonie (zwłoki: cztery razy tyle, ciało wgniata się pod ciężarem)
const SLEEP_TOL := 0.13            ## m: uśpiona siedzi na nogach; w posadzce jest tylko skrawek spodu za przednimi mackami, niewidoczny z kamery
const JUMP := 0.32              ## m na klatkę 60 kl./s: najszybszy cios ręką ma 0,30; więcej = skok pozy
const CALM := 0.05              ## m na klatkę w połowie trwania animacji (falowanie, oddech); więcej = szarpanie
const STRETCH := 0.30           ## m: o tyle najwyżej rośnie krawędź siatki (dłuższe = widoczna błona)
const BONES := 51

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
		"stunned": false, "sink": 0.0, "face": 0.0, "hit_seq": 0, "hit_at": Vector2.ZERO, "alive": true, "attack_seq": 0}
	d.merge(over, true)
	return d

func _step(e: Enemy, anim: String, info: Dictionary, dt := DT) -> void:
	e.motion_context(info)
	e.track_hits(info)
	e.pose(dt, anim, false, Color.WHITE)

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
	for t in range(0, _tris, 9):                     # co dziewiąty trójkąt: ok. 7 tys. punktów na całej skórze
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

func _skin(e: Enemy) -> PackedVector3Array:
	var m: Array[Transform3D] = []
	var to := e._sk.global_transform
	for b in _bind.size():
		m.append(to * e._sk.get_bone_global_pose(_bind_bone[b]) * _bind[b])
	var out := PackedVector3Array()
	out.resize(_p.size())
	for i in _p.size():
		var q := Vector3.ZERO
		for j in range(i * 4, i * 4 + 4):
			if _w[j] > 0.0:
				q += (m[_bone[j]] * _p[i]) * _w[j]
		out[i] = q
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

static func _far(a: PackedVector3Array, b: PackedVector3Array) -> float:
	var worst := 0.0
	for i in a.size():
		worst = maxf(worst, a[i].distance_to(b[i]))
	return worst if is_finite(worst) and b[0].is_finite() else INF      # NaN w pozie to też skok

func _run() -> void:
	var e := _spawn()
	_load_skin(e)
	check("szkielet ma %d kości, w tym ogon (jest %d)" % [BONES, e._sk.get_bone_count()],
		e._sk.get_bone_count() == BONES and e._sk.find_bone("Tail_5") >= 0 and e._sk.find_bone("Tent_K_2") >= 0)
	check("budżet siatki: 32 tys. trójkątów (jest %d)" % _tris, _tris <= 32000 and _tris > 28000)
	_step(e, "dormant", _info({"state": 0}))
	e._vein_rig.reset()                              # wzorzec długości krawędzi: poza spoczynkowa z modelu
	var rest := _skin(e)
	for i in range(0, _edges.size(), 2):
		_rest_len.append(rest[_edges[i]].distance_to(rest[_edges[i + 1]]))
	_poses(e)
	_jumps(e)
	_hits(e)
	_under(e)
	_restart(e)
	_death(e)
	e.free()
	print("%s vein motion (%d sprawdzeń, %d błędów)" % ["PASS" if failures == 0 else "FAIL", checks, failures])
	quit(1 if failures > 0 else 0)

const CASES := [
	["dormant", {"state": 0}], ["idle", {}],
	["windup", {"atk": 1, "winding": true, "atk_side": -1.0}], ["windup", {"atk": 1, "winding": true, "atk_side": 1.0}],
	["windup", {"atk": 3, "winding": true}], ["spit", {"atk": 2, "winding": true, "spitting": true}],
	["open", {"maw_open": true}], ["open", {"maw_open": true, "stunned": true}],
]

func _poses(e: Enemy) -> void:
	for face: float in [-1.0, 0.0, 1.0]:
		for c: Array in CASES:
			var info := _info(c[1])
			info["face"] = face if c[0] != "dormant" else 0.0
			if c[0] == "dormant" and face != 0.0:
				continue
			var name := "%s atak %d strona %.0f oślepiona %s zwrot %.0f" % [c[0], int(info["atk"]), float(info["atk_side"]), str(info["stunned"]), face]
			for f in 90:
				_step(e, c[0], info)
			var back := INF
			var low := INF
			var top := -INF
			var grow := 0.0
			var grow_at := Vector3.ZERO
			var low_at := ""
			for s in 14:
				for f in 17:
					_step(e, c[0], info)
				var q := _skin(e)
				for i in q.size():
					var v := q[i]
					back = minf(back, v.z)
					top = maxf(top, v.y)
					if v.y < low:
						low = v.y
						low_at = "%s %s" % [_bone_name(e, i), str(v.snappedf(0.01))]
				for i in range(0, _edges.size(), 2):
					var d := q[_edges[i]].distance_to(q[_edges[i + 1]]) - _rest_len[i / 2]
					if d > grow:
						grow = d
						grow_at = q[_edges[i]]
			if verbose:
				print("     %s: tył %.3f m, dół %.3f (%s), góra %.3f, rozciągnięcie %.3f przy %s" % [name, back, low, low_at, top, grow, str(grow_at)])
			check("%s: przed ścianą hali (tył %.3f m, ściana %.2f)" % [name, back, WALL_Z], back >= WALL_Z)
			check("%s: macki nie toną w posadzce (%.3f m)" % [name, low], low >= (-SLEEP_TOL if c[0] == "dormant" else -FLOOR_TOL))
			check("%s: pod pomostem (%.2f z %.2f m)" % [name, top, DECK_Y], top <= DECK_Y or absf(face) < 0.5 and top <= DECK_Y + 0.25)
			check("%s: siatka cała (najdłuższe rozciągnięcie %.2f m)" % [name, grow], grow <= STRETCH)

## Kolejność z prawdziwej walki; największy ruch kości w jednej klatce, przeliczony na 60 kl./s.
func _jumps(e: Enemy) -> void:
	var seq := [["idle", {}, 0.7], ["windup", {"atk": 1, "atk_side": 1.0}, 0.75], ["open", {"maw_open": true, "face": 1.0}, 0.5], ["idle", {"face": 1.0}, 0.4],
		["windup", {"atk": 1, "atk_side": -1.0, "face": -1.0}, 0.75], ["open", {"maw_open": true, "face": -1.0}, 0.5],
		["windup", {"atk": 3, "face": -1.0}, 0.9], ["open", {"maw_open": true}, 0.5], ["spit", {"atk": 2}, 0.8], ["open", {"maw_open": true, "stunned": true}, 1.2],
		["idle", {}, 0.5], ["dormant", {"state": 1}, 0.6], ["idle", {}, 0.5]]
	for hz: float in [30.0, 60.0, 144.0]:
		var face := 0.0
		var worst := 0.0
		var where := ""
		var prev := PackedVector3Array()
		for c: Array in seq:
			for f in int(float(c[2]) * hz):
				face = move_toward(face, float((c[1] as Dictionary).get("face", 0.0)), 2.0 / 0.3 / hz)     # obrót jak w boss.gd (TURN_T)
				var info := _info(c[1])
				info["face"] = face
				_step(e, c[0], info, 1.0 / hz)
				var j := _joints(e)
				if not prev.is_empty():
					var d := _far(prev, j) * hz / 60.0
					if d > worst:
						worst = d
						where = "%s, klatka %d" % [c[0], f]
				prev = j
		# sam obrót bryły o 70° w 0,3 s daje na końcu macki (3 m) 0,2 m na klatkę, więc limit rośnie o ten ruch
		check("poza nie skacze przy %.0f kl./s (najwięcej %.3f m na 1/60 s: %s)" % [hz, worst, where], worst <= JUMP + 0.22)
	var still := 0.0
	var calm := 0.0
	var prev2 := PackedVector3Array()
	for c: Array in seq:
		for f in int(float(c[2]) * 60.0):
			var info := _info(c[1])
			info["face"] = 0.0
			_step(e, c[0], info)
			var j := _joints(e)
			if not prev2.is_empty():
				still = maxf(still, _far(prev2, j))
				if f > 30:
					calm = maxf(calm, _far(prev2, j))
			prev2 = j
	check("poza nie skacze bez obrotu bryły (najwięcej %.3f m na klatkę)" % still, still <= JUMP)
	check("w trakcie animacji ruch jest płynny (najwięcej %.3f m na klatkę)" % calm, calm <= CALM)

func _hits(e: Enemy) -> void:
	var info := _info({"atk": 1, "winding": true, "atk_side": 1.0})
	for f in 30:
		_step(e, "windup", info)
	e.trigger("attack", "lash")
	var twin := _joints(e)
	info["hit_seq"] = 1
	var moved := 0.0
	var jump := 0.0
	var prev := twin
	for f in 24:
		if f == 3 or f == 6 or f == 9:
			info["hit_seq"] = int(info["hit_seq"]) + 1
		_step(e, "windup", info)
		var j := _joints(e)
		moved = maxf(moved, _far(twin, j))
		jump = maxf(jump, _far(prev, j))
		prev = j
	check("trafienie w trakcie ciosu widać (%.3f m), bez skoku pozy (%.3f m na klatkę)" % [moved, jump], e._vein_rig._hit_t < 1.0 and moved > 0.03 and jump <= JUMP)
	for f in 60:
		_step(e, "idle", _info({"hit_seq": 5}))

func _under(e: Enemy) -> void:
	_step(e, "idle", _info({"hit_seq": 5, "sink": 1.0}))
	var hidden: bool = not e._pivot.visible
	for f in 40:
		_step(e, "idle", _info({"hit_seq": 5, "sink": 0.9}))
	_step(e, "open", _info({"hit_seq": 5, "sink": 0.5, "maw_open": true}))
	check("pod podłogą model jest ukryty i wraca przy wynurzeniu", hidden and e._pivot.visible)

func _restart(e: Enemy) -> void:
	for f in 30:
		_step(e, "windup", _info({"hit_seq": 5, "atk": 3, "face": 1.0}))
	_step(e, "dormant", _info({"hit_seq": 5, "state": 0}))
	var fresh := _spawn()
	_step(fresh, "dormant", _info({"state": 0}))
	var d := _far(_joints(e), _joints(fresh))
	check("restart misji: od pierwszej klatki poza snu (różnica %.3f m)" % d, d < 0.25)
	fresh.free()

func _death(e: Enemy) -> void:
	for start: Array in [["windup", {"atk": 3, "hit_seq": 5, "face": 1.0}], ["idle", {"hit_seq": 5, "face": -1.0}], ["open", {"hit_seq": 5, "stunned": true, "maw_open": true}]]:
		for f in 40:
			_step(e, start[0], _info(start[1]))
		var info := _info(start[1])
		info["alive"] = false
		var prev := _joints(e)
		var jump := 0.0
		var low := INF
		var back := INF
		var top := 0.0
		var grow := 0.0
		e.corpse_hold = Enemy.CORPSE_HOLD
		e.die(1.0)
		var frames := 0
		while not e.finished and frames < 600:
			_step(e, "idle", info)
			frames += 1
			var j := _joints(e)
			jump = maxf(jump, _far(prev, j))
			prev = j
			if frames % 12 == 0 and e._sink_y == 0.0:
				var q := _skin(e)
				top = -INF
				for v in q:
					low = minf(low, v.y)
					back = minf(back, v.z)
					top = maxf(top, v.y)
				for i in range(0, _edges.size(), 2):
					grow = maxf(grow, q[_edges[i]].distance_to(q[_edges[i + 1]]) - _rest_len[i / 2])
		var last := -INF
		for v in _skin(e):
			last = maxf(last, v.y)
		var nm := "śmierć (%s, zwrot %.0f)" % [start[0], float((start[1] as Dictionary).get("face", 0.0))]
		if verbose:
			print("     %s: dół %.3f, tył %.3f, wierzch zwłok %.2f, rozciągnięcie %.3f, skok %.3f, koniec po %d klatkach na %.2f m" % [nm, low, back, top, grow, jump, frames, last])
		check("%s: zwłoki leżą na posadzce (dół %.3f m)" % [nm, low], low >= -FLOOR_TOL * 4.0)
		check("%s: przed ścianą (tył %.3f m)" % [nm, back], back >= WALL_Z)
		check("%s: bestia osiada (wierzch %.2f m)" % [nm, top], top < 4.1)
		check("%s: siatka cała (%.2f m)" % [nm, grow], grow <= STRETCH * 1.3)
		check("%s: bez skoku pozy (%.3f m na klatkę)" % [nm, jump], jump <= JUMP)
		check("%s: znika w całości pod podłogą (wierzch %.2f m)" % [nm, last], e.finished and last < 0.0)
		e.revive()
		_step(e, "idle", _info({"hit_seq": 5}))
		check("%s: po wskrzeszeniu stoi" % nm, not e._dead and not e.finished and e._pivot.visible and e._sink_y == 0.0)
