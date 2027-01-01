extends RefCounted
## Montaż części na ławie w świecie (SERVICE_WORK_PLAN.md E5): broń stoi w imadle już z nową częścią (stan profilu zapisany), a kopia broni
## sprzed montażu oddaje starą część. Stara część schodzi z gniazda w stylu gniazda (mount_job.gd), leci łukiem na filc i kładzie się
## bokiem; nowa leży na filcu obok imadła (tam, gdzie R4 kładzie nową część), podnosi się i wchodzi do gniazda tym samym ruchem od tyłu.
## Gwinty luzuje i dociąga klucz opaskowy, kołki wybija młotek z wybijakiem (mount_tools.gd), broń w imadle drga od ciosów; podzespół
## wiszący na wymienianej części (chwyt przedni GNIEW-4, kompensator) schodzi przed nią i wraca na koniec. Przebieg liczy MountJob z własnego zegara — u pracującego i u kolegów tak samo; pominięcie
## (`finish`) od razu kładzie wszystko na miejsca. Układ: metry korzenia stanowiska (`holder` stanowiska bez obrotu i skali).

const MountJob := preload("res://scripts/mount_job.gd")
const GunModel := preload("res://scripts/gun_model.gd")
const Char3D := preload("res://scripts/char3d.gd")
const PartsPose := preload("res://scripts/weapon_parts_pose.gd")
const Tools := preload("res://scripts/mount_tools.gd")

## Dźwięk przedmiotu przy stole (styl gniazda); gra go stanowisko tylko u montującego (`_station_sound`, słyszy drużyna).
signal foley(key: String, variants: int, vol_db: float, pitch: float)

const LIFT := 0.12                            ## m — łuk części w drodze między gniazdem a filcem
const DROP := 0.012                           ## m — jak daleko opada magazynek (pod bronią jest blat, nie ma gdzie spaść jak w podglądzie)
const GAP := 0.004                            ## m — część leżąca na filcu tuż nad nim

var gun: Node3D                               ## broń w imadle (z nową częścią) — budowana przez station_state3d.gd
var outgoing: Node3D                          ## kopia broni sprzed montażu: widoczna tylko stara część
var items: Array = []                         ## MountJob.mount_item + {rest: Vector3 (środek na filcu, świat), flat: Basis}
var hangers: Array = []                       ## podzespoły zdejmowane na czas wymiany (MountJob.HANGERS): jak items + {from: Transform3D sprzed montażu}
var t := 0.0                                  ## s od startu montażu
var _last := -1.0
var _done := false
var _fwd := 1.0
var _punch: Node3D
var _hammer: Node3D
var _styles: Array = []
var _home := Transform3D.IDENTITY              ## broń w imadle w spoczynku (drga od ciosów i ruchów klucza)
var _last_q := -1.0                           ## faza montażu właściwego przy ostatniej klatce (dźwięki)

