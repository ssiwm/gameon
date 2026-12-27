extends SceneTree
## Widok 3D przebranego Mimika (MIMIC_PLAN.md M1–M2, enemy3d.gd SPEC `carry` / `eye_shine`): w przebraniu broń w obu dłoniach (chwyt w prawej,
## lufa w dół i do przodu — nie celuje), bez oddechu i bez świecących oczu; w snopie latarki oczy łapią połysk, klatka piersiowa oddycha,
## a twarz odwraca się od kamery; po demaskacji broń wypada z rąk i ląduje na ziemi, oczy świecą stale; przy ponownym przebraniu (restart)
## broń wraca do dłoni. Przemiana (M7): przedramiona dłuższe o ~42%, nakładka materiału (skóra z żyłami, szary mundur), większe oczy,
## plecak spada i leży na ziemi, głowa skręca się za daleko w szarpnięciu, chód pochylony z rękami niżej; restart wraca do przebrania.
## Naprawy (raport Mimik-AAA etap 1): połysk siedzi w gałkach ocznych, zapowiedź przemiany i chwytu świeci (obwódka
## i małe światło oczu), w przebraniu i po śmierci nic nie świeci, zwłoki zostają po przemianie, wstający z ziemi nie ma broni.
## Koszt (ENEMY_POLISH_PLAN.md E8): przebrany Mimik ma tyle siatek, powierzchni i trójkątów co gracz w tym samym stroju (male_scav + m83),
## w snopie dochodzą tylko dwie kulki oczu.
##   godot --headless --path prototype -s tools/test_mimic3d.gd
const Enemy3D := preload("res://scripts/enemy3d.gd")
const Char3D := preload("res://scripts/char3d.gd")
const Glint := preload("res://tools/glint_check.gd")
const DT := 1.0 / 60.0

var _fails := 0
var _errors := Errors.new()
var _e: Node3D

## Błąd skryptu urywa część testu, więc bez tego test drukował PASS mimo pominiętych sprawdzeń.
class Errors extends Logger:
	var list: Array[String] = []
	func _log_error(function: String, file: String, line: int, code: String, rationale: String, _editor: bool, type: int, _trace: Array[ScriptBacktrace]) -> void:
		if type == ErrorType.ERROR_TYPE_SCRIPT:
			list.append("%s:%d %s %s %s" % [file, line, function, code, rationale])

func _ok(cond: bool, msg: String) -> void:
	print("[MIMIC-3D] %s  %s" % ["PASS" if cond else "FAIL", msg])
	if not cond:
		_fails += 1

func _initialize() -> void:
	OS.add_logger(_errors)
	_e = Enemy3D.new()
	root.add_child(_e)
	_e.set("life_seed", 11)
	_ok(_e.setup("mimik"), "model Mimika")
	# E2: ten sam GLB co postać gracza i w tej samej skali (Char3D nie skaluje modelu) — do 1.7.855 ×1,141 z uciętej siatki „body”
	_ok(is_equal_approx((_e.get("_pivot") as Node3D).scale.x, 1.0), "w skali postaci gracza (×%.3f)" % (_e.get("_pivot") as Node3D).scale.x)
	_go.call_deferred()

func _ctx(disguised: bool, lit: float) -> void:
	_e.call("motion_context", {"disguised": disguised, "lit": lit, "grounded": true})

## `secs` s póz; zwraca rozrzut obrotu klatki piersiowej (Spine2) w stopniach — miara oddechu.
func _run(secs: float, disguised: bool, lit: float) -> float:
	var sk: Skeleton3D = _e.get("_sk")
	var b: Dictionary = _e.get("_b")
	var lo := INF
	var hi := -INF
	for i in int(secs / DT):
		_ctx(disguised, lit)
		_e.call("pose", DT, "idle", false, Color.WHITE)
		var q := sk.get_bone_global_pose(b["Spine2"]).basis.get_euler()
		lo = minf(lo, q.z)
		hi = maxf(hi, q.z)
	return rad_to_deg(hi - lo)

## `secs` s póz z czasem od demaskacji od `since0`.
func _run_since(secs: float, since0: float, anim := "idle") -> void:
	var t := since0
	for i in int(secs / DT):
		_e.call("motion_context", {"disguised": false, "lit": 0.0, "grounded": true, "since_reveal": t})
		_e.call("pose", DT, anim, false, Color.WHITE, 0.0, 1, true, 0.0, 0, false, 95.0, 95.0 * DT)
		t += DT

func _forearm() -> float:
	var sk: Skeleton3D = _e.get("_sk")
	var b: Dictionary = _e.get("_b")
	return sk.get_bone_global_pose(b["RightForeArm"]).origin.distance_to(sk.get_bone_global_pose(b["RightHand"]).origin)

func _hand_y() -> float:
	var sk: Skeleton3D = _e.get("_sk")
	var b: Dictionary = _e.get("_b")
	return (sk.global_transform * sk.get_bone_global_pose(b["RightHand"]).origin).y - _e.global_position.y

func _gear_mesh(n: String) -> MeshInstance3D:
	for m in (_e.get("_model") as Node).find_children("*", "MeshInstance3D", true, false):
		if String(m.name) == n:
			return m
	return null

func _eyes_visible() -> bool:
	for m in _e.get("_eyes"):
		if (m as Node3D).visible:
			return true
	return false

## Kierunek twarzy w świecie (oś przodu kości głowy w spoczynku → w pozie).
func _face_dir() -> Vector3:
	var sk: Skeleton3D = _e.get("_sk")
	var b: Dictionary = _e.get("_b")
	var head: int = b["Head"]
	var rest := sk.get_bone_global_rest(head)
	var pose := sk.get_bone_global_pose(head)
	var fwd_rest := rest.basis.inverse() * Vector3.RIGHT       # przód modelu (+X) w układzie kości głowy
	return (sk.global_transform.basis * (pose.basis * fwd_rest)).normalized()

# ---------------------------------------------------------------- ENEMY_POLISH_PLAN.md E0/E2: materiały Mimika

## Przed E2 audyt materiałów tylko raportował (`[MIMIC-3D] TODO`, bez FAIL); od E2 (1.7.856) to zwykłe asercje.
const POLISH_E2 := true
const PX_M := 1.8 / 22.0                      ## m na piksel symulacji

func _polish(cond: bool, msg: String) -> void:
	if POLISH_E2: _ok(cond, msg)
	elif not cond: print("[MIMIC-3D] TODO  " + msg)

## Uniform materiału; nieustawiony — wartość domyślna z kodu shadera; null — shader nie ma takiego uniformu (albo to nie ShaderMaterial).
func _param(mat: Material, name: String) -> Variant:
	var sm := mat as ShaderMaterial
	if sm == null or sm.shader == null: return null
	var value: Variant = sm.get_shader_parameter(name)
	if value != null: return value
	var rx := RegEx.create_from_string("uniform\\s+\\w+\\s+" + name + "\\b\\s*(?:=\\s*([-0-9.]+))?")
	var hit := rx.search(sm.shader.code)
	if hit == null: return null
	return float(hit.get_string(1)) if hit.get_string(1) != "" else 0.0

