extends SceneTree
## Rzeźnik: skóra i detale ciała w widoku 3D (raport Rzeznik-AAA etap 4; enemy3d.gd, body_wounds.gd, enemy_ragdoll.gd `fit_skin`).
## Światło oczu tylko w zapowiedzi, na ciało i graczy, bez mgły. Obwódka ciosu ≤ 0,32. Tył ściany w materiale dwustronnym odwraca sam Godot
## (`back_faces`) — tylko u Rzeźnika, shader innych wrogów bez zmian. Rany przypięte do kości: na skórze pod trafieniem, w chodzie, ciosie i na
## zwłokach, najwyżej 3, strużki z granicą długości, po restarcie misji czysto; na fartuchu idą za płótnem ze sprężyn; stal tasaka nie krwawi.
## Para z ust: spokojna, przy niskim zdrowiu częstsza i większa, w ryku cztery gęste obłoki. Zwłoki: tasak leży na gruncie płazem do kamery i nie
## podpiera ciała, dłoń nie przeskakuje (30–240 kl./s), na równym gruncie nic nie wystaje przed jego krawędź ani w tylną ścianę; mur i stopień
## (przed krawędź najwyżej to, co jest nad ziemią, `LOW`), brzeg kałuży i inne zwłoki.
## Łańcuchy z `rzeznik_chains.py` (etap 6): siatka to jedno ciało i 109 ogniw, bez strzępów. Każde ogniwo ma jeden zestaw wag; w chodzie, szarży,
## ciosie, ogłuszeniu i na zwłokach sąsiednie bryły się stykają, ogniwo zostaje w granicy skrótu `LINK_FLAT`, a pod skórą jest ich najwyżej tyle, ile
## pozwalają `LINK_SUNK` (w całym ruchu) i `LINK_DIP` (w jednej klatce).
##   PART=corpse,wounds — wybrane części (PARTS).
##   godot --headless --fixed-fps 60 --path prototype -s tools/test_rzeznik_skin.gd     → ostatni wiersz: [RZEZNIK-SKIN] PASS / FAIL
const Enemy3D := preload("res://scripts/enemy3d.gd")
const BodyWounds := preload("res://scripts/body_wounds.gd")
const SkinHull := preload("res://scripts/skin_hull.gd")
const Ragdoll := preload("res://scripts/enemy_ragdoll.gd")
const Char3D := preload("res://scripts/char3d.gd")
const Level3D := preload("res://scripts/level3d.gd")
const PARTS := ["shaders", "eyes", "wounds", "cloth", "breath", "corpse", "corpse_wall", "corpse_edge", "corpse_prop", "tired", "chains"]
const PX := 1.8 / 22.0
const DT := 1.0 / 60.0
const EDGE := 13.0                          ## px: brzeg hitboxa — tam widok podaje punkt trafienia
const BLADE_UP := 0.04                      ## m: najwyżej tyle tasak zwłok nad gruntem
const TRUNK_UP := 0.25                      ## m: najwyżej tyle nad gruntem najniższy punkt klatki i każdego barku (ręka pod ciałem unosiła je wyżej)…
const LOW := 0.6                            ## m nad gruntem: przy murze niżej ciało leży, wyżej stoi oparte (`_deep`)
const BACK := Level3D.DEPTH_BACK - 0.3 + ENEMY_Z      ## m od wroga do lica tylnej ściany (płyta o grubości 0,3 m kończy się w DEPTH_BACK)
const HIPS_UP := 0.45                       ## …i bioder: po śmierci w szarży nogi zostają podkurczone i biodra leżą wyżej (0,39; w etapie 3 0,41)
const FLAT := 0.7                           ## najmniejsza składowa z normalnej płazu tasaka
const ENEMY_Z := 0.3                        ## m: modele wrogów przed płaszczyzną gry (view3d.gd ENEMY_Z)
const WADE := 0.38                          ## m: brodzenie w oleju (Level3D WADE)
const TURN_MAX := 14.5                      ## rad/s: najszybszy obrót dłoni z tasakiem na zwłokach (bez ograniczenia przy murze do 113)
const BENT := 0.1                           ## …a zabity we śnie i pod niskim stropem pada na podkulone nogi: klatka i barki tyle wyżej…
const HIPS_BENT := 0.85                     ## …i biodra (0,80; w etapie 3 tak samo)
const HIPS_DECK := 0.95                    ## …a pod kładką 2 kafle nad gruntem jeszcze niżej schylony (0,91; w etapie 3 0,92)
const DECK_LEAP := 18.0                    ## m/s: …i dłoń do 17,5 (w etapie 3 do 35)
const CLAWS := 0.15                        ## m: tyle ręka oparta wyżej niż LOW (pazury na wierzchu stopnia) może wejść w tylną ścianę (0,10)
const BODY_IN := 0.2                       ## m: najwyżej tyle skóra ciała leżącego pod murem w nim
const CLAWS_WALL := 0.05                   ## …a przy wysokim murze ramię z tasakiem (0,03)
const CLAW_LATE := 0.15                    ## m: dłoń z pazurami ciała wypchniętego z muru dopiero w kadrze w tylnej ścianie (0,11)
const SETTLED := 6.0                       ## m/s w świecie: najszybszy ruch ciała, które wchodzi w kadr z fizyką dołączoną dopiero wtedy
const PAST := 0.02                         ## m: …i tyle skóra leżącego przy murze przed krawędź gruntu (0,01)
const BENT_LIM := {"trunk": TRUNK_UP + BENT, "hips": HIPS_BENT, "jerk": WALL_LEAP, "thigh": false}      ## granice `_lies`: sen i niski strop…
const DECK_LIM := {"trunk": TRUNK_UP + BENT, "hips": HIPS_DECK, "jerk": WALL_LEAP, "thigh": false, "leap": DECK_LEAP, "claws": 0.1}      ## …kładka (pazury w ścianie do 0,08)…
const BARE_LIM := {"stał": {"trunk": 0.3}, "szarża": {"trunk": 0.3, "hips": 0.6, "pitch": 40.0}, "sen": {"trunk": 0.35, "hips": HIPS_BENT, "pitch": 50.0, "top": 0.8, "jerk": WALL_LEAP, "thigh": false}}      ## …i sam klip, bez fizyki
const REST_GAP := 0.06                      ## m: najwyżej tyle nad stopniem albo gruntem najniższy punkt broni albo pięści przy stopniu
const TOP_MAX := 0.6                        ## m: najwyżej tyle rękojeść z łańcuszkiem na zwłokach (tasak do góry nogami: 0,99)
const HOVER := 0.15                         ## m: najwyżej tyle najniższa skóra zwłok nad gruntem, gdy padają samym klipem (uniesione tasakiem: 0,69)
const THIGH := 0.30                         ## m: najmniej tyle od kości dłoni do osi uda (przez udo: 0,12)
const LATE_TIP := 15.0                      ## m/s: najszybszy ruch czubka względem barku od tej chwili (przeskok ze stopnia na grunt: 21–35)
const LATE := 1.2                          ## s od śmierci: ciało prawie leży
const LEAP_MAX := 15.0                      ## m/s: najszybszy ruch dłoni z tasakiem i łokcia względem barku od pierwszej klatki upadku (w etapie 3 do 42)…
const WALL_LEAP := 25.0                     ## …a łokcia przy murze, stopniu i pod niskim stropem (prawie prosta ręka zgina się tam w jednej klatce; w etapie 3 dłoń do 62)
const DIVE := -0.01                         ## m: najniżej tyle tasak w którejkolwiek klatce upadku (stal nie podpiera ciała: bez IK ręki do −0,24)
const DIVE_FAST := -0.025                   ## …a w 120 i 144 kl./s w pierwszych 0,05 s po ciosie (0,02), zanim ręka przejmie ostrze (REST_BLADE_LIFT)
const HULL_OFF := 0.015                     ## m modelu: tyle punkt otoczki z pliku może odstawać od skóry…
const HULL_LOOSE := 0.07                    ## …najwyżej taka część punktów (w miejscach po strzępach starej siatki)
const HULL_CELL := 0.03                     ## m modelu: komórka wyszukiwania trójkątów skóry
const LINKS := 109                          ## ogniwa: pierś 11, biodra 34 i 28, nadgarstki po 18 (`rzeznik_chains.py`)
const LINK_POINTS := 24                     ## wierzchołki jednego ogniwa po scaleniu szwów UV
const LINK_TILE := Rect2(187.0 / 2048.0, 1329.0 / 2048.0, 176.0 / 2048.0, 176.0 / 2048.0)      ## kafel stali w atlasie ciała
const LINK_NEAR := 0.046                    ## m modelu: sąsiednie ogniwa łańcucha (odstęp 0,037, długość 0,050)…
const LINK_TOUCH := 0.0003                  ## m modelu: bliżej niż tyle bryły ogniw uznajemy za stykające się (dokładność `_apart`)
const LINK_FLAT := 0.7                      ## …i tyle długości ma mieć w ruchu każde ogniwo (z wagami dłoni i ud spłaszczało się do 42%)
const LINK_END := 0.008                     ## m modelu: środek ogniwa na końcu łańcucha od skóry (wchodzi w klamrę albo węzeł)
const LINK_END_MOVE := 0.08                 ## …a w ruchu od najbliższego wierzchołka skóry: w szarży skóra pod węzłem odjeżdża (< 1 px w grze); przypięcie końca do niej rwało łańcuch o 13–80 mm
const UV_EDGE := 100.0                      ## px atlasu: najdłuższy bok trójkąta ciała (95; łata z rogiem poza atlasem miała 1570)
const LINK_SUNK := 0.16                     ## najwyżej taka część próbek jednego łańcucha w jednym ruchu głębiej niż LINK_DEEP pod skórą albo fałdą (0,14 w szarży)
const LINK_DIP := 0.45                      ## …a w pojedynczej klatce najwyżej taka część łańcucha (szczyt szarży 0,43: 15 mm to 0,4 px w grze)
const LINK_DEEP := -0.015                   ## m modelu
const LINK_SEEN := 0.003                    ## m modelu: ogniwo, które nigdzie nie wystaje ponad materiał o tyle, jest niewidoczne…
const LINK_RUN := 3                         ## …i w chodzie, spoczynku, zapowiedzi i ciosie tylu z rzędu najwyżej może brakować (z wagą miednicy 5)
const LINK_RUN_FAST := 10                   ## …a w szarży, śnie, ogłuszeniu i na zwłokach, gdzie spodnie się marszczą, tylu
const OPEN_MAX := 60                        ## otwarte krawędzie skóry (ze strzępami 1524)
const BLEED := "pin_at"                     ## uniform shadera z ranami (body_wounds.gd `FN`)
## Błąd skryptu przerywa część testu bez FAIL — liczony osobno.
class Errors extends Logger:
	var seen: Array[String] = []
	func _log_error(_function: String, file: String, line: int, code: String, rationale: String, _editor: bool, type: int, _traces: Array[ScriptBacktrace]) -> void:
		if type == Logger.ERROR_TYPE_SCRIPT:
			seen.append("%s:%d %s %s" % [file.get_file(), line, code, rationale])

var _errors := Errors.new()
var _fails := 0
var _frames := 0
var _seq := 0
var _hp := 1.0                              ## zdrowie z ostatniej klatki: samo nie wraca (powrót do pełnego to restart misji i czyści rany)

func _ok(cond: bool, msg: String) -> void:
	print("[RZEZNIK-SKIN] %s  %s" % ["PASS" if cond else "FAIL", msg])
	if not cond:
		_fails += 1

func _make(kind := "rzeznik", life := 11) -> Node3D:
	var e: Node3D = Enemy3D.new()
	root.add_child(e)
	e.set("life_seed", life)
	if not e.setup(kind):
		_ok(false, "setup " + kind)
	_seq = 0
	_hp = 1.0
	return e

## Jedna klatka jak w view3d.gd `_sync_enemies`; zwraca zdarzenia efektów.
func _step(e: Node3D, anim: String, flip := false, vx := 0.0, extra := {}, dt := DT) -> Array:
	var info := {"grounded": true, "alive": true, "hit_seq": _seq, "hit_at": Vector2.ZERO, "hit_from": 1, "hp_frac": _hp}
	info.merge(extra, true)
	_hp = float(info["hp_frac"])
	e.position.x += vx * PX * dt
	e.motion_context(info)
	e.track_hits(info)
	e.pose(dt, anim, flip, Color.WHITE, 0.0, 1, true, 0.0, int(extra.get("sp", 0)), false, absf(vx), absf(vx) * dt)
	return e.take_fx()

func _go(e: Node3D, anim: String, secs: float, flip := false, vx := 0.0, extra := {}) -> Array:
	var out: Array = []
	for i in int(round(secs / DT)):
		out.append_array(_step(e, anim, flip, vx, extra))
	return out

func _windup(e: Node3D, left: float, flip := false) -> void:
	_step(e, "windup", flip, 0.0, {"winding": true, "windup_duration": 0.8, "windup_remaining": left})

func _mat(e: Node3D, surface: int) -> ShaderMaterial:
	return (e.get("_mats") as Array)[surface]

func _hand(e: Node3D) -> Transform3D:
	var sk: Skeleton3D = e.get("_sk")
	return sk.global_transform * sk.get_bone_global_pose(int((e.get("_blade") as Array)[0]))

## Skóra ciała (powierzchnia 0) w bieżącej pozie, świat (m); `only` — same te wierzchołki.
func _skin(e: Node3D, only := PackedInt32Array()) -> PackedVector3Array:
	var sk: Skeleton3D = e.get("_sk")
	var mi: MeshInstance3D = e.get("_mesh")
	var arr := mi.mesh.surface_get_arrays(0)
	var vs: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
	var bs: PackedInt32Array = arr[Mesh.ARRAY_BONES]
	var ws: PackedFloat32Array = arr[Mesh.ARRAY_WEIGHTS]
	@warning_ignore("integer_division")
	var per := bs.size() / vs.size()
	var xf: Array[Transform3D] = []
	for k in mi.skin.get_bind_count():
		var b := mi.skin.get_bind_bone(k)
		if b < 0:
			b = sk.find_bone(mi.skin.get_bind_name(k))
		xf.append(sk.global_transform * sk.get_bone_global_pose(b) * mi.skin.get_bind_pose(k))
	var out := PackedVector3Array()
	for v in (Array(only) if not only.is_empty() else range(vs.size())):
		var p := Vector3.ZERO
		for j in per:
			var w := ws[v * per + j]
			if w > 0.0:
				p += (xf[bs[v * per + j]] * vs[v]) * w
		out.append(p)
	return out

func _pin_n(e: Node3D) -> int:
	var n: Variant = _mat(e, 0).get_shader_parameter("pin_n")
	return 0 if n == null else int(n)

func _pin(e: Node3D, i: int) -> Vector3:
	var at := (_mat(e, 0).get_shader_parameter(BLEED) as PackedVector4Array)[i]
	return Vector3(at.x, at.y, at.z)

## Wierzchołki skóry najbliżej ran (parametry shadera ciała) w bieżącej pozie.
func _pin_vertices(e: Node3D) -> PackedInt32Array:
	var skin := _skin(e)
	var out := PackedInt32Array()
	for i in _pin_n(e):
		var p := _pin(e, i)
		var best := 0
		for v in skin.size():
			if skin[v].distance_squared_to(p) < skin[best].distance_squared_to(p):
				best = v
		out.append(best)
	return out

## Największa odległość ran od swoich wierzchołków skóry, m: rana, która przeskoczy na inną część ciała, też jest daleko.
func _off_skin(e: Node3D, own: PackedInt32Array) -> float:
	var skin := _skin(e, own)
	var worst := 0.0
	for i in own.size():
		worst = maxf(worst, skin[i].distance_to(_pin(e, i)))
	return worst

func _process(_delta: float) -> bool:
	_frames += 1
	if _frames < 3:
		return false
	if _frames == 3:
		_run()
	return false

func _run() -> void:
	OS.add_logger(_errors)
	var only := PackedStringArray()
	for part in OS.get_environment("PART").split(",", false):
		only.append(part.strip_edges())
		_ok(part.strip_edges() in PARTS, "część testu „%s”" % part.strip_edges())
	for part: String in PARTS:
		if only.is_empty() or part in only:
			await call("_" + part)
	_ok(_errors.seen.is_empty(), "bez błędów skryptu %s" % [_errors.seen.slice(0, 3)])
	print("[RZEZNIK-SKIN] %s" % ("PASS" if _fails == 0 else "FAIL (%d)" % _fails))
	quit(0 if _fails == 0 else 1)

## Kod shadera: rany tylko na ciele Rzeźnika, podwójne odwrócenie normalnej usunięte tylko u niego i u Kapłana (`test_kaplan.gd`).
func _shaders() -> void:
	var e := _make()
	var body := _mat(e, 0).shader.code
	var steel := _mat(e, 1).shader.code
	_ok(BLEED in body and not BLEED in steel and (e.get("_wound_mats") as Array) == [_mat(e, 0)], "rany w shaderze ciała, a nie tasaka")
	_ok(not "wound_n" in body and not "//WOUND" in body + steel, "bez ran w UV i bez niewypełnionych miejsc w shaderze")
	_ok(not Enemy3D.BACK_FLIP in body and not Enemy3D.BACK_FLIP in steel and "cull_disabled" in body, "tył fartucha i spodni: normalną odwraca sam Godot")
	_ok(Enemy3D.BACK_FLIP in Enemy3D.SHADER, "blok odwracania jest w szablonie")
	e.free()
	var other := []
	for kind: String in Enemy3D.SPEC:
		if not kind in ["rzeznik", "kaplan"] and (Enemy3D.SPEC[kind] as Dictionary).has("back_faces"):
			other.append(kind)
	for kind in ["wolek", "skoczek", "trzosek", "slepiec"]:
		var o := _make(kind)
		for m: ShaderMaterial in o.get("_mats"):
			if not Enemy3D.BACK_FLIP in m.shader.code:
				other.append(kind + " (shader)")
		o.free()
	_ok(other.is_empty(), "shader innych wrogów bez zmian %s" % [other])
	_ok(not (Enemy3D._muzzle_cache as Dictionary).has("rzeznik") and (Enemy3D._wound_cache as Dictionary).has("rzeznik"), "dane skóry gotowe po budowie, bez liczenia pyska czworonoga")

