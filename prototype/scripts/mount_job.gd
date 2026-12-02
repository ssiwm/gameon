extends RefCounted
## Montaż części broni wg gniazda (WORKSHOP_HANDS_PLAN.md I4, SERVICE_WORK_PLAN.md E5) — wspólne dane i ruch bez węzłów sceny: styl gniazda,
## kierunek zdejmowania, poza części przy postępie, dźwięki stylu, fabryczne podzespoły gniazda i zapis czynności dla drużyny.
## Rysują: podgląd ławy (gun_stage.gd — broń biała i „Reduce effects”) i ława w świecie (mount_table.gd — broń palna w imadle).
## Montaż to tylko prezentacja: stan profilu jest zapisany, zanim ruch się zacznie.

const Parts := preload("res://scripts/parts.gd")
const GunModel := preload("res://scripts/gun_model.gd")
const Weapons := preload("res://scripts/weapons.gd")

## Styl ruchu wg gniazda: magazynek wypada i wchodzi z zakołysaniem, lufa i wylot się wykręcają, celownik zsuwa po szynie, kolbę zdejmuje wybijak.
const MOUNT_STYLE := {"feed": "drop", "barrel": "screw", "muzzle": "screw", "optic": "rail", "stock": "punch"}
const MOUNT_TIME := 1.2                       ## s — cały montaż w podglądzie (zdjęcie, wymiana przez tacę, założenie)
## Ława w świecie (E5): najpierw kamera dojeżdża do imadła (LEAD), potem ten sam przebieg co w podglądzie, wolniej (SPAN) — z odległości
## ujęcia pracy 1,2 s było nieczytelne; na końcu krótka chwila na nową część w gnieździe, zanim karta wróci (HOLD).
const WORLD_LEAD := 0.45
const WORLD_SPAN := 2.0
const WORLD_HOLD := 0.35
const WORLD_TIME := WORLD_LEAD + WORLD_SPAN + WORLD_HOLD
## Granice przebiegu montażu (faza 0..1): zdjęcie starej części, droga na odkład, nowa część w drodze do gniazda, założenie.
const OFF_END := 0.38
const LAND := 0.62
const ON_FROM := 0.3
const ON_START := 0.55

## Kierunek zdejmowania części z gniazda (układ broni: x wzdłuż lufy, y w górę).
const PULL_DIR := {
	"feed": Vector3(0.0, -1.0, 0.0), "barrel": Vector3(1.0, 0.0, 0.0), "muzzle": Vector3(1.0, 0.0, 0.0), "action": Vector3(0.0, 1.0, 0.0),
	"stock": Vector3(-1.0, 0.0, 0.0), "optic": Vector3(0.0, 1.0, 0.0), "edge": Vector3(0.0, 1.0, 0.0), "head": Vector3(0.0, 1.0, 0.0),
	"special": Vector3(0.0, -1.0, 0.0),
}
## Fabryczne podzespoły typowe dla gniazda, gdy żadna jego część nie ma `hides` (P-83: magazynek, PELLET-8: czółenko). Pomijane, jeśli
## podzespół należy już do innego gniazda tej broni (kilof: głowica to gniazdo „head”, nie „edge”).
const SLOT_COMPS := {
	"feed": ["mag", "tube", "tank"], "barrel": ["front", "barrel"], "muzzle": ["muzzle"], "action": ["bolt", "pump"],
	"stock": ["stock", "grip", "saddle"], "optic": ["optic"], "edge": ["blade"], "head": ["head"],
}
## Zdarzenia dźwiękowe stylu: [faza całego montażu 0..1, klucz, warianty, dB, wysokość]. Faza 0–0,38 zdejmowanie, 0,62 stara odłożona,
## 0,55–1 zakładanie. Od I7 gwint, dźwignia, wybijak i kliknięcia części z nagrań (bake_hybrid.workshop; synteza — wersja publiczna).
const MOUNT_SOUNDS := {
	"drop": [[0.0, "mech_mag_release", 2, -9.0, 1.0], [0.62, "mech_mag_out", 2, -12.0, 0.9], [0.98, "mech_mag_in", 3, -8.0, 1.0]],
	"screw": [[0.0, "thread_turn", 2, -4.0, 1.0], [0.62, "strip_click", 8, -8.0, 0.9], [0.75, "thread_turn", 2, -4.0, 1.05],
		[0.98, "strip_click", 8, -6.0, 1.1]],
	"rail": [[0.0, "lever_clamp", 2, -4.0, 1.0], [0.62, "strip_click", 8, -8.0, 0.9], [0.98, "lever_clamp", 2, -4.0, 1.05]],
	"punch": [[0.06, "pin_punch", 3, -4.0, 1.0], [0.13, "pin_punch", 3, -5.0, 1.05], [0.62, "strip_click", 8, -8.0, 0.9],
		[0.86, "pin_punch", 3, -4.0, 1.0], [0.94, "pin_punch", 3, -5.0, 1.05]],
	"default": [[0.0, "strip_click", 8, -6.0, 1.0], [0.62, "strip_click", 8, -8.0, 0.9], [0.98, "strip_click", 8, -6.0, 1.1]],
}