## Widoczne powierzchnie postaci, które mają reagować na błysk trafienia, `mod`, zanik i `flare` (`_mats`): wszystko w modelu poza
## kartami brwi i rzęs, kulkami oczu i bronią `carry` (filtr jak w `morph_overlay`, ale z wyposażeniem — plecak też jest Mimikiem).
func _body_surfaces() -> Array:
	var out := []
	var gun: Node3D = _e.get("_carry_gun")
	var eyes: Array = _e.get("_eyes")
	for node in (_e.get("_model") as Node).find_children("*", "MeshInstance3D", true, false):
		var mi := node as MeshInstance3D
		var name := String(mi.name)
		if mi.mesh == null or not mi.is_visible_in_tree() or mi in eyes or name.begins_with("eyebrow") or name.begins_with("eyelash"):
			continue
		if gun != null and (gun == mi or gun.is_ancestor_of(mi)):
			continue
		for i in mi.mesh.get_surface_count():
			out.append([mi, i])
	return out

## Przebrany (E2): każda powierzchnia ma materiał palety postaci gracza (`Char3D.PALETTE_SHADER` z `grime` jak u gracza), bez chłodnej
## sylwetki `sil` shadera `Enemy3D` — przebrany nie może różnić się od kolegi w tym samym stroju niczym poza celowym połyskiem oczu.
func _audit_disguise() -> void:
	var surfaces := _body_surfaces()
	var player_path := 0
	var lit_sil := 0
	for entry in surfaces:
		var mat := (entry[0] as MeshInstance3D).get_active_material(int(entry[1]))
		var grime: Variant = _param(mat, "grime")
		if grime != null and absf(float(grime) - Char3D.GRIME) < 0.001: player_path += 1
		var sil: Variant = _param(mat, "sil")
		if sil != null and float(sil) > 0.0: lit_sil += 1
	_polish(player_path == surfaces.size(), "przebrany: materiał palety jak u gracza (grime) na %d / %d powierzchniach" % [player_path, surfaces.size()])
	_polish(lit_sil == 0, "przebrany: bez sylwetki sil (świeci %d powierzchni)" % lit_sil)

## Zdemaskowany po przemianie (E2): błysk trafienia, `mod`, zanik i `flare` działają na całej postaci — materiał każdej powierzchni należy
## do `_mats` (przemianę prowadzą te same materiały) i ma sylwetkę `sil > 0` jak inni wrogowie.
func _audit_revealed() -> void:
	var surfaces := _body_surfaces()
	var mats: Array = _e.get("_mats")
	var covered := 0
	var sil_on := 0
	for entry in surfaces:
		var mat := (entry[0] as MeshInstance3D).get_active_material(int(entry[1]))
		if mat in mats: covered += 1
		var sil: Variant = _param(mat, "sil")
		if sil != null and float(sil) > 0.0: sil_on += 1
	_polish(covered == surfaces.size(), "zdemaskowany: powierzchnie w _mats (błysk, mod, zanik, flare) %d / %d" % [covered, surfaces.size()])
	_polish(sil_on == surfaces.size(), "zdemaskowany: sylwetka sil > 0 na %d / %d powierzchniach" % [sil_on, surfaces.size()])

## Siatki widoczne w drzewie (bez kopii warstwy normalnych 2): [siatki, powierzchnie — każda to wywołanie rysowania, trójkąty].
func _mesh_cost(root_n: Node) -> Vector3i:
	var out := Vector3i.ZERO
	for n in root_n.find_children("*", "MeshInstance3D", true, false):
		var mi := n as MeshInstance3D
		if mi.mesh == null or not mi.is_visible_in_tree() or mi.layers == 2:
			continue
		out.x += 1
		out.y += mi.mesh.get_surface_count()
		for s in mi.mesh.get_surface_count():
			if mi.mesh is ArrayMesh:
				var am := mi.mesh as ArrayMesh
				var n_idx := am.surface_get_array_index_len(s)
				out.z += (n_idx if n_idx > 0 else am.surface_get_array_len(s)) / 3
			else:                                            # kulki oczu (SphereMesh)
				var arr := mi.mesh.surface_get_arrays(s)
				var idx: PackedInt32Array = arr[Mesh.ARRAY_INDEX]
				out.z += (idx.size() if not idx.is_empty() else (arr[Mesh.ARRAY_VERTEX] as PackedVector3Array).size()) / 3
	return out

## E8: gracz w tym samym stroju i z tą samą bronią (model i broń, jak rig `view3d.gd`) kontra przebrany Mimik w ciemności i w snopie.
## Pomiar w oknie (ENEMY_POLISH_PLAN.md E8): 14 wywołań rysowania i 52 021 prymitywów u obu, w snopie +2 (oczy); w przebiegu cienia
## Mimik 14, gracz 21 (kopie „tylko cień”, shadow_casts.gd).
func _cost_vs_player(dark: Vector3i, lit: Vector3i) -> void:
	var c := Char3D.new()
	root.add_child(c)
	c.setup("male_scav", "m83")
	c.update(DT, "idle", 1.0, Vector2(1, 0), 0.0)
	var player := _mesh_cost(c.get("_char_node")) + _mesh_cost(c.get("_gun"))
	var eyes := (_e.get("_eyes") as Array).size()
	_ok(dark.x <= player.x and dark.y <= player.y and dark.z <= player.z,
			"koszt: przebrany w ciemności nie droższy od gracza (siatki %d / %d, powierzchnie %d / %d, trójkąty %d / %d)" % [dark.x, player.x, dark.y, player.y, dark.z, player.z])
	_ok(eyes == 2 and lit.y <= player.y + eyes and lit.z <= player.z + 400,
			"koszt: w snopie dochodzą tylko oczy (powierzchnie %d ≤ %d + %d, trójkąty %d)" % [lit.y, player.y, eyes, lit.z])
	c.free()

## Najgorsze oko: jak daleko połysk jest od widocznej twarzy albo szkła maski, w metrach.
func _eye_gap() -> float:
	return Glint.gap(_e.get("_model"), _e.get("_sk"), (_e.get("_b") as Dictionary)["Head"], _e.get("_eyes"))

## Ile połysku dociera do kamery (0..1).
func _eyes_seen() -> float:
	return Glint.seen(_e.get("_model"), _e.get("_sk"), (_e.get("_b") as Dictionary)["Head"], _e.get("_eyes"), Vector3(0.0, 0.08, 1.0))

## Ile jasnego środka połysku wystaje w kadrze poza głowę (0..1).
func _eyes_spill() -> float:
	return Glint.spill(_e.get("_model"), _e.get("_sk"), (_e.get("_b") as Dictionary)["Head"], _e.get("_eyes"), Vector3(0.0, 0.08, 1.0))

func _light_on() -> bool:
	var l: OmniLight3D = _e.get("_eye_light")
	return l != null and l.visible and l.light_energy > 0.05

## Zapowiedź widać w ciemności, a przebranie i zwłoki nie świecą.
func _glow() -> void:
	_run(0.5, true, 1.0)
	_e.call("motion_context", {"disguised": true, "lit": 1.0, "grounded": true, "winding": true, "windup_remaining": 0.05, "windup_duration": 0.9})
	_e.call("pose", DT, "windup", false, Color.WHITE)
	_ok(is_zero_approx(float(_e.get("_flare"))) and not _light_on(), "przebrany: bez obwódki i światła oczu, także w snopie i w stanie zapowiedzi")
	_run_since(0.4, 0.0, "windup")
	_ok(float(_e.get("_flare")) > 0.12 and _light_on(), "przemiana: obwódka i światło oczu od początku (%.2f)" % float(_e.get("_flare")))
	_run_since(1.0, 1.2)
	_ok(is_zero_approx(float(_e.get("_flare"))) and not _light_on(), "po przemianie: spokojny nie świeci")
	for i in 20:
		_e.call("motion_context", {"disguised": false, "lit": 0.0, "grounded": true, "since_reveal": 2.5 + i * DT})
		_e.call("pose", DT, "attack", false, Color.WHITE, 0.0, 1, true, 0.0, 1)
	_ok(float(_e.get("_flare")) > 0.12 and _light_on(), "chwyt: obwódka i światło oczu przez cały chwyt")