func _eyes() -> void:
	var e := _make()
	var light: OmniLight3D = e.get("_eye_light")
	e.eye_light_layers(2, 4)
	_ok(light.light_volumetric_fog_energy == 0.0, "światło oczu bez mgły")
	_ok(light.light_cull_mask & 2 == 0 and light.light_cull_mask & 4 == 4 and ((e.get("_mesh") as MeshInstance3D).layers & light.light_cull_mask) != 0,
			"świeci na ciało i graczy, a nie na mapę")
	var lit := []
	for c in [["idle", 0.0, {}], ["walk", 60.0, {}], ["sleep", 0.0, {}], ["walk", 190.0, {"sp": 2}], ["idle", 0.0, {"sp": 4}], ["idle", 0.0, {"sp": 5}]]:
		_go(e, "idle", 1.0)
		for i in 40:
			_step(e, c[0], false, c[1], c[2])
			if i > 20 and light.visible:
				lit.append(c)
				break
	_ok(lit.is_empty(), "poza zapowiedzią światło zgaszone %s" % [lit])
	_go(e, "idle", 0.5)
	for flip in [false, true]:
		var tag := "w lewo" if flip else "w prawo"
		for kind in ["cleave", "charge_butcher"]:
			_go(e, "idle", 1.0, flip)
			var hot := 0.0
			var flare := 0.0
			var blade := 0.0
			for f in 48:
				_step(e, "windup", flip, 0.0, {"winding": true, "windup_duration": 0.8, "windup_remaining": 0.8 - f * DT, "motion_action": kind, "sp": int(kind != "cleave")})
				for pt: Vector3 in (e.get("_blade") as Array)[3]:
					blade = maxf(blade, (_hand(e) * pt).distance_to(light.global_position) if light.light_energy > 1.0 else 0.0)
				hot = maxf(hot, light.light_energy if light.visible else 0.0)
				flare = maxf(flare, float(_mat(e, 0).get_shader_parameter("flare")))
			var head := _bone(e, "Head").origin
			_ok(hot > 1.0 and (light.global_position.x - head.x) * (-1.0 if flip else 1.0) > 0.2 and light.global_position.z > head.z, "%s (%s): w zapowiedzi świeci (%.1f) sprzed twarzy, od strony kamery" % [tag, kind, hot])
			if kind == "cleave":                 # w zapowiedzi szarży tasak jest cofnięty za plecy
				_ok(blade > 1.5 and light.omni_range > blade * 1.05, "%s: światło oczu sięga tasaka nad głową: %.2f m, zasięg %.2f m" % [tag, blade, light.omni_range])
			_ok(flare >= 0.28 and flare <= 0.32, "%s (%s): obwódka ciosu %.2f (0,28–0,32)" % [tag, kind, flare])
	e.free()

func _bone(e: Node3D, name: String) -> Transform3D:
	var sk: Skeleton3D = e.get("_sk")
	return sk.global_transform * sk.get_bone_global_pose(int((e.get("_b") as Dictionary)[name]))

func _wounds() -> void:
	for flip in [false, true]:
		var sgn := -1.0 if flip else 1.0
		var tag := "w lewo" if flip else "w prawo"
		var e := _make()
		_go(e, "idle", 0.5, flip)
		var high := 0.0
		var front := INF
		for h in [36.0, 24.0, 12.0]:
			_seq += 1
			_step(e, "idle", flip, 0.0, {"hit_at": Vector2(EDGE * sgn, -h), "hit_from": int(sgn), "hp_frac": 0.8})
			var p := (_mat(e, 0).get_shader_parameter(BLEED) as PackedVector4Array)[_pin_n(e) - 1]
			high = maxf(high, absf(p.y - h * PX))
			front = minf(front, p.z)
		_ok(_pin_n(e) == 3 and high < 0.2, "%s: trzy trafienia — trzy rany, wysokość ±%.2f m" % [tag, high])
		_ok(front > 0.0, "%s: rany od strony kamery (z od %.2f m)" % [tag, front])
		var r0 := (_mat(e, 0).get_shader_parameter(BLEED) as PackedVector4Array)[0].w
		var own := _pin_vertices(e)
		var worst := _off_skin(e, own)
		for f in 45:
			_step(e, "walk", flip, 60.0 * sgn, {"hp_frac": 0.8})
			worst = maxf(worst, _off_skin(e, own))
		for f in 48:
			_windup(e, 0.8 - f * DT, flip)
			worst = maxf(worst, _off_skin(e, own))
		e.trigger("attack", "cleave")
		for f in 60:
			_step(e, "idle", flip, 0.0, {"hp_frac": 0.1})
			worst = maxf(worst, _off_skin(e, own))
		var r1 := (_mat(e, 0).get_shader_parameter(BLEED) as PackedVector4Array)[0].w
		var run := (_mat(e, 0).get_shader_parameter("pin_down") as PackedVector4Array)[0].w
		_ok(worst < 0.01, "%s: w chodzie, zapowiedzi i ciosie rany na skórze (najwyżej %.3f m)" % [tag, worst])
		_ok(r1 > r0 * 1.15 and run > 1.0, "%s: przy niskim zdrowiu rana większa (%.3f → %.3f m), strużka %.1f promienia" % [tag, r0, r1, run])
		for i in 6:
			_seq += 1
			_step(e, "idle", flip, 0.0, {"hit_at": Vector2(EDGE * sgn, -34.0 + 4.0 * i), "hit_from": int(sgn), "hp_frac": 0.1})
		_ok(_pin_n(e) == BodyWounds.MAX, "%s: po dziewięciu trafieniach %d rany" % [tag, BodyWounds.MAX])
		_seq += 1
		_step(e, "idle", flip, 0.0, {"alive": false, "hp_frac": 0.0, "hit_at": Vector2(EDGE * sgn, -20.0), "hit_from": int(sgn)})
		e.die(sgn)
		e.corpse_hold = 60.0
		worst = 0.0
		for f in 150:
			_step(e, "death", flip, 0.0, {"alive": false, "hp_frac": 0.0})
			worst = maxf(worst, _off_skin(e, own))
		_ok(_pin_n(e) == 3 and worst < 0.01, "%s: na zwłokach rany na skórze (najwyżej %.3f m)" % [tag, worst])
		_ok(_mat(e, 1).get_shader_parameter(BLEED) == null, "%s: tasak bez danych ran" % tag)
		e.revive()
		_ok(_pin_n(e) == 0, "%s: po ożywieniu bez ran" % tag)
		e.free()
		_barrage(flip)
	var c := _make()
	_ok((c.call("_wound_data") as Dictionary).has("weights"), "wagi skóry zapamiętane przy budowie modelu (bez odczytu siatki z karty graficznej przy trafieniu)")
	_go(c, "idle", 0.5)
	var hit := INF
	var t := 0
	for h in [36.0, 24.0, 12.0]:                 # najszybsze z trzech: zajęty komputer nie wywraca testu, a odczyt siatki spowolniłby każde
		t = Time.get_ticks_usec()
		c.add_wound(Vector2(EDGE, -h))
		hit = minf(hit, (Time.get_ticks_usec() - t) / 1000.0)
	t = Time.get_ticks_usec()
	for i in 200:
		c.call("_pins_update", 0.0)
	var each := (Time.get_ticks_usec() - t) / 200000.0
	_ok(_pin_n(c) == BodyWounds.MAX and hit < 8.0 and each < 0.4, "koszt: trafienie %.2f ms, trzy rany w klatce %.3f ms" % [hit, each])
	c.free()
	_twins()

## Wierzchołki o wspólnym UV (szew, lustrzane wyspy) leżą nieraz na innych częściach ciała: rana idzie za trafionym, nie za pierwszym z tym UV.
func _twins() -> void:
	var e := _make()
	_go(e, "idle", 0.2)
	var data: Dictionary = e.call("_wound_data")
	var rest: PackedVector3Array = data["rest"]
	var uvs: PackedVector2Array = data["uv"]
	var first := {}
	for i in uvs.size():
		if not first.has(uvs[i]):
			first[uvs[i]] = i
	var bad := []
	var far := 0
	for b: Array in data["binds"]:
		var numbers: PackedInt32Array = b[7]
		for j in numbers.size():
			if ((b[6] as Transform3D) * rest[numbers[j]]).distance_to((b[2] as PackedVector3Array)[j]) > 0.0001:
				bad.append(numbers[j])
			far += int(rest[numbers[j]].distance_to(rest[first[(b[3] as PackedVector2Array)[j]]]) > 0.05)
	_ok(bad.is_empty() and far > 0, "próbki ran znają numer swojego wierzchołka (%d ma bliźniaka UV ponad 5 cm dalej)" % far)
	# każda kula z gęstej siatki: rana po klatce tam, gdzie trafiła (bliźniak przenosił ją o 0,1–2,3 m)
	var worst := 0.0
	var aside := 0.0
	var made := 0
	var steel := 0                             # rany przypięte do ogniw łańcuchów, a nie do skóry pod nimi
	for x in range(-10, 11, 2):
		for y in range(2, 44, 1):
			e.call("_clear_pins")
			if e.add_wound(Vector2(x, -y)):
				made += 1
				steel += int(LINK_TILE.has_point(e.get("last_wound_uv")))
				var at: Vector3 = ((e.get("_pins") as BodyWounds)._list[0] as Dictionary)["at"]
				var bone := int(((e.get("_pins") as BodyWounds)._list[0] as Dictionary)["bone"])
				var sk: Skeleton3D = e.get("_sk")
				var p0 := sk.global_transform * sk.get_bone_global_pose(bone) * at
				e.call("_pins_place")
				worst = maxf(worst, p0.distance_to(_pin(e, 0)))
				var off := _pin(e, 0) - e.global_position - Vector3(x * Enemy3D.WOUND_IN, y, 0.0) * PX
				aside = maxf(aside, Vector2(off.x, off.y).length())
	_ok(made > 440 and worst < 0.01 and aside < 0.42, "%d z 462 trafień zostawia ranę (reszta mija ciało): rana na wybranej skórze (%.3f m), najdalej %.2f m od toru kuli" % [made, worst, aside])
	_ok(steel == 0, "rana na skórze, a nie na ogniwie łańcucha (na ogniwach %d z %d)" % [steel, made])      # z samej głównej kości 0,47 i 0,54
	e.free()

## Setka kul: strużki nie rosną bez końca. Restart misji (żywy, znów pełne zdrowie) czyści rany, a następna kula robi nową. Kule w plecy.
func _barrage(flip: bool) -> void:
	var sgn := -1.0 if flip else 1.0
	var tag := "w lewo" if flip else "w prawo"
	var e := _make()
	_go(e, "idle", 0.3, flip)
	for i in 100:
		_seq += 1
		for f in 8:
			_step(e, "idle", flip, 0.0, {"hit_at": Vector2(EDGE * sgn, -34.0 + float(i * 7 % 26)), "hit_from": int(sgn), "hp_frac": 1.0 - 0.0095 * (i + 1)})
	var longest := 0.0
	for i in BodyWounds.MAX:
		longest = maxf(longest, (_mat(e, 0).get_shader_parameter("pin_down") as PackedVector4Array)[i].w * (_mat(e, 0).get_shader_parameter(BLEED) as PackedVector4Array)[i].w)
	_ok(longest > 0.3 and longest < 0.75, "%s: po stu kulach najdłuższa strużka %.2f m" % [tag, longest])
	_step(e, "sleep", flip, 0.0, {"hp_frac": 1.0})
	_ok(_pin_n(e) == 0, "%s: po restarcie misji bez ran" % tag)
	for h in [34.0, 24.0, 12.0]:
		_seq += 1
		_step(e, "idle", flip, 0.0, {"hit_at": Vector2(-EDGE * sgn, -h), "hit_from": -int(sgn), "hp_frac": 0.8})
	var n := _pin_n(e)
	var behind := 0
	for i in n:
		behind += 1 if (_pin(e, i).x - e.global_position.x) * sgn < 0.1 else 0
	_ok(n >= 2 and behind == n and _off_skin(e, _pin_vertices(e)) < 0.01, "%s: trzy kule w plecy — %d rany, z tyłu %d" % [tag, n, behind])
	e.free()

## Fartuch prowadzą sprężyny po pozie z kodu: rana na nim idzie za płótnem, a nie za kośćmi sprzed sprężyn — w marszu i na zastygłych zwłokach.
func _cloth() -> void:
	var was: bool = Char3D.braid_spring
	Char3D.braid_spring = true
	var e := _make()
	Char3D.braid_spring = was
	var m := {"off": 0.0, "sway": 0.0, "own": PackedInt32Array(), "n": 0}
	var sk: Skeleton3D = e.get("_sk")
	var seen := {}
	sk.skeleton_updated.connect(func() -> void:
		if (m["own"] as PackedInt32Array).is_empty():
			if _pin_n(e) > 0 and m["n"] > 0:
				m["own"] = _pin_vertices(e)
			if (m["own"] as PackedInt32Array).is_empty():
				return
		seen["at"] = _skin(e, m["own"])[0]
		seen["pin"] = _pin(e, 0))
	var from := 999
	for f in 240:
		var hit := {}
		if f >= 30 and f < from:                 # strzela w wysokość rąbka, aż kula trafi w płótno, a nie w nogę przed nim
			hit = {"hp_frac": 1.0}
			if f % 2 == 1:
				_seq += 1
				hit = {"hit_at": Vector2(EDGE, -8.0), "hit_from": 1, "hp_frac": 0.9}
		_step(e, "walk", false, 60.0, hit)
		var pins: Array = e.get("_pin_skin")
		if from == 999 and not pins.is_empty():
			var cloth := 0.0
			for q: Array in pins[0]:
				cloth += float(q[2]) if sk.get_bone_name(q[0]).begins_with("apron") else 0.0
			if cloth > 0.8:
				from = f + 1
				m["n"] = 1
			else:
				m["own"] = PackedInt32Array()
		elif from == 999:
			m["own"] = PackedInt32Array()
		var still: Vector3 = _skin(e, m["own"])[0] if f > from + 2 else Vector3.ZERO
		await process_frame
		if f > from + 2:
			m["off"] = maxf(m["off"], (seen["at"] as Vector3).distance_to(seen["pin"]))
			m["sway"] = maxf(m["sway"], (seen["at"] as Vector3).distance_to(still))
	_ok(from < 200 and float(m["sway"]) > 0.05 and float(m["off"]) < 0.01, "rana na fartuchu w marszu: płótno odchyla się o %.2f m, rana od niego o %.3f m" % [m["sway"], m["off"]])
	e.die(1.0)
	e.corpse_hold = 60.0
	m["off"] = 0.0
	for f in 200:
		_step(e, "death", false, 0.0, {"alive": false, "hp_frac": 0.0})
		await process_frame
		m["off"] = maxf(m["off"], (seen["at"] as Vector3).distance_to(seen["pin"]))
	_ok(bool(e.get("_death_rest")) and float(m["off"]) < 0.01, "rana na fartuchu zwłok, także zastygłych: %.3f m od płótna" % m["off"])
	e.free()

func _puffs(list: Array) -> Array:
	return list.filter(func(x: Dictionary) -> bool: return String(x["ev"]) == "breath")

func _breath() -> void:
	var e := _make()
	e.set("fx_on", true)
	var calm := _puffs(_go(e, "idle", 9.0))
	var hurt := _puffs(_go(e, "idle", 9.0, false, 0.0, {"hp_frac": 0.1}))
	var ks := func(list: Array) -> float: return list.reduce(func(m: float, x: Dictionary) -> float: return maxf(m, float(x["k"])), 0.0)
	_ok(calm.size() >= 2 and calm.size() <= 4 and hurt.size() >= 2 * calm.size() and ks.call(hurt) > 1.4 * ks.call(calm),
			"para: spokojny %d obłoczki w 9 s (%.2f), ranny %d (%.2f)" % [calm.size(), ks.call(calm), hurt.size(), ks.call(hurt)])
	_ok(calm.all(func(x: Dictionary) -> bool: return not x.has("jet")), "spokojny wydech bez podmuchu")
	_go(e, "idle", 1.0, false, 0.0, {"hp_frac": 1.0})
	for rate in [30.0, 60.0, 144.0]:
		e.trigger("attack", "butcher_roar")
		var jets := 0
		var ahead := INF
		var below := INF
		for f in int(rate):
			for ev in _puffs(_step(e, "idle", false, 0.0, {}, 1.0 / rate)):
				if float(ev.get("jet", 0.0)) > 0.0:
					jets += 1
					var m: Vector3 = e.mouth_world()
					var eyes: Array = e.get("_eyes")
					ahead = minf(ahead, m.x - _bone(e, "Head").origin.x)
					below = minf(below, (eyes[0] as Node3D).global_position.y - m.y)
		_ok(jets == 4 and ahead > 0.3 and below > 0.18, "ryk w %.0f kl./s: %d gęste obłoki z ust (%.2f m przed głową, %.2f m pod oczami)" % [rate, jets, ahead, below])
		_go(e, "idle", 0.5)
	_step(e, "idle", true)
	_go(e, "idle", 0.5, true)
	e.trigger("attack", "butcher_roar")          # ryk na gracza za plecami: ciało odwraca się dopiero po ćwierci gestu
	var wrong := 0
	var sides := {}
	for f in 45:
		for ev in _puffs(_step(e, "idle", false)):
			var side := signf((e.mouth_world() as Vector3).x - _bone(e, "Head").origin.x)
			sides[side] = true
			wrong += 1 if float(ev.get("dir", 0.0)) != side else 0
	_ok(wrong == 0 and sides.size() == 2, "ryk z odwróceniem: obłoki lecą od ust w stronę, w którą patrzy głowa (źle: %d)" % wrong)
	_step(e, "idle", true)
	_go(e, "idle", 0.5, true)
	_ok((e.mouth_world() as Vector3).x < _bone(e, "Head").origin.x - 0.3, "w lewo usta też z przodu głowy")
	_ok(_puffs(_go(e, "walk", 2.0, true, -60.0)).size() >= 1, "w chodzie paruje")
	e.free()