## Montaż w broni `gun_node` (już z częściami `after`) w `holder`: kopia sprzed montażu z częściami `before`, nowa część leży w punkcie
## `new_at` na filcu (wierzch blatu, układ świata — jak całe obliczenia ruchu), stara odkłada się w `old_at`. `elapsed` — od kiedy trwa (dołączający, przebudowa stołu).
## `notch` — nacięcia broni: zdjęta kolba schodzi ze swoimi.
## Zwraca false, gdy montaż nie zmienia żadnej części z węzłem w modelu (nic do pokazania).
func build(holder: Node3D, gun_node: Node3D, gun_key: String, before: Array, after: Array, new_at: Vector3, old_at: Vector3,
		elapsed := 0.0, notch := 0) -> bool:
	gun = gun_node
	var bm: Vector3 = Char3D.gun_info(gun_key)["muzzle"]
	var muzzle := GunModel.barrel_muzzle(bm, after)
	_home = gun.transform
	_fwd = 1.0 if muzzle.x >= _gun_box(gun).get_center().x else -1.0
	outgoing = GunModel.build(gun_key, before, bm, notch % 16, notch / 16)
	PartsPose.rest(outgoing, gun_key)                             # stara część z tym samym osprzętem, z którym siedziała w broni
	outgoing.name = "MountOld"
	outgoing.transform = gun.transform
	holder.add_child(outgoing)
	var olds: Array = []
	for ch in MountJob.changed_slots(gun_key, before, after):
		var slot := String(ch[0])
		var style := MountJob.style_of(gun_key, slot)
		for pair in [[outgoing, String(ch[1]), true], [gun, String(ch[2]), false]]:
			for node in MountJob.slot_targets(pair[0], gun_key, String(pair[1]), slot):
				var it := MountJob.mount_item(node as Node3D, gun_key, slot, style, bool(pair[2]), bm.y)
				var dir_w: Vector3 = (node as Node3D).get_parent().global_transform.basis * (it["dir"] as Vector3)
				if style != "drop" and dir_w.normalized().y < -0.5:     # broń odwrócona w imadle (kilof, B4): zdejmowanie w górę, nie w blat
					it["dir"] = -(it["dir"] as Vector3)
				if bool(pair[2]):
					olds.append(node)
				items.append(it)
		if not _styles.has(style):
			_styles.append(style)
		_add_hangers(gun_key, slot, after, bm.y)
	for mesh in outgoing.find_children("*", "MeshInstance3D", true, false):
		mesh.visible = olds.any(func(target: Node) -> bool: return target == mesh or target.is_ancestor_of(mesh))
	if items.is_empty():
		dispose()
		return false
	# miejsca na filcu: części leżą na boku (bok ku górze), długie wzdłuż blatu, wysokie (magazynek) w głąb; środek tuż nad filcem, bliższy
	# kamerze brzeg w punkcie `new_at` / `old_at`, kolejne części tego samego montażu obok siebie. Długa stara część sięgałaby nowej — wtedy w lewo
	var nx := 0.0
	var old_w := 0.0
	for it in items:
		if bool(it["old"]):
			old_w += maxf(float(it["w"]), float(it["h"])) + 0.03
	var ox := minf(0.0, new_at.x - old_w - old_at.x)
	for it in items:
		var long := float(it["w"]) >= float(it["h"])
		var along := float(it["w"]) if long else float(it["h"])
		_lay(it, (old_at + Vector3(ox, 0.0, 0.0)) if bool(it["old"]) else (new_at + Vector3(nx, 0.0, 0.0)))
		if bool(it["old"]):
			ox += along + 0.03
		else:
			nx += along + 0.03
	var hx := new_at.x                                             # zdjęte podzespoły między starą częścią a nową
	for it in hangers:
		hx -= (float(it["w"]) if float(it["w"]) >= float(it["h"]) else float(it["h"])) + 0.03
		_lay(it, Vector3(hx, new_at.y, new_at.z))
	_build_tools()
	t = maxf(0.0, elapsed)
	_last = MountJob.world_phase(t) if elapsed > 0.0 else -1.0
	_last_q = MountJob.main_phase(_last, not hangers.is_empty()) if elapsed > 0.0 else -1.0
	tick(0.0)
	return true

## Podzespoły wiszące na części z gniazda `slot` (MountJob.HANGERS): fabryczny podzespół po nazwie albo część zamontowana w tym gnieździe.
## Zaczynają w miejscu sprzed montażu (lufa innej długości — kompensator stał gdzie indziej), kończą tam, gdzie stoją w złożonej broni.
func _add_hangers(gun_key: String, slot: String, after: Array, bore_y: float) -> void:
	for h in MountJob.HANGERS.get(gun_key + "/" + slot, []):
		var comp := String(h[0])
		var nodes: Array = gun.find_children("*__" + comp, "MeshInstance3D", true, false)
		if nodes.is_empty():
			nodes = MountJob.slot_targets(gun, gun_key, MountJob.slot_id(after, comp), comp)
		for node in nodes:
			if items.any(func(it: Dictionary) -> bool: return it["node"] == node):      # sama też się zmienia — ma własny ruch
				continue
			var it := MountJob.mount_item(node as Node3D, gun_key, comp, String(h[1]), false, bore_y)
			var was := outgoing.find_child(String(node.name), true, false) as Node3D
			it["from"] = was.transform if was != null else (node as Node3D).transform
			hangers.append(it)

