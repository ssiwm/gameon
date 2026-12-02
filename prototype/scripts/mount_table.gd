extends RefCounted
## Montaż części na ławie w świecie (SERVICE_WORK_PLAN.md E5): broń stoi w imadle już z nową częścią (stan profilu zapisany), a kopia broni
## sprzed montażu oddaje starą część. Stara część schodzi z gniazda w stylu gniazda (mount_job.gd), leci łukiem na filc i kładzie się
## bokiem; nowa leży na filcu obok imadła (tam, gdzie R4 kładzie nową część), podnosi się i wchodzi do gniazda tym samym ruchem od tyłu.
## Kolbę zdejmuje i osadza wybijak. Przebieg liczy MountJob z własnego zegara — u pracującego i u kolegów tak samo; pominięcie
## (`finish`) od razu kładzie wszystko na miejsca. Układ: metry korzenia stanowiska (`holder` stanowiska bez obrotu i skali).

const MountJob := preload("res://scripts/mount_job.gd")
const GunModel := preload("res://scripts/gun_model.gd")
const Char3D := preload("res://scripts/char3d.gd")

## Dźwięk przedmiotu przy stole (styl gniazda); gra go stanowisko tylko u montującego (`_station_sound`, słyszy drużyna).
signal foley(key: String, variants: int, vol_db: float, pitch: float)

const LIFT := 0.12                            ## m — łuk części w drodze między gniazdem a filcem
const DROP := 0.02                            ## m — jak daleko opada magazynek (pod bronią jest blat, nie ma gdzie spaść jak w podglądzie)
const GAP := 0.004                            ## m — część leżąca na filcu tuż nad nim

var gun: Node3D                               ## broń w imadle (z nową częścią) — budowana przez station_state3d.gd
var outgoing: Node3D                          ## kopia broni sprzed montażu: widoczna tylko stara część
var items: Array = []                         ## MountJob.mount_item + {rest: Vector3 (środek na filcu, świat), flat: Basis}
var t := 0.0                                  ## s od startu montażu
var _last := -1.0
var _done := false
var _fwd := 1.0
var _punch: Node3D
var _styles: Array = []

## Montaż w broni `gun_node` (już z częściami `after`) w `holder`: kopia sprzed montażu z częściami `before`, nowa część leży w punkcie
## `new_at` na filcu (wierzch blatu, układ świata — jak całe obliczenia ruchu), stara odkłada się w `old_at`. `elapsed` — od kiedy trwa (dołączający, przebudowa stołu).
## Zwraca false, gdy montaż nie zmienia żadnej części z węzłem w modelu (nic do pokazania).
func build(holder: Node3D, gun_node: Node3D, gun_key: String, before: Array, after: Array, new_at: Vector3, old_at: Vector3,
		elapsed := 0.0) -> bool:
	gun = gun_node
	var bm: Vector3 = Char3D.gun_info(gun_key)["muzzle"]
	var muzzle := GunModel.barrel_muzzle(bm, after)
	_fwd = 1.0 if muzzle.x >= _gun_box(gun).get_center().x else -1.0
	outgoing = GunModel.build(gun_key, before, bm)
	outgoing.name = "MountOld"
	outgoing.transform = gun.transform
	holder.add_child(outgoing)
	var olds: Array = []
	for ch in MountJob.changed_slots(gun_key, before, after):
		var slot := String(ch[0])
		var style := String(MountJob.MOUNT_STYLE.get(slot, "default"))
		for pair in [[outgoing, String(ch[1]), true], [gun, String(ch[2]), false]]:
			for node in MountJob.slot_targets(pair[0], gun_key, String(pair[1]), slot):
				var it := MountJob.mount_item(node as Node3D, slot, style, bool(pair[2]))
				var dir_w: Vector3 = (node as Node3D).get_parent().global_transform.basis * (it["dir"] as Vector3)
				if style != "drop" and dir_w.normalized().y < -0.5:     # broń odwrócona w imadle (kilof, B4): zdejmowanie w górę, nie w blat
					it["dir"] = -(it["dir"] as Vector3)
				if bool(pair[2]):
					olds.append(node)
				items.append(it)
		if not _styles.has(style):
			_styles.append(style)
	for mesh in outgoing.find_children("*", "MeshInstance3D", true, false):
		mesh.visible = olds.any(func(target: Node) -> bool: return target == mesh or target.is_ancestor_of(mesh))
	if items.is_empty():
		dispose()
		return false
	# miejsca na filcu: części leżą na boku (bok ku górze), długością wzdłuż blatu — magazynek końcem do kamery czytał się jak klocek;
	# środek tuż nad filcem, bliższy kamerze brzeg w punkcie `new_at` / `old_at`, kolejne części tego samego montażu obok siebie
	var nx := 0.0
	var ox := 0.0
	for it in items:
		var flat := Basis(Vector3.UP, PI * 0.5) * Basis(Vector3.RIGHT, -PI * 0.5) * (it["basis"] as Basis)
		it["flat"] = flat
		var half := float(it["half"])
		if bool(it["old"]):
			it["rest"] = old_at + Vector3(ox + float(it["h"]) * 0.5, half + GAP, -float(it["w"]) * 0.5)
			ox += float(it["h"]) + 0.03
		else:
			it["rest"] = new_at + Vector3(nx + float(it["h"]) * 0.5, half + GAP, -float(it["w"]) * 0.5)
			nx += float(it["h"]) + 0.03
	_build_punch()
	t = maxf(0.0, elapsed)
	_last = MountJob.world_phase(t) if elapsed > 0.0 else -1.0
	tick(0.0)
	return true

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
	if _punch != null and is_instance_valid(_punch):
		_punch.queue_free()
	_punch = null