## Cała powierzchnia broni w przestrzeni kości dłoni, punkty co ok. 8 cm: skrajne punkty z gry nie widzą środka ostrza.
var _steel_points := PackedVector3Array()
func _steel(e: Node3D) -> PackedVector3Array:
	if _steel_points.is_empty():
		var mesh: MeshInstance3D = e.get("_mesh")
		var arrays := mesh.mesh.surface_get_arrays(int(Enemy3D.SPEC["rzeznik"]["death_blade"]["surface"]))
		var at: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
		var index: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
		var to_bone := mesh.skin.get_bind_pose((arrays[Mesh.ARRAY_BONES] as PackedInt32Array)[0]) \
				* Enemy3D._transform_under(e.get("_sk"), e.get("_model")).affine_inverse() * Enemy3D._transform_under(mesh, e.get("_model"))
		var seen := {}
		for i in range(0, index.size(), 3):
			var a := to_bone * at[index[i]]
			var b := to_bone * at[index[i + 1]]
			var c := to_bone * at[index[i + 2]]
			var n := ceili(maxf(a.distance_to(b), maxf(b.distance_to(c), c.distance_to(a))) / 0.04)
			for u in n + 1:
				for v in n + 1 - u:
					var q := a + (b - a) * (float(u) / n) + (c - a) * (float(v) / n)
					seen[q.snapped(Vector3.ONE * 0.04)] = q
		_steel_points = PackedVector3Array(seen.values())
	return _steel_points

## Pomiar zwłok po `secs` s: ostrze i rękojeść z łańcuszkiem (`grip`) nad podporą (`ground`: wysokość w punkcie świata), pochylenie osi (°), płaz do kamery (0..1), najniższa skóra,
## tułów (najwyższy z najniższych punktów klatki i barków) i biodra, skóra i broń w głąb sceny, największy obrót dłoni (rad/s) od chwili
## układania, najdalszy punkt broni w x.
## `map`: kafle — najgłębiej w nich (`solid`) w każdej klatce i najszybszy ruch czubka, gdy ciało już prawie leży (`late`, m/s, od LATE s).
func _lay(e: Node3D, flip: bool, secs: float, rate: float, ground := Callable(), map: Object = null) -> Dictionary:
	var bl: Array = e.get("_blade")
	var hull: Array = e.get("_hull")
	var steel: PackedByteArray = e.get("_weapon_skin")
	var last := e.global_basis.inverse() * _hand(e).basis.orthonormalized()
	var spin := 0.0
	var leap := 0.0
	var jerk := 0.0
	var body := e.global_basis.inverse()       # w układzie wroga: zabity w zwrocie obraca się cały
	var palm := body * (_hand(e).origin - _bone(e, "RightArm").origin)
	var elbow := body * (_bone(e, "RightForeArm").origin - _bone(e, "RightArm").origin)
	var thigh := INF
	var reach := -INF
	var dive := INF
	var sk: Skeleton3D = e.get("_sk")
	var solid := 0.0
	var late := 0.0
	var road := 0.0
	var through := 0
	var tip := Vector3.ZERO
	for pt: Vector3 in bl[3]:
		tip = pt if pt.dot(bl[1]) > tip.dot(bl[1]) else tip
	var peak := 0.0
	var hover := 0.0
	var tip_was := _hand(e) * tip - _bone(e, "RightArm").origin
	for f in int(secs * rate):
		_step(e, "death", flip, 0.0, {"alive": false, "hp_frac": 0.0}, 1.0 / rate)
		body = e.global_basis.inverse()
		var b := body * _hand(e).basis.orthonormalized()
		spin = maxf(spin, (last.inverse() * b).get_rotation_quaternion().get_angle() * rate)
		var palm_now := body * (_hand(e).origin - _bone(e, "RightArm").origin)
		var elbow_now := body * (_bone(e, "RightForeArm").origin - _bone(e, "RightArm").origin)
		leap = maxf(leap, palm.distance_to(palm_now) * rate)
		jerk = maxf(jerk, elbow.distance_to(elbow_now) * rate)
		last = b
		palm = palm_now
		elbow = elbow_now
		for side in ["Right", "Left"]:
			var hip := _bone(e, side + "UpLeg").origin
			var knee := _bone(e, side + "Leg").origin
			thigh = minf(thigh, _hand(e).origin.distance_to(Geometry3D.get_closest_point_to_segment(_hand(e).origin, hip, knee)))
		var tip_now := _hand(e) * tip - _bone(e, "RightArm").origin
		if float(e.get("_dead_t")) > LATE:
			late = maxf(late, tip_was.distance_to(tip_now) * rate)
			road += tip_was.distance_to(tip_now)
		tip_was = tip_now
		hover = maxf(hover, e.call("_hull_lowest_in", Transform3D.IDENTITY))
		if map != null:
			var deep := _in_solid(e, map)
			solid = maxf(solid, deep)
			through += int(deep > 0.05)
		for pt: Vector3 in bl[3]:
			var q := _hand(e) * pt
			reach = maxf(reach, q.x * (-1.0 if flip else 1.0))
			peak = maxf(peak, q.y)
			dive = minf(dive, q.y)
	var hand := _hand(e)
	var out := {"peak": peak, "hover": hover, "solid": solid, "through": through / rate, "late": late, "road": road, "spin": spin, "leap": leap, "jerk": jerk, "dive": dive, "low": INF, "grip": INF, "skin": INF, "reach": reach, "near": -INF, "near_low": -INF, "far": INF, "far_body": INF, "far_high": INF, "last": -INF, "top": -INF, "thigh": thigh, "body": -INF}
	var mains: PackedInt32Array = e.call("_hull_mains")
	var bones: Dictionary = e.get("_b")
	var hips := INF
	var trunk := {bones["Spine2"]: INF, bones["RightShoulder"]: INF, bones["LeftShoulder"]: INF}
	for pt in _steel(e):
		var q := hand * pt
		var part := "low" if pt.dot(bl[1]) > Enemy3D.BLADE_FROM else "grip"
		out[part] = minf(float(out[part]), q.y - (float(ground.call(q)) if ground.is_valid() else 0.0))
		if part == "grip":
			out["top"] = maxf(float(out["top"]), q.y)
		out["near"] = maxf(float(out["near"]), q.z)
		out["near_low"] = maxf(float(out["near_low"]), q.z)
		out["far"] = minf(float(out["far"]), q.z)
		out["far_body"] = minf(float(out["far_body"]), q.z)
		out["last"] = maxf(float(out["last"]), q.x * (-1.0 if flip else 1.0))
	var poses := {}
	for i in hull.size():
		if steel[i] == 0:
			var q := sk.global_transform * (e.call("_hull_point", hull[i], poses) as Vector3)
			var bone := sk.get_bone_name(mains[i])
			if q.y < LOW and not (bone.contains("Claw") or bone.contains("Hand")):
				out["far_body"] = minf(float(out["far_body"]), q.z)
			out["skin"] = minf(float(out["skin"]), q.y)
			out["near"] = maxf(float(out["near"]), q.z)
			out["body"] = maxf(float(out["body"]), q.x * (-1.0 if flip else 1.0))
			if q.y - (_step_under(map, q) if map is Wall else 0.0) < LOW:
				out["near_low"] = maxf(float(out["near_low"]), q.z)
				out["far"] = minf(float(out["far"]), q.z)
			out["far_high"] = minf(float(out["far_high"]), q.z)
			if mains[i] == int(bones["Hips"]):
				hips = minf(hips, q.y)
			if trunk.has(mains[i]):
				trunk[mains[i]] = minf(float(trunk[mains[i]]), q.y)
	out["trunk"] = trunk.values().max()
	out["hips"] = hips
	var turn := hand.basis.orthonormalized()
	out["pitch"] = rad_to_deg(asin((turn * (bl[1] as Vector3)).y))
	out["flat"] = absf((turn * (bl[1] as Vector3).cross(bl[2])).z)
	return out

## m: wierzch stopnia albo płyty pod punktem świata `q`; 0 — grunt.
func _step_under(map: Wall, q: Vector3) -> float:
	return float(map.rows) * 16.0 * PX if map.shape(floori(q.x / PX / 16.0), -map.rows) > 0.0 and q.y > float(map.rows) * 16.0 * PX - 0.05 else 0.0

## m: najmniejszy odstęp broni albo pięści od gruntu i wierzchu stopnia. Pięść leży czasem na krawędzi stopnia, a ostrze 7 cm nad nim (kostki
## pod rękojeścią) — który z tych punktów dotyka, zależy od fizyki, innej na każdym systemie.
func _over_step(e: Node3D, map: Wall) -> float:
	var hand := _hand(e)
	var gap := INF
	for points: PackedVector3Array in [_steel(e), e.get("_rest_points"), e.get("_rest_fist")]:
		for pt in points:
			var q := hand * pt
			gap = minf(gap, q.y - _step_under(map, q))
	return gap

## Największe wychylenia z dwóch kolejnych pomiarów tych samych zwłok: ułożenie z drugiego, ruch z obu.
func _both(a: Dictionary, b: Dictionary) -> Dictionary:
	var out := b.duplicate()
	for k in ["peak", "hover", "through", "solid", "late", "spin", "leap", "jerk", "reach"]:
		out[k] = maxf(float(a[k]), float(b[k]))
	for k in ["dive", "thigh"]:
		out[k] = minf(float(a[k]), float(b[k]))
	return out

## Ciało i tasak między licem tylnej ściany a krawędzią przekroju gruntu. `near`: na równym gruncie liczy się cała skóra, przy murze (`near_low`)
## tylko to, co leży niżej niż LOW nad gruntem albo stopniem — bark ciała siedzącego pod murem wystaje przed krawędź na wysokości 1–2 m, jak u żywego.
## `claws`: tyle wyżej niż LOW skóra może wejść w tylną ścianę, `low`: tyle niżej, ale sama dłoń z pazurami.
func _deep(tag: String, m: Dictionary, near := "near", claws := 0.0, low := 0.0) -> void:
	_ok(float(m[near]) < Level3D.DEPTH_FRONT - ENEMY_Z + (PAST if near == "near_low" else 0.0) and float(m["far"]) > -BACK - (claws if near == "near" else low) and (low == 0.0 or float(m["far_body"]) > -BACK) and float(m["far_high"]) > -BACK - claws,
			"%s: w głąb sceny od %.2f (bez dłoni %.2f, nad stopniem %.2f) do %.2f m (ściana i krawędź %.1f…%.1f)" % [tag, m["far"], m["far_body"], m["far_high"], m[near], -BACK, Level3D.DEPTH_FRONT - ENEMY_Z])

## Zwłoki na równym gruncie: tasak płasko na ziemi, ciało na ziemi, całość przed licem tylnej ściany i za krawędzią przekroju (Level3D).
## `lim`: szersze granice (trunk, hips, pitch, top, leap, jerk, claws) i `thigh`: false, gdy dłoń zaczyna przy udzie (BENT_LIM: padł na podkulone nogi).
func _lies(tag: String, m: Dictionary, lim := {}) -> void:
	_ok(float(m["low"]) > -0.01 and float(m["low"]) < BLADE_UP and float(m["grip"]) > -0.01 and absf(float(m["pitch"])) < float(lim.get("pitch", 35.0)) and float(m["flat"]) > FLAT,
			"%s: tasak na gruncie (ostrze %.3f m, rękojeść %.3f m), pochylenie %.0f°, płazem do kamery (%.2f)" % [tag, m["low"], m["grip"], m["pitch"], m["flat"]])
	_ok(float(m["skin"]) > -0.01 and float(m["trunk"]) < float(lim.get("trunk", TRUNK_UP)) and float(m["hips"]) < float(lim.get("hips", HIPS_UP)),
			"%s: ciało leży, dłoń go nie podpiera (skóra %.3f m, klatka i barki do %.2f m, biodra %.2f m)" % [tag, m["skin"], m["trunk"], m["hips"]])
	_deep(tag, m, "near", float(lim.get("claws", 0.0)))
	_ok(float(m["spin"]) < TURN_MAX and float(m["dive"]) > DIVE, "%s: w upadku dłoń bez skoków (%.1f rad/s), a tasak nad gruntem (%.3f m)" % [tag, m["spin"], m["dive"]])
	_ok(float(m["leap"]) < float(lim.get("leap", LEAP_MAX)) and float(m["jerk"]) < float(lim.get("jerk", LEAP_MAX)), "%s: ręka bez skoków względem barku (dłoń do %.1f m/s, łokieć do %.1f m/s)" % [tag, m["leap"], m["jerk"]])
	_ok(float(m["top"]) < float(lim.get("top", TOP_MAX)) and (not lim.get("thigh", true) or float(m["thigh"]) > THIGH), "%s: rękojeść leży (najwyżej %.2f m), dłoń w upadku %.2f m od osi uda" % [tag, m["top"], m["thigh"]])

## Zajmuje jedyny start ragdolla w klatce (Space.max_starts).
class Body extends RefCounted:
	var solid := false

## Co robił tuż przed śmiercią: „stał”, „zamach”, „cios”, „szarża”, „poślizg”, „ogłuszony”, „sen”, „strop” (schylony w korytarzu 2 kafli), „zwrot”
## (patrzył w drugą stronę: view3d.gd woła `die` przed pozą z nowym zwrotem); „kładka …” — to samo pod niską kładką.
func _busy(e: Node3D, what: String, flip: bool) -> void:
	if what == "strop" or what.begins_with("kładka"):
		var tunnel := Tunnel.new()
		tunnel.deck = what != "strop"
		what = what.trim_prefix("kładka ")
		var space := Ragdoll.Space.new()
		space.cells = Callable(tunnel, "shape")
		e.set("rag_space", space)
		e.set_meta("map", tunnel)
		e.ceiling = func(_dx: float, limit: float) -> float: return minf(tunnel.roof(), limit)
	_go(e, "sleep" if what == "sen" else "idle", 0.5, flip != (what == "zwrot"))
	match what:
		"zamach":
			for f in 42:
				_windup(e, 0.8 - f * DT, flip)
		"cios":
			for f in 48:
				_windup(e, 0.8 - f * DT, flip)
			e.trigger("attack", "cleave")
			_go(e, "idle", 0.15, flip)
		"szarża", "poślizg":
			_go(e, "walk", 0.6, flip, 190.0 * (-1.0 if flip else 1.0), {"sp": 2})
			if what == "poślizg":
				_go(e, "idle", 0.25, flip, 0.0, {"sp": 5})
		"ogłuszony":
			_go(e, "idle", 0.6, flip, 0.0, {"sp": 4})