## Faza montażu (0..1) po `t` s na ławie w świecie: przed WORLD_LEAD — 0, po WORLD_LEAD + WORLD_SPAN — 1.
static func world_phase(t: float) -> float:
	return clampf((t - WORLD_LEAD) / WORLD_SPAN, 0.0, 1.0)

## Węzły części gniazda w modelu broni `root`: węzeł części z modelem albo fabryczne podzespoły, które części tego gniazda zastępują
## (`hides`), a gdy żadna nie ma `hides` — typowe podzespoły gniazda (SLOT_COMPS).
static func slot_targets(root: Node3D, key: String, id: String, slot: String) -> Array:
	var targets: Array = []
	if id != "" and GunModel.has_model(id):
		for child in root.get_children():
			if String(child.name).begins_with("gunpart_" + id):
				targets.append(child)
	elif slot != "":
		var names := {}
		for part in Parts.in_slot(key, slot):
			for hidden in GunModel.part_info(String(part["id"])).get("hides", []):
				names[String(hidden)] = true
		for mesh in root.find_children("*__*", "MeshInstance3D", true, false):
			if names.has(String(mesh.name).get_slice("__", 1)):
				targets.append(mesh)
		if names.is_empty():
			var claimed := {}
			for part in Parts.of(key):
				for hidden in GunModel.part_info(String(part["id"])).get("hides", []):
					claimed[String(hidden)] = true
			var typical := {}
			for comp in SLOT_COMPS.get(slot, []):
				if not claimed.has(comp):
					typical[comp] = true
			for mesh in root.find_children("*__*", "MeshInstance3D", true, false):
				if typical.has(String(mesh.name).get_slice("__", 1)):
					targets.append(mesh)
	return targets

## Część zamontowana w gnieździe `slot` (z listy `ids`) albo "" — fabryczna.
static func slot_id(ids: Array, slot: String) -> String:
	for id in ids:
		if String(Parts.get_part(String(id)).get("slot", "")) == slot:
			return String(id)
	return ""

## Gniazda, w których montaż zmienia część: [[gniazdo, stara, nowa], …].
static func changed_slots(key: String, before: Array, after: Array) -> Array:
	var out: Array = []
	for slot in Parts.slots_of(key):
		var a := slot_id(before, String(slot))
		var b := slot_id(after, String(slot))
		if a != b:
			out.append([String(slot), a, b])
	return out

## Wpis ruchu montażu dla węzła części (węzeł w drzewie sceny): położenie i obrót wyjściowy, środek siatek w układzie węzła, szerokość,
## wysokość i połowa grubości w świecie.
static func mount_item(node: Node3D, slot: String, style: String, old: bool) -> Dictionary:
	var lo := Vector3.INF
	var hi := -Vector3.INF
	for mesh in ([node] if node is MeshInstance3D else []) + node.find_children("*", "MeshInstance3D", true, false):
		var box: AABB = (mesh as MeshInstance3D).get_aabb()
		for i in 8:
			var p: Vector3 = (mesh as Node3D).global_transform * box.get_endpoint(i)
			lo = lo.min(p)
			hi = hi.max(p)
	var center := (lo + hi) * 0.5 if lo.x < INF else node.global_position
	return {"node": node, "base": node.position, "basis": node.basis, "center": node.global_transform.affine_inverse() * center,
		"dir": PULL_DIR.get(slot, Vector3.UP), "slot": slot, "style": style, "old": old,
		"w": (hi.x - lo.x) if lo.x < INF else 0.1, "h": (hi.y - lo.y) if lo.x < INF else 0.05,
		"half": (hi.z - lo.z) * 0.5 if lo.x < INF else 0.02}