## Klatka: zdejmowanie wg stylu, droga starej części na filc i nowej z filcu, zakładanie, wybijak, dźwięki stylu.
func tick(delta: float) -> void:
	if _done and delta > 0.0:
		return
	t += delta
	var phase := MountJob.world_phase(t)
	if _punch != null:
		_punch.visible = false
	for it in items:
		var node: Node3D = it["node"]
		if not is_instance_valid(node):
			continue
		var base: Vector3 = it["base"]
		if bool(it["old"]):
			var u := clampf(phase / MountJob.OFF_END, 0.0, 1.0)
			var pose: Array = MountJob.style_pose(it, u, true, _fwd, DROP)
			var detached: Vector3 = base + (pose[0] as Vector3)
			var s := smoothstep(MountJob.OFF_END, MountJob.LAND, phase)
			if s <= 0.0:
				node.position = detached
				node.basis = pose[1]
			else:
				var from := (node.get_parent() as Node3D).to_global(detached + (pose[1] as Basis) * (it["center"] as Vector3))
				var world := from.lerp(it["rest"], s) + Vector3(0.0, LIFT * sin(PI * s), 0.0)
				var basis := MountJob.blend_basis(pose[1], it["flat"], s)
				node.basis = basis
				node.position = _node_at(it, world, basis)
		else:
			var u := clampf((1.0 - phase) / (1.0 - MountJob.ON_START), 0.0, 1.0)      # 1 przy ON_START (zdjęta), 0 przy 1 (w gnieździe)
			var pose: Array = MountJob.style_pose(it, u, false, _fwd, DROP)
			var start: Vector3 = base + (pose[0] as Vector3)
			if phase < MountJob.ON_START:                                              # z filcu do gniazda
				var s := smoothstep(MountJob.ON_FROM, MountJob.ON_START, phase)
				var to := (node.get_parent() as Node3D).to_global(start + (pose[1] as Basis) * (it["center"] as Vector3))
				var world: Vector3 = (it["rest"] as Vector3).lerp(to, s) + Vector3(0.0, LIFT * sin(PI * s), 0.0)
				var basis := MountJob.blend_basis(it["flat"], pose[1], s)
				node.basis = basis
				node.position = _node_at(it, world, basis)
			else:
				node.basis = pose[1]
				node.position = start
		if String(it["style"]) == "punch" and _punch != null and ((bool(it["old"]) and phase < 0.2) or (not bool(it["old"]) and phase > 0.8 and phase < 1.0)):
			_place_punch(it, phase)
	if t >= MountJob.WORLD_LEAD:                               # dźwięki od początku ruchu (zatrzask magazynka nie gra, póki kamera dojeżdża)
		for ev in MountJob.sounds(_styles, _last, phase):
			foley.emit(String(ev[0]), int(ev[1]), float(ev[2]), float(ev[3]))
		_last = phase
	if phase >= 1.0 and not _done:
		_done = true
		for it in items:                                          # nowa część dokładnie w gnieździe; stara zostaje na filcu
			if not bool(it["old"]) and is_instance_valid(it["node"]):
				(it["node"] as Node3D).position = it["base"]
				(it["node"] as Node3D).basis = it["basis"]
		if _punch != null:
			_punch.visible = false

## Położenie węzła (układ rodzica), przy którym środek jego siatek wypada w punkcie świata `world`.
func _node_at(it: Dictionary, world: Vector3, basis: Basis) -> Vector3:
	var node: Node3D = it["node"]
	return (node.get_parent() as Node3D).to_local(world) - basis * (it["center"] as Vector3)

## Środek części teraz (świat) — testy: stara na filcu, nowa w gnieździe.
func item_center(i: int) -> Vector3:
	var it: Dictionary = items[i]
	return (it["node"] as Node3D).global_transform * (it["center"] as Vector3)

## Wybijak (styl „punch”): stalowy trzpień z łebkiem, czubek w złączu kolby z korpusem, trzpień ku kamerze.
func _build_punch() -> void:
	if not _styles.has("punch"):
		return
	_punch = Node3D.new()
	_punch.name = "MountPunch"
	gun.add_child(_punch)
	var steel := StandardMaterial3D.new()
	steel.albedo_color = Color("a9aea6")
	steel.metallic = 0.75
	steel.roughness = 0.3
	for r in [[0.08, 0.005, 0.04], [0.014, 0.01, 0.087]]:
		var mi := MeshInstance3D.new()
		var c := CylinderMesh.new()
		c.height = float(r[0])
		c.top_radius = float(r[1])
		c.bottom_radius = float(r[1])
		c.radial_segments = 12
		mi.mesh = c
		mi.material_override = steel
		mi.position = Vector3(0.0, 0.0, float(r[2]))
		mi.rotation = Vector3(PI * 0.5, 0.0, 0.0)
		_punch.add_child(mi)
	_punch.visible = false

## Wybijak przed złączem kolby z korpusem, dwa stuknięcia przy zdejmowaniu (faza 0–0,2) i przy zakładaniu (0,8–1).
func _place_punch(it: Dictionary, phase: float) -> void:
	var node: Node3D = it["node"]
	var model: Node3D = outgoing if bool(it["old"]) else gun
	var local := model.to_local(node.global_transform * (it["center"] as Vector3))
	var joint := Vector3(local.x + _fwd * float(it["w"]) * 0.5, local.y, local.z)
	var u := clampf(phase / 0.2, 0.0, 1.0) if phase < 0.2 else clampf((phase - 0.8) / 0.2, 0.0, 1.0)
	_punch.visible = true
	_punch.position = joint + Vector3(0.0, 0.0, 0.03 + 0.025 * absf(sin(TAU * 2.0 * u)))
	_punch.rotation = Vector3(-0.6, 0.0, 0.0)