func _corpse() -> void:
	var e0 := _make()
	var marks: PackedByteArray = e0.get("_weapon_skin")
	_ok(marks.size() == (e0.get("_hull") as Array).size() and marks.count(1) > 10 and marks.count(1) < 80, "broń odróżniona od skóry dłoni (%d z %d próbek)" % [marks.count(1), marks.size()])
	e0.free()
	_ok(Enemy3D.REST_BLADE_DEPTH.is_equal_approx(Vector2(-BACK, Level3D.DEPTH_FRONT - ENEMY_Z)), "granice głębokości jak w Level3D: lico tylnej ściany i krawędź gruntu")
	var sides := {}
	# [w lewo, strona strzału w świecie, kl./s, co robił, ziarno osobnika (12 i 13 przechylają się na drugą stronę niż 11)]
	for c in [[false, 1.0, 60.0, "stał", 11], [true, 1.0, 60.0, "stał", 11], [false, -1.0, 30.0, "stał", 11], [true, -1.0, 144.0, "stał", 11], [false, 1.0, 240.0, "stał", 11],
			[false, 1.0, 60.0, "zamach", 11], [true, -1.0, 60.0, "szarża", 11], [false, 1.0, 60.0, "ogłuszony", 11], [true, -1.0, 60.0, "tłum", 11],
			[false, 1.0, 60.0, "stał", 12], [true, -1.0, 60.0, "stał", 12], [false, -1.0, 60.0, "stał", 13], [true, 1.0, 60.0, "zamach", 13],
			[false, 1.0, 60.0, "zwrot", 11], [true, 1.0, 60.0, "zwrot", 11], [false, 1.0, 60.0, "sen", 11], [true, 1.0, 60.0, "sen", 11], [true, 1.0, 144.0, "sen", 12],
			[false, 1.0, 60.0, "cios", 11], [true, 1.0, 60.0, "cios", 12], [false, 1.0, 60.0, "poślizg", 11], [true, -1.0, 60.0, "poślizg", 11],
			[false, 1.0, 60.0, "strop", 11], [true, 1.0, 60.0, "strop", 11], [true, 1.0, 60.0, "strop", 13],
			[false, 1.0, 60.0, "kładka stał", 11], [true, 1.0, 60.0, "kładka stał", 11], [true, 1.0, 60.0, "kładka zamach", 11], [true, 1.0, 60.0, "kładka szarża", 11],
			[false, 1.0, 60.0, "kładka szarża", 11], [true, -1.0, 60.0, "kładka szarża", 11], [false, 1.0, 144.0, "kładka szarża", 12], [false, -1.0, 60.0, "kładka stał", 11],
			[false, 1.0, 240.0, "kładka stał", 11], [true, 1.0, 30.0, "kładka stał", 11], [false, 1.0, 60.0, "kładka poślizg", 11], [false, 1.0, 60.0, "kładka stał", 12],
			[false, 1.0, 60.0, "bez fizyki stał", 11], [true, 1.0, 60.0, "bez fizyki stał", 11], [true, -1.0, 60.0, "bez fizyki stał", 12],
			[false, 1.0, 60.0, "bez fizyki sen", 11], [true, 1.0, 60.0, "bez fizyki sen", 11], [false, 1.0, 60.0, "bez fizyki szarża", 11], [true, 1.0, 60.0, "bez fizyki szarża", 11]]:
		var flip: bool = c[0]
		var e := _make("rzeznik", c[4])
		_busy(e, String(c[3]).trim_prefix("bez fizyki "), flip)
		var space := Ragdoll.Space.new()
		var body := Body.new()
		var low_roof: bool = e.has_meta("map")
		var roof: float = (e.get_meta("map") as Tunnel).roof() * PX if low_roof else INF
		var bare: bool = c[3].begins_with("bez fizyki")      # w tłumie bez miejsca na fizykę przez cały upadek: sam klip
		if c[3] == "tłum" or bare:               # brak miejsca na fizykę: najpierw sam klip, ragdoll dołącza po 0,8 s upadku
			e.set("rag_space", space)
			space.max_starts = 1
			space.join(body)
		e.die(c[1])
		sides[float(e.get("_death_side"))] = true
		e.corpse_hold = 60.0
		var first := {}
		if c[3] == "tłum":
			_ok(bool(e.get("_rag_wait")), "w tłumie ragdoll czeka na miejsce")
			first = _lay(e, flip, 0.8, c[2])
			space.max_starts = 0
		var m := _lay(e, flip, 3.0, c[2])
		if not first.is_empty():
			m = _both(first, m)
		if c[3] == "tłum" or bare:
			_ok(float(m["hover"]) < HOVER, "zwłoki %s (%s, osobnik %d): ciało bez fizyki nie wisi na tasaku (najwyżej %.2f m nad gruntem)" % ["w lewo" if flip else "w prawo", c[3], c[4], m["hover"]])
		if bare:
			_ok(e.get("_ragdoll") == null, "bez fizyki do końca")
			_lies("zwłoki %s (%s, osobnik %d)" % ["w lewo" if flip else "w prawo", c[3], c[4]], m, BARE_LIM.get(String(c[3]).trim_prefix("bez fizyki "), {}))
			e.free()
			continue
		var bounds: Vector2 = (e.get("_ragdoll") as RefCounted).get("depth")
		_ok(bounds.is_equal_approx(Vector2(-(Level3D.DEPTH_FRONT - ENEMY_Z), BACK) if flip else Vector2(-BACK, Level3D.DEPTH_FRONT - ENEMY_Z)),
				"zwłoki %s (%s): granice głębi po stronie kamery (%.1f…%.1f)" % ["w lewo" if flip else "w prawo", c[3], bounds.x, bounds.y])
		_lies("zwłoki %s (%s, osobnik %d), strzał z %s, %.0f kl./s" % ["w lewo" if flip else "w prawo", c[3], c[4], "przodu" if float(c[1]) * (-1.0 if flip else 1.0) > 0.0 else "tyłu", c[2]], m, DECK_LIM if low_roof and (e.get_meta("map") as Tunnel).deck else BENT_LIM if low_roof or c[3] == "sen" else {})
		if low_roof:
			_ok(float(m["peak"]) < roof + (0.24 * 16.0 * PX if (e.get_meta("map") as Tunnel).deck else 0.15), "zwłoki %s (%s, osobnik %d): ostrze w upadku najwyżej %.2f m za licem stropu" % ["w lewo" if flip else "w prawo", c[3], c[4], float(m["peak"]) - roof])
		e.free()
	_ok(sides.size() == 2, "zwłoki przechylone na obie strony %s" % [sides.keys()])
	_corpse_hidden()
	_corpse_late_view()
	_corpse_back_whole()
	_corpse_own_side()
	_corpse_low_deck()
	_corpse_gone_edge()
	# ciało wypchnięte 0,5 m przed krawędź gruntu wraca bez rozpędu, a nie przeskakuje w głąb
	for flip in [false, true]:
		var e := _make()
		_go(e, "idle", 0.3, flip)
		e.die(-1.0 if flip else 1.0)
		e.corpse_hold = 60.0
		_lay(e, flip, 1.3, 60.0)
		var rag: RefCounted = e.get("_ragdoll")
		var side := -1.0 if flip else 1.0
		for list: String in ["pos", "tip_pos"]:
			var at: PackedVector3Array = rag.get(list)
			for i in at.size():
				at[i].z += 0.5 * side
			rag.set(list, at)
		var fast := 0.0
		var past := 0.0
		for f in 90:
			_step(e, "death", flip, 0.0, {"alive": false, "hp_frac": 0.0})
			for v: Vector3 in rag.get("vel"):
				fast = maxf(fast, -v.z * side)
		var at: PackedVector3Array = rag.get("pos")
		for i in at.size():
			past = maxf(past, at[i].z * side + float((rag.get("radius") as PackedFloat32Array)[i]) - (Level3D.DEPTH_FRONT - ENEMY_Z))
		_ok(fast < 1.5 and past < 0.05, "%s: ciało wypchnięte przed krawędź wraca (zostaje %.2f m) bez rozpędu (%.2f m/s)" % ["w lewo" if flip else "w prawo", past, fast])
		e.free()

## Zabity poza kadrem (view3d.gd nie liczy wtedy pozy, `skip_skeleton`) albo taki, który wyszedł z kadru w upadku: w pierwszej narysowanej klatce
## tasak już leży, a nie dochodzi z pozy sprzed przerwy, i leży dalej.
func _corpse_hidden() -> void:
	for flip in [false, true]:
		# [s upadku w kadrze, co robił, px do muru (0: bez kafli), wysokość muru w kaflach, w kadrze znów od (s)]
		for c in [[0.0, "stał", 0.0, 0, 3.2], [0.35, "stał", 0.0, 0, 3.2], [0.9, "stał", 0.0, 0, 3.2], [0.0, "sen", 0.0, 0, 3.2], [0.0, "szarża", 0.0, 0, 3.2],
				[0.0, "stał", 8.0, 12, 1.0], [0.0, "stał", 8.0, 12, 2.0], [0.0, "stał", 4.0, 12, 3.2], [0.0, "szarża", 8.0, 12, 3.2],
				[0.0, "stał", 8.0, 1, 1.0], [0.0, "stał", 8.0, 1, 3.2], [0.0, "szarża", 4.0, 1, 3.2]]:
			var seen: float = c[0]
			var e := _make()
			_busy(e, c[1], flip)
			var wall := Wall.new()
			wall.rows = c[3]
			if c[3] > 0:
				var space := Ragdoll.Space.new()
				space.cells = Callable(wall, "shape")
				e.set("rag_space", space)
				e.position.x = (32.0 - float(c[2]) - EDGE) * PX * (-1.0 if flip else 1.0)
			e.set("skip_skeleton", seen == 0.0)
			e.die(-1.0 if flip else 1.0)
			e.corpse_hold = 60.0
			var tag := "zwłoki %s (%s%s), w kadrze %.2f s upadku i od %.1f s" % ["w lewo" if flip else "w prawo", c[1], ", %.0f px przed %s" % [c[2], "murem" if c[3] > 1 else "stopniem"] if c[3] > 0 else "", seen, c[4]]
			for f in roundi(float(c[4]) / DT):
				e.set("skip_skeleton", f * DT >= seen)
				_step(e, "death", flip, 0.0, {"alive": false, "hp_frac": 0.0})
			e.set("skip_skeleton", false)
			if c[3] > 0:                         # fizyka dopiero teraz poznaje mur, w który ciało padło samym klipem: wypycha je razem z tasakiem
				_lay(e, flip, DT * 1.5, 60.0)      # pierwsza klatka w kadrze: poza sprzed przerwy nie liczy się jako skok
				var out := _lay(e, flip, 3.0, 60.0, Callable(), wall)
				var body_in := _skin_in(e, wall)
				var deep := _in_solid(e, wall)
				_ok(deep < 0.08 and _in_solid(e, wall, 0.06, true) > 0.0 and body_in < BODY_IN, "%s: tasak %.2f m w kaflu, ciało %.2f m" % [tag, deep, body_in])
				_ok(float(out["trunk"]) < (1.8 if c[3] == 1 else 1.0) and bool(e.get("_death_rest")), "%s: zastygły, klatka i barki do %.2f m" % [tag, out["trunk"]])
				_ok(float(out["grip"]) > -0.01 and float(out["low"]) > -0.01 and absf(float(out["pitch"])) < 70.0 and float(out["flat"]) > FLAT, "%s: tasak nad gruntem (ostrze %.3f m, rękojeść %.3f m), pochylenie %.0f°, płazem do kamery (%.2f)" % [tag, out["low"], out["grip"], out["pitch"], out["flat"]])
				_deep(tag, out, "near_low", CLAWS, CLAW_LATE)
				_ok(float(out["leap"]) < LEAP_MAX and float(out["jerk"]) < WALL_LEAP and float(out["spin"]) < TURN_MAX, "%s: ręka bez skoków (dłoń do %.1f m/s i %.1f rad/s, łokieć do %.1f m/s)" % [tag, out["leap"], out["spin"], out["jerk"]])
				e.free()
				continue
			var at_once := _lay(e, flip, DT * 1.5, 60.0)
			var over: float = float(e.get("_rest_over")) - _hand(e).origin.y       # podpory szuka tuż nad dłonią, nie metr wyżej (kładka nad zwłokami)…
			var m := _lay(e, flip, 1.5, 60.0)
			e.set("_rest_past", true)               # …także gdy dopiero teraz kładzie broń za kaflem
			e.set("_rest_over", _hand(e).origin.y + 0.9)
			e.set("_death_rest", false)
			_lay(e, flip, DT * 1.5, 60.0)
			over = maxf(over, float(e.get("_rest_over")) - _hand(e).origin.y)
			_ok(over < Enemy3D.REST_BLADE_KEEP.x + 0.01, "%s: podpora od %.2f m nad dłonią" % [tag, over])
			_ok(float(at_once["low"]) > -0.01 and float(at_once["low"]) < BLADE_UP and float(at_once["flat"]) > FLAT, "%s: w pierwszej klatce ostrze %.3f m nad gruntem, płazem do kamery (%.2f)" % [tag, at_once["low"], at_once["flat"]])
			if seen == 0.35:                     # tu fizyka każdego wroga wznawia upadek z pozy sprzed przerwy i ciało zostaje wyżej: liczy się sam tasak
				_ok(float(m["low"]) > -0.01 and float(m["low"]) < BLADE_UP and float(m["grip"]) > -0.01 and float(m["flat"]) > FLAT, "%s: tasak na gruncie (ostrze %.3f m, rękojeść %.3f m), płazem do kamery (%.2f)" % [tag, m["low"], m["grip"], m["flat"]])
			else:
				_lies(tag, m, BARE_LIM[c[1]])
			_ok(float(m["leap"]) < 5.0 and bool(e.get("_death_rest")), "%s: zastygły, a dłoń już nie dochodzi (do %.1f m/s)" % [tag, m["leap"]])
			e.free()

## Zabity poza kadrem wchodzi w kadr, gdy już zaczął znikać: kładzie się bez pchnięcia sprzed kilku sekund, cały widoczny, i dopiero potem leży.
func _corpse_late_view() -> void:
	var crowd := Body.new()
	for c in [[false, 4.9, "szarża"], [true, 5.3, "stał"], [false, 5.7, "szarża"], [true, 5.7, "sen"]]:
		var flip: bool = c[0]
		var e := _make()
		_busy(e, c[2], flip)
		e.set("rag_space", Ragdoll.Space.new())
		e.set("skip_skeleton", true)
		e.die(-1.0 if flip else 1.0)
		for f in roundi(float(c[1]) / DT):
			_step(e, "death", flip, 0.0, {"alive": false, "hp_frac": 0.0})
		e.set("skip_skeleton", false)
		var ghost := 0.0
		var kick: float = ((e.get("_ragdoll") as RefCounted).get("impulse") as Vector3).length()
		_ok(kick > 0.5, "zwłoki czekają z pchnięciem strzału (%.2f m/s)" % kick)
		kick = -1.0
		if flip:                                 # w tej klatce nie ma miejsca na nowy start: rusza ragdoll z chwili śmierci
			var space: RefCounted = e.get("rag_space")
			space.max_starts = 1
			space.join(crowd)
		var rest := INF
		for f in 240:
			_step(e, "death", flip, 0.0, {"alive": false, "hp_frac": 0.0})
			if bool(e.get("_death_rest")) and rest == INF:      # view3d.gd: od zastygnięcia zwłoki leżą 6 s
				rest = float(e.get("_dead_t"))
				e.corpse_hold = 6.0
			for mi: GeometryInstance3D in e.get("_death_meshes"):
				ghost = maxf(ghost, mi.transparency)
			if kick < 0.0:
				kick = ((e.get("_ragdoll") as RefCounted).get("impulse") as Vector3).length()
				for v: Vector3 in (e.get("_ragdoll") as RefCounted).get("vel"):
					kick = maxf(kick, absf(v.x))
		_ok(ghost == 0.0 and not bool(e.get("finished")) and rest < INF, "zwłoki %s (%s), w kadrze od %.1f s: widoczne w całości (przezroczystość do %.2f), zastygły po %.2f s" % ["w lewo" if flip else "w prawo", c[2], c[1], ghost, rest - float(c[1])])
		_ok(kick >= 0.0 and kick < 0.4, "zwłoki %s (%s), w kadrze od %.1f s: bez pchnięcia strzału sprzed kilku sekund (%.2f m/s)" % ["w lewo" if flip else "w prawo", c[2], c[1], kick])
		e.free()

## Widziany na początku upadku (albo w tłumie, bez miejsca na fizykę) wychodzi z kadru i wraca, gdy już zanikał: od pierwszej klatki cały widoczny.
func _corpse_back_whole() -> void:
	# [w lewo, s upadku w kadrze, w kadrze znów od (s), tłum]
	for c in [[false, 0.9, 5.65, false], [true, 0.9, 5.75, false], [false, 0.0, 1.65, true], [true, 0.0, 1.8, true], [false, 0.4, 1.7, true]]:
		var flip: bool = c[0]
		var e := _make()
		_go(e, "idle", 0.3, flip)
		var space := Ragdoll.Space.new()
		var body := Body.new()
		if c[3]:
			space.max_starts = 1
		e.set("rag_space", space)
		if c[3]:
			space.join(body)
		e.set("skip_skeleton", float(c[1]) == 0.0)
		e.die(-1.0 if flip else 1.0)
		var faded := 0.0
		for f in roundi(float(c[2]) / DT):
			if c[3]:                             # tłum: miejsca nie ma także w tej klatce
				space.join(body)
			e.set("skip_skeleton", f * DT >= float(c[1]))
			_step(e, "death", flip, 0.0, {"alive": false, "hp_frac": 0.0})
			faded = maxf(faded, (e.get("_death_meshes") as Array)[0].transparency)
		e.set("skip_skeleton", false)
		e.set("_rest_moves", true)
		var ghost := 0.0
		var rest := INF
		for f in 240:
			if c[3]:
				space.join(body)
			_step(e, "death", flip, 0.0, {"alive": false, "hp_frac": 0.0})
			if bool(e.get("_death_rest")) and rest == INF:      # view3d.gd: od zastygnięcia zwłoki leżą 6 s
				rest = float(e.get("_dead_t"))
				e.corpse_hold = 6.0
			for mi: GeometryInstance3D in e.get("_death_meshes"):
				ghost = maxf(ghost, mi.transparency)
		_ok(faded > 0.0 and ghost == 0.0 and not bool(e.get("finished")) and rest < float(c[2]) + 2.5, "zwłoki %s%s, %.1f s upadku w kadrze i znów od %.2f s: widoczne w całości (przezroczystość do %.2f, poza kadrem %.2f), zastygły po %.2f s" % ["w lewo" if flip else "w prawo", " (tłum)" if c[3] else "", c[1], c[2], ghost, faded, rest - float(c[2])])
		e.free()
	var e := _make()
	e.die(1.0)
	_step(e, "death", false, 0.0, {"alive": false, "hp_frac": 0.0})
	e.set("_rest_moves", true)
	e.set("skip_skeleton", true)
	_step(e, "death", false, 0.0, {"alive": false, "hp_frac": 0.0})
	_ok(not bool(e.get("_rest_moves")), "poza kadrem zwłoki nie czekają na tasak")
	e.free()
	# [s poza kadrem, od której chwili względem końca upadku, spadek z kładki (m), fizyka od nowa]: krótka przerwa ani przerwa po upadku nie
	# zaczyna fizyki od nowa — ciało nie przeskakuje w pozę klipu
	for c in [[0.2, -0.1, 0.0, false], [0.8, -0.1, 0.0, true], [0.8, 0.02, 0.0, false], [2.0, -9.0, 3.0, true]]:
		var gone: float = c[0]
		e = _make()
		_go(e, "idle", 0.3)
		var space := Ragdoll.Space.new()
		var ground := Ledge.new()                # spadek: grunt 3 m niżej, równy
		ground.high = roundi(float(c[2]) / PX / 16.0)
		if c[2] > 0.0:
			space.cells = Callable(ground, "flat")
		e.set("rag_space", space)
		e.die(1.0, float(ground.high) * 16.0 * PX if c[2] > 0.0 else 0.0)
		e.corpse_hold = 60.0
		var rag: RefCounted = e.get("_ragdoll")
		while float(e.get("_dead_t")) < maxf(float(e.call("_settle_t")) + float(c[1]), 0.15):
			_step(e, "death", false, 0.0, {"alive": false, "hp_frac": 0.0})
			e.position.y = -float(e.call("death_drop"))
		var rested: bool = e.get("_death_rest")
		e.set("skip_skeleton", true)
		for f in roundi(gone / DT):
			_step(e, "death", false, 0.0, {"alive": false, "hp_frac": 0.0})
			e.position.y = -float(e.call("death_drop"))
		e.set("skip_skeleton", false)
		_step(e, "death", false, 0.0, {"alive": false, "hp_frac": 0.0})
		_ok(not rested and e.get("_ragdoll") != null and (e.get("_ragdoll") == rag) != bool(c[3]), "%.1f s poza kadrem od %.2f s względem końca upadku%s: fizyka zwłok %s" % [gone, c[1], " w locie z kładki" if c[2] > 0.0 else "", "zaczyna od pozy klipu" if c[3] else "trwa dalej"])
		e.free()

