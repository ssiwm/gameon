extends RefCounted
## Montaż części broni wg gniazda (WORKSHOP_HANDS_PLAN.md I4, SERVICE_WORK_PLAN.md E5) — wspólne dane i ruch bez węzłów sceny: styl gniazda,
## kierunek zdejmowania, poza części przy postępie, dźwięki stylu, fabryczne podzespoły gniazda i zapis czynności dla drużyny.
## Rysuje ława w świecie (mount_table.gd — każda broń w imadle, od BENCH_WORLD_PLAN.md B4 także biała).
## Montaż to tylko prezentacja: stan profilu jest zapisany, zanim ruch się zacznie.

const Parts := preload("res://scripts/parts.gd")
const GunModel := preload("res://scripts/gun_model.gd")
const Weapons := preload("res://scripts/weapons.gd")

## Styl ruchu wg gniazda: magazynek wypada i wchodzi z zakołysaniem, lufa i wylot się wykręcają (klucz opaskowy), celownik zsuwa po szynie,
## kolbę zdejmuje wybijak z młotkiem.
const MOUNT_STYLE := {"feed": "drop", "barrel": "screw", "muzzle": "screw", "optic": "rail", "stock": "punch"}
## Wyjątki „broń/gniazdo”, gdy kształt części przeczy stylowi gniazda: [styl, kierunek zdejmowania]. Lufa z łożem i osłoną nie obraca się
## wokół własnej osi — trzyma ją kołek; nasadka SOKÓŁ-6 i grot CIĘGNO-6 (gniazda „action” / „special”) to gwint na końcu lufy.
const STYLE_FIX := {
	"m83/barrel": ["punch", Vector3.RIGHT], "spread12/barrel": ["punch", Vector3.RIGHT], "p64/barrel": ["punch", Vector3.RIGHT],
	"widmo1/barrel": ["punch", Vector3.RIGHT], "hkm9/muzzle": ["punch", Vector3.RIGHT], "sokol6/action": ["screw", Vector3.RIGHT],
	"ciegno6/special": ["screw", Vector3.RIGHT], "maczeta/special": ["punch", Vector3.RIGHT], "srut8/feed": ["screw", Vector3.RIGHT],
	"srut8/action": ["punch", Vector3.LEFT], "srut8/stock": ["default", Vector3.BACK],
}
## Podzespoły, które trzymają się wymienianej części: „broń/gniazdo” → [[podzespół albo gniazdo, styl], …]. Schodzą przed nią i wracają po niej
## (chwyt przedni GNIEW-4 na obejmie tubusu, kompensator na końcu lufy) — inaczej wisiałyby w powietrzu.
const HANGERS := {"gniew4/barrel": [["foregrip", "clamp"]], "m83/barrel": [["muzzle", "spin"]], "spread12/barrel": [["muzzle", "spin"]]}
## Okno montażu właściwego, gdy coś wisi na części (reszta to zdjęcie i założenie podzespołu z HANGERS), i fazy tego podzespołu.
const MAIN_FROM := 0.12
const MAIN_TO := 0.87
const HANG_OFF := 0.15
const HANG_LAND := 0.25
const HANG_LIFT := 0.75
const HANG_ON := 0.86
const MOUNT_TIME := 1.2                       ## s — sam ruch montażu (zdjęcie, wymiana, założenie)
## Ława w świecie (E5): najpierw kamera dojeżdża do imadła (LEAD), potem ten sam przebieg co w podglądzie, wolniej (SPAN) — z odległości
## ujęcia pracy 1,2 s było nieczytelne; na końcu krótka chwila na nową część w gnieździe, zanim karta wróci (HOLD).
const WORLD_LEAD := 0.45
const WORLD_SPAN := 3.2
const WORLD_HOLD := 0.35
const WORLD_TIME := WORLD_LEAD + WORLD_SPAN + WORLD_HOLD
## Granice przebiegu montażu (faza 0..1): zdjęcie starej części, droga na odkład, nowa część w drodze do gniazda, założenie.
const OFF_END := 0.36
const LAND := 0.57
const ON_FROM := 0.44                        ## nowa rusza, gdy stara minęła już broń — inaczej mijały się w jednym miejscu
const ON_START := 0.62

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
## Ruchy kluczem (styl „screw”): obroty o kąt [°] przy luzowaniu i dociąganiu; reszta gwintu ręką (SPIN obrotów).
const STROKES_OUT := [46.0, 46.0, 46.0]
const STROKES_IN := [44.0, 30.0, 12.0]
const SPIN := 1.5
const THREAD := 0.012                         ## m — o tyle część wychodzi z gwintu przy wykręcaniu ręką
## Stuknięcia młotka w wybijak (styl „punch”): postęp zdejmowania i zakładania, w którym spada cios.
const TAPS_OUT := [0.12, 0.25, 0.38]
const TAPS_IN := [0.64, 0.78, 0.92]