## Dłonie w chwycie sięgają ofiary od chwili kontaktu, z obu stron i na innej wysokości, a dołączający widzi pozę trzymania bez zdarzenia ciosu.
func _hold() -> void:
	var sk: Skeleton3D = _e.get("_sk")
	var b: Dictionary = _e.get("_b")
	var worst := 0.0
	var where := ""
	var late := INF
	var out := 0.0
	var out_at := ""
	for side: float in [1.0, -1.0]:
		for at: Vector2 in [Vector2(12, 0), Vector2(20, 0), Vector2(26, 0), Vector2(26, 6), Vector2(26, 8), Vector2(26, -8), Vector2(20, 18), Vector2(20, -18)]:
			var to := Vector2(at.x * side, at.y)
			for i in 30:
				_e.call("motion_context", {"disguised": false, "lit": 0.0, "grounded": true, "since_reveal": 3.0, "hold_to": Vector2(INF, INF)})
				_e.call("pose", DT, "idle", side < 0.0, Color.WHITE)
			for i in 34:
				var hit := i >= 24
				if i == 24:
					_e.call("trigger", "attack", "grab_hold")
				_e.call("motion_context", {"disguised": false, "lit": 0.0, "grounded": true, "since_reveal": 3.0 + i * DT, "winding": not hit, "windup_remaining": (24 - i) * DT,
						"windup_duration": 0.4, "motion_action": "grab_hold", "hold_to": to})
				_e.call("pose", DT, "idle" if hit else "windup", side < 0.0, Color.WHITE, 0.0, 1, true, 0.0, 1 if hit else 0)
				for part in ["Head", "Spine2", "Hips"]:      # to, co widać, leży w strefie trafień (10 px + 1 px tolerancji serwera, enemy.gd `lag_rect`)
					var bx := (sk.global_transform * sk.get_bone_global_pose(b[part]).origin - _e.global_position).x / PX_M
					if absf(bx) > absf(out):
						out = bx
						out_at = "%s %s klatka %d" % [part, to, i - 24]
				if i < 24:
					continue
				for hand in ["LeftHand", "RightHand"]:
					var p := sk.global_transform * sk.get_bone_global_pose(b[hand]).origin - _e.global_position
					var feet := -to.y * PX_M
					var gap := maxf(absf(p.x - to.x * PX_M) - 0.26, 0.0) + maxf(feet - p.y, 0.0) + maxf(p.y - feet - 1.75, 0.0) - (0.14 if at.y > 10.0 else 0.0)      # ofiara 1,5 m niżej: dłonie nie przechodzą przez podłogę pod Mimikiem
					if gap > worst:
						worst = gap
						where = "%s klatka %d, dłoń %s" % [to, i - 24, p]
	_ok(worst < 0.20, "chwyt: obie dłonie na tułowiu ofiary od kontaktu, 12–26 px, różnica wysokości do 18 px (najdalej %.2f m: %s)" % [worst, where])
	_ok(absf(out) <= 6.0, "chwyt: głowa, tułów i biodra w strefie trafień przez cały chwyt (najdalej %.1f px: %s)" % [out, out_at])
	var jump := 0.0                               # puszczenie: ręce wracają płynnie, tułów nie skacze (runda 2 krytyka, P1)
	var last := {}
	for i in 40:
		_e.call("motion_context", {"disguised": false, "lit": 0.0, "grounded": true, "since_reveal": 3.0, "hold_to": Vector2(-26, 0) if i < 20 else Vector2(INF, INF)})
		_e.call("pose", DT, "idle", true, Color.WHITE, 0.0, 1, true, 0.0, 1 if i < 20 else 0)
		for part in ["Head", "Hips"]:
			var at2 := sk.global_transform * sk.get_bone_global_pose(b[part]).origin
			if i >= 20:
				jump = maxf(jump, at2.distance_to(last[part]) / PX_M)
			last[part] = at2
	_ok(jump < 1.0, "puszczenie: głowa i biodra bez skoku (najwięcej %.2f px na klatkę)" % jump)
	_run_since(0.6, 5.0)
	_ok(sk.get_bone_pose_scale(b["LeftArm"]).is_equal_approx(Vector3.ONE), "po chwycie ręce wracają do długości po przemianie")
	# ofiara po drugiej stronie dopiero w chwili kontaktu albo potem, także bez zdarzenia ciosu: odwraca się i sięga (runda 3 krytyka, B1)
	var wrong := []
	for fps: int in [30, 60, 120]:
		for at_t: float in [0.0, 0.1, 0.5]:
			for joined in [false, true]:
				_run_since(0.5, 5.0)
				var dt := 1.0 / fps
				if not joined:
					_e.call("trigger", "attack", "morph")
				for i in int(1.2 * fps):
					var s := 1.0 if i * dt < at_t else -1.0
					_e.call("motion_context", {"disguised": false, "lit": 0.0, "grounded": true, "since_reveal": 3.0, "hold_to": Vector2(22.0 * s, 0)})
					_e.call("pose", dt, "idle", s < 0.0, Color.WHITE, 0.0, 1, true, 0.0, 1)
				for hand in ["LeftHand", "RightHand"]:
					var hx := (sk.global_transform * sk.get_bone_global_pose(b[hand]).origin - _e.global_position).x
					if absf(hx + 22.0 * PX_M) > 0.6:
						wrong.append("%d kl./s, %.1f s, %s: %.2f m" % [fps, at_t, joined, hx])
	_ok(wrong.is_empty(), "chwyt: ofiara zmienia stronę przy kontakcie i po nim, ręce idą za nią %s" % str(wrong.slice(0, 4)))
	# kroki słychać dopiero po demaskacji (raport Mimik-AAA etap 1): model nie wysyła ich, póki udaje, i po restarcie
	var heard := []
	for hidden in [true, false, true]:
		_e.call("take_fx")
		var n := 0
		for i in 120:
			_e.call("motion_context", {"disguised": hidden, "lit": 0.0, "grounded": true, "since_reveal": -1.0 if hidden else 6.0})
			_e.call("pose", DT, "walk", false, Color.WHITE, 0.0, 1, true, 0.0, 0, false, 95.0)
			for ev in _e.call("take_fx"):
				n += int(String(ev["ev"]) == "step")
		heard.append(n)
	_ok(heard[0] == 0 and heard[1] >= 3 and heard[2] == 0, "kroki: przebrany i po restarcie milczy, zdemaskowany stąpa %s" % str(heard))
	_run_since(0.6, 5.0)
	for i in 30:                                  # bez `trigger`: dołączył w trakcie
		_e.call("motion_context", {"disguised": false, "lit": 0.0, "grounded": true, "since_reveal": 99.0, "hold_to": Vector2(12, 0)})
		_e.call("pose", DT, "idle", false, Color.WHITE, 0.0, 1, true, 0.0, 1)
	late = _hand_y()
	_ok(late > 0.9 and String(_e.get("_clip")) == "attack", "dołączający w trakcie chwytu: ręce trzymają ofiarę (dłoń %.2f m)" % late)
	_run_since(0.8, 5.0)
	var lit_at := INF
	for i in 24:                                  # zwykły zamach 0,4 s
		_e.call("motion_context", {"disguised": false, "lit": 0.0, "grounded": true, "since_reveal": 6.0, "winding": true, "windup_remaining": 0.4 - i * DT, "windup_duration": 0.4,
				"motion_action": "jab", "hold_to": Vector2(INF, INF)})
		_e.call("pose", DT, "windup", false, Color.WHITE)
		if float(_e.get("_flare")) > 0.12:
			lit_at = minf(lit_at, i * DT)
	_ok(lit_at < 0.12, "zwykły cios: obwódka od początku zamachu (po %.2f s)" % lit_at)

