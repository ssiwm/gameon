extends SceneTree
## Wtórny ruch wrogów (ANIM_QUALITY_PLAN.md A6b–A6c, enemy3d.gd `springs`, `skirt`): łańcuchy Kapłana z `tools/rig_secondary.py`. W marszu czaszka
## i kość wahają się w granicach, dół szaty (łańcuch z bioder) kołysze się blisko pionu i nie schodzi pod podłogę; po zatrzymaniu
## łańcuchy się uspokajają; w niskiej jakości bez sprężyn. `SPRING_OFF=1` — te same łańcuchy bez sprężyn do porównania (sztywne:
## czaszka 10–12°, szata 6–7° od pionu, bez wahań). Klatki jak w grze
## (SpringBoneSimulator3D działa przy aktualizacji szkieletu). Pozę po modyfikatorach daje tylko `skeleton_updated`, a ten przychodzi
## dwa razy na klatkę (drzewo klipów `advance(0)` też aktualizuje szkielet) — liczy się ostatni, czyli to, co idzie do renderu.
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

func _initialize() -> void:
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
	_check("ręce i dłonie bez wag łańcuchów (wierzchołki: %d)" % _arm_on_chains(), _arm_on_chains() == 0)
	# pazury (A6c, `rig_trellis.py --claws`): 4 palce × 2 człony na dłoń, zginane z kodu (`_curl_claws`)
	var claws: Array = _e.get("_claws")
	_check("pazury: %d kości zginanych z kodu" % claws.size(), claws.size() == 16)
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
	Char3D.braid_spring = true
	# inne rodzaje bez `springs` — bez węzła
	var sl: Node3D = Enemy3D.new()
	root.add_child(sl)
	sl.setup("slepiec")
	_check("Ślepiec bez sprężyn", sl.springs == null)
	sl.free()

## Wierzchołki z wagą ręki albo dłoni i jednocześnie łańcucha: palce wiszące przy szacie przeszły kiedyś na dół szaty i kołysały się z nią.
func _arm_on_chains() -> int:
	var bad := 0
	for node in _e.find_children("*", "MeshInstance3D", true, false):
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
					chain = chain or name.begins_with("hem_") or name.begins_with("skull_") or name.begins_with("bone_")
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
	_frame += 1
	var d := 1.0 / 60.0
	if _frame < 150:
		_e.position.x += SPEED * Enemy3D.PX * d
		_e.pose(d, "walk", false, Color.WHITE, 0.0, 1, true, 0.0, 0, false, SPEED)
	else:
		_e.pose(d, "idle", false, Color.WHITE)
	if _frame == 300:
		for b in CHAINS:
			var lim: Array = CHAINS[b]
			_check("%s: w marszu %.1f–%.1f° od pionu (rozrzut ≥ %.0f°, maks. %.0f°)" % [b, float(_lo[b]), float(_hi[b]), float(lim[0]), float(lim[1])],
				float(_hi[b]) - float(_lo[b]) >= float(lim[0]) and float(_hi[b]) <= float(lim[1]))
			_check("%s: po 2,5 s postoju zmiana w 0,5 s %.2f° < %.1f°" % [b, float(_drift[b]), SETTLE], float(_drift[b]) < SETTLE)
		_check("koniec szaty nad podłogą w marszu (najniżej %.3f m)" % _floor, _floor > 0.0)
		_check("pozy skończone", _finite)
		_finish()
	return false

func _check(label: String, ok: bool) -> void:
	print("[ENEMY-SPRINGS] %s  %s" % ["PASS" if ok else "FAIL", label])
	if not ok:
		_failed += 1

func _finish() -> void:
	print("[ENEMY-SPRINGS] %s" % ("PASS" if _failed == 0 else "FAIL (%d)" % _failed))
	quit(0 if _failed == 0 else 1)