## Zdarzenia dźwiękowe stylu: [faza całego montażu 0..1, klucz, warianty, dB, wysokość]. Faza 0–0,36 zdejmowanie, 0,57 stara odłożona,
## 0,62–1 zakładanie. Od I7 gwint, dźwignia, wybijak i kliknięcia części z nagrań (bake_hybrid.workshop; synteza — wersja publiczna).
const MOUNT_SOUNDS := {
	"drop": [[0.0, "mech_mag_release", 2, -9.0, 1.0], [0.57, "mech_mag_out", 2, -12.0, 0.9], [0.92, "mech_mag_in", 3, -8.0, 1.0]],
	"screw": [[0.022, "thread_turn", 2, -6.0, 0.8], [0.072, "thread_turn", 2, -6.0, 0.84], [0.122, "thread_turn", 2, -6.0, 0.88],
		[0.18, "thread_turn", 2, -4.0, 1.1], [0.57, "strip_click", 8, -8.0, 0.9], [0.665, "thread_turn", 2, -4.0, 1.1],
		[0.81, "thread_turn", 2, -6.0, 0.9], [0.87, "thread_turn", 2, -6.0, 0.84], [0.96, "strip_click", 8, -6.0, 1.1]],
	"rail": [[0.0, "lever_clamp", 2, -4.0, 1.0], [0.57, "strip_click", 8, -8.0, 0.9], [0.96, "lever_clamp", 2, -4.0, 1.05]],
	"punch": [[0.043, "pin_punch", 3, -5.0, 0.97], [0.09, "pin_punch", 3, -4.0, 1.0], [0.137, "pin_punch", 3, -5.0, 1.05],
		[0.57, "strip_click", 8, -8.0, 0.9], [0.863, "pin_punch", 3, -5.0, 0.97], [0.916, "pin_punch", 3, -4.0, 1.0], [0.97, "pin_punch", 3, -5.0, 1.05]],
	"hang": [[0.02, "lever_clamp", 2, -6.0, 1.1], [0.25, "strip_click", 8, -9.0, 0.9], [0.985, "lever_clamp", 2, -5.0, 1.0]],
	"default": [[0.0, "strip_click", 8, -6.0, 1.0], [0.57, "strip_click", 8, -8.0, 0.9], [0.98, "strip_click", 8, -6.0, 1.1]],
}

## Faza montażu (0..1) po `t` s na ławie w świecie: przed WORLD_LEAD — 0, po WORLD_LEAD + WORLD_SPAN — 1.
static func world_phase(t: float) -> float:
	return clampf((t - WORLD_LEAD) / WORLD_SPAN, 0.0, 1.0)

## Faza montażu właściwego przy fazie całości `phase`: z podzespołem do zdjęcia (HANGERS) mieści się między MAIN_FROM a MAIN_TO.
static func main_phase(phase: float, hanging: bool) -> float:
	return clampf((phase - MAIN_FROM) / (MAIN_TO - MAIN_FROM), 0.0, 1.0) if hanging else phase

## Styl ruchu części w gnieździe broni (STYLE_FIX przed stylem gniazda).
static func style_of(key: String, slot: String) -> String:
	var fix: Array = STYLE_FIX.get(key + "/" + slot, [])
	return String(fix[0]) if not fix.is_empty() else String(MOUNT_STYLE.get(slot, "default"))

## Kierunek zdejmowania części z gniazda broni (układ broni).
static func pull_of(key: String, slot: String) -> Vector3:
	var fix: Array = STYLE_FIX.get(key + "/" + slot, [])
	return fix[1] if not fix.is_empty() else PULL_DIR.get(slot, Vector3.UP)

## Obrót części leżącej na filcu na boku (bok ku górze): długa wzdłuż blatu, wysoka (magazynek) — końcem ku kamerze. `size` w układzie broni.
static func flat_basis(size: Vector3) -> Basis:
	var side := Basis(Vector3.RIGHT, -PI * 0.5)
	return side if size.x >= size.y else Basis(Vector3.UP, PI * 0.5) * side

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