func _at(bone: String) -> Vector3:
	var sk: Skeleton3D = _e.get("_sk")
	return sk.global_transform * sk.get_bone_global_pose((_e.get("_b") as Dictionary)[bone]).origin - _e.global_position

## Poza zapowiedzi `action` tuż przed ciosem (0,08 s) i w klatce kontaktu: [dłonie przed ciosem, dłonie w kontakcie], prawa i lewa.
func _wind(action: String) -> Array:
	_run_since(1.0, 5.0)
	var out := []
	for i in 25:
		if i == 24:
			_e.call("trigger", "attack", action)
		_e.call("motion_context", {"disguised": false, "lit": 0.0, "grounded": true, "since_reveal": 6.0 + i * DT, "winding": i < 24, "windup_remaining": (24 - i) * DT,
				"windup_duration": 0.4, "motion_action": action, "hold_to": Vector2(INF, INF)})
		_e.call("pose", DT, "windup" if i < 24 else "idle", false, Color.WHITE)
		if i in [19, 24]:
			out.append([_at("RightHand"), _at("LeftHand")])
	return out

## Odchylenie po trafieniu `zone`: [największy obrót głowy °, największe przesunięcie karku m, największe przestawienie stopy m, środek czaszki najdalej od osi px].
func _struck(zone: int) -> Array:
	_run_since(1.2, 5.0)
	var sk: Skeleton3D = _e.get("_sk")
	var b: Dictionary = _e.get("_b")
	var rot0 := sk.get_bone_global_pose(b["Head"]).basis.get_rotation_quaternion()
	var neck0 := _at("Neck")
	var feet0 := [_at("LeftFoot"), _at("RightFoot")]
	_e.call("hit", 1.0, zone)
	var out := [0.0, 0.0, 0.0, 0.0]
	for i in 36:
		_e.call("motion_context", {"disguised": false, "lit": 0.0, "grounded": true, "since_reveal": 6.0})
		_e.call("pose", DT, "idle", false, Color.WHITE)
		out[0] = maxf(out[0], rad_to_deg(rot0.angle_to(sk.get_bone_global_pose(b["Head"]).basis.get_rotation_quaternion())))
		out[1] = maxf(out[1], neck0.distance_to(_at("Neck")))
		out[2] = maxf(out[2], maxf(feet0[0].distance_to(_at("LeftFoot")), feet0[1].distance_to(_at("RightFoot"))))
		out[3] = maxf(out[3], absf(_at("Head").x) / PX_M)
	return out

const LIMBS := ["LeftHand", "RightHand", "LeftForeArm", "RightForeArm"]

## Odtwarza ciąg stanów klatka po klatce od `from` do `to` s względem kontaktu i zwraca największy skok dłoni i łokci od `watch` s
## (px na klatkę ciała, które stoi w miejscu). `state(t)` daje: anim, sp, hold_to i pola zapowiedzi.
func _steps(fps: int, from: float, to: float, watch: float, state: Callable) -> Array:
	var dt := 1.0 / fps
	var last := {}
	var worst := 0.0
	var where := ""
	var struck := false
	for i in int(round((to - from) * fps)):
		var t := from + (i + 1) * dt
		var s: Dictionary = state.call(t)
		if s.has("strike") and not struck and t > -0.001:
			struck = true
			_e.call("trigger", "attack", s["strike"])
		if s["anim"] == "death" and not bool(_e.get("_dead")):
			_e.call("die")
		var ctx := {"disguised": false, "lit": 0.0, "grounded": true, "since_reveal": 6.0, "hold_to": Vector2(INF, INF)}
		ctx.merge(s, true)
		_e.call("motion_context", ctx)
		_e.call("pose", dt, s["anim"], s.get("flip", false), Color.WHITE, 0.0, 1, true, 0.0, s.get("sp", 0), false, s.get("v", 0.0), float(s.get("v", 0.0)) * dt)
		for b in LIMBS:
			var p := _at(b)
			if last.has(b) and t > watch and p.distance_to(last[b]) / PX_M > worst:
				worst = p.distance_to(last[b]) / PX_M
				where = "%s w %.2f s" % [b, t]
			last[b] = p
	return [worst, where]

## Prawdziwy chwyt: przemiana 0,9 s z ofiarą `px` przed nim, kontakt, trzymanie i puszczenie po `free` s.
func _seize(px: float, free: float, t: float) -> Dictionary:
	var s := {"anim": "idle", "flip": px < 0.0, "since_reveal": 0.9 + t, "strike": "morph"}
	if t < -0.001:
		s.merge({"anim": "windup", "winding": true, "windup_remaining": -t, "windup_duration": 0.9, "motion_action": "morph"}, true)
	elif t < free:
		s["sp"] = 1
	if t < free:
		s["hold_to"] = Vector2(px, 0)
	return s

## Nowy model zdemaskowanego, bez żadnej wcześniejszej klatki (dołączający).
func _fresh() -> void:
	_e.free()
	_e = Enemy3D.new()
	root.add_child(_e)
	_e.set("life_seed", 11)
	_e.setup("mimik")
	_e.call("gear_gone")

func _limit(fps: int) -> float:
	return 4.0 * 60.0 / fps

func _tip(side: String) -> Vector3:
	var sk: Skeleton3D = _e.get("_sk")
	var out := Vector3.ZERO
	for f in ["Index3", "Middle3", "Ring3"]:
		out += sk.global_transform * sk.get_bone_global_pose(sk.find_bone(sk.get_bone_name((_e.get("_b") as Dictionary)[side + "Hand"]) + f)).origin - _e.global_position
	return out / 3.0

## Trzymanie przez 0,5 s od klatki obrażeń (t = 0, już policzona): czy palce obu rąk są na tułowiu ofiary. Cios zaczął się wcześniej, więc bez `strike`.
func _held_on(fps: int, px: float) -> Array:
	var off := []
	for i in fps / 2:
		if i > 0:
			_steps(fps, float(i - 1) / fps, float(i) / fps, 9.0, func(t: float) -> Dictionary:
				var s := _seize(px, 9.0, t)
				s.erase("strike")
				return s)
		for side in ["Right", "Left"]:
			var p := _tip(side)
			var gap := (px * PX_M - p.x) * signf(px)
			if gap < -0.1 or gap > (0.25 if i < 3 else 0.22) or absf(p.z) > 0.2 or p.y < 0.8 or p.y > 1.65:      # ciało kończy jeszcze wypad: 0,3 px w pierwszych klatkach
				off.append("%d px, %s, %d kl./s, klatka %d: %.2f m od osi, wysokość %.2f, bok %.2f" % [int(px), side, fps, i, gap, p.y, p.z])
	return off

## Nowy model, który przejął pozę ciała kończącego wstawanie (view3d.gd: `Corpse3D.rise`, `take_corpse`), przodem w prawo.
func _risen(dt: float) -> Node3D:
	var c: Node3D = preload("res://scripts/corpse3d.gd").new()
	root.add_child(c)
	c.build("tech", "side", 11, 1.0, true)
	c.set_process(false)
	c.rise(1.0 - dt / 0.75, 0.75 - dt)
	_e.free()
	_e = Enemy3D.new()
	root.add_child(_e)
	_e.set("life_seed", 11)
	_e.set("model_path", c.model_path)
	_e.setup("mimik")
	_e.take_corpse(c, 1.0)
	return c