## Ciało, które bez fizyki padło w cienką ścianę, w mur 2 kafli albo w mur przy kładce, wraca na swoją stronę: nie wychodzi z drugiej, nie siada na
## wierzchu i nie wylatuje w górę. Tak samo, gdy fizyka stanęła w połowie upadku (0,9 s w kadrze).
func _corpse_own_side() -> void:
	# [mapa, w lewo, px do muru, co robił, s bez fizyki, tłum, s upadku w kadrze]
	for c in [["przepierzenie", false, 4.0, "stał", 2.0, false, 0.0], ["przepierzenie", true, 0.0, "szarża", 2.0, false, 0.0], ["przepierzenie", true, 4.0, "stał", 0.8, true, 0.0], ["przepierzenie", false, 12.0, "sen", 3.2, false, 0.0],
			["mur 2 kafli", false, 4.0, "stał", 2.0, false, 0.0], ["mur 2 kafli", true, 0.0, "szarża", 2.0, false, 0.0], ["mur 2 kafli", false, 0.0, "szarża", 3.9, false, 0.9], ["mur 2 kafli", true, 2.0, "szarża", 3.9, false, 0.9],
			["kładka", false, 4.0, "stał", 2.0, false, 0.0], ["kładka", false, 0.0, "cios", 2.0, false, 0.0], ["kładka", true, 4.0, "stał", 0.8, true, 0.0], ["mur", false, 0.0, "szarża", 2.0, false, 0.0], ["stopień", false, 2.0, "sen", 2.0, false, 0.0], ["stopień", true, 0.0, "sen", 2.0, false, 0.0], ["stopień", true, 8.0, "sen", 0.8, true, 0.0]]:
		var flip: bool = c[1]
		var sgn := -1.0 if flip else 1.0
		var e := _make()
		var map: Object
		_busy(e, ("kładka " if c[0] == "kładka" else "") + String(c[3]), flip)
		if c[0] == "kładka":
			map = e.get_meta("map")
			map.block = true
		else:
			map = Wall.new()
			map.rows = 1 if c[0] == "stopień" else 2 if c[0] == "mur 2 kafli" else 12
			map.single = c[0] == "przepierzenie"
		var space := Ragdoll.Space.new()
		space.cells = Callable(map, "shape")
		e.set("rag_space", space)
		e.position.x = (32.0 - float(c[2]) - EDGE) * PX * sgn
		var body := Body.new()
		if c[5]:
			space.max_starts = 1
			space.join(body)
		e.die(sgn)
		e.corpse_hold = 60.0
		for f in roundi(float(c[4]) / DT):
			e.set("skip_skeleton", not c[5] and f * DT >= float(c[6]))
			_step(e, "death", flip, 0.0, {"alive": false, "hp_frac": 0.0})
		e.set("skip_skeleton", false)
		space.max_starts = 0
		_lay(e, flip, DT * 1.5, 60.0)            # pierwsza klatka: poza sprzed przerwy nie liczy się jako skok
		var up := 0.0
		var m := {}
		var fast := 0.0                          # m/s w świecie: biodra, głowa i stopy
		var first_in := _skin_in(e, map)
		var was := {}
		for f in 180:
			for bone: String in ["Hips", "Head", "LeftFoot", "RightFoot"]:
				var at := _bone(e, bone).origin
				if was.has(bone):
					fast = maxf(fast, at.distance_to(was[bone]) / DT)
				was[bone] = at
			var part := _lay(e, flip, DT * 1.5, 60.0)
			m = part if m.is_empty() else _both(m, part)
			up = maxf(up, _bone(e, "Hips").origin.y)
		var hips := _bone(e, "Hips").origin.x * sgn - 32.0 * PX
		var head := _bone(e, "Head").origin.x * sgn - 32.0 * PX
		var body_in := _skin_in(e, map)
		var tag := "zwłoki %s (%s, %.0f px przed: %s), fizyka od %.1f s%s" % ["w lewo" if flip else "w prawo", c[3], c[2], c[0], c[4], " w tłumie" if c[5] else ""]
		if c[0] == "stopień":                    # na stopniu leży wolno: byle nie wyskoczył z niego jak z katapulty
			_ok(up < 2.7 and body_in < BODY_IN and bool(e.get("_death_rest")), "%s: nie wylatuje (biodra do %.2f m), ciało %.2f m w kaflu" % [tag, up, body_in])
			_ok(_in_solid(e, map, 0.06, true) > 0.0 and (float(m["low"]) < 0.1 or float(m["low"]) > 16.0 * PX - 0.05), "%s: tasak leży na ziemi albo na stopniu (ostrze %.2f m nad gruntem)" % [tag, m["low"]])
			e.free()
			continue
		_ok(hips < 0.0 and head < 0.0 and body_in < 0.1 and _in_solid(e, map) < 0.08, "%s: na swojej stronie (biodra %.2f m, głowa %.2f m od lica), ciało %.2f m w murze" % [tag, -hips, -head, body_in])
		_ok(up < 1.9 and float(m["trunk"]) < 0.7 and bool(e.get("_death_rest")), "%s: nie wylatuje (biodra do %.2f m) i nie stoi (klatka i barki do %.2f m)" % [tag, up, m["trunk"]])
		_ok(float(m["body"]) - 32.0 * PX < 0.1 and float(m["last"]) - 32.0 * PX < 0.08, "%s: nic nie wystaje za lico muru (skóra %.2f m, tasak %.2f m)" % [tag, float(m["body"]) - 32.0 * PX, float(m["last"]) - 32.0 * PX])
		_ok(float(m["low"]) > -0.01 and float(m["grip"]) > -0.01 and _in_solid(e, map, 0.15) + maxf(0.15 - float(m["low"]), 0.0) > 0.0, "%s: tasak leży (ostrze %.2f m, rękojeść %.2f m nad gruntem)" % [tag, m["low"], m["grip"]])
		_deep(tag, m, "near_low", CLAWS, CLAW_LATE)
		if c[5]:                                 # tłum: mur wypycha ciało na oczach gracza
			_ok(float(m["leap"]) < DECK_LEAP and float(m["jerk"]) < WALL_LEAP and fast < 20.0, "%s: wysuwa się z muru bez skoków (dłoń do %.1f m/s, łokieć do %.1f m/s), ciało do %.1f m/s" % [tag, m["leap"], m["jerk"], fast])
		else:
			_ok(float(m["leap"]) < LEAP_MAX and float(m["dive"]) > DIVE and fast < SETTLED and first_in < 0.1, "%s: wchodzi w kadr już ułożony (biodra, głowa i stopy do %.1f m/s, dłoń do %.1f m/s, %.2f m w murze, tasak od %.2f m nad gruntem)" % [tag, fast, m["leap"], first_in, m["dive"]])
		e.free()

## Ciało, które zsunęło się już za krawędź, po przerwie poza kadrem leży dalej na dole, a nie wraca na górę i nie spada drugi raz. Zabity w locie
## obok kładki (view3d.gd obniża model o `death_drop`) nie wlecze za sobą jej spodu jako niewidzialnego stropu.
func _corpse_gone_edge() -> void:
	for c in [[1, 4.0, 1.0], [-1, 4.0, 1.0], [1, -8.0, 0.9], [-1, -8.0, 0.9], [1, 4.0, 1.5], [-1, 4.0, 1.5], [1, 8.0, 1.8], [-1, 8.0, 2.0]]:
		var map := Ledge.new()
		map.dir = c[0]
		var flip: bool = c[0] < 0
		var e := _make()
		_busy(e, "szarża", flip)
		var space := Ragdoll.Space.new()
		space.cells = Callable(map, "shape")
		e.set("rag_space", space)
		e.position.x = (16.0 - float(c[1])) * PX * float(c[0])
		e.die(float(c[0]))
		e.corpse_hold = 60.0
		while float(e.get("_dead_t")) < float(c[2]):
			_step(e, "death", flip, 0.0, {"alive": false, "hp_frac": 0.0})
		var before := _bone(e, "Hips").origin.y
		var rested: bool = e.get("_death_rest")
		e.set("skip_skeleton", true)
		for f in 48:
			_step(e, "death", flip, 0.0, {"alive": false, "hp_frac": 0.0})
		e.set("skip_skeleton", false)
		var up := -INF
		for f in 120:
			_step(e, "death", flip, 0.0, {"alive": false, "hp_frac": 0.0})
			up = maxf(up, _bone(e, "Hips").origin.y)
		_ok(up < before + 0.6, "zwłoki za krawędzią (%s, %.0f px, przerwa od %.1f s%s): biodra na %.2f m, po powrocie najwyżej %.2f m" % ["w lewo" if flip else "w prawo", c[1], c[2], ", już leżały" if rested else "", before, up])
		e.free()
	# ciało, które fizyka ułożyła przed stopniem, też zostaje na miejscu
	for flip in [false, true]:
		for px in [1.0, 4.0]:
			var sgn := -1.0 if flip else 1.0
			var wall := Wall.new()
			wall.rows = 1
			var body := _make()
			_busy(body, "szarża", flip)
			var space := Ragdoll.Space.new()
			space.cells = Callable(wall, "shape")
			body.set("rag_space", space)
			body.position.x = (32.0 - px - EDGE) * PX * sgn
			body.die(sgn)
			body.corpse_hold = 60.0
			while float(body.get("_dead_t")) < float(body.call("_settle_t")) + 0.05:
				_step(body, "death", flip, 0.0, {"alive": false, "hp_frac": 0.0})
			var was := _bone(body, "Hips").origin
			body.set("skip_skeleton", true)
			for f in 48:
				_step(body, "death", flip, 0.0, {"alive": false, "hp_frac": 0.0})
			body.set("skip_skeleton", false)
			_step(body, "death", flip, 0.0, {"alive": false, "hp_frac": 0.0})
			var moved := was.distance_to(_bone(body, "Hips").origin)
			_ok(moved < 0.25, "zwłoki przy stopniu (%s, %.0f px): po powrocie w kadr biodra %.2f m od miejsca, w którym leżały" % ["w lewo" if flip else "w prawo", px, moved])
			body.free()
	var e := _make()
	_busy(e, "kładka stał", false)
	e.die(1.0)
	_step(e, "death", false, 0.0, {"alive": false, "hp_frac": 0.0})
	var rag: RefCounted = e.get("_ragdoll")
	var press: float = rag.call("_plank_push", Vector3(0.0, 2.6, 0.0), 0.1)
	e.position.y -= 3.0
	rag.call("place", e.global_transform)
	_ok(press > 0.0 and float(rag.call("_plank_push", Vector3(0.0, 2.6, 0.0), 0.1)) == 0.0 and float(rag.call("_plank_push", Vector3(0.0, 5.6, 0.0), 0.1)) > 0.0, "kładka nad głową dociska ciało (%.3f m) i zostaje na miejscu, gdy zwłoki spadają" % press)
	e.free()

## Szarża w kładkę kafel nad gruntem: noga, która w niej była, nie zostaje w desce. Pod kładką 2 kafle nad gruntem przy murze: ciało schodzi pod deskę,
## a głowa i tasak nie przechodzą nad nią na wierzch muru.
func _corpse_low_deck() -> void:
	for c in [[1, false, 1.0, "szarża"], [1, true, 1.0, "szarża"], [1, false, -16.0, "cios"], [1, true, -24.0, "cios"], [2, false, 0.0, "szarża"], [2, true, 0.0, "szarża"], [2, true, 1.0, "szarża"], [2, false, 1.0, "cios"]]:
		var flip: bool = c[1]
		var sgn := -1.0 if flip else 1.0
		var e := _make()
		var map: Object
		_busy(e, ("kładka " if c[0] == 2 else "") + String(c[3]), flip)
		if c[0] == 2:
			map = e.get_meta("map")
			map.block = true
		else:
			map = Wall.new()
			map.rows = 1
			map.thick = 0.24
			var space := Ragdoll.Space.new()
			space.cells = Callable(map, "shape")
			e.set("rag_space", space)
		e.position.x = (32.0 - float(c[2]) - EDGE) * PX * sgn
		e.die(sgn)
		e.corpse_hold = 60.0
		var m := _lay(e, flip, 3.0, 60.0)
		var hull: Array = e.get("_hull")
		var steel: PackedByteArray = e.get("_weapon_skin")
		var poses := {}
		var deck := 0.0
		var top := 0.0
		for i in hull.size():
			if steel[i] == 0:
				var q := (e.get("_sk") as Skeleton3D).global_transform * (e.call("_hull_point", hull[i], poses) as Vector3)
				deck = maxf(deck, _depth_in(map, q))
				top = maxf(top, q.y)
		var tag := "zwłoki %s (%s, %.0f px przed kładką %s)" % ["w lewo" if flip else "w prawo", c[3], c[2], "kafel nad gruntem" if c[0] == 1 else "2 kafle nad gruntem i murem"]
		if float(c[2]) < 0.0:                    # stał w desce: gdziekolwiek legnie, ręka się nie szarpie
			_ok(float(m["leap"]) < LEAP_MAX and float(m["jerk"]) < WALL_LEAP and bool(e.get("_death_rest")), "%s: ręka bez skoków (dłoń do %.1f m/s, łokieć do %.1f m/s); ciało %.2f m w desce, w której stał" % [tag, m["leap"], m["jerk"], deck])
			e.free()
			continue
		_ok(deck < 0.1, "%s: ciało %.2f m w desce" % [tag, deck])
		if c[0] == 2:
			var roof := (map as Tunnel).roof() * PX
			_ok(top < roof + 0.02 and _hand(e).origin.y < 1.6 and float(m["peak"]) < roof + 0.24 * 16.0 * PX, "%s: leży pod nią (najwyżej %.2f m, dłoń %.2f m), ostrze w upadku do %.2f m (deska %.2f–%.2f m)" % [tag, top, _hand(e).origin.y, m["peak"], roof, roof + 0.24 * 16.0 * PX])
		e.free()

## Kładka, która dochodzi do muru: deska, pod którą zginął, przepuszcza ciało, a kafle muru obok niej dalej je zatrzymują.
func _corpse_deck_wall() -> void:
	# [w lewo, px do muru, strona strzału w świecie, co robił]
	for c in [[false, 1.0, 1.0, "stał"], [false, 8.0, 1.0, "stał"], [true, 1.0, -1.0, "stał"], [true, 8.0, 1.0, "stał"], [false, 4.0, 1.0, "szarża"], [true, 1.0, -1.0, "szarża"], [true, 4.0, 1.0, "szarża"]]:
		var flip: bool = c[0]
		var e := _make()
		_busy(e, "kładka " + String(c[3]), flip)
		var map: Tunnel = e.get_meta("map")
		map.block = true
		e.position.x = (32.0 - float(c[1]) - EDGE) * PX * (-1.0 if flip else 1.0)
		e.die(c[2])
		e.corpse_hold = 60.0
		var m := _lay(e, flip, 3.0, 60.0)
		var body_in := _skin_in(e, map)
		_ok(body_in < BODY_IN and _in_solid(e, map) < 0.05 and float(m["leap"]) < DECK_LEAP, "zwłoki pod kładką %.0f px przed murem %s (%s, strzał z %s): ciało %.2f m w murze, tasak %.2f m, dłoń do %.1f m/s" % [c[1], "w lewo" if flip else "w prawo", c[3], "przodu" if float(c[2]) * (-1.0 if flip else 1.0) > 0.0 else "tyłu", body_in, _in_solid(e, map), m["leap"]])
		e.free()

## Korytarz 2 kafli: pod skałą albo (`deck`) pod kładką 0,24 kafla w drugim wierszu, jak pomosty Pompowni.
class Tunnel:
	var deck := false
	var block := false                         ## obok kładki mur tej samej wysokości (2 kafle), lico w x = ±32 px
	func shape(c: int, r: int) -> float:
		return 1.0 if block and r >= -2 and absi(2 * c + 1) >= 5 else 1.0 if r >= 0 or (r <= -3 and not deck) else 0.24 if r == -2 and deck else 0.0
	func roof() -> float:                      ## px nad gruntem: spód stropu
		return (2.0 - 0.24) * 16.0 if deck else 32.0

class Wall:
	var rows := 12
	var thick := 1.0                           ## grubość stopnia (rows = 1) od góry, w kaflach: 0,24 to płyta kładki
	var single := false                        ## tylko jeden kafel z każdej strony, dalej pusto…
	var beyond := false                        ## …przez jedną kolumnę, a za nią mur 12 kafli
	func shape(c: int, r: int) -> float:
		if beyond and absi(2 * c + 1) >= 9 and r >= -12:
			return 1.0
		return 1.0 if r >= 0 else thick if r >= -rows and (absi(2 * c + 1) == 5 or absi(2 * c + 1) > 5 and not single) else 0.0      # szyb: lico w x = ±32 px