## Miejsce i obrót części leżącej na filcu: lewy bliższy kamerze róg w `at`.
func _lay(it: Dictionary, at: Vector3) -> void:
	var long := float(it["w"]) >= float(it["h"])
	it["flat"] = MountJob.flat_basis(Vector3(it["w"], it["h"], 0.0)) * (it["basis"] as Basis)
	var along := float(it["w"]) if long else float(it["h"])
	var deep := float(it["h"]) if long else float(it["w"])
	it["rest"] = at + Vector3(along * 0.5, float(it["half"]) + GAP, -deep * 0.5)

## Obrys siatek broni w jej układzie.
static func _gun_box(n: Node3D) -> AABB:
	var box := AABB()
	var first := true
	for mi in n.find_children("*", "MeshInstance3D", true, false):
		var b: AABB = GunModel._xf_in(mi as Node3D, n) * (mi as MeshInstance3D).get_aabb()
		box = b if first else box.merge(b)
		first = false
	return box

## Montaż od razu do końca (pominięcie klawiszem, koniec czynności u kolegów): nowa część w gnieździe, stara na filcu, bez dźwięków.
func finish() -> void:
	if _done:
		return
	t = MountJob.WORLD_TIME
	_last = 1.0
	_last_q = 1.0
	tick(0.0)

func done() -> bool:
	return _done

## Faza przebiegu 0..1 (testy).
func phase() -> float:
	return MountJob.world_phase(t)

## Usuwa kopię broni sprzed montażu (stara część znika z filcu) i wybijak.
func dispose() -> void:
	if outgoing != null and is_instance_valid(outgoing):
		outgoing.get_parent().remove_child(outgoing)
		outgoing.queue_free()
	outgoing = null
	var tools: Array = [_punch, _hammer]
	for it in items:
		tools.append(it.get("wrench"))
	for n in tools:
		if n != null and is_instance_valid(n):
			(n as Node).queue_free()
	_punch = null
	_hammer = null