## Przejścia chwytu klatka po klatce (runda 1 krytyka etapu 3): dłonie i łokcie bez skoku, palce na ofierze, zapowiedź jak w grze (przemiana 0,9 s).
func _transitions() -> void:
	var bad := []
	var most := {}                                # scenariusz → największy ruch w px na 1/60 s
	var note := func(name: String, fps: int, r: Array, k := 1.0) -> void:
		if not name in most or float(most[name][0]) < float(r[0]) * fps / 60.0:
			most[name] = [float(r[0]) * fps / 60.0, "%d kl./s" % fps]
		if float(r[0]) > _limit(fps) * k:
			bad.append("%s %d kl./s: %.1f px, %s" % [name, fps, r[0], r[1]])
	for fps: int in [30, 60, 120]:
		for px: float in [0.0, 3.0, 12.0, 26.0, -12.0, -26.0]:
			_run_since(0.3, 5.0)
			note.call("chwyt i puszczenie z %d px" % int(px), fps, _steps(fps, -0.9, 1.0, -0.5, func(t: float) -> Dictionary: return _seize(px, 0.5, t)))
		for px: float in [12.0, 26.0]:
			_run_since(0.3, 5.0)
			# ofiara przeskakuje na drugą stronę w jednej chwili, a dłonie mają do niej do 52 px: tu wolno szybciej
			note.call("zmiana strony z %d px" % int(px), fps, _steps(fps, -0.9, 1.4, 0.4, func(t: float) -> Dictionary: return _seize(px if t < 0.5 else -px, 9.0, t)), 1.8)
			_fresh()                               # nowy model: na tym samym zostawał klip poprzedniego chwytu
			_steps(fps, 0.0, 1.0 / fps, 0.0, func(_t: float) -> Dictionary: return {"anim": "idle", "sp": 1, "since_reveal": 99.0, "hold_to": Vector2(px, 0)})
			_ok(absf(_tip("Right").x - px * PX_M) < 0.25 and absf(_tip("Left").x - px * PX_M) < 0.25 and String(_e.get("_clip")) == "attack",
					"dołączający, %d px, %d kl./s: trzyma ofiarę od pierwszej klatki" % [int(px), fps])
			_fresh()
			note.call("dołączający z %d px" % int(px), fps, _steps(fps, 0.0, 0.8, 0.0, func(_t: float) -> Dictionary: return {"anim": "idle", "sp": 1, "since_reveal": 99.0, "hold_to": Vector2(px, 0)}))
			_ok(absf(_tip("Right").x - px * PX_M) < 0.25 and absf(_tip("Left").x - px * PX_M) < 0.25, "dołączający, %d px, %d kl./s: trzyma ofiarę" % [int(px), fps])
			_run_since(0.3, 5.0)
			note.call("ogłuszony w chwycie z %d px" % int(px), fps, _steps(fps, -0.9, 1.0, 0.3, func(t: float) -> Dictionary: return _seize(px, 9.0, t) if t < 0.4 else {"anim": "stun"}))
			_run_since(0.3, 5.0)
			note.call("śmierć w chwycie z %d px" % int(px), fps, _steps(fps, -0.9, 1.0, 0.3, func(t: float) -> Dictionary: return _seize(px, 9.0, t) if t < 0.4 else {"anim": "death"}))
			_e.call("revive")
		# ofiara stopień wyżej albo niżej
		for y: float in [-16.0, -8.0, 8.0, 16.0]:
			for dir: float in [1.0, -1.0]:
				_run_since(0.3, 5.0)
				note.call("chwyt z 26 px, różnica wysokości %d px" % int(y), fps, _steps(fps, -0.9, 1.0, -0.5, func(t: float) -> Dictionary:
					var s := _seize(26.0 * dir, 0.5, t)
					if s.has("hold_to"):
						s["hold_to"] = Vector2(26.0 * dir, y)
					return s))
		# tuż przed kontaktem chwyta kogoś innego (dwóch graczy)
		for other: Vector2 in [Vector2(24, 16), Vector2(12, 0), Vector2(20, -16), Vector2(-25, 0)]:
			_run_since(0.3, 5.0)
			note.call("inna ofiara tuż przed kontaktem %s" % other, fps, _steps(fps, -0.9, 1.0, -0.5, func(t: float) -> Dictionary:
				var s := _seize(26.0 if t < -0.034 else other.x, 9.0, t)
				s["hold_to"] = Vector2(26, 0) if t < -0.034 else other
				return s), 1.8 if other.x < 0.0 else 1.0)
		_run_since(0.3, 5.0)
		note.call("cios i bieg", fps, _steps(fps, -0.4, 0.8, 0.0, func(t: float) -> Dictionary:
			return {"anim": "windup", "winding": true, "windup_remaining": -t, "windup_duration": 0.4, "motion_action": "jab"} if t < -0.001 else {"anim": "run", "v": 95.0, "strike": "jab"}))
	_ok(bad.is_empty(), "przejścia chwytu i ciosu, 30–120 kl./s: dłonie i łokcie bez skoku %s" % str(bad.slice(0, 4)))
	for name: String in most:
		print("[MIMIC-3D]       %s: do %.1f px na 1/60 s (%s)" % [name, most[name][0], most[name][1]])
	# palce na ofierze od kontaktu: tułów gracza sięga ok. 0,15 m od osi
	var off := []
	for px: float in [0.0, 0.05, -0.05, 3.0]:      # ofiara stoi w nim: ręce obejmują ją z przodu, a nie wiszą
		for left in [false, true]:
			if left and px > 1.0:
				continue                           # serwer odwraca go ku ofierze dalszej niż 0,1 px
			_run_since(0.3, 5.0)
			_steps(60, -0.9, 0.4, 9.0, func(t: float) -> Dictionary: return _seize(px, 9.0, t).merged({"flip": left}, true))
			for side in ["RightHand", "LeftHand"]:
				var p := _at(side)
				if absf(p.x) > 0.5 or p.x * (-1.0 if left else 1.0) < 0.0 or p.y < 0.8 or p.y > 1.65:
					off.append("%.2f px, %s: dłoń %.2f m od osi, wysokość %.2f" % [px, side, p.x, p.y])
	for px: float in [12.0, -12.0, 20.0, 26.0, -26.0]:
		_run_since(0.3, 5.0)
		_steps(60, -0.9, 0.0, 0.0, func(t: float) -> Dictionary: return _seize(px, 9.0, t))
		off.append_array(_held_on(60, px))
	_ok(off.is_empty(), "chwyt: dłonie na tułowiu ofiary od klatki obrażeń, 0–26 px, oba zwroty %s" % str(off.slice(0, 4)))
	# wstał ze zwłok: ofiarę zna dopiero 0,15 s przed kontaktem, a bywa za jego plecami (runda 3 krytyka etapu 3)
	off = []
	bad = []
	for fps: int in [30, 60, 120]:
		for px: float in [12.0, -12.0, 26.0, -26.0]:
			var c := _risen(1.0 / fps)
			var r := _steps(fps, -float(floori(0.15 * fps + 0.001) + 1) / fps, 0.0, -1.0, func(t: float) -> Dictionary: return _seize(px, 9.0, t).merged({"from_corpse": true}, true))
			off.append_array(_held_on(fps, px))
			c.free()
			print("[MIMIC-3D]       po wstaniu ze zwłok, %d px, %d kl./s: do %.1f px na 1/60 s" % [int(px), fps, float(r[0]) * fps / 60.0])
			if float(r[0]) > _limit(fps) * (1.8 if px < 0.0 else 1.0):      # za plecami: razem z obrotem całego ciała
				bad.append("%d px, %d kl./s: %.1f px, %s" % [int(px), fps, r[0], r[1]])
	_fresh()
	_ok(off.is_empty(), "wstał ze zwłok: dłonie na ofierze od klatki obrażeń, z przodu i za plecami %s" % str(off.slice(0, 4)))
	_ok(bad.is_empty(), "wstał ze zwłok: dłonie i łokcie bez skoku %s" % str(bad.slice(0, 4)))
	# zapowiedź chwytu (przemiana) z ofiarą tuż przy nim i daleko: obie dłonie nisko, żadna nie wchodzi nad hełm jak w zwykłym ciosie
	var high := 0.0
	var reach := {}
	for px: float in [0.5, 3.0, 12.0, 26.0, INF]:
		for dir: float in [1.0, -1.0]:
			_run_since(0.3, 5.0)
			var state := func(t: float) -> Dictionary: return _seize(px * dir, 9.0, t) if is_finite(px) else _seize(dir, 9.0, t).merged({"hold_to": Vector2(INF, INF), "sp": 0}, true)
			_steps(60, -0.9, -0.5, 9.0, state)
			for i in 30:
				_steps(60, -0.5 + i * DT, -0.5 + (i + 1) * DT, 9.0, state)
				high = maxf(high, maxf(_at("RightHand").y, _at("LeftHand").y))
			reach["%s%s" % ["pudło" if is_inf(px) else str(int(px)), "" if dir > 0.0 else " w lewo"]] = minf(_at("RightHand").x * dir, _at("LeftHand").x * dir)
	_ok(high < 22.0 * PX_M - 0.2, "zapowiedź chwytu w grze (przemiana): dłonie nigdy nad hełmem gracza (najwyżej %.2f m)" % high)
	_ok(reach["26"] > reach["pudło"] + 0.8 and reach["26 w lewo"] > reach["pudło w lewo"] + 0.8, "chwyt z daleka i pudło: dłonie sięgają ofiary tylko wtedy, gdy ją łapie %s" % str(reach))
	# restart misji w trakcie chwytu: nic z niego nie zostaje
	_run_since(0.3, 5.0)
	_steps(60, -0.9, 0.4, 9.0, func(t: float) -> Dictionary: return _seize(26.0, 9.0, t))
	_ctx(true, 0.0)
	_e.call("pose", DT, "idle", false, Color.WHITE)
	var sk: Skeleton3D = _e.get("_sk")
	var clean := true
	for side in ["LeftArm", "RightArm", "LeftForeArm", "RightForeArm", "LeftHand", "RightHand"]:
		clean = clean and sk.get_bone_pose_scale((_e.get("_b") as Dictionary)[side]).is_equal_approx(Vector3.ONE)
	_ok(clean and is_zero_approx(float(_e.get("_hold_w"))) and (_e.get("_hold_k") as Dictionary).is_empty(), "restart w chwycie: ręce od razu zwykłej długości, chwyt wyzerowany")