func _corpse_wall() -> void:
	var wall := Wall.new()
	# [w lewo, px do muru, strona strzału w świecie, co robił, ragdoll (a z nim mur) dołącza po (s) — tłum, wysokość muru w kaflach, grubość stopnia
	# (−1: pojedynczy kafel, −2: a kolumnę za nim mur), kl./s]
	for c in [[false, 4.0, -1.0, "stał", 0.0, 12], [false, 8.0, 1.0, "stał", 0.0, 12], [true, 7.0, -1.0, "stał", 0.0, 12], [true, 8.0, -1.0, "stał", 0.0, 12],
			[true, 20.0, -1.0, "stał", 0.0, 12], [false, 4.0, 1.0, "szarża", 0.0, 12], [true, 10.0, -1.0, "szarża", 0.0, 12], [true, 4.0, 1.0, "zamach", 0.0, 12],
			[false, 1.0, 1.0, "szarża", 0.0, 12], [false, 1.0, 1.0, "zamach", 0.0, 12], [true, 4.0, 1.0, "zwrot", 0.0, 12], [false, 6.0, 1.0, "sen", 0.0, 12],
			[true, 8.0, -1.0, "stał", 0.3, 12], [false, 8.0, 1.0, "stał", 0.5, 12], [true, 8.0, -1.0, "stał", 0.8, 12], [false, 8.0, 1.0, "stał", 0.8, 12],
			[false, 1.0, 1.0, "szarża", 0.0, 12, -1.0], [true, 2.0, 1.0, "cios", 0.0, 12, -1.0], [true, 1.0, 1.0, "poślizg", 0.0, 12, -1.0],
			[false, 8.0, 1.0, "stał", 0.0, 1], [true, 4.0, -1.0, "stał", 0.0, 1], [false, 4.0, 1.0, "szarża", 0.0, 1], [true, 16.0, 1.0, "zamach", 0.0, 1],
			[false, 12.0, 1.0, "stał", 0.0, 1], [false, 4.0, 1.0, "zamach", 0.0, 1], [false, 7.0, 1.0, "zamach", 0.0, 1], [true, 1.0, -1.0, "szarża", 0.0, 1], [true, 1.0, 1.0, "stał", 0.0, 1],
			[false, 7.0, -1.0, "stał", 0.0, 1, 0.24], [false, 14.0, 1.0, "stał", 0.0, 1, 0.24], [true, 1.0, 1.0, "stał", 0.0, 1, 0.24], [true, 4.0, -1.0, "szarża", 0.0, 1, 0.24],
			[true, 1.0, 1.0, "cios", 0.0, 1, -1.0, 144.0], [true, 1.0, 1.0, "cios", 0.0, 1, -1.0, 120.0], [false, 8.0, 1.0, "stał", 0.0, 12, 1.0, 144.0],
			[false, 1.0, 1.0, "szarża", 0.0, 1, -2.0], [true, 1.0, -1.0, "szarża", 0.0, 1, -2.0],
			[false, 1.0, 1.0, "szarża", 0.0, 1, -1.0], [true, 2.0, 1.0, "szarża", 0.0, 1, -1.0], [false, 2.0, -1.0, "stał", 0.0, 1, -1.0],
			[false, 4.0, 1.0, "cios", 0.0, 1], [false, 6.0, 1.0, "cios", 0.0, 1], [true, 4.0, 1.0, "cios", 0.0, 1],
			[false, 1.0, 1.0, "szarża", 0.0, 1], [false, 1.0, 1.0, "sen", 0.0, 1], [true, 6.0, 1.0, "sen", 0.0, 1], [true, 1.0, 1.0, "cios", 0.0, 1, -1.0], [true, 9.0, 1.0, "ogłuszony", 0.0, 1, -1.0],
			[true, 1.13, 1.0, "cios", 0.0, 1, -1.0, 120.0], [false, 7.13, -1.0, "szarża", 0.0, 1, -1.0, 120.0]]:      # dłoń wysoko na ciele: ostrze wisiało 0,39 i 0,10 m nad gruntem (REST_BLADE_DROP)
		var flip: bool = c[0]
		wall.rows = c[5]
		wall.thick = minf(absf(c[6]), 1.0) if c.size() > 6 else 1.0
		wall.single = c.size() > 6 and float(c[6]) < 0.0
		wall.beyond = c.size() > 6 and float(c[6]) < -1.0
		var rate: float = c[7] if c.size() > 7 else 60.0
		var e := _make()
		_busy(e, c[3], flip)
		var space := Ragdoll.Space.new()
		space.cells = Callable(wall, "shape")
		e.position.x = (32.0 - float(c[1]) - EDGE) * PX * (-1.0 if flip else 1.0)
		e.set("rag_space", space)
		var body := Body.new()
		if c[4] > 0.0:
			space.max_starts = 1
			space.join(body)
		e.die(c[2])
		e.corpse_hold = 60.0
		var first := {}
		if c[4] > 0.0:                           # bez fizyki nie zna muru: ostrze cofa się dopiero od tej chwili
			first = _lay(e, flip, c[4], rate)
			space.max_starts = 0
		var before := 0.0
		for pt: Vector3 in (e.get("_blade") as Array)[3]:
			before = maxf(before, (_hand(e) * pt).x * (-1.0 if flip else 1.0) - 32.0 * PX)
		var m := _lay(e, flip, 3.0, rate, Callable(), wall if c[5] == 1 else null)
		var tag := "zwłoki %.0f px przed %s %s (%s%s)" % [c[1], "przepierzeniem" if c[5] > 1 and wall.single else "murem" if c[5] > 1 else "kaflem i murem" if wall.beyond else "jednym kaflem" if wall.single else "stopniem" if wall.thick == 1.0 else "kładką", "w lewo" if flip else "w prawo", c[3], ", ragdoll po %.1f s" % c[4] if c[4] > 0.0 else ", %.0f kl./s" % rate if rate != 60.0 else ""]
		var step: bool = c[5] == 1
		if wall.beyond:                          # w szczelinie węższej niż broń rękojeść zostaje w kaflu, ale ostrze nie wchodzi w mur za nią
			_ok(float(m["last"]) - 64.0 * PX < 0.05, "%s: ostrze %.2f m od muru za kaflem (ma być ≥ −0.05)" % [tag, 64.0 * PX - float(m["last"])])
			_ok(float(m["leap"]) < LEAP_MAX and float(m["jerk"]) < WALL_LEAP and float(m["spin"]) < TURN_MAX, "%s: ręka bez skoków (dłoń do %.1f m/s, łokieć do %.1f m/s)" % [tag, m["leap"], m["jerk"]])
			e.free()
			continue
		if step:                                 # ostrze przed stopniem albo na nim
			var deep := _in_solid(e, wall)
			var gap := _over_step(e, wall)
			_ok(deep < 0.08 and gap < REST_GAP, "%s: tasak albo pięść leży (%.3f m nad podporą, ostrze %.2f m nad gruntem, pochylenie %.0f°), najwyżej %.3f m w kaflu" % [tag, gap, m["low"], m["pitch"], deep])
			_ok(float(m["late"]) < LATE_TIP and float(m["through"]) < 0.3, "%s: gdy ciało już leży, ostrze nie przeskakuje (czubek %.1f m/s), w upadku przecina kafel %.2f s" % [tag, m["late"], m["through"]])
		else:                                    # ciało, które bez fizyki padło już w mur, wychodzi z niego razem z tasakiem
			var body_in := float(m["body"]) - 32.0 * PX
			_ok(float(m["last"]) - 32.0 * PX < 0.05 and body_in < BODY_IN and float(m["reach"]) - 32.0 * PX < maxf(0.15, before + 0.05),
					"%s: ostrze w upadku %.2f m za licem (na początku %.2f m), na końcu %.2f m (ciało %.2f m)" % [tag, float(m["reach"]) - 32.0 * PX, before, float(m["last"]) - 32.0 * PX, body_in])
		if not first.is_empty():
			m = _both(first, m)
		_ok(float(m["spin"]) < TURN_MAX and float(m["dive"]) > (DIVE if rate == 60.0 else DIVE_FAST), "%s: w upadku ostrze %.3f m nad gruntem, dłoń %.1f rad/s" % [tag, m["dive"], m["spin"]])
		_ok(float(m["low"]) > -0.01 and (step or float(m["low"]) < BLADE_UP) and float(m["grip"]) > -0.01 and absf(float(m["pitch"])) < (75.0 if step else 70.0) and float(m["flat"]) > FLAT and float(m["skin"]) > -0.01,
				"%s: tasak na gruncie (ostrze %.3f m, rękojeść %.3f m), pochylenie %.0f°, płazem do kamery (%.2f)" % [tag, m["low"], m["grip"], m["pitch"], m["flat"]])
		_ok(float(m["leap"]) < LEAP_MAX and float(m["jerk"]) < WALL_LEAP, "%s: ręka odsuwa się płynnie (względem barku dłoń do %.1f m/s, łokieć do %.1f m/s)" % [tag, m["leap"], m["jerk"]])
		_deep(tag, m, "near_low", CLAWS if step else CLAWS_WALL)
		e.free()
	_corpse_slides()
	_corpse_deck_wall()

## Ciało zsuwa się ze stopnia dopiero po 2 s: zwłoki czekają na tasak, a nie zastygają z nim w powietrzu (0,62 m nad gruntem).
func _corpse_slides() -> void:
	var wall := Wall.new()
	wall.rows = 1
	var e := _make()
	_busy(e, "cios", true)
	var space := Ragdoll.Space.new()
	space.cells = Callable(wall, "shape")
	e.position.x = -(32.0 - 4.0 - EDGE) * PX
	e.set("rag_space", space)
	e.die(1.0)
	e.corpse_hold = 60.0
	var m := _lay(e, true, 4.0, 240.0, Callable(), wall)
	var hips := _bone(e, "Hips").origin
	_ok(absf(hips.x) < 32.0 * PX and hips.y < 16.0 * PX and _skin_in(e, wall) < BODY_IN, "zwłoki zsuwają się ze stopnia: biodra %.2f m przed licem, na %.2f m" % [32.0 * PX - absf(hips.x), hips.y])
	_ok(bool(e.get("_death_rest")) and _in_solid(e, wall, 0.15) > 0.0, "zwłoki zsuwają się ze stopnia: tasak na końcu %.2f m nad gruntem" % m["low"])
	e.free()

## Koniec gruntu 4 kafle nad następnym (jak `Ledge` w test_enemy_ragdoll.gd): skała albo cienki pomost, w prawo albo w lewo.
class Ledge:
	var high := 0                              ## równy grunt tyle kafli niżej (`flat`)
	func flat(_c: int, r: int) -> float:
		return 1.0 if r >= high else 0.0
	var dir := 1
	var thick := 1.0
	func shape(c: int, r: int) -> float:
		if r >= 4:
			return 1.0
		return (thick if r == 0 or thick >= 1.0 else 0.0) if r >= 0 and (c < 1 if dir > 0 else c >= -1) else 0.0

## Najgłębiej w litym kaflu albo desce, m: cała powierzchnia broni (`_steel`). `lower`: broń opuszczona o tyle (m) — zero znaczy, że na niczym
## nie leży. `blade`: samo ostrze, bez rękojeści.
func _in_solid(e: Node3D, map: Object, lower := 0.0, blade := false) -> float:
	var hand := _hand(e)
	var axis: Vector3 = (e.get("_blade") as Array)[1]
	var worst := 0.0
	for pt in _steel(e):
		if not blade or pt.dot(axis) > Enemy3D.BLADE_FROM:
			worst = maxf(worst, _depth_in(map, hand * pt - Vector3(0.0, lower, 0.0)))
	return worst

## m: jak głęboko punkt świata `q` tkwi w kaflu `map`: do wierzchu albo z boku do pustej kolumny; 0 — nie tkwi. `solid`: bez desek.
func _depth_in(map: Object, q: Vector3, solid := false) -> float:
	var x := q.x / PX / 16.0
	var y := -q.y / PX / 16.0
	var c := floori(x)
	var r := floori(y)
	var full: float = map.shape(c, r)
	if full <= 0.0 or y - r > full or (solid and full < 1.0):
		return 0.0
	var out := y - r                           # kafle do wierzchu, a z boku do pustej kolumny
	var up := r - 1
	while map.shape(c, up) >= 1.0 and up > r - 14:
		out += 1.0
		up -= 1
	if map.shape(c - 1, r) < full:
		out = minf(out, x - c)
	if map.shape(c + 1, r) < full:
		out = minf(out, c + 1.0 - x)
	return out * 16.0 * PX

## Najgłębiej w litym kaflu (bez desek), m: skóra ciała, bez broni.
func _skin_in(e: Node3D, map: Object) -> float:
	var hull: Array = e.get("_hull")
	var steel: PackedByteArray = e.get("_weapon_skin")
	var sk: Skeleton3D = e.get("_sk")
	var poses := {}
	var worst := 0.0
	for i in hull.size():
		if steel[i] == 0:
			worst = maxf(worst, _depth_in(map, sk.global_transform * (e.call("_hull_point", hull[i], poses) as Vector3), true))
	return worst

## Zwłoki na krawędzi skały i pomostu: tasak leży na desce albo zwisa za jej końcem, nie przechodzi przez nią na wylot, a ręka się nie szarpie.
func _corpse_edge() -> void:
	var top := 0
	var fell := 0
	# [grubość, strona końca, w lewo, m od krawędzi, co robił, strona strzału (1: z przodu)]
	var list := []
	for thick in [1.0, 0.24]:
		for dir in [1, -1]:
			for flip in [false, true]:
				for off in [0.25, 1.2, 2.0, 2.4, 2.8, 3.2] if (dir > 0) != flip else [0.25, 1.2]:
					list.append([thick, dir, flip, off, "stał", 1.0])
	# ciało zsuwa się za krawędź już po upadku: dłoń skakała tu z gruntu pod krawędzią na jej wierzch (do 82 m/s)
	for thick in [1.0, 0.24]:
		list.append_array([[thick, -1, true, 19.0 * PX, "cios", -1.0], [thick, -1, true, 19.0 * PX, "cios", 1.0], [thick, -1, true, 19.0 * PX, "ogłuszony", -1.0],
				[thick, 1, false, 29.0 * PX, "szarża", -1.0], [thick, 1, false, 24.0 * PX, "sen", 1.0], [thick, 1, false, 14.0 * PX, "ogłuszony", 1.0]])
	for c in list:
		var thick: float = c[0]
		var dir: int = c[1]
		var flip: bool = c[2]
		var off: float = c[3]
		var ledge := Ledge.new()
		ledge.dir = dir
		ledge.thick = thick
		var space := Ragdoll.Space.new()
		space.cells = Callable(ledge, "shape")
		var e := _make()
		e.position.x = (16.0 * PX - off) * dir
		e.set("rag_space", space)
		_busy(e, c[4], flip)
		e.die(float(c[5]) * (-1.0 if flip else 1.0))
		e.corpse_hold = 60.0
		var m := _lay(e, flip, 4.0, 60.0, Callable(), ledge)
		var deep := _in_solid(e, ledge)
		var hips := _bone(e, "Hips").origin
		fell += int(hips.y < -2.0)
		top += int(hips.y > -0.5)
		var tag := "%s, koniec z %s, %s, %.2f m od krawędzi (%s, strzał z %s)" % ["skała" if thick >= 1.0 else "pomost", "prawej" if dir > 0 else "lewej", "w lewo" if flip else "w prawo", off, c[4], "przodu" if float(c[5]) > 0.0 else "tyłu"]
		_ok(deep < 0.05 and float(m["through"]) < 0.5, "%s: tasak %.3f m w skale albo desce, w upadku przecina ją %.2f s (biodra na %.2f m, ostrze na %.2f m)" % [tag, deep, m["through"], hips.y, m["low"]])
		_ok(float(m["leap"]) < LEAP_MAX and float(m["jerk"]) < WALL_LEAP and float(m["spin"]) < TURN_MAX,
				"%s: ręka bez skoków (dłoń do %.1f m/s i %.1f rad/s, łokieć do %.1f m/s)" % [tag, m["leap"], m["spin"], m["jerk"]])
		_ok(not bool(e.get("_death_rest")) or _in_solid(e, ledge, 0.1) > 0.0, "%s: zastygłe zwłoki nie trzymają tasaka w powietrzu" % tag)
		if c[4] != "stał":
			_ok(hips.y < -1.0, "%s: ciało zsunęło się za krawędź (biodra na %.2f m)" % [tag, hips.y])
		e.free()
	_ok(top >= 4 and fell >= 2, "krawędź: %d ciał zostało na górze, %d spadło" % [top, fell])

class Flat:
	var shelf := 99                            ## od tej kolumny półka o wysokości jednego kafla
	func shape(c: int, r: int) -> float:
		return 1.0 if r >= 0 or (r == -1 and c >= shelf) else 0.0