## Wpis ruchu montażu dla węzła części broni `key` (węzeł w drzewie sceny): położenie i obrót wyjściowy, środek siatek w układzie węzła,
## szerokość, wysokość i połowa grubości w świecie, oś obrotu (`axis`, układ broni). `bore_y` — wysokość osi lufy w układzie broni.
static func mount_item(node: Node3D, key: String, slot: String, style: String, old: bool, bore_y: float) -> Dictionary:
	var lo := Vector3.INF
	var hi := -Vector3.INF
	var a := Vector3.INF
	var b := -Vector3.INF
	var model := node.get_parent() as Node3D
	for mesh in ([node] if node is MeshInstance3D else []) + node.find_children("*", "MeshInstance3D", true, false):
		var box: AABB = (mesh as MeshInstance3D).get_aabb()
		for i in 8:
			var p: Vector3 = (mesh as Node3D).global_transform * box.get_endpoint(i)
			lo = lo.min(p)
			hi = hi.max(p)
			p = model.to_local(p)
			a = a.min(p)
			b = b.max(p)
	var none := lo.x == INF
	var center := (lo + hi) * 0.5 if not none else node.global_position
	var mid := (a + b) * 0.5 if not none else node.position                         # układ broni (w imadle kilof stoi odwrócony)
	var dir := pull_of(key, slot)
	var axis := Vector3(mid.x, bore_y if absf(mid.y - bore_y) < 0.03 else mid.y, 0.0)   # gwint: oś lufy albo środek rury magazynka pod nią
	if style == "clamp":                                                            # obejma na lufie: chwyt obraca się wokół niej
		axis.y = bore_y
	if style == "drop":                                                             # zaczep z przodu u góry, wokół niego magazynek się kołysze
		axis = Vector3(b.x - 0.01, b.y - 0.02, 0.0) if not none else mid
	return {"node": node, "base": node.position, "basis": node.basis, "center": node.global_transform.affine_inverse() * center,
		"dir": dir, "slot": slot, "style": style, "old": old, "axis": axis, "mid": mid,
		"rock": 0.3 if not none and b.y - a.y > 0.06 else 0.0,                        # stopka magazynka P-83 tylko się wysuwa
		"w": (hi.x - lo.x) if not none else 0.1, "h": (hi.y - lo.y) if not none else 0.05,
		"half": (hi.z - lo.z) * 0.5 if not none else 0.02}

## Postęp wewnątrz odcinka [a, b].
static func _in(u: float, a: float, b: float) -> float:
	return clampf((u - a) / (b - a), 0.0, 1.0)

## Ruchy kluczem przy postępie `x` (0..1 przez wszystkie): [obrót części, kąt rękojeści klucza] w radianach; ostatnie 35% ruchu to powrót klucza.
static func strokes(list: Array, x: float) -> Array:
	var n := list.size()
	var i := mini(int(x * n), n - 1)
	var part := 0.0
	for k in i:
		part += deg_to_rad(float(list[k]))
	var f := x * n - i
	var go := smoothstep(0.0, 0.65, f) * deg_to_rad(float(list[i]))
	return [part + go, go - smoothstep(0.65, 1.0, f) * deg_to_rad(float(list[i]))]