func _bend(a: String, m: String, e: String) -> float:
	return rad_to_deg((_at(m) - _at(a)).angle_to(_at(e) - _at(m)))

## Walka (raport Mimik-AAA etap 3).
func _fight() -> void:
	var jab := _wind("jab")
	var tall := 22.0 * PX_M
	# gracz rysuje się zawsze nad wrogiem, więc zapowiedź zwykłego ciosu ma wystawać ponad jego hełm
	_ok(jab[0][0].y > tall + 0.1 and jab[0][1].y < 1.5, "zwykły cios: jedna dłoń ponad hełmem gracza (%.2f m), druga niżej (%.2f m)" % [jab[0][0].y, jab[0][1].y])
	_ok(jab[1][0].x > 0.6 and jab[1][0].y < 1.6, "zwykły cios: w kontakcie dłoń przed ciałem na tułowiu ofiary (%.2f m, wysokość %.2f m)" % [jab[1][0].x, jab[1][0].y])
	# palce: po przemianie szpony
	_run_since(0.6, 5.0)
	var sk: Skeleton3D = _e.get("_sk")
	var fold := func(side: String) -> float:
		var pt := []
		for s in ["1", "2", "3"]:
			pt.append(sk.get_bone_global_pose(sk.find_bone(sk.get_bone_name((_e.get("_b") as Dictionary)[side + "Hand"]) + "Middle" + s)).origin)
		return rad_to_deg((pt[1] - pt[0]).angle_to(pt[2] - pt[1]))
	_ok(fold.call("Right") > 30.0 and fold.call("Left") > 30.0, "po przemianie palce zgięte w szpony (%.0f° i %.0f°)" % [fold.call("Right"), fold.call("Left")])
	# chwyt: z bliska łokcie zgięte, dłonie na różnych wysokościach
	for px: float in [12.0, -12.0, 26.0, -26.0]:
		for i in 40:
			_e.call("motion_context", {"disguised": false, "lit": 0.0, "grounded": true, "since_reveal": 6.0, "hold_to": Vector2(px, 0)})
			_e.call("pose", DT, "idle", px < 0.0, Color.WHITE, 0.0, 1, true, 0.0, 1)
		var bend := minf(_bend("LeftArm", "LeftForeArm", "LeftHand"), _bend("RightArm", "RightForeArm", "RightHand"))
		_ok((bend > 25.0 or absf(px) > 20.0) and _at("RightHand").y - _at("LeftHand").y > 0.2, "chwyt z %d px: łokcie zgięte (%.0f°), dłonie na różnej wysokości (%.2f m)" % [
				int(px), bend, _at("RightHand").y - _at("LeftHand").y])
	# zryw zaraz po przemianie: nogi robią kroki, gdy ręce kończą jeszcze gest
	for fps: int in [30, 60, 120]:
		var dt := 1.0 / fps
		_run_since(0.5, 5.0)
		_e.call("trigger", "attack", "morph")
		var span := {"LeftFoot": Vector2(INF, -INF), "RightFoot": Vector2(INF, -INF)}
		for i in int(0.5 * fps):
			_e.global_position.x += 110.0 * PX_M * dt
			_e.call("motion_context", {"disguised": false, "lit": 0.0, "grounded": true, "since_reveal": 0.9 + i * dt, "hold_to": Vector2(INF, INF)})
			_e.call("pose", dt, "run", false, Color.WHITE, 0.0, 1, true, 0.0, 0, false, 110.0, 110.0 * dt)
			for f in span:
				var x := _at(f).x - _at("Hips").x
				span[f] = Vector2(minf(span[f].x, x), maxf(span[f].y, x))
		_ok(span.values().all(func(v: Vector2) -> bool: return v.x < -0.2 and v.y > 0.2) and absf(span["LeftFoot"].y - span["RightFoot"].y) < 0.09,
				"zryw po przemianie, %d kl./s: obie nogi stawiają równe kroki przed ciałem i za nim %s" % [fps, span.values()])
	_e.global_position.x = 0.0
	# trafienia
	var body := _struck(0)
	var head := _struck(1)
	var heavy := _struck(2)
	_ok(head[0] > body[0] + 8.0 and body[1] > head[1] * 1.3, "trafienie w głowę szarpie głową (%.0f° i %.0f°), w tułów — tułowiem (%.2f i %.2f m)" % [head[0], body[0], body[1], head[1]])
	_ok(heavy[1] > body[1] * 1.2 and heavy[2] > 0.08 and body[2] < 0.03, "mocne trafienie odrzuca dalej (%.2f m) i cofa stopę (%.2f m)" % [heavy[1], heavy[2]])
	_ok(maxf(maxf(body[3], head[3]), heavy[3]) <= 6.0, "trafiony: głowa zostaje w strefie trafień (najdalej %.1f px od środka)" % maxf(maxf(body[3], head[3]), heavy[3]))
	_ok(int((preload("res://scripts/enemy_defs.gd").DEFS["mimik"]["death_fx"] as Dictionary)["gibs"]) <= 4, "śmierć: szczątki nie zasłaniają padającego ciała")