## Podpora wyżej niż grunt pod stopami: brzeg kałuży (view3d.gd obniża brodzącego o `wade`) i inne zwłoki.
func _corpse_prop() -> void:
	for flip in [false, true]:
		var sgn := -1.0 if flip else 1.0
		var tag := "w lewo" if flip else "w prawo"
		var e := _make()
		var flat := Flat.new()
		var space := Ragdoll.Space.new()
		space.cells = Callable(flat, "shape")
		e.position = Vector3(1.0 * sgn, -WADE, 0.0)
		_go(e, "idle", 0.5, flip)
		e.set("rag_space", space)
		e.die(sgn)
		e.corpse_hold = 60.0
		var rag: RefCounted = e.get("_ragdoll")
		var bank := func(q: Vector3) -> float:
			return -WADE if (rag.get("_ignore") as Dictionary).has(Vector2i(floori(q.x / PX / Ragdoll.TILE), 0)) else 0.0
		var m := _lay(e, flip, 3.0, 60.0, bank)
		_ok(minf(m["low"], m["grip"]) > -0.02 and float(m["low"]) < BLADE_UP, "zwłoki na brzegu kałuży %s: tasak nad posadzką (ostrze %.3f m, rękojeść %.3f m)" % [tag, m["low"], m["grip"]])
		e.free()
	# na wcześniejszych, zastygłych zwłokach Wołka i obok nich: [w lewo, przesunięcie Wołka w przód (m), ragdoll dołącza po (s) — tłum]
	var on := {false: 0, true: 0}
	for c in [[false, 0.0, 0.0], [false, 1.0, 0.0], [false, 2.0, 0.0], [false, 2.2, 0.0], [true, 0.0, 0.0], [true, 1.0, 0.0], [true, 1.3, 0.0], [true, 1.5, 0.0], [true, 1.7, 0.0],
			[false, 0.0, 0.9], [false, 2.0, 0.9], [true, 0.0, 0.9], [true, 1.5, 0.9]]:
		var flip: bool = c[0]
		var sgn := -1.0 if flip else 1.0
		var tag := "%s (Wołek %.1f m w przód%s)" % ["w lewo" if flip else "w prawo", c[1], ", ragdoll po %.1f s" % c[2] if c[2] > 0.0 else ""]
		var heap := Ragdoll.Space.new()
		var w := _make("wolek")
		w.set("rag_space", heap)
		w.position.x = float(c[1]) * sgn
		_go(w, "idle", 0.2, flip)
		w.die(sgn)
		w.corpse_hold = 60.0
		for f in 300:
			_step(w, "death", flip, 0.0, {"alive": false})
		var r := _make()
		r.set("rag_space", heap)
		_go(r, "idle", 0.2, flip)
		var body := Body.new()
		if c[2] > 0.0:
			heap.max_starts = 1
			heap.join(body)
		r.die(sgn)
		r.corpse_hold = 60.0
		var leap := 0.0
		if c[2] > 0.0:
			leap = float(_lay(r, flip, c[2], 60.0)["leap"])
			heap.max_starts = 0
		var m := _lay(r, flip, 4.0, 60.0)
		leap = maxf(leap, m["leap"])
		var deep := -INF
		var other: RefCounted = w.get("_ragdoll")
		for pt in _steel(r):
			var q := _hand(r) * pt
			for j in other.world_pos.size():
				deep = maxf(deep, other.world_r[j] - q.distance_to(other.world_pos[j]))
		on[flip] += int(deep > -0.02 and float(m["low"]) > 0.05)
		_ok(deep < 0.06 and (deep > -0.05 or float(m["low"]) < BLADE_UP) and minf(m["low"], m["grip"]) > -0.01 and leap < LEAP_MAX and float(m["road"]) < 2.0,
				"zwłoki na zwłokach %s: tasak %.2f m w ciele pod spodem (nad gruntem %.2f m), dłoń względem barku do %.1f m/s, droga czubka po upadku %.2f m" % [tag, deep, m["low"], leap, m["road"]])
		r.free()
		w.free()
	_ok(on[false] >= 2 and on[true] >= 1, "tasak oparty na zwłokach pod spodem: %d ustawienia w prawo, %d w lewo" % [on[false], on[true]])
	_corpse_over()
	_support()
	_tiles_near()
	_corpse_waits()

## Podpora broni pod punktem (`support_y`) liczy się od dłoni w dół: dłoń nad cienką płytą i w jej grubości — wierzch płyty, pod płytą — grunt pod
## nią; punkt, który zszedł pod deskę pomostu, dalej podpiera deska, a nie grunt 4 kafle niżej.
func _support() -> void:
	var tile := 16.0 * PX
	for flip in [false, true]:
		var sgn := -1.0 if flip else 1.0
		var wall := Wall.new()
		wall.rows = 1
		wall.thick = 0.24
		var ledge := Ledge.new()
		ledge.dir = int(sgn)
		ledge.thick = 0.24
		# [kafle, wróg od środka (px), punkt w przód (m), jego wysokość, wysokość dłoni, podpora (m)]
		for c in [[wall, 28.0 - EDGE, (40.0 - 28.0 + EDGE) * PX, 0.5, 1.5, tile], [wall, 28.0 - EDGE, (40.0 - 28.0 + EDGE) * PX, 0.5, tile - 0.15, tile],
				[wall, 28.0 - EDGE, (40.0 - 28.0 + EDGE) * PX, 0.5, 0.8, 0.0], [ledge, 8.0, 0.2, -1.0, 0.3, 0.0], [ledge, 8.0, 0.2, -1.0, -0.8, -4.0 * tile]]:
			var e := _make()
			var space := Ragdoll.Space.new()
			space.cells = Callable(c[0], "shape")
			e.position.x = float(c[1]) * PX * sgn
			_go(e, "idle", 0.2, flip)
			e.set("rag_space", space)
			e.die(sgn)
			_lay(e, flip, 0.1, 60.0)
			var y: float = (e.get("_ragdoll") as RefCounted).call("support_y", Vector3(c[2], c[3], 0.0), c[4])
			_ok(absf(y - float(c[5])) < 0.01, "podpora %s, %s: punkt na %.1f m, dłoń na %.2f m — %.2f m (ma być %.2f)" % ["płyty" if c[0] == wall else "deski", "w lewo" if flip else "w prawo", c[3], c[4], y, c[5]])
			e.free()

## Miary kafli przy dłoni zwłok, wprost: droga do muru, wyjście z pojedynczego kafla, stopień pod barkiem i strop nad punktem. Lico kafla 32 px.
func _tiles_near() -> void:
	var tile := 16.0 * PX
	for flip in [false, true]:
		var sgn := -1.0 if flip else 1.0
		var wall := Wall.new()
		wall.rows = 1
		var e := _make()
		var space := Ragdoll.Space.new()
		space.cells = Callable(wall, "shape")
		e.position.x = 15.0 * PX * sgn
		_go(e, "idle", 0.2, flip)
		e.set("rag_space", space)
		e.die(sgn)
		_lay(e, flip, 0.1, 60.0)
		var rag: RefCounted = e.get("_ragdoll")
		var own := Vector2i(-3 if flip else 2, -1)
		var at := func(px: float, y: float) -> Vector3: return Vector3((px - 15.0) * PX, y, 0.0)
		var before: Vector3 = at.call(25.0, 0.5)
		var inside: Vector3 = at.call(40.0, 0.5)
		var got := []
		rag.set("_ignore", {})
		got.append(rag.call("room_ahead", before, 1.6))
		rag.set("_ignore", {own: false})          # w chwili śmierci była w nim sama ręka: dla broni dalej mur
		got.append(rag.call("room_ahead", before, 1.6))
		rag.set("_ignore", {own: true})           # był w nim tułów
		got.append(rag.call("room_ahead", before, 1.6))
		got.append(rag.call("room_above", inside, 1.6))
		got.append(rag.call("hung_top", before, at.call(40.0, 1.8)))
		got.append(rag.call("hung_top", before, at.call(40.0, 1.0)))
		got.append(rag.call("hung_top", before, at.call(20.0, 1.8)))
		got.append(rag.call("way_out", inside))
		wall.single = true
		(rag.get("_cells") as Dictionary).clear()
		got.append(rag.call("way_out", inside))
		got.append(rag.call("way_out", at.call(52.0, 0.5)))
		got.append(rag.call("way_out", before))
		# przepierzenie grube na jeden kafel, a wysokie na dwa: mur, choć tkwi w nim tułów
		wall.rows = 2
		(rag.get("_cells") as Dictionary).clear()
		got.append(rag.call("room_ahead", before, 1.6))
		got.append(rag.call("room_above", inside, 1.6))
		got.append(rag.call("way_out", inside))
		got.append(rag.call("way_out", at.call(52.0, 0.5)))
		# płyta 0,24 kafla: stopień tylko dla punktu w niej i nad nią
		wall.rows = 1
		wall.thick = 0.24
		(rag.get("_cells") as Dictionary).clear()
		got.append(rag.call("step_top", inside))
		got.append(rag.call("step_top", at.call(40.0, tile - 0.1)))
		got.append(rag.call("step_top", at.call(40.0, tile + 0.5)))
		var want := [7.0 * PX, 7.0 * PX, 1.6, 1.6, tile, -INF, -INF, -INF, 8.0 * PX, -4.0 * PX, -INF, 7.0 * PX, 1.6, -INF, -INF, 0.0, tile, tile]
		var same := true
		for i in want.size():
			same = same and (got[i] == want[i] or absf(float(got[i]) - float(want[i])) < 0.01)
		_ok(same, "miary kafli przy dłoni %s: %s (ma być %s)" % ["w lewo" if flip else "w prawo", got, want])
		e.free()

## Zwłoki zastygają dopiero z bronią na miejscu: dłoń z tasakiem odrzucona tuż przed zastygnięciem dochodzi na grunt, a nie zostaje w powietrzu.
func _corpse_waits() -> void:
	for flip in [false, true]:
		var fall := func() -> Node3D:
			var body := _make()
			_go(body, "idle", 0.5, flip)
			body.die(-1.0 if flip else 1.0)
			body.corpse_hold = 60.0
			return body
		var twin: Node3D = fall.call()          # bliźniak pokazuje, w której klatce zwłoki same zastygają: tasak odrzucamy dwie klatki wcześniej
		var frames := 0
		while not bool(twin.get("_death_rest")) and frames < 300:
			_step(twin, "death", flip, 0.0, {"alive": false, "hp_frac": 0.0})
			frames += 1
		twin.free()
		var e: Node3D = fall.call()
		_lay(e, flip, (frames - 2 + 0.5) * DT, 60.0)
		var early: bool = e.get("_death_rest")
		e.set("_rest_hand", (e.get("_rest_hand") as Vector3) + Vector3(0.0, 0.9, 0.0))
		var up: float = _lay(e, flip, DT, 60.0)["low"]
		var m := _lay(e, flip, 1.0, 60.0)
		_ok(not early and up > 0.3 and float(m["low"]) < BLADE_UP and bool(e.get("_death_rest")), "zwłoki %s czekają na tasak: odrzucony na %.2f m leży na %.3f m" % ["w lewo" if flip else "w prawo", up, m["low"]])
		e.free()

## Ciało, które nie leżało pod spodem, tasaka nie podnosi: Wołek pada na broń leżącego Rzeźnika, a drugi leży już na półce kafel wyżej.
func _corpse_over() -> void:
	for flip in [false, true]:
		for late in [1.0, 1.2, 1.4]:
			var sgn := -1.0 if flip else 1.0
			var space := Ragdoll.Space.new()
			var r := _make()
			r.set("rag_space", space)
			_go(r, "idle", 0.2, flip)
			r.die(sgn)
			r.corpse_hold = 60.0
			var w := _make("wolek")
			w.set("rag_space", space)
			w.position.x = 1.6 * sgn
			_go(w, "idle", 0.2, not flip)
			_lay(r, flip, late, 60.0)
			w.die(-sgn)
			w.corpse_hold = 60.0
			var high := 0.0
			var m := {}
			for f in 240:
				_step(w, "death", not flip, 0.0, {"alive": false})
				m = _lay(r, flip, DT, 60.0)
				if f > 90:
					high = maxf(high, m["low"])
			_ok(high < 0.2, "zwłoki %s, Wołek pada na tasak po %.1f s: ostrze najwyżej %.2f m nad gruntem" % ["w lewo" if flip else "w prawo", late, high])
			r.free()
			w.free()
	var shelf := Flat.new()
	shelf.shelf = 3                              # lico w x = 48 px
	var space := Ragdoll.Space.new()
	space.cells = Callable(shelf, "shape")
	var w := _make("wolek")
	w.set("rag_space", space)
	w.position = Vector3(56.0 * PX, 16.0 * PX, 0.0)
	_go(w, "idle", 0.2)
	w.die(-1.0)
	w.corpse_hold = 60.0
	for f in 300:
		_step(w, "death", false, 0.0, {"alive": false})
	_ok(_bone(w, "Hips").origin.y > 16.0 * PX, "Wołek leży na półce (biodra na %.2f m)" % _bone(w, "Hips").origin.y)
	var r := _make()
	r.set("rag_space", space)
	r.position.x = 14.0 * PX
	_go(r, "idle", 0.2)
	r.die(1.0)
	r.corpse_hold = 60.0
	var m := _lay(r, false, 4.0, 60.0)
	_ok(float(m["low"]) < BLADE_UP and float(m["leap"]) < LEAP_MAX, "zwłoki pod półką z Wołkiem: tasak na gruncie (ostrze %.3f m), dłoń do %.1f m/s" % [m["low"], m["leap"]])
	r.free()
	w.free()

## Ranny oddycha głębiej (`wounds.breath`): tasak w zwisie dalej nie szoruje po gruncie.
func _tired() -> void:
	var worst := INF
	var tired := 0.0
	for life in [11, 23, 42]:
		var e := _make()
		e.set("life_seed", life)
		for f in 480:
			_step(e, "idle", life == 23, 0.0, {"hp_frac": 0.1})
			for pt: Vector3 in (e.get("_blade") as Array)[3]:
				worst = minf(worst, (_hand(e) * pt).y)
		tired = maxf(tired, float(e.get("low_hp")))
		e.free()
	_ok(tired == 1.0 and worst > 0.03, "ranny w spoczynku: tasak co najmniej %.2f m nad gruntem" % worst)

## Części skóry (powierzchnia 0) po scaleniu wierzchołków w tym samym miejscu: {"parts": [[numery wierzchołków]], "open": otwarte krawędzie}.
func _parts(e: Node3D) -> Dictionary:
	var arr := (e.get("_mesh") as MeshInstance3D).mesh.surface_get_arrays(0)
	var vs: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
	var idx: PackedInt32Array = arr[Mesh.ARRAY_INDEX]
	var first := {}
	var weld := PackedInt32Array()
	for v in vs.size():
		var key := Vector3i((vs[v] * 100000.0).round())
		if not first.has(key):
			first[key] = v
		weld.append(first[key])
	var parent := PackedInt32Array(range(vs.size()))
	var top := func(i: int) -> int:
		while parent[i] != i:
			parent[i] = parent[parent[i]]
			i = parent[i]
		return i
	var edges := {}
	@warning_ignore("integer_division")
	for t in idx.size() / 3:
		for c in 3:
			var a := weld[idx[t * 3 + c]]
			var b := weld[idx[t * 3 + (c + 1) % 3]]
			var k := Vector2i(mini(a, b), maxi(a, b))
			edges[k] = int(edges.get(k, 0)) + 1
			parent[top.call(a)] = top.call(b)
	var by := {}
	for v in first.values():
		by.get_or_add(top.call(v), PackedInt32Array()).append(v)
	return {"parts": by.values(), "open": edges.values().count(1)}

func _to_triangle(q: Vector3, a: Vector3, b: Vector3, c: Vector3) -> float:
	var n := (b - a).cross(c - a)
	if n.length_squared() > 1e-20:
		n = n.normalized()
		var p := q - n * n.dot(q - a)
		if (b - a).cross(p - a).dot(n) >= 0.0 and (c - b).cross(p - b).dot(n) >= 0.0 and (a - c).cross(p - c).dot(n) >= 0.0:
			return absf(n.dot(q - a))
	var out := INF
	for s: Array in [[a, b], [b, c], [c, a]]:
		out = minf(out, q.distance_to(Geometry3D.get_closest_point_to_segment(q, s[0], s[1])))
	return out

## Odległość dwóch brył wypukłych po `n` wierzchołków (`pts` od `a` i od `b`); 0, gdy bliżej niż `touch`. Szuka najkrótszego wektora różnicy brył
## (Gilbert): każdy krok daje kierunek, a rzut brył na niego dowodzi przerwy, także bocznej, której nie widać na osi między środkami.
func _apart(pts: PackedVector3Array, a: int, b: int, n: int, touch: float) -> float:
	var v := pts[b] - pts[a]
	var proven := 0.0
	for _i in 400:
		var size := v.length()
		if size < touch:
			return 0.0
		var far := pts[a]
		var near := pts[b]
		for k in n:
			if pts[a + k].dot(v) > far.dot(v):
				far = pts[a + k]
			if pts[b + k].dot(v) < near.dot(v):
				near = pts[b + k]
		var w := near - far
		proven = maxf(proven, w.dot(v) / size)
		if size - proven < touch:
			return proven if proven > touch else 0.0
		v = Geometry3D.get_closest_point_to_segment(Vector3.ZERO, v, w)
	return v.length()                          # bez rozstrzygnięcia: górne ograniczenie, żeby przerwa się nie ukryła