## Klatka: zdejmowanie wg stylu, droga starej części na filc i nowej z filcu, zakładanie, narzędzia, drganie broni, dźwięki stylu.
func tick(delta: float) -> void:
	if _done and delta > 0.0:
		return
	t += delta
	var phase := MountJob.world_phase(t)
	var q := MountJob.main_phase(phase, not hangers.is_empty())
	var kick := 0.0
	for st in _styles:
		kick = MountJob.jolt(String(st), q) if absf(MountJob.jolt(String(st), q)) > absf(kick) else kick
	for model in [gun, outgoing]:
		if model != null and is_instance_valid(model):
			(model as Node3D).transform = _home * Transform3D(Basis(Vector3.BACK, kick * 0.8), Vector3(0.0, kick, 0.0)) if phase < 1.0 else _home
	for n in [_punch, _hammer]:
		if n != null:
			n.visible = false
	for it in items:
		if not is_instance_valid(it["node"]):
			continue
		if bool(it["old"]):
			var u := clampf(q / MountJob.OFF_END, 0.0, 1.0)
			_place(it, it["base"], MountJob.style_pose(it, u, true, _fwd, DROP), smoothstep(MountJob.OFF_END, MountJob.LAND, q))
			_work(it, u, true)
		else:
			var u := clampf((1.0 - q) / (1.0 - MountJob.ON_START), 0.0, 1.0)      # 1 przy ON_START (zdjęta), 0 przy 1 (w gnieździe)
			_place(it, it["base"], MountJob.style_pose(it, u, false, _fwd, DROP), 1.0 - smoothstep(MountJob.ON_FROM, MountJob.ON_START, q))
			_work(it, 1.0 - u, false)
	for it in hangers:
		if not is_instance_valid(it["node"]):
			continue
		var off := phase < 0.5
		var u := clampf(phase / MountJob.HANG_OFF, 0.0, 1.0) if off else clampf((1.0 - phase) / (1.0 - MountJob.HANG_ON), 0.0, 1.0)
		var s := smoothstep(MountJob.HANG_OFF, MountJob.HANG_LAND, phase) if off else 1.0 - smoothstep(MountJob.HANG_LIFT, MountJob.HANG_ON, phase)
		_place(it, (it["from"] as Transform3D).origin if off else it["base"], MountJob.style_pose(it, u, off, _fwd, DROP), s)
	if t >= MountJob.WORLD_LEAD:                               # dźwięki od początku ruchu (zatrzask magazynka nie gra, póki kamera dojeżdża)
		for ev in MountJob.sounds(_styles, _last_q, q) + (MountJob.sounds(["hang"], _last, phase) if not hangers.is_empty() else []):
			foley.emit(String(ev[0]), int(ev[1]), float(ev[2]), float(ev[3]))
		_last = phase
		_last_q = q
	if phase >= 1.0 and not _done:
		_done = true
		for it in items + hangers:                                # nowa część dokładnie w gnieździe; stara zostaje na filcu
			if not bool(it["old"]) and is_instance_valid(it["node"]):
				(it["node"] as Node3D).position = it["base"]
				(it["node"] as Node3D).basis = it["basis"]
		for it in items:
			if it.get("wrench") != null:
				(it["wrench"] as Node3D).visible = false
		for n in [_punch, _hammer]:
			if n != null:
				n.visible = false

## Część w pozie `pose` (MountJob.style_pose) przy gnieździe w `base`, przeniesiona w ułamku `s` łukiem na jej miejsce na filcu (1 — leży).
func _place(it: Dictionary, base: Vector3, pose: Array, s: float) -> void:
	var node: Node3D = it["node"]
	var at: Vector3 = base + (pose[0] as Vector3)
	if s <= 0.0:
		node.position = at
		node.basis = pose[1]
		return
	var from := (node.get_parent() as Node3D).to_global(at + (pose[1] as Basis) * (it["center"] as Vector3))
	var world := from.lerp(it["rest"], s) + Vector3(0.0, LIFT * sin(PI * s), 0.0)
	var basis := MountJob.blend_basis(pose[1], it["flat"], s)
	node.basis = basis
	node.position = _node_at(it, world, basis)

## Położenie węzła (układ rodzica), przy którym środek jego siatek wypada w punkcie świata `world`.
func _node_at(it: Dictionary, world: Vector3, basis: Basis) -> Vector3:
	var node: Node3D = it["node"]
	return (node.get_parent() as Node3D).to_local(world) - basis * (it["center"] as Vector3)

## Środek części teraz (świat) — testy: stara na filcu, nowa w gnieździe.
func item_center(i: int) -> Vector3:
	var it: Dictionary = items[i]
	return (it["node"] as Node3D).global_transform * (it["center"] as Vector3)

## Narzędzia stylów: klucz na każdą wykręcaną część (opaska na jej promień), wybijak z młotkiem do kołków.
func _build_tools() -> void:
	for it in items:
		if String(it["style"]) == "screw":
			var w := Tools.wrench(clampf(float(it["half"]), 0.008, 0.06))
			w.name = "MountWrench"
			w.visible = false
			gun.add_child(w)
			it["wrench"] = w
	if _styles.has("punch"):
		_punch = Tools.punch()
		_punch.name = "MountPunch"
		_hammer = Tools.hammer()
		_hammer.name = "MountHammer"
		for n in [_punch, _hammer]:
			n.visible = false
			gun.add_child(n)