## Zabity po przemianie: przedramiona, nakładka i leżący plecak zostają (do etapu 1 śmierć cofała przemianę w jednej klatce).
func _death() -> void:
	_run_since(1.5, 0.0)
	var arm := _forearm()
	_e.call("die")
	for i in 30:
		_e.call("motion_context", {"disguised": false, "lit": 0.0, "grounded": true, "since_reveal": 1.5})
		_e.call("pose", DT, "death", false, Color.WHITE)
	var mats: Array = _e.get("_morph_mats")
	_ok(absf(_forearm() / arm - 1.0) < 0.03 and is_equal_approx(float((mats[0] as ShaderMaterial).get_shader_parameter("amount")), 1.0) and not _gear_mesh("backpack").visible,
			"śmierć: zwłoki zostają po przemianie (przedramię ×%.2f)" % (_forearm() / arm))
	_ok(is_zero_approx(float(_e.get("_flare"))) and not _light_on(), "śmierć: obwódka i światło gasną")
	# zabity w chwycie z 26 px: wydłużone ręce kurczą się płynnie, nie w jednej klatce (runda 3 krytyka, P2)
	_e.call("revive")
	_run_since(0.6, 5.0)
	var sk: Skeleton3D = _e.get("_sk")
	var b: Dictionary = _e.get("_b")
	var last := {}
	var jump := 0.0
	var reach := 0.0
	for i in 70:
		if i == 30:
			_e.call("die")
		_e.call("motion_context", {"disguised": false, "lit": 0.0, "grounded": true, "since_reveal": 5.0, "hold_to": Vector2(26, 0) if i < 30 else Vector2(INF, INF)})
		_e.call("pose", DT, "idle" if i < 30 else "death", false, Color.WHITE, 0.0, 1, true, 0.0, 1 if i < 30 else 0)
		for hand in ["LeftHand", "RightHand"]:
			var at := sk.global_transform * sk.get_bone_global_pose(b[hand]).origin
			if i >= 30:
				jump = maxf(jump, at.distance_to(last[hand]))
			else:
				reach = at.x - _e.global_position.x
			last[hand] = at
	_ok(reach > 1.5 and jump < 0.2 and sk.get_bone_pose_scale(b["LeftArm"]).is_equal_approx(Vector3.ONE), "śmierć w chwycie: ręce wracają płynnie (z %.2f m, najwięcej %.2f m na klatkę)" % [reach, jump])

## Wstał z ziemi (zwłoki, powalony): od pierwszej klatki bez broni, a stojący wciąż ją upuszcza.
func _from_ground() -> void:
	_e.free()
	_e = Enemy3D.new()
	root.add_child(_e)
	_e.set("life_seed", 11)
	_e.setup("mimik")
	var seen := false
	for i in 5:                                   # model stoi ukryty, póki leżące ciało udaje zwłoki
		_e.call("motion_context", {"disguised": true, "from_corpse": true, "lit": 0.0, "grounded": true})
		_e.call("pose", DT, "idle", false, Color.WHITE)
	var before := root.get_children()             # broń upuszczona wcześniej w tym teście jeszcze leży
	for i in 40:
		_e.call("motion_context", {"disguised": false, "from_corpse": true, "lit": 0.0, "grounded": true, "since_reveal": 0.6 + i * DT})
		_e.call("pose", DT, "windup", false, Color.WHITE)
		var g: Node3D = _e.get("_carry_gun")
		seen = seen or (g != null and is_instance_valid(g) and g.visible)
	for n in root.get_children():
		seen = seen or (not n in before and n != _e and n != _e.get("_gear_drop"))              # broń upuszczona do świata
	_ok(not seen, "wstał z ziemi: broń nie pojawia się w dłoniach")