func _chains() -> void:
	var was: bool = Char3D.braid_spring
	Char3D.braid_spring = true
	var e := _make()
	Char3D.braid_spring = was
	var mesh := (e.get("_mesh") as MeshInstance3D).mesh
	var arr := mesh.surface_get_arrays(0)
	var vs: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
	var uv: PackedVector2Array = arr[Mesh.ARRAY_TEX_UV]
	var bs: PackedInt32Array = arr[Mesh.ARRAY_BONES]
	var ws: PackedFloat32Array = arr[Mesh.ARRAY_WEIGHTS]
	@warning_ignore("integer_division")
	var per := bs.size() / vs.size()
	var split := _parts(e)
	var links: Array[PackedInt32Array] = []
	var other := 0
	var soft := 0                              # ogniwa o różnych wagach: gięłyby się
	for part: PackedInt32Array in split["parts"]:
		if not Array(part).all(func(v: int) -> bool: return LINK_TILE.has_point(uv[v])):
			other += 1
			continue
		links.append(part)
		var a := part[0]
		for v in part:
			if bs.slice(v * per, v * per + per) != bs.slice(a * per, a * per + per) or ws.slice(v * per, v * per + per) != ws.slice(a * per, a * per + per):
				soft += 1
				break
	_ok(other == 1 and int(split["open"]) <= OPEN_MAX, "skóra w jednym kawałku, bez strzępów: %d, otwartych krawędzi %d" % [other, split["open"]])
	_ok(links.size() == LINKS and links.all(func(l: PackedInt32Array) -> bool: return l.size() == LINK_POINTS) and soft == 0,
		"%d ogniw łańcuchów, wszystkie sztywne (giętkich %d)" % [links.size(), soft])
	# tekstura ciała: żaden trójkąt nie wychodzi poza atlas ani nie rozciąga się przez obce wyspy
	var tris: PackedInt32Array = arr[Mesh.ARRAY_INDEX]
	var cells := {}                            # komórka → trójkąty skóry (bez stali), które przez nią przechodzą
	var stray := 0
	var side := 0.0
	for t in range(0, tris.size(), 3):
		if LINK_TILE.has_point(uv[tris[t]]) and LINK_TILE.has_point(uv[tris[t + 1]]) and LINK_TILE.has_point(uv[tris[t + 2]]):
			continue
		var box := AABB(vs[tris[t]], Vector3.ZERO)
		for k in 3:
			var u := uv[tris[t + k]]
			stray += int(u.x < -0.001 or u.y < -0.001 or u.x > 1.001 or u.y > 1.001)
			side = maxf(side, u.distance_to(uv[tris[t + (k + 1) % 3]]) * 2048.0)
			box = box.expand(vs[tris[t + k]])
		var lo := Vector3i((box.position / HULL_CELL).floor())
		var hi := Vector3i((box.end / HULL_CELL).floor())
		for x in range(lo.x, hi.x + 1):
			for y in range(lo.y, hi.y + 1):
				for z in range(lo.z, hi.z + 1):
					var cell := Vector3i(x, y, z)
					if not cells.has(cell):
						cells[cell] = []
					cells[cell].append(t)
	_ok(stray == 0 and side < UV_EDGE, "tekstura ciała w atlasie: %d rogów poza nim, najdłuższy bok trójkąta %.0f px" % [stray, side])
	var skin_far := func(q: Vector3) -> float:         # odległość od powierzchni skóry, najwyżej HULL_CELL
		var near := HULL_CELL
		var at := Vector3i((q / HULL_CELL).floor())
		for x in [-1, 0, 1]:
			for y in [-1, 0, 1]:
				for z in [-1, 0, 1]:
					for t: int in cells.get(at + Vector3i(x, y, z), []):
						near = minf(near, _to_triangle(q, vs[tris[t]], vs[tris[t + 1]], vs[tris[t + 2]]))
		return near
	# otoczka ciała z pliku (SPEC `hull`): gra jej używa, kości są w szkielecie, a punkty leżą na skórze tej siatki
	var steel: PackedByteArray = e.get("_weapon_skin")
	var hull: Array = e.get("_hull")
	var sk: Skeleton3D = e.get("_sk")
	var saved: Dictionary = (load(String(Enemy3D.SPEC["rzeznik"]["hull"])) as JSON).data
	var same := hull.size() == (saved["samples"] as Array).size()
	var broken := 0
	var flesh := 0
	var off := 0
	for i in hull.size():
		var q := Vector3.ZERO
		var sum := 0.0
		for inf: Array in hull[i]:
			if int(inf[0]) < 0 or int(inf[0]) >= sk.get_bone_count():
				broken += 1
				continue
			q += sk.get_bone_global_rest(int(inf[0])) * (inf[1] as Vector3) * float(inf[2])
			sum += float(inf[2])
		broken += int(absf(sum - 1.0) > 0.01)
		if same:                               # każda kość, punkt i waga próbki, nie tylko pierwsza
			var row: Array = saved["samples"][i]
			same = row.size() == hull[i].size() * 5
			for k in (hull[i].size() if same else 0):
				var inf: Array = hull[i][k]
				same = same and String(sk.get_bone_name(int(inf[0]))) == String(saved["bones"][int(row[k * 5])]) \
					and (inf[1] as Vector3).distance_to(Vector3(row[k * 5 + 1], row[k * 5 + 2], row[k * 5 + 3])) < 1e-5 and absf(float(inf[2]) - float(row[k * 5 + 4])) < 1e-5
		if steel[i] == 0:
			flesh += 1
			off += int(float(skin_far.call(q)) > HULL_OFF)
	_ok(same and broken == 0 and steel.count(1) > 10, "otoczka ciała pochodzi z pliku (%d próbek, złych %d, broń %d)" % [hull.size(), broken, steel.count(1)])
	_ok(off <= flesh * HULL_LOOSE, "otoczka ciała leży na skórze: %d z %d punktów dalej niż %.1f cm" % [off, flesh, HULL_OFF * 100.0])
	# zepsuty plik daje pustą otoczkę (wtedy liczy ją `build`), a nie częściową
	var row0: Array = saved["samples"][0]
	var short: Array = row0.slice(0, row0.size() - 1)
	var alien: Array = row0.duplicate()
	alien[0] = (saved["bones"] as Array).size()
	var text: Array = row0.duplicate()
	text[0] = "0"
	var minus: Array = row0.duplicate()
	minus[4] = -float(minus[4])
	var split_id: Array = row0.duplicate()
	split_id[0] = 0.75
	var heavy: Array = row0.duplicate()
	heavy[4] = 2.0
	var refused := 0
	for bad: Dictionary in [{}, {"bones": saved["bones"], "samples": []}, {"bones": saved["bones"], "samples": [row0, short]}, {"bones": saved["bones"], "samples": [row0, alien]},
			{"bones": saved["bones"], "samples": [row0, []]}, {"bones": ["nie ma takiej"], "samples": [row0]}, {"bones": saved["bones"], "samples": [row0, text]}, {"bones": saved["bones"], "samples": [row0, minus]}, {"bones": saved["bones"], "samples": [row0, split_id]}, {"bones": saved["bones"], "samples": [row0, heavy]}]:
		refused += int(SkinHull.parse(bad, sk).is_empty())
	_ok(refused == 10 and SkinHull.parse(saved, sk).size() == hull.size(), "zepsuty plik otoczki odrzucony w całości (%d z 10)" % refused)
	# krew rany nie wchodzi na stal: maska kafla w shaderze ciała, u innych wrogów shader bez niej
	var body_code := ((e.get("_mesh") as MeshInstance3D).get_active_material(0) as ShaderMaterial).shader.code
	var tile_mask := "if (pin_n > 0 && (UV.x < %.6f || UV.x > %.6f || UV.y < %.6f || UV.y > %.6f)) {" % [LINK_TILE.position.x, LINK_TILE.end.x, LINK_TILE.position.y, LINK_TILE.end.y]
	_ok(tile_mask in body_code and not "if (pin_n > 0) {" in body_code, "rany nie malują krwi na ogniwach (maska kafla stali w shaderze)")
	if links.is_empty():
		e.free()
		return
	# sąsiednie ogniwa w spoczynku; każde poza końcami łańcucha ma dwóch sąsiadów
	var rest := PackedVector3Array()
	for l in links:
		var c := Vector3.ZERO
		for v in l:
			c += vs[v] / l.size()
		rest.append(c)
	var pairs: Array[Vector2i] = []
	for i in rest.size():
		for j in range(i + 1, rest.size()):
			if rest[i].distance_to(rest[j]) < LINK_NEAR:
				pairs.append(Vector2i(i, j))
	# łańcuchy: ogniwa połączone sąsiedztwem; koniec ma jednego sąsiada
	var chain := PackedInt32Array(range(rest.size()))
	var tied := PackedInt32Array()
	tied.resize(rest.size())
	for p in pairs:
		tied[p.x] += 1
		tied[p.y] += 1
		var from := chain[p.y]
		for i in chain.size():
			chain[i] = chain[p.x] if chain[i] == from else chain[i]
	var ends := 0
	var loose := 0.0
	for i in rest.size():
		if tied[i] == 1:
			ends += 1
			loose = maxf(loose, skin_far.call(rest[i]))
	_ok(ends == 6 and loose < LINK_END, "końce łańcuchów siedzą w ciele: %d końców, najdalej %.1f mm" % [ends, loose * 1000.0])
	# skóra wokół ogniwa: numery wierzchołków ciała w promieniu 0,1 m, przy końcach 0,3 m, bo skóra spod nich odjeżdża (rąk tylko pod ogniwami na nadgarstkach)
	var ns: PackedVector3Array = arr[Mesh.ARRAY_NORMAL]
	var is_arm := {}
	var mi: MeshInstance3D = e.get("_mesh")
	for k in mi.skin.get_bind_count():
		var bn := String(mi.skin.get_bind_name(k))
		for part: String in ["Arm", "Hand", "Claw", "Grip"]:
			if part in bn:
				is_arm[k] = true
	var around: Array[PackedInt32Array] = []   # …jako miejsca w `cloth` (każdy punkt skóry raz, bez kopii na szwach UV)
	for c in rest:
		around.append(PackedInt32Array())
	var cloth := PackedInt32Array()
	var known := {}
	for v in vs.size():
		if known.has(vs[v]) or LINK_TILE.has_point(uv[v]):
			continue
		var arm := 0.0
		for j in per:
			arm += ws[v * per + j] if is_arm.has(bs[v * per + j]) else 0.0
		var slot := cloth.size()
		for i in rest.size():
			if vs[v].distance_squared_to(rest[i]) < (0.09 if tied[i] == 1 else 0.01) and (arm > 0.5) == (absf(rest[i].z) > 0.42):
				around[i].append(slot)
				known[vs[v]] = true
		if known.has(vs[v]):
			cloth.append(v)
	var points := PackedInt32Array()
	var spans: Array[Array] = []               # najdłuższe przekątne ogniwa w spoczynku: [wierzchołek, wierzchołek]
	var length := PackedFloat32Array()
	for l in links:
		points.append_array(l)
		var top := 0.0
		for a in l.size():
			for b in a:
				top = maxf(top, vs[l[a]].distance_to(vs[l[b]]))
		var span := []
		for a in l.size():
			for b in a:
				if vs[l[a]].distance_to(vs[l[b]]) > top * 0.93:
					span.append([a, b])
		spans.append(span)
		length.append(top)
	var worst := {}
	var flat := {}
	var sunk := {}
	var dip := {}                              # największa część jednego łańcucha pod skórą w jednej klatce
	var lost := {}                             # najdłuższy odcinek otwartego łańcucha schowany w całości pod materiałem (bez dwóch ogniw przy końcach)
	var inner := PackedByteArray()
	for i in rest.size():
		inner.append(int(i >= 2 and i + 2 < rest.size() and chain[i - 2] == chain[i] and chain[i + 2] == chain[i] and absf(rest[i].z) < 0.42))
	var tag := [""]
	var last := []                             # ostatnia poza klatki: [ruch, skala, wierzchołki ogniw, ich środki, macierze kości]
	var off_end := {}                          # najdalej koniec łańcucha od najbliższego wierzchołka skóry
	sk.skeleton_updated.connect(func() -> void:
		var name: String = tag[0]
		if name == "":
			return
		var scale := sk.global_transform.basis.get_scale().x
		var skin := _skin(e, points)
		var at := PackedVector3Array()
		var n := 0
		for l in links:
			var c := Vector3.ZERO
			for v in l:
				c += skin[n] / l.size()
				n += 1
			at.append(c)
		for p in pairs:
			worst[name] = maxf(float(worst.get(name, 0.0)), _apart(skin, p.x * LINK_POINTS, p.y * LINK_POINTS, LINK_POINTS, LINK_TOUCH * scale) / scale)
		for i in links.size():
			var now := 0.0
			for s: Array in spans[i]:
				now = maxf(now, skin[i * LINK_POINTS + int(s[0])].distance_to(skin[i * LINK_POINTS + int(s[1])]))
			flat[name] = minf(float(flat.get(name, 1.0)), now / scale / length[i])
		var xf: Array[Transform3D] = []
		for k in mi.skin.get_bind_count():
			var bo := mi.skin.get_bind_bone(k)
			xf.append(sk.global_transform * sk.get_bone_global_pose(bo if bo >= 0 else sk.find_bone(mi.skin.get_bind_name(k))) * mi.skin.get_bind_pose(k))
		last.assign([name, scale, skin, at, xf]))
	# wysokość ogniw nad materiałem: z ostatniej pozy klatki, bo tylko ją widać (szkielet liczy się w klatce kilka razy)
	var seat := func() -> void:
		if last.is_empty():
			return
		var name: String = last[0]
		var scale: float = last[1]
		var skin: PackedVector3Array = last[2]
		var at: PackedVector3Array = last[3]
		var xf: Array[Transform3D] = last[4]
		var body := PackedVector3Array()
		for v in cloth:
			var q := Vector3.ZERO
			for j in per:
				if ws[v * per + j] > 0.0:
					q += (xf[bs[v * per + j]] * vs[v]) * ws[v * per + j]
			body.append(q)
		var under := {}
		var streak := 0
		for i in links.size():
			var count: Array = sunk.get_or_add("%s, łańcuch %d" % [name, chain[i]], [0, 0])
			var best := around[i][0]
			var near := INF
			for c in around[i]:
				var d := body[c].distance_squared_to(at[i])
				if d < near:
					near = d
					best = c
			var nv := Vector3.ZERO
			for j in per:
				var w := cloth[best] * per + j
				nv += (xf[bs[w]].basis * ns[cloth[best]]) * ws[w]
			nv = nv.normalized()
			var low := int((at[i] - body[best]).dot(nv) / scale < LINK_DEEP)
			var top := -INF
			for k in LINK_POINTS:
				top = maxf(top, (skin[i * LINK_POINTS + k] - body[best]).dot(nv) / scale)
			streak = streak + 1 if inner[i] == 1 and top < LINK_SEEN else 0
			lost[name] = maxi(int(lost.get(name, 0)), streak)
			if tied[i] == 1:
				off_end[name] = maxf(float(off_end.get(name, 0.0)), sqrt(near) / scale)
			count[0] += low
			count[1] += 1
			under[chain[i]] = int(under.get(chain[i], 0)) + low
		for c: int in under:
			var key := "%s, łańcuch %d" % [name, c]
			dip[key] = maxf(float(dip.get(key, 0.0)), float(under[c]) / chain.count(c))
		last.clear()
	var run := func(name: String, anim: String, frames: int, vx := 0.0, extra := {}) -> void:
		tag[0] = name
		for f in frames:
			_step(e, anim, false, vx, extra)
			await process_frame
			seat.call()
	await run.call("spoczynek", "idle", 40)
	await run.call("chód", "walk", 90, 60.0)
	for f in 48:
		tag[0] = "zapowiedź"
		_windup(e, 0.8 - f * DT)
		await process_frame
		seat.call()
	e.trigger("attack", "cleave")
	await run.call("cios", "idle", 45)
	await run.call("szarża", "walk", 80, 192.0, {"sp": 2})
	await run.call("poślizg", "idle", 25, 0.0, {"sp": 5})
	await run.call("ogłuszenie", "idle", 50, 0.0, {"sp": 4})
	await run.call("sen", "sleep", 60)
	await run.call("chód", "walk", 30, 60.0)
	e.die(1.0)
	e.corpse_hold = 60.0
	await run.call("zwłoki", "death", 200, 0.0, {"alive": false, "hp_frac": 0.0})
	tag[0] = ""
	var pick := func(d: Dictionary, sgn: float) -> String:
		var out: String = d.keys()[0]
		for name: String in d:
			out = name if float(d[name]) * sgn > float(d[out]) * sgn else out
		return out
	for name: String in sunk:
		sunk[name] = float(sunk[name][0]) / sunk[name][1]
	var wide: String = pick.call(worst, 1.0)
	var thin: String = pick.call(flat, -1.0)
	var deep: String = pick.call(sunk, 1.0)
	var pose: String = pick.call(dip, 1.0)
	_ok(pairs.size() == LINKS - 3 and worst[wide] == 0.0, "bryły sąsiednich ogniw stykają się w każdej klatce: przerwa najwyżej %.1f mm (%s, par %d)" % [worst[wide] * 1000.0, wide, pairs.size()])
	_ok(flat[thin] > LINK_FLAT, "ogniwa trzymają kształt: najkrótsze ma %.0f%% swojej długości (%s)" % [100.0 * flat[thin], thin])
	_ok(sunk[deep] < LINK_SUNK, "ogniwa leżą na skórze i fartuchu: pod nimi najwyżej %.1f%% jednego łańcucha (%s)" % [100.0 * sunk[deep], deep])
	var slow := 0
	var fast := 0
	for name: String in lost:
		if name in ["spoczynek", "chód", "zapowiedź", "cios"]:
			slow = maxi(slow, lost[name])
		else:
			fast = maxi(fast, lost[name])
	_ok(inner.count(1) > 40 and slow <= LINK_RUN and fast <= LINK_RUN_FAST, "łańcuch nie znika pod materiałem: najwyżej %d ogniw z rzędu w chodzie i ciosie, %d w szarży, śnie i na zwłokach %s" % [slow, fast, lost])
	var far_end: String = pick.call(off_end, 1.0)
	_ok(off_end[far_end] < LINK_END_MOVE, "końce łańcuchów w ruchu najdalej %.1f mm od skóry (%s) %s" % [off_end[far_end] * 1000.0, far_end, off_end])
	_ok(dip[pose] < LINK_DIP, "w jednej klatce pod skórą najwyżej %.1f%% łańcucha (%s)" % [100.0 * dip[pose], pose])
	e.free()