## Przesunięcie (układ broni) i obrót części w stylu wpisu przy postępie `u` (0 — w gnieździe, 1 — zdjęta, gotowa do drogi). `out` —
## zdejmowanie; przy zakładaniu `u` maleje od 1 do 0. `fwd` — kierunek wylotu wzdłuż x, `drop` — jak daleko opada magazynek (na ławie
## w świecie pod bronią jest blat).
static func style_pose(item: Dictionary, u: float, out: bool, fwd: float, drop := 0.09) -> Array:
	var dir: Vector3 = item["dir"]
	var basis: Basis = item["basis"]
	var v := 1.0 - u                                                                # postęp zakładania
	var move := Vector3.ZERO
	var rot := Basis.IDENTITY
	match String(item["style"]):
		"drop":                                             # zatrzask, dół magazynka do przodu wokół zaczepu, w dół i ku sobie; zakładany odwrotnie, z dobiciem
			var rock := float(item["rock"])
			if out:
				var nudge := 0.004 * sin(PI * _in(u, 0.0, 0.2))
				var pull := smoothstep(0.5, 1.0, u)
				move = dir * (nudge + drop * pull) + Vector3.BACK * 0.09 * pull * pull
				rot = Basis(Vector3.BACK, rock * smoothstep(0.15, 0.6, u))
			else:
				var away := 1.0 - smoothstep(0.0, 0.5, v)
				move = dir * drop * away + Vector3.BACK * 0.09 * away
				rot = Basis(Vector3.BACK, rock * (1.0 - smoothstep(0.5, 0.82, v)) - 0.03 * sin(PI * _in(v, 0.82, 1.0)))
		"screw":                                            # trzy ruchy kluczem, reszta gwintu ręką, zsunięcie; zakładana odwrotnie, klucz dociąga
			var turn := 0.0
			if out:
				turn = float(strokes(STROKES_OUT, _in(u, 0.06, 0.48))[0]) + TAU * SPIN * smoothstep(0.5, 0.85, u)
				move = dir * (THREAD * smoothstep(0.5, 0.85, u) + 0.06 * smoothstep(0.82, 1.0, u))
			else:
				var all := 0.0
				for a in STROKES_IN:
					all += deg_to_rad(float(a))
				turn = all - float(strokes(STROKES_IN, _in(v, 0.5, 0.97))[0]) + TAU * SPIN * (1.0 - smoothstep(0.12, 0.46, v))
				move = dir * (THREAD * (1.0 - smoothstep(0.12, 0.46, v)) + 0.06 * (1.0 - smoothstep(0.0, 0.14, v)))
			rot = Basis(Vector3.RIGHT, turn * fwd)
		"spin":                                             # urządzenie wylotowe zdejmowane przed lufą: samą ręką
			rot = Basis(Vector3.RIGHT, TAU * 1.5 * smoothstep(0.0, 0.75, u) * fwd)
			move = Vector3.RIGHT * fwd * (THREAD * smoothstep(0.0, 0.75, u) + 0.04 * smoothstep(0.7, 1.0, u))
		"clamp":                                            # chwyt na obejmie: luz, obrót wokół lufy dołem ku sobie, zdjęcie w bok
			rot = Basis(Vector3.RIGHT, -0.9 * smoothstep(0.12, 0.65, u) + 0.04 * sin(TAU * 2.0 * _in(u, 0.0, 0.2)))
			move = rot * Vector3.DOWN * 0.07 * smoothstep(0.55, 1.0, u)
		"rail":                                             # dźwignia, luz na szynie, zsunięcie ku tyłowi, uniesienie
			var e := smoothstep(0.25, 0.85, u)
			move = Vector3.UP * 0.004 * sin(PI * _in(u, 0.0, 0.2)) + Vector3(-fwd * 0.1 * e, 0.035 * smoothstep(0.7, 1.0, u), 0.0)
			rot = Basis(Vector3.RIGHT, 0.035 * sin(TAU * 1.5 * _in(u, 0.05, 0.5)) * (1.0 - e))
		"punch":                                            # każde stuknięcie wybija część o 2 mm, potem zsuwa się wzdłuż broni z lekkim kołysaniem
			var step := 0.0
			for at in (TAPS_OUT if out else TAPS_IN):
				step += 0.002 * (smoothstep(float(at), float(at) + 0.03, u) if out else 1.0 - smoothstep(float(at), float(at) + 0.03, v))
			var far := smoothstep(0.48, 1.0, u)
			move = dir * (step + 0.09 * far)
			rot = Basis(Vector3.UP, 0.03 * sin(TAU * 1.5 * _in(u, 0.48, 1.0)) * far)
		_:
			move = dir * 0.1 * smoothstep(0.0, 1.0, u)
	var arm: Vector3 = (item["axis"] as Vector3) - (item["base"] as Vector3)          # obrót wokół osi części, nie początku węzła (nadgarstek pod chwytem)
	return [move + arm - rot * arm, rot * basis]

## Szarpnięcie broni w imadle (m, w górę) w fazie montażu `q`: ciosy młotka, ruchy klucza, zatrzaśnięcie — gasnące drganie.
static func jolt(style: String, q: float) -> float:
	var out := 0.0
	var hits: Array = []
	match style:
		"punch":
			for a in TAPS_OUT:
				hits.append([float(a) * OFF_END, 0.0022])
			for a in TAPS_IN:
				hits.append([ON_START + float(a) * (1.0 - ON_START), 0.0022])
		"screw":
			for k in 3:                                                             # początek każdego ruchu klucza (odcinki pracy jak w style_pose)
				hits.append([OFF_END * (0.06 + 0.14 * k), 0.001])
				hits.append([ON_START + (1.0 - ON_START) * (0.5 + 0.157 * k + 0.08), 0.0012 + 0.0004 * k])
		"drop":
			hits = [[0.04, 0.0014], [0.92, 0.0032]]
		"rail":
			hits = [[0.03, 0.0012], [0.96, 0.002]]
		_:
			hits = [[0.97, 0.0015]]
	for hit in hits:
		var dt := (q - float(hit[0])) * WORLD_SPAN
		if dt >= 0.0 and dt < 0.4:
			out += float(hit[1]) * exp(-dt * 14.0) * cos(dt * 70.0)
	return out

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
	if p.size() != 4 or p[0] != "mount" or not Weapons.is_valid(int(p[1])):
		return {}
	return {"weapon": int(p[1]), "before": int(p[2]), "after": int(p[3])}