## Przesunięcie (układ rodzica węzła) i obrót części w stylu wpisu przy postępie `u` (0 — w gnieździe, 1 — zdjęta, gotowa do drogi).
## Ten sam ruch od tyłu zakłada nową część. `fwd` — kierunek wylotu wzdłuż x, `drop` — jak daleko opada magazynek (na ławie w świecie
## pod bronią jest blat — krócej niż w podglądzie).
static func style_pose(item: Dictionary, u: float, out: bool, fwd: float, drop := 0.09) -> Array:
	var dir: Vector3 = item["dir"]
	var basis: Basis = item["basis"]
	match String(item["style"]):
		"drop":                                             # zatrzask, magazynek opada; zakładany wchodzi przechylony i dokołysuje się
			if out:
				var nudge := dir * 0.004 * sin(PI * clampf(u / 0.25, 0.0, 1.0))
				var fall := clampf((u - 0.25) / 0.75, 0.0, 1.0)
				return [nudge + dir * drop * fall * fall, basis * Basis(Vector3.BACK, 0.25 * fall)]
			var slide := 1.0 - smoothstep(0.0, 0.6, 1.0 - u)
			var rock := 1.0 - smoothstep(0.5, 1.0, 1.0 - u)
			return [dir * drop * 0.78 * slide, basis * Basis(Vector3.BACK, 0.26 * rock)]
		"screw":                                            # dwa obroty wokół osi przewodu przy wysuwaniu z gwintu
			return [dir * 0.05 * u, basis * Basis(Vector3.RIGHT, (-1.0 if out else 1.0) * TAU * 2.0 * u)]
		"rail":                                             # dźwignia, zsunięcie po szynie ku tyłowi, uniesienie
			var jolt := Vector3.UP * 0.004 * sin(PI * clampf(u / 0.2, 0.0, 1.0))
			var e := smoothstep(0.2, 0.85, u)
			return [jolt + Vector3(-fwd * 0.08 * e, 0.025 * smoothstep(0.7, 1.0, u), 0.0), basis]
		"punch":                                            # wybijak wybija kołek (pierwsze 45 %), kolba zsuwa się wzdłuż broni
			return [dir * 0.09 * smoothstep(0.45, 1.0, u), basis]
	return [dir * 0.1 * smoothstep(0.0, 1.0, u), basis]

## Dźwięki stylów `styles` między fazą `last` (wyłącznie) a `phase` (włącznie): [[klucz, warianty, dB, wysokość], …].
static func sounds(styles: Array, last: float, phase: float) -> Array:
	var out: Array = []
	for st in styles:
		for ev in MOUNT_SOUNDS.get(String(st), []):
			if last < float(ev[0]) and phase >= float(ev[0]):
				out.append([String(ev[1]), int(ev[2]), float(ev[3]), float(ev[4])])
	return out

## Obrót pośredni dwóch baz z zachowaniem skali (węzły z GLB mogą mieć skalę w bazie, a `Basis.slerp` wymaga ortonormalnej).
static func blend_basis(a: Basis, b: Basis, s: float) -> Basis:
	return Basis(a.get_rotation_quaternion().slerp(b.get_rotation_quaternion(), s)) * Basis.from_scale(a.get_scale().lerp(b.get_scale(), s))

# ---------------------------------------------------------------- `player.station_act`

## Montaż na ławie: „mount|<broń>|<kod części przed>|<kod po>” (Profile.fit_code) — wysyłany raz na start; odbiorca liczy własnym zegarem,
## koniec (albo pominięcie) przychodzi jako `gun|<broń>` (clean_job.gd `gun_act`).
static func act_string(weapon: int, before: int, after: int) -> String:
	return "mount|%d|%d|%d" % [weapon, before, after]

## Montaż z `station_act`: {weapon, before, after}; {} — to nie montaż albo zapis bez sensu (pole ustawia właściciel).
static func parse_act(act: String) -> Dictionary:
	var p := act.left(64).split("|")
	if p.size() != 4 or p[0] != "mount" or not Weapons.is_valid(int(p[1])) or Weapons.def(int(p[1])).is_melee():
		return {}
	return {"weapon": int(p[1]), "before": int(p[2]), "after": int(p[3])}