## Praca narzędzi nad częścią: `x` — postęp zdejmowania (`out`) albo zakładania 0..1.
func _work(it: Dictionary, x: float, out: bool) -> void:
	match String(it["style"]):
		"screw":
			_work_wrench(it, x, out)
		"punch":
			_work_punch(it, x, out)

## Klucz opaskowy wsuwa się na część od strony gniazda, trzy ruchy i w bok — od siebie. Luzowanie ku kamerze, dociąganie od niej.
func _work_wrench(it: Dictionary, x: float, out: bool) -> void:
	var w: Node3D = it["wrench"]
	var a := 0.06 if out else 0.5                              # odcinek pracy jak w MountJob.style_pose
	var b := 0.48 if out else 0.97
	var here := smoothstep(a - 0.06, a, x) * (1.0 - smoothstep(b, b + (0.07 if out else 0.03), x))
	w.visible = here > 0.0
	if not w.visible:
		return
	var deg: Array = MountJob.STROKES_OUT if out else MountJob.STROKES_IN
	var arm := float(MountJob.strokes(deg, clampf((x - a) / (b - a), 0.0, 1.0))[1])
	var dir: Vector3 = it["dir"]
	var pose: Array = MountJob.style_pose(it, x if out else 1.0 - x, out, _fwd, DROP)
	var at: Vector3 = it["axis"]
	at.x = (it["mid"] as Vector3).x - dir.x * float(it["w"]) * 0.24 + dir.x * absf((pose[0] as Vector3).dot(dir))
	w.position = at + Vector3(0.0, 0.16 * (1.0 - here), 0.05 * (1.0 - here))
	w.rotation = Vector3((0.15 + arm if out else 1.05 - arm) * _fwd, 0.0, 0.0)

## Wybijak przy złączu części z bronią (od strony gniazda), trzpień ku kamerze i w górę; młotek z boku, zamach wokół dłoni na trzonku.
func _work_punch(it: Dictionary, x: float, out: bool) -> void:
	if _punch == null:
		return
	var taps: Array = MountJob.TAPS_OUT if out else MountJob.TAPS_IN
	var first := float(taps[0])
	var last := float(taps[-1])
	var here := smoothstep(first - 0.12, first - 0.04, x) * (1.0 - smoothstep(last + 0.03, last + 0.08, x))
	if here <= 0.0:
		return
	var dir: Vector3 = it["dir"]
	var tip: Vector3 = it["mid"]
	tip -= dir * float(it["w"]) * 0.5 - dir * 0.012
	var sunk := 0.0                                                 # kołek wchodzi po 3 mm na cios
	var gap := 1.0                                                  # młotek: 1 — w górze, 0 — na wybijaku
	for at in taps:
		sunk += 0.003 * smoothstep(float(at), float(at) + 0.012, x)
		gap = minf(gap, smoothstep(0.0, 0.055, float(at) - x) if x < float(at) else smoothstep(0.0, 0.07, x - float(at)))
	var axis := Vector3(0.0, 0.5, 0.866)
	var side := Basis(axis.cross(Vector3(-dir.x, 0.0, 0.0)).normalized(), axis, Vector3(-dir.x, 0.0, 0.0))      # trzonek nad zdejmowaną częścią
	tip.z = float(it["half"]) + 0.004
	tip += axis * (0.09 * (1.0 - here) - sunk)
	_punch.visible = true
	_punch.transform = Transform3D(side, tip)
	var hand := Transform3D(side, tip + axis * Tools.PUNCH_LEN) * Transform3D(Basis.IDENTITY, Vector3(0.0, 0.0, -Tools.HAMMER_LEN))
	_hammer.visible = true
	_hammer.transform = hand * Transform3D(Basis(Vector3.RIGHT, -0.5 * gap), Vector3.ZERO) * Transform3D(Basis.IDENTITY, Vector3(0.0, 0.0, Tools.HAMMER_LEN))