func _go() -> void:
	await process_frame
	# przebrany, ciemno
	var calm := _run(4.0, true, 0.0)
	_audit_disguise()
	var gun: Node3D = _e.get("_carry_gun")
	_ok(gun != null and gun.visible and gun.get_parent() != _e.get_parent(), "przebrany: broń w dłoniach (widoczna, w modelu)")
	if gun != null:
		var sk: Skeleton3D = _e.get("_sk")
		var palm: Vector3 = sk.global_transform * Vector3(_e.call("_palm", "Right"))
		var info: Dictionary = Char3D.gun_info("m83")
		var grip: Vector3 = gun.global_transform * (info["rear"] as Vector3)
		var muzzle: Vector3 = gun.global_transform * (info["muzzle"] as Vector3)
		var fwd := _e.global_transform.basis * Vector3.RIGHT
		_ok(grip.distance_to(palm) < 0.03, "przebrany: chwyt w prawej dłoni (%.3f m)" % grip.distance_to(palm))
		var drop := grip.y - muzzle.y
		_ok(drop > 0.12 and (muzzle - grip).dot(fwd) > 0.2, "przebrany: lufa w dół i do przodu — nie celuje (spadek %.2f m)" % drop)
		var pl: Vector3 = sk.global_transform * Vector3(_e.call("_palm", "Left"))
		var axis := ((info["fore"] as Vector3) - (info["rear"] as Vector3)).normalized()
		var off := (pl - grip) - (gun.global_basis.orthonormalized() * axis) * (pl - grip).dot(gun.global_basis.orthonormalized() * axis)
		_ok(off.length() < 0.03, "przebrany: lewa dłoń na osi broni (%.3f m)" % off.length())
	_ok(calm < 0.15, "przebrany w ciemności nie oddycha (klatka %.2f°)" % calm)
	_ok(not _eyes_visible(), "przebrany w ciemności: oczy nie świecą")
	var dark_cost := _mesh_cost(_e)
	var face_dark := _face_dir()
	# snop latarki
	_run(0.5, true, 1.0)
	var glance := _face_dir()
	var yaw := deg_to_rad(Enemy3D.LOOK_YAW)
	var want := Vector3(cos(yaw) * signf(glance.x), 0.0, sin(yaw))       # w stronę światła, z twarzą lekko do kamery
	_ok(_eyes_visible() and _eyes_seen() > 0.6 and glance.distance_to(want) < 0.15, "w snopie: najpierw patrzy w światło, z głową prosto, i błyska oczami (widać %.2f, twarz %s, miało być %s)" % [_eyes_seen(), glance.snappedf(0.01), want.snappedf(0.01)])
	_ok(_eyes_spill() <= 0.1, "w snopie: połysk nie wystaje poza głowę (%.0f%% brzegu)" % (_eyes_spill() * 100.0))
	var lit := _run(4.0, true, 1.0)
	_ok(lit > 0.8, "w snopie oddycha głęboko (klatka %.2f°)" % lit)
	_ok(_eye_gap() < 0.015, "w snopie: połysk jest na twarzy (%.0f mm od niej)" % (_eye_gap() * 1000.0))
	_ok(_eyes_seen() < 0.05, "w snopie: potem odwraca twarz i połysk nie prześwieca przez głowę (%.2f)" % _eyes_seen())
	_cost_vs_player(dark_cost, _mesh_cost(_e))
	var face_lit := _face_dir()
	_ok(face_lit.z < face_dark.z - 0.3 and face_lit.y < face_dark.y, "w snopie: twarz odwrócona od kamery i opuszczona (z %.2f → %.2f, y %.2f → %.2f)" % [face_dark.z, face_lit.z, face_dark.y, face_lit.y])
	# demaskacja
	_run(0.2, false, 0.0)
	var dropped: Node3D = gun
	await create_timer(0.7).timeout             # tween upadku broni idzie w czasie gry, nie w pętli póz
	_ok(_e.get("_carry_gun") == null and dropped != null and is_instance_valid(dropped) and dropped.get_parent() == _e.get_parent(),
			"demaskacja: broń wypada z rąk do świata")
	if dropped != null and is_instance_valid(dropped):
		_ok(absf(dropped.global_position.y - (_e.global_position.y + 0.03)) < 0.02, "demaskacja: broń leży na ziemi (y %.3f)" % dropped.global_position.y)
		_ok(absf(dropped.global_basis.orthonormalized().x.y) < 0.05, "demaskacja: broń leży płasko")
	_ok(_eyes_visible(), "zdemaskowany: oczy świecą stale")
	var awake := _run(4.0, false, 0.0)
	_ok(awake > 0.15, "zdemaskowany oddycha zwyczajnie (klatka %.2f°)" % awake)
	# przemiana (M7)
	var arm0 := _forearm()
	_run_since(0.5, -1.0, "walk")
	var hand_walk0 := _hand_y()
	_run_since(0.3, 0.0)
	var face_turn := _face_dir()
	_run_since(1.2, 0.3)
	var face_after := _face_dir()
	var arm1 := _forearm()
	_ok(absf(arm1 / arm0 - 1.42) < 0.03, "przemiana: przedramiona dłuższe ×%.2f" % (arm1 / arm0))
	_ok(face_turn.angle_to(face_after) > deg_to_rad(35.0), "przemiana: głowa skręca się za daleko w szarpnięciu (%.0f°)" % rad_to_deg(face_turn.angle_to(face_after)))
	var cloth: Array = _e.get("_cloth_mats")
	_ok(not cloth.is_empty() and cloth.all(func(m): return is_equal_approx(float(m.get_shader_parameter("decay")), 1.0) and m.next_pass == null), "strój po przemianie: odbarwiona paleta bez nakładki")
	var mats: Array = _e.get("_morph_mats")
	var amount := float((mats[0] as ShaderMaterial).get_shader_parameter("amount")) if not mats.is_empty() else 0.0
	var skin := false
	for m in mats:
		skin = skin or int((m as ShaderMaterial).get_shader_parameter("mat_role")) == 1
	_ok(not mats.is_empty() and skin and is_equal_approx(amount, 1.0), "przemiana: sina skóra z żyłami w materiale skóry (%d, skóra %s, %.2f)" % [mats.size(), skin, amount])
	var eye_s := ((_e.get("_eyes") as Array)[0] as Node3D).scale.x
	_ok(eye_s > 1.2 and eye_s < 1.4, "przemiana: oczy większe, ale nie na pół twarzy (×%.2f)" % eye_s)
	_ok(_eye_gap() < 0.015 and _eyes_seen() > 0.6, "po przemianie: żar jest na twarzy (%.0f mm od niej) i widać go z kamery (%.2f)" % [_eye_gap() * 1000.0, _eyes_seen()])
	_ok(_eyes_spill() <= 0.1, "po przemianie: żar nie wystaje poza głowę (%.0f%% brzegu)" % (_eyes_spill() * 100.0))
	_audit_revealed()
	var pack := _gear_mesh("backpack")
	var lying: Node3D = _e.get("_gear_drop")
	await create_timer(0.6).timeout
	var bottom := INF
	if lying != null and is_instance_valid(lying):
		for c in lying.get_children():
			var mi := c as MeshInstance3D
			var ab: AABB = mi.global_transform * mi.mesh.get_aabb()
			bottom = minf(bottom, ab.position.y - _e.global_position.y)
	_ok(pack != null and not pack.visible and lying != null and is_instance_valid(lying) and lying.get_parent() == _e.get_parent()
			and absf(bottom) < 0.12 and absf(lying.global_position.x - _e.global_position.x) < 1.0,
			"przemiana: plecak spada z pleców i leży przy nim (spód %.2f m nad ziemią)" % bottom)
	_run_since(0.5, 2.0, "walk")
	var hand_walk1 := _hand_y()
	# od 1.7.856 Mimik w skali gracza (SPEC `scale`, wcześniej ×1,141): próg 0,1 m → 0,085 m, ten sam ułamek wzrostu
	_ok(hand_walk1 < hand_walk0 - 0.085 and hand_walk1 > 0.15, "przemiana: chód pochylony, dłonie niżej (%.2f → %.2f m), nad ziemią" % [hand_walk0, hand_walk1])
	# hitbox kontra model po wydłużeniu (enemy_defs.gd: strefa trafień `hurt_h` 22 px, zasięg ciosu 14 px od krawędzi ciała 10 px)
	var sk: Skeleton3D = _e.get("_sk")
	var b: Dictionary = _e.get("_b")
	var worst_x := 0.0
	var top := 0.0
	var low := INF
	for i in 40:
		_run_since(DT * 3.0, 2.5 + i * 0.05, "walk" if i % 2 == 0 else "idle")
		for side in ["Left", "Right"]:
			var hp := sk.global_transform * sk.get_bone_global_pose(b[side + "Hand"]).origin
			worst_x = maxf(worst_x, absf(hp.x - _e.global_position.x))
			low = minf(low, hp.y - _e.global_position.y)
		top = maxf(top, (sk.global_transform * sk.get_bone_global_pose(b["Head"]).origin).y - _e.global_position.y)
	const PXM := 1.8 / 22.0
	_ok(worst_x < (5.0 + 14.0) * PXM and low > 0.1 and top < 22.0 * PXM, "przemiana: dłonie w zasięgu ciosu (%.2f m < %.2f) i nad ziemią (%.2f m), głowa w strefie trafień (%.2f m < %.2f)" % [worst_x, 19.0 * PXM, low, top, 22.0 * PXM])
	# restart: znów przebrany
	_run(1.0, true, 0.0)
	var again: Node3D = _e.get("_carry_gun")
	_ok(again != null and again != dropped and again.visible, "ponowne przebranie (restart): nowa broń w dłoniach")
	_ok(absf(_forearm() / arm0 - 1.0) < 0.01 and pack.visible and not is_instance_valid(lying) or (lying != null and lying.is_queued_for_deletion()),
			"restart: przedramiona i plecak wracają, leżący plecak znika")
	var amount2 := float((mats[0] as ShaderMaterial).get_shader_parameter("amount")) if not mats.is_empty() else -1.0
	_ok(is_zero_approx(amount2), "restart: bez nakładki przemiany")
	_glow()
	_hold()
	_fight()
	_transitions()
	_death()
	_from_ground()
	_ok(_errors.list.is_empty(), "bez błędów skryptu %s" % [_errors.list.slice(0, 3)])
	print("[MIMIC-3D] %s (%d błędów)" % ["PASS" if _fails == 0 else "FAIL", _fails])
	quit(0 if _fails == 0 else 1)
