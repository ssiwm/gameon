extends SceneTree
## Broń rozłożona na części w kadrze pracy (STRIP_VIEW_PLAN.md E1): strip_job.gd, strip_view.gd, stations/strip_labels.gd i pliki
## `art/char3d/strip/` (tools/gun_strip.py). Dla każdej broni z układem i każdego zestawu części:
## - pliki: bryła na każdy wpis, budżet trójkątów, nazwy przetłumaczone;
## - złożona broń na początku i na końcu (każda część na swoim miejscu), pełne rozłożenie w fazie czyszczenia;
## - kadr: części i podpisy na ekranie, podpisy bez nakładania się na siebie i na pasek faz — EN / PL, 16:10 … 21:9, obie rozbiórki, oględziny;
## - czynności, dźwięki, nagar, przerwanie, „Ogranicz efekty”; wymiana lufy; wybór, obrót i przybliżenie w oględzinach.
## - broń biała (E3): szczerby rosnące ze stępieniem, świeża krawędź za tarczą i osełką, ostrzenie bez rozbiórki z kadrem przy tarczy, przerwanie,
##   wymiana rękojeści, głowni i samej krawędzi.
## - wymiana w pozostałych gniazdach (E5): magazynek, urządzenie wylotowe i kolba — droga bez skoków, obie części i podpisy w kadrze.
## godot --headless --path prototype -s tools/test_strip_view.gd [-- --gun=p64|m83|spread12|srut8|gniew4|sokol6|widmo1|lr7|hkm9|ciegno6|maczeta|kilof]   (jedna broń — do puszczania równolegle)
const StripView := preload("res://scripts/strip_view.gd")
const StripJob := preload("res://scripts/strip_job.gd")
const StripSlot := preload("res://scripts/strip_slot.gd")
const Parts := preload("res://scripts/parts.gd")
const GunModel := preload("res://scripts/gun_model.gd")
const Front3D := preload("res://scripts/front3d.gd")
const SCREENS := [Vector2(1280, 720), Vector2(1280, 800), Vector2(1720, 720), Vector2(1024, 768)]
const TRIS := {"p64": 120000, "m83": 230000, "spread12": 265000, "srut8": 240000, "gniew4": 255000, "sokol6": 265000, "widmo1": 230000, "lr7": 245000, "hkm9": 215000, "ciegno6": 190000, "maczeta": 105000, "kilof": 130000}  ## trójkątów w pliku (broń + warianty luf + narzędzia)
const SHOWN := {"p64": 100000, "m83": 180000, "spread12": 190000, "srut8": 190000, "gniew4": 195000, "sokol6": 215000, "widmo1": 200000, "lr7": 200000, "hkm9": 180000, "ciegno6": 165000, "maczeta": 75000, "kilof": 60000} ## trójkątów na ekranie w jednym zestawie części
## Warstwy wizualne zajęte przez świat gry: widok nie może ich używać (inaczej jego lampy świecą na mapę, a światła mapy na części)
const TAKEN := 1 | 2 | 8 | 16 | 32 | 64 | 128 | Front3D.LAYER_FRONT | Front3D.LAYER_WALL | Front3D.LAYER_TREE
const BAR := Rect2(0.336, 0.895, 0.328, 0.085)  ## pasek faz na ekranie (ułamki), work_bar.gd
## Zestawy części: fabryczna, każda lufa, wszystko naraz
const KITS := {"p64": [[], ["p64_match"], ["p64_long"], ["p64_ext", "p64_supp", "p64_match"], ["p64_ext", "p64_supp", "p64_long", "p64_stock"]],
	"m83": [[], ["m83_short"], ["m83_rpkbar"], ["m83_rpk40", "m83_pbs1", "m83_akms"], ["m83_drum75", "m83_hider", "m83_rpkbar"], ["m83_short", "m83_pbs1", "m83_drum75", "m83_akms"],
		["m83_rpkbar", "m83_pbs1"]],
	"spread12": [[], ["sp12_sawn"], ["sp12_choke"], ["sp12_drum30", "sp12_ported"], ["sp12_box8", "sp12_sawn", "sp12_ported"], ["sp12_choke", "sp12_drum30", "sp12_ported"]],
	"srut8": [[], ["s8_long"], ["s8_tube", "s8_carrier"], ["s8_pump", "s8_tube"], ["s8_slam", "s8_carrier", "s8_long"], ["s8_long", "s8_pump", "s8_tube", "s8_carrier"]],
	"gniew4": [[], ["g4_short"], ["g4_loader", "g4_heavy"], ["g4_cluster"], ["g4_loader", "g4_cluster", "g4_short"]],
	"sokol6": [[], ["f6_belt"], ["f6_salvo", "f6_belt"], ["f6_seeker"], ["f6_seeker", "f6_belt", "f6_salvo"]],
	"widmo1": [[], ["w1_cap"], ["w1_fast"], ["w1_rails"], ["w1_cap", "w1_over"], ["w1_cap", "w1_fast", "w1_rails"]],
	"lr7": [[], ["lr7_cell"], ["lr7_lens"], ["lr7_diffuser", "lr7_coil"], ["lr7_cell", "lr7_coil", "lr7_lens"]],
	"hkm9": [[], ["hkm_tank"], ["hkm_nozzle"], ["hkm_gel", "hkm_mix"], ["hkm_tank", "hkm_mix", "hkm_nozzle"]],
	"ciegno6": [[], ["c6_twin"], ["c6_bands"], ["c6_tether"], ["c6_twin", "c6_bands", "c6_tether"]],
	"maczeta": [[], ["mc_honed"], ["mc_long"], ["mc_short"], ["mc_exec"], ["mc_long", "mc_honed", "mc_exec"], ["mc_short", "mc_exec"]],
	"kilof": [[], ["kf_sharp"], ["kf_heavy"], ["kf_seismic"], ["kf_sharp", "kf_heavy"], ["kf_sharp", "kf_seismic"]]}
## Wymiany [stara, nowa] albo — gdy widok pokazuje kilka gniazd tej broni — [stara, nowa, gniazdo]
const SWAPS := {"p64": [["", "p64_match"], ["p64_match", "p64_long"], ["p64_long", ""]], "m83": [["", "m83_short"], ["m83_short", "m83_rpkbar"], ["m83_rpkbar", ""]],
	"spread12": [["", "sp12_sawn"], ["sp12_sawn", "sp12_choke"], ["sp12_choke", ""]], "srut8": [["", "s8_long"], ["s8_long", ""]], "gniew4": [["", "g4_short"], ["g4_short", ""]],
	"widmo1": [["", "w1_rails"], ["w1_rails", ""]], "lr7": [["", "lr7_lens"], ["lr7_lens", "lr7_diffuser"], ["lr7_diffuser", ""]], "hkm9": [["", "hkm_nozzle"], ["hkm_nozzle", "hkm_gel"], ["hkm_gel", ""]], "ciegno6": [["", "c6_tether"], ["c6_tether", ""]],
	"maczeta": [["", "mc_long", "stock"], ["mc_long", "mc_short", "stock"], ["mc_short", "", "stock"], ["", "mc_exec", "special"], ["mc_exec", "", "special"], ["", "mc_honed", "edge"], ["mc_honed", "", "edge"]],
	"kilof": [["", "kf_heavy", "head"], ["kf_heavy", "kf_seismic", "head"], ["kf_seismic", "", "head"], ["kf_heavy", "", "head"], ["", "kf_sharp", "edge"], ["kf_sharp", "", "edge"]],
	"sokol6": []}                                  ## bez gniazda lufy — wymianę innych części pokazuje zwykły montaż
## Wymiana lufy z innymi częściami w broni: urządzenie wylotowe musi stanąć na nowym wylocie
const SWAP_MORE := {"p64": [[], ["p64_supp", "p64_ext"]], "m83": [[], ["m83_pbs1", "m83_akms"]], "spread12": [[], ["sp12_ported", "sp12_box8"]], "srut8": [[], ["s8_tube", "s8_carrier", "s8_slam"]],
	"gniew4": [[], ["g4_loader", "g4_heavy"]], "widmo1": [[], ["w1_fast", "w1_cap"]], "lr7": [[], ["lr7_cell", "lr7_coil"]], "hkm9": [[], ["hkm_tank", "hkm_mix"]], "ciegno6": [[], ["c6_twin", "c6_bands"]],
	"maczeta": [[], ["mc_exec"]], "kilof": [[], ["kf_sharp"]]}
## Wymiany w pozostałych gniazdach (E5): [stara, nowa, gniazdo], każda sama i z innymi częściami w broni
const SLOTS := {"m83": [["", "m83_rpk40", "feed"], ["m83_rpk40", "m83_drum75", "feed"], ["m83_drum75", "", "feed"], ["", "m83_pbs1", "muzzle"], ["m83_pbs1", "m83_hider", "muzzle"], ["m83_hider", "", "muzzle"],
	["", "m83_akms", "stock"], ["m83_akms", "", "stock"]],
	"p64": [["", "p64_ext", "feed"], ["p64_ext", "", "feed"], ["", "p64_supp", "muzzle"], ["p64_supp", "", "muzzle"], ["", "p64_stock", "stock"], ["p64_stock", "", "stock"]],
	"spread12": [["", "sp12_drum30", "feed"], ["sp12_drum30", "sp12_box8", "feed"], ["sp12_box8", "", "feed"], ["", "sp12_ported", "muzzle"], ["sp12_ported", "", "muzzle"]],
	"srut8": [["", "s8_tube", "feed"], ["s8_tube", "", "feed"], ["", "s8_carrier", "stock"], ["s8_carrier", "", "stock"],
		["", "s8_pump", "action"], ["s8_pump", "s8_slam", "action"], ["s8_slam", "s8_pump", "action"], ["s8_pump", "", "action"], ["", "s8_slam", "action"], ["s8_slam", "", "action"]],
	"gniew4": [["", "g4_loader", "feed"], ["g4_loader", "", "feed"], ["", "g4_heavy", "special"], ["g4_heavy", "g4_cluster", "special"], ["g4_cluster", "", "special"]],
	"lr7": [["", "lr7_cell", "feed"], ["lr7_cell", "", "feed"], ["", "lr7_coil", "action"], ["lr7_coil", "", "action"]],
	"hkm9": [["", "hkm_tank", "feed"], ["hkm_tank", "", "feed"], ["", "hkm_mix", "action"], ["hkm_mix", "", "action"]],
	"sokol6": [["", "f6_belt", "feed"], ["f6_belt", "", "feed"], ["", "f6_seeker", "optic"], ["f6_seeker", "", "optic"], ["", "f6_salvo", "action"], ["f6_salvo", "", "action"]],
	"widmo1": [["", "w1_cap", "feed"], ["w1_cap", "", "feed"], ["", "w1_fast", "action"], ["w1_fast", "w1_over", "action"], ["w1_over", "w1_fast", "action"], ["w1_fast", "", "action"], ["", "w1_over", "action"], ["w1_over", "", "action"]],
	"ciegno6": [["", "c6_twin", "feed"], ["c6_twin", "", "feed"], ["", "c6_bands", "action"], ["c6_bands", "", "action"]]}
const SLOT_MORE := {"m83": [[], ["m83_rpkbar", "m83_akms"], ["m83_short", "m83_drum75"], ["m83_pbs1"]], "p64": [[], ["p64_long", "p64_stock"], ["p64_match", "p64_ext"], ["p64_supp"]],
	"spread12": [[], ["sp12_sawn", "sp12_box8"], ["sp12_choke", "sp12_ported"]], "srut8": [[], ["s8_long", "s8_carrier"], ["s8_tube", "s8_pump"]], "lr7": [[], ["lr7_lens", "lr7_coil"], ["lr7_diffuser", "lr7_cell"]], "gniew4": [[], ["g4_short", "g4_loader"], ["g4_heavy"]],
	"hkm9": [[], ["hkm_nozzle", "hkm_mix"], ["hkm_gel", "hkm_tank"]], "sokol6": [[], ["f6_seeker", "f6_salvo"], ["f6_belt"]], "widmo1": [[], ["w1_rails", "w1_over"], ["w1_rails", "w1_cap"]], "ciegno6": [[], ["c6_tether", "c6_bands"], ["c6_tether", "c6_twin"]]}
const MIN_TAGS := {"p64": 28, "m83": 38, "spread12": 42, "srut8": 43, "gniew4": 43, "sokol6": 53, "widmo1": 43, "lr7": 52, "hkm9": 50, "ciegno6": 46, "maczeta": 7, "kilof": 4}      ## podpisów w pełnej rozbiórce
## Dźwięki, które muszą zabrzmieć przy czyszczeniu i przy wymianie lufy (pompka: ruch czółenka zamiast zamka, nakrętka zamiast magazynka)
const SOUNDS := ["oil_drip", "dry_fire", "mech_bolt_fwd", "mech_mag_release"]
const SOUNDS_OWN := {"srut8": ["oil_drip", "dry_fire", "srut8_pump", "thread_turn"], "gniew4": ["oil_drip", "dry_fire", "strip_click", "thread_turn", "lever_clamp"], "hkm9": ["oil_drip", "dry_fire", "mech_bolt_fwd", "thread_turn", "lever_clamp"], "ciegno6": ["oil_drip", "dry_fire", "mech_bolt_fwd", "strip_click", "thread_turn", "lever_clamp"], "maczeta": ["oil_drip", "clean_brush", "pin_punch", "strip_click", "thread_turn"], "kilof": ["oil_drip", "clean_brush", "pin_punch", "strip_click"]}
const SWAP_SOUNDS := {"p64": ["pin_punch", "mech_bolt_fwd"], "srut8": ["thread_turn", "strip_click"], "gniew4": ["thread_turn", "lever_clamp"], "widmo1": ["thread_turn", "strip_click", "pin_punch"], "lr7": ["thread_turn"], "hkm9": ["thread_turn"], "ciegno6": ["thread_turn"], "edge": ["clean_brush"], "kilof": ["pin_punch", "strip_click"]}

var StripLabels: GDScript                     ## wczytany po starcie — używa autoloadu Audio
var total := 0
var failed := 0

func check(label: String, ok: bool) -> void:
	total += 1
	if not ok:
		failed += 1
		print("FAIL rozłożona broń: ", label)

func _initialize() -> void:
	call_deferred("run")

func run() -> void:
	StripLabels = load("res://scripts/stations/strip_labels.gd")
	var keys: Array = []
	for f in DirAccess.get_files_at("res://art/char3d/strip"):
		if f.ends_with(".json"):
			keys.append(f.trim_prefix("gunstrip_").trim_suffix(".json"))
	check("jest układ P-83, M-83, SPREAD-12, PELLET-8, WRATH-4, FALCON-6, SPECTER-1, LR-7, HKM-9, SINEW-6, maczety i kilofa", ["p64", "m83", "spread12", "srut8", "gniew4", "sokol6", "widmo1", "lr7", "hkm9", "ciegno6", "maczeta", "kilof"].all(func(k: String) -> bool: return keys.has(k)))
	check("widok ma własną warstwę wizualną", (StripView.LAYER_LIT & TAKEN) == 0)
	check("każdy układ ma zestawy w teście", keys.all(func(k: String) -> bool: return KITS.has(k) and SWAPS.has(k)))
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--gun="):
			keys = [a.trim_prefix("--gun=")]
	var slots_only := "--only=slots" in OS.get_cmdline_user_args()   # sama wymiana gniazd (E5) — szybka próba układu
	for k in keys:
		_files(k)
		for ids in KITS.get(k, [[]]) if not slots_only else []:
			await _kit(k, ids)
		for s in SLOTS.get(k, []):
			await _slot(k, String(s[0]), String(s[1]), String(s[2]))
		for slot in (StripView.layout(k).get("swaps", {}) as Dictionary):      # każda część z gniazda układu ma tu swoją wymianę
			for p in Parts.in_slot(k, slot):
				check("%s: wymiana „%s” w teście" % [k, p["id"]], (SLOTS.get(k, []) + SWAPS[k]).any(func(s: Array) -> bool: return s[1] == p["id"]))
		for s in SWAPS.get(k, []) if not slots_only else []:
			await _swap(k, String(s[0]), String(s[1]), String(s[2]) if s.size() > 2 else String(StripView.SWAP_SLOT.get(k, "barrel")))
	print("[STRIP] %d sprawdzeń, błędów %d" % [total, failed])
	print("PASS rozłożona broń" if failed == 0 else "FAIL rozłożona broń")
	quit(0 if failed == 0 else 1)

func _files(key: String) -> void:
	var data := StripView.layout(key)
	var src := GunModel.scene(StripView.DIR % key + ".glb").instantiate() as Node3D
	var meshes := {}
	var tris := 0
	for mi: MeshInstance3D in src.find_children("*", "MeshInstance3D", true, false):
		meshes[String(mi.name)] = mi
		for i in mi.mesh.get_surface_count():
			tris += mi.mesh.surface_get_array_index_len(i) / 3
	check("%s: trójkąty %d ≤ %d" % [key, tris, TRIS[key]], tris > 0 and tris <= int(TRIS[key]))
	var pl := TranslationServer.get_translation_object("pl")
	for n in data["parts"]:
		check("%s: bryła %s" % [key, n], meshes.has(n))
	var used: Array = (data["work"] + data["field_work"]).map(func(e: Array) -> String: return String(e[0])) + (data.get("finish", {}) as Dictionary).values() + ["oil"]
	for t in used if data.has("edge") else ["rod", "brush", "rag", "oil"]:
		check("%s: narzędzie %s" % [key, t], meshes.has("tool_" + t))
	for n in data["parts"]:                                       # części z montażu biorą nazwę z parts.gd
		var d: Dictionary = data["parts"][n]
		for f in ["label", "flabel"]:
			var s := String(d.get(f, ""))
			if s != "" and (not d.has("opt") or d.has("piece")) and not s[0].is_valid_int():
				check("%s: „%s” po polsku" % [key, s], pl != null and String(pl.get_message(s)) != "")
	src.free()

## Materiał z teksturą modelu; głownia ma ją w shaderze krawędzi.
func _skinned(m: Material) -> bool:
	if m is ShaderMaterial:
		return (m as ShaderMaterial).get_shader_parameter("tex_albedo") != null
	return m is BaseMaterial3D and (m as BaseMaterial3D).albedo_texture != null

## Widok gotowy do sprawdzeń: broń stoi w początku układu.
func _make(key: String, ids: Array) -> StripView:
	var v := StripView.new()
	root.add_child(v)
	v.setup(key, ids, Vector3.ZERO)
	v.bind(Transform3D.IDENTITY)
	return v

func _open(v: StripView) -> void:
	for i in 60:
		v.tick(1.0 / 30.0)

## Odchylenie części `n` od miejsca w złożonej broni [mm].
func _off(v: StripView, n: String) -> float:
	return ((v.parts[n]["node"] as Node3D).position - v._to_m(v.parts[n]["mm"])).length() * 1000.0

## Największe odchylenie części od miejsca w złożonej broni [mm].
func _apart(v: StripView) -> float:
	var m := 0.0
	for n in v._have([]):
		m = maxf(m, _off(v, n))
	return m

## Złożona po sprawdzeniu mechanizmu: jak `_apart`, ale bęben rewolweru stoi o komorę dalej — jego części zajmują miejsca sąsiadów.
func _apart_spun(v: StripView) -> float:
	var spun: Array = (v.data["action"].get("spin", {}) as Dictionary).get("parts", [])
	var m := 0.0
	for n in v._have([]):
		var off := _off(v, n)
		if spun.has(n) and v.job.spin() >= 1.0:
			for o in v._have([]):
				if spun.has(o) and v.parts[o]["mm"].x == v.parts[n]["mm"].x:
					off = minf(off, ((v.parts[n]["node"] as Node3D).position - v._to_m(v.parts[o]["mm"])).length() * 1000.0 - 1.5)      # środek siatki nie leży dokładnie na osi obrotu
		m = maxf(m, off)
	return m

func _kit(key: String, ids: Array) -> void:
	var what := "%s %s" % [key, str(ids)]
	var v := _make(key, ids)
	await process_frame
	var have := v._have([])
	var only := v.job.core if v.data.has("edge") else "barrel"   # broń biała: jedna głownia zamiast jednej lufy
	check(what + ": jedna część „%s”" % only, have.filter(func(n: String) -> bool: return v._base(n) == only).size() == 1)
	var tris := 0
	for n in have:
		for mi: MeshInstance3D in v.parts[n]["meshes"]:
			for i in mi.mesh.get_surface_count():
				tris += mi.mesh.surface_get_array_index_len(i) / 3
	check("%s: na ekranie %d trójkątów" % [what, tris], tris <= int(SHOWN[key]))
	for id in ids:
		if (v.data.get("finish", {}) as Dictionary).has(id):     # sama krawędź: bez bryły
			check(what + ": faza krawędzi z montażu " + id, v.blade.honed)
			continue
		check(what + ": część z montażu " + id, have.any(func(n: String) -> bool: return n == id or String(v.parts[n]["d"].get("opt", "")) == id))
	for n in have:
		var d: Dictionary = v.parts[n]["d"]
		check(what + ": jedna z dwóch — " + n, not (d.get("replaces", []) + d.get("drops", []) + [d.get("base", "")]).any(func(x: String) -> bool: return have.has(x)))
		if d.has("opt"):                                         # wariant ma skórę ze swojego modelu, nie domyślną z pliku
			var mi := v.parts[n]["node"] as MeshInstance3D
			for i in mi.mesh.get_surface_count():
				if String(mi.mesh.surface_get_material(i).resource_name).begins_with("ext_"):
					check(what + ": skóra " + n, _skinned(mi.get_surface_override_material(i)))
	var labels: Control = StripLabels.new()
	root.add_child(labels)
	for time: float in [9.0, 4.5, 1.5]:
		await _clean(v, labels, what + (" pełna" if time > StripJob.FULL_FROM else " krótka %.1f s" % time), time)
	await _look(v, labels, what)
	labels.queue_free()
	v.queue_free()
	await process_frame

func _clean(v: StripView, labels: Control, what: String, time: float) -> void:
	var heard := {}
	var listen := func(k: String, _a: int, _b: float, _c: float) -> void: heard[k] = int(heard.get(k, 0)) + 1
	v.foley.connect(listen)
	v.job.tool_gap = 0.0
	v.job.part_gap = 0.0
	v.job._sound_ms.clear()                                  # odstępy dźwięków są w czasie zegara, a próby lecą jedna za drugą
	v.begin_clean(0.7, 0.05, time)
	check(what + ": wybór rozbiórki", v.job.full == (time >= StripJob.FULL_FROM))
	v.job.progress(0.0)
	_open(v)
	check(what + ": na początku złożona", _apart(v) < 0.01)
	var stays := v.job.names.is_empty()                      # krótkie ostrzenie: nic nie odchodzi, kadr jedzie za narzędziem
	if v.blade != null:
		check(what + ": tępa krawędź (%.2f)" % float(v.blade.state["dull"]), absf(float(v.blade.state["dull"]) - 0.7) < 0.001 and v.blade.untouched())
	var ground := 0.0                                        # klatki z tarczą na krawędzi
	var worked := {}
	var dirty := 0.0
	var main := String(v.data["action"]["parts"][0])         # zamek pistoletu albo suwadło karabinu
	var pulled := 0.0
	var turned := 0.0                                        # próba rewolweru: obrót bębna [rad] i ruch kurka [mm]
	var swung := 0.0
	var rest := (v.parts[main]["node"] as Node3D).basis.get_rotation_quaternion()
	var steps := 400
	for i in steps + 1:
		var f := float(i) / float(steps)
		v.job.progress(f)
		v.tick(1.0 / 120.0)
		var w := v.job.work()
		if not w.is_empty():
			worked["%s>%s" % [w["tool"], w["part"]]] = true
			check(what + ": narzędzie nad obecną częścią " + String(w["part"]), v._have([]).has(String(w["part"])))
			check(what + ": narzędzie widać", (v.tools[w["tool"]] as Node3D).visible)
			if v.blade != null and String(w["tool"]) != "oil" and v.blade.touching(float(w["q"])):
				ground += 1.0 if v.grinding() else 0.0
				_contact(v, w, what)
		if absf(f - float(v.job.ends[0])) < 0.5 / steps:
			dirty = v.job.dirt(main)
			check(what + ": wszystko rozłożone", v.job.open() > 0.999 if not stays else _apart(v) < 0.01)
			_frame(v, labels, what)
		if f >= v.job.built:
			pulled = maxf(pulled, _off(v, main))
			turned = maxf(turned, (v.parts[main]["node"] as Node3D).basis.get_rotation_quaternion().angle_to(rest))
			swung = maxf(swung, _off(v, "hammer")) if v.parts.has("hammer") else 0.0
		if f >= v.job.built and v.job.slide() <= 0.0 and (v.job.spin() in [0.0, 1.0]) and v.job.cock() <= 0.0:
			check(what + ": złożona po %d%% (%.2f mm)" % [int(f * 100.0), _apart_spun(v)], _apart_spun(v) < 0.01)
	check(what + ": czynności %d + %d" % [v.job.works.size(), v.job.oils.size()], worked.size() == v.job.works.size() + v.job.oils.size())
	check(what + ": zamek czystszy (%.2f → %.2f)" % [dirty, v.job.dirt(main)], v.job.dirt(main) < dirty * 0.2)
	if not v.data["action"].has("spin"):
		check(what + ": sprawdzenie zamka — skok %.0f mm" % pulled, absf(pulled - float(v.data["action"]["travel"])) < 1.0)
	else:
		check(what + ": bęben o jedną komorę (%.0f°)" % rad_to_deg(turned), absf(rad_to_deg(turned) - float(v.data["action"]["spin"]["deg"])) < 1.0)
		check(what + ": kurek odchodzi (%.1f mm)" % swung, swung > 5.0)
	if v.blade != null:
		check(what + ": krawędź ostra na całej długości", v.sharpened() >= 1.0 and v.blade.finished())
		check(what + ": tarcza szlifuje (%d klatek)" % int(ground), ground > steps * 0.2)
	for k in SOUNDS_OWN.get(v.key, SOUNDS) if not stays else ["clean_brush"]:
		check(what + ": dźwięk " + k, heard.has(k))
	v.end()
	check(what + ": po końcu czysta", absf(v.job.dirt0 - 0.05) < 0.001)
	_open(v)
	check(what + ": widok zamknięty", not v.shown() and not v.framing() and not v.visible)
	# przerwanie w połowie: szybkie złożenie, brud zostaje
	v.begin_clean(0.7, 0.05, time, 0.5)
	v.job.progress(0.5)
	_open(v)
	check(what + ": dołączenie w połowie — rozłożona", stays or v.job.open() > 0.999)
	v.end()
	v.tick(StripJob.CANCEL * 0.5)
	_open(v)
	check(what + ": przerwana — złożona, brud został", _apart(v) < 0.01 and v.job.settled() and v.job.dirt0 > 0.69 and not v.shown())
	if v.blade != null:                                      # szczerby wracają, bo postęp przepada
		v.begin_look()
		_open(v)
		check(what + ": przerwana — krawędź znów tępa", v.blade.untouched() and float(v.blade.state["dull"]) > 0.69 and v.sharpened() == 0.0)
		v.end()
		_open(v)
	# „Ogranicz efekty”: bez ruchu części i narzędzi
	v.begin_clean(0.7, 0.05, time)
	for f: float in [0.01, 0.3, float(v.job.ends[2]) - 0.01]:
		v.job.progress(f)
		v.tick(1.0 / 30.0, true)
		check(what + ": ograniczone efekty — od razu rozłożona, bez narzędzi", (stays or v.job.open() == 1.0) and v.k == 1.0
			and not v.tools.values().any(func(t: Node3D) -> bool: return t.visible))
	v.job.progress(0.95)
	v.tick(1.0 / 30.0, true)
	check(what + ": ograniczone efekty — złożona", _apart(v) < 0.01)
	v.end()
	v.tick(1.0 / 30.0, true)
	check(what + ": ograniczone efekty — zamknięta od razu", not v.shown())
	v.job.reduced = false
	v.foley.disconnect(listen)
	_open(v)

## Miejsce styku narzędzia z krawędzią: na ekranie, nad paskiem faz, a w zbliżeniu z zapasem od brzegu.
func _contact(v: StripView, w: Dictionary, what: String) -> void:
	var mm: Vector3 = v._tool_pose(String(w["tool"]), String(w["part"]), float(w["q"])).origin
	for size: Vector2 in SCREENS:
		var q := v.StationShot.project(v._world(v._asm.transform * v._to_m(mm)), v.frame(size.x / size.y), size.x / size.y)
		var at := Vector2((q.x + 1.0) * 0.5, (1.0 - q.y) * 0.5)
		check("%s %dx%d: %s przy krawędzi w kadrze %s" % [what, size.x, size.y, w["tool"], str(at)], Rect2(0.0, 0.0, 1.0, 1.0).grow(-0.12 if v.following() else -0.02).has_point(at) and not BAR.has_point(at))

## Części i podpisy w kadrze dla każdej proporcji i języka; podpisy bez nakładania.
func _frame(v: StripView, labels: Control, what: String) -> void:
	for size: Vector2 in SCREENS:
		var fr := v.frame(size.x / size.y)
		var screen := Rect2(Vector2.ZERO, size)
		for n in v._have([]):
			if bool(v.parts[n]["d"].get("away", false)) or v.following():      # w zbliżeniu na krawędź broń celowo wychodzi z kadru
				continue
			var r := v.screen_rect(n, fr, size)
			check("%s %dx%d: %s w kadrze %s" % [what, size.x, size.y, n, str(r)], screen.encloses(r))
			check("%s %dx%d: %s nad paskiem faz" % [what, size.x, size.y, n], not Rect2(BAR.position * size, BAR.size * size).intersects(r))
		labels.size = size
		for lang in ["en", "pl"]:
			TranslationServer.set_locale(lang)
			labels.present(v, fr, "P-83", {"barrel": [["zużycie 62% — do wymiany", Color.WHITE]], "recoil_spring": [["zużycie 18%", Color.WHITE]], "blade": [["ostrze 45%", Color.WHITE]]})
			labels.size = size
			var list: Array = labels.layout()
			check("%s %s: podpisów %d" % [what, lang, list.size()], list.size() >= (int(MIN_TAGS[v.key]) - (4 if v.ids.any(func(i: String) -> bool: return i.contains("rpk40") or i.contains("drum75")) else 7 if v.ids.any(func(i: String) -> bool: return i.contains("drum30") or i.contains("box8") or i == "f6_belt") else 0) if v.job.full else 1 if v.following() else 4))
			var bare := list.filter(func(l: Dictionary) -> bool: return l["from"] == l["to"]).map(func(l: Dictionary) -> String: return l["text"])
			check("%s %dx%d %s: nazwy bez kreski %s" % [what, size.x, size.y, lang, str(bare)], bare.size() <= 3)
			for i in list.size():
				var a: Rect2 = list[i]["rect"]
				check("%s %dx%d %s: podpis „%s” na ekranie" % [what, size.x, size.y, lang, list[i]["text"]], screen.encloses(a))
				check("%s %dx%d %s: podpis „%s” nad paskiem faz" % [what, size.x, size.y, lang, list[i]["text"]], not Rect2(BAR.position * size, BAR.size * size).intersects(a))
				for j in i:
					check("%s %dx%d %s: „%s” nie nachodzi na „%s”" % [what, size.x, size.y, lang, list[i]["text"], list[j]["text"]], not a.intersects(list[j]["rect"]))
				for l in list:
					check("%s %dx%d %s: kreska „%s” nie przecina „%s”" % [what, size.x, size.y, lang, list[i]["text"], l["text"]], not StripLabels.crosses(list[i], l["rect"]))

func _look(v: StripView, labels: Control, what: String) -> void:
	v.begin_look()
	_open(v)
	_frame(v, labels, what + " oględziny")
	var size: Vector2 = SCREENS[0]
	var fr := v.frame(size.x / size.y)
	for n in v._have([]):
		if bool(v.parts[n]["d"].get("away", false)):
			continue
		v.select("")
		_open(v)
		check(what + ": kursor trafia w " + n, v.pick(v.screen_rect(n, fr, size).get_center(), fr, size) != "")
		v.select(n)
		v.rotate_sel(Vector2(9.0, 9.0))
		_open(v)
		check(what + ": obrót ograniczony " + n, absf(v.turn.x) <= PI and absf(v.turn.y) <= 1.36)
		v.turn = Vector2.ZERO
		v.zoomed = true
		_open(v)
		var z := v.frame(size.x / size.y)
		var c := v.screen_rect(n, z, size)
		check("%s: przybliżona %s w kadrze" % [what, n], Rect2(Vector2.ZERO, size).encloses(c))
		check("%s: przybliżona %s jest większa" % [what, n], c.size.length() >= v.screen_rect(n, fr, size).size.length())
		labels.size = size
		labels.present(v, z, "P-83", {})
		labels.size = size
		var mine: Array = labels.layout().filter(func(l: Dictionary) -> bool: return l["id"] == v.main_of(n))
		check("%s: podpis przybliżonej %s" % [what, n], mine.size() == 1 and Rect2(Vector2.ZERO, size).encloses(mine[0]["rect"]))
		check("%s: podpis przybliżonej %s nad paskiem klawiszy" % [what, n], mine.size() == 1 and not Rect2(BAR.position * size, BAR.size * size).intersects(mine[0]["rect"]))
		v.zoomed = false
	# strzałkami da się dojść do każdej części
	var seen := {}
	v.select("")
	v.step(Vector2.RIGHT)
	var queue: Array = [v.sel]
	while not queue.is_empty():
		var at: String = queue.pop_back()
		if seen.has(at):
			continue
		seen[at] = true
		for d in [Vector2.LEFT, Vector2.RIGHT, Vector2.UP, Vector2.DOWN]:
			v.select(at)
			v.step(d)
			queue.append(v.sel)
	for n in v._have([]):
		check(what + ": strzałki dochodzą do " + n, seen.has(n) or bool(v.parts[n]["d"].get("away", false)))
	v.select("")
	StripView.names_on = false
	labels.present(v, fr, "P-83", {})
	check(what + ": [V] chowa nazwy", labels.layout().is_empty())
	StripView.names_on = true
	v.end()
	var last := INF
	for i in 60:
		v.tick(1.0 / 60.0)
		if v.shown():
			last = _apart(v)
	check(what + ": po oględzinach złożona (%.2f mm)" % last, last < 2.0 and not v.shown())
	await process_frame

## Podpisy przy wymianie (nazwa lufy i do dwóch zmian pod nią): obie lufy podpisane, na ekranie, bez nakładania się na siebie i na lufy.
func _swap_tags(v: StripView, labels: Control, what: String) -> void:
	for lang: String in ["en", "pl"]:
		TranslationServer.set_locale(lang)
		for size: Vector2 in SCREENS:
			labels.set_anchors_and_offsets_preset(Control.PRESET_TOP_LEFT)
			labels.size = size
			var fr := v.frame(size.x / size.y)
			labels.present(v, fr, "X", {v.swap_old: [["schodzi", Color.WHITE]], v.swap_new: [["▲ Dobycie −0,08 s", Color.WHITE], ["▼ Promień rozbłysku +40%", Color.WHITE]]})
			var list: Array = labels.layout()
			for n in [v.swap_old, v.swap_new].filter(func(m: String) -> bool: return m != ""):
				check("%s %dx%d %s: podpis „%s”" % [what, size.x, size.y, lang, n], list.any(func(l: Dictionary) -> bool: return l["id"] == n))
			for i in list.size():
				var a: Rect2 = list[i]["rect"]
				check("%s %dx%d %s: podpis „%s” na ekranie" % [what, size.x, size.y, lang, list[i]["text"]], Rect2(Vector2.ZERO, size).encloses(a))
				check("%s %dx%d %s: podpis „%s” nad paskiem faz" % [what, size.x, size.y, lang, list[i]["text"]], not Rect2(BAR.position * size, BAR.size * size).intersects(a))
				check("%s %dx%d %s: kreska „%s” obok napisów" % [what, size.x, size.y, lang, list[i]["text"]], not list.any(func(l: Dictionary) -> bool: return StripLabels.crosses(list[i], l["rect"])))
				for j in range(i + 1, list.size()):
					check("%s %dx%d %s: „%s” nie nachodzi na „%s”" % [what, size.x, size.y, lang, list[i]["text"], list[j]["text"]], not a.intersects(list[j]["rect"]))

func _swap(key: String, before: String, after: String, slot: String) -> void:      # laser wymienia stożek z soczewkami, miotacz dyszę w gnieździe wylotu, a kusza grot
	for more in SWAP_MORE[key]:
		if more.has(before) or more.has(after):
			continue
		var ids: Array = more + ([after] if after != "" else [])
		var what := "%s %s „%s” → „%s” %s" % [key, slot, before, after, str(more)]
		check(what + ": pokazuje ją ten widok", StripView.can_swap(key, [[slot, before, after]]))
		var v := _make(key, ids)
		await process_frame
		var heard := {}
		v.foley.connect(func(k: String, _a: int, _b: float, _c: float) -> void: heard[k] = true)
		var edge := slot == "edge"                               # ta sama głownia, zmienia się faza na krawędzi
		v.begin_swap(before, after, 0.0, slot)
		check(what + ": dwie różne części", (v.swap_old != v.swap_new) != edge and v.parts.has(v.swap_old) and v.parts.has(v.swap_new))
		_open(v)
		var labels: Control = StripLabels.new()
		root.add_child(labels)
		check(what + ": nabój wyjęty", not v.parts.has("cartridge") or not (v.parts["cartridge"]["node"] as Node3D).visible)
		var both := false
		for i in 101:
			v.swap_progress(float(i) / 100.0)
			v.tick(1.0 / 60.0)
			if edge and i == 0:
				check(what + ": na początku stara krawędź", v.blade.untouched() and float(v.blade.state["bevel"]) == (0.0 if after != "" else 1.0))
			if edge and v.blade.touching(float(i) / 100.0):
				check(what + ": pilnik przy krawędzi", (v.tools["file"] as Node3D).visible)
				_contact(v, {"tool": "file", "part": v.blade.part, "q": float(i) / 100.0}, what)
			if i != 50:
				continue
			both = (v.parts[v.swap_old]["node"] as Node3D).visible and (v.parts[v.swap_new]["node"] as Node3D).visible
			_swap_tags(v, labels, what)
			for size: Vector2 in SCREENS:
				var fr := v.frame(size.x / size.y)
				if edge:
					continue
				if key == "kilof":                                # trzonek wychodzi z kadru: przy wymianie głowicy liczy się jego koniec
					for n: String in [v.swap_old, v.swap_new, "wedge", "pin_a", "pin_b"]:
						var at := v.screen_rect(n, fr, size)
						check("%s %dx%d: %s w kadrze" % [what, size.x, size.y, n], Rect2(Vector2.ZERO, size).encloses(at))
						check("%s %dx%d: %s nad paskiem faz" % [what, size.x, size.y, n], not Rect2(BAR.position * size, BAR.size * size).intersects(at))
					continue
				var both_have := func(n: String) -> bool:      # nit, którego nie ma druga rękojeść, właśnie wjeżdża albo schodzi z kadru
					return not (v._base(n).begins_with("rivet") or v._base(n).begins_with("nut")) or [v._olds, v._news].all(func(l: Array) -> bool: return l.any(func(m: String) -> bool: return v._base(m) == v._base(n)))
				var watch: Array = (v._olds + v._news).filter(both_have) + (["guard"] if slot == "special" else []) if v.blade != null else ["slide", "frame", "recoil_spring"] if key == "p64" else (["frame"] if key != "ciegno6" else ["head"]) + v._olds + v._news      # belka kuszy celowo wychodzi z kadru w lewo
				for n in [v.swap_old, v.swap_new] + watch + v._have([]).filter(func(m: String) -> bool: return bool(v.parts[m]["muzzle"])):
					var r := v.screen_rect(n, fr, size)
					check("%s %dx%d: %s w kadrze" % [what, size.x, size.y, n], Rect2(Vector2.ZERO, size).encloses(r))
					check("%s %dx%d: %s nad paskiem faz" % [what, size.x, size.y, n], n == "frame" or not Rect2(BAR.position * size, BAR.size * size).intersects(r))
		labels.queue_free()
		check(what + ": obie lufy obok siebie", both)
		check(what + ": stara zniknęła", edge or not (v.parts[v.swap_old]["node"] as Node3D).visible)
		if edge:
			check(what + ": na końcu nowa krawędź", float(v.blade.state["bevel_new"]) == (1.0 if after != "" else 0.0) and v.blade.finished())
		check(what + ": na końcu złożona (%.2f mm)" % _apart(v), _apart(v) < 0.5)
		for n in v._have([]):                                    # wylot starej i nowej lufy: kompensator / tłumik styka się z końcem lufy
			if bool(v.parts[n]["muzzle"]):
				var b: Dictionary = v.parts[v.swap_new]
				var gap := float(v.parts[n]["mm"].x) - float(v.parts[n]["size"].x) * 0.5 - (float(b["mm"].x) + float(b["size"].x) * 0.5)
				check("%s: %s na nowym wylocie (%.1f mm)" % [what, n, gap], gap < 1.0 and gap > -30.0)
		check(what + ": dźwięki wymiany", SWAP_SOUNDS.get("edge" if edge else key, ["pin_punch", "thread_turn"]).all(func(k: String) -> bool: return heard.has(k)))
		v.end()
		_open(v)
		check(what + ": widok zamknięty", not v.shown())
		v.queue_free()
		await process_frame
	check("dwie zmiany naraz pokazuje zwykły montaż", not StripView.can_swap(key, [[slot, "", after], ["optic", "", "x"]]))
	check("wymianę innego gniazda pokazuje zwykły montaż", not StripView.can_swap(key, [["brak", "", "x"]]))

## Bryła części w układzie rozłożenia [mm], z obrotem, ciaśniejsza o 12% (rogi pudełka okrągłej części są puste).
func _box(v: StripView, n: String) -> AABB:
	var s: Vector3 = v.parts[n]["size"] * 0.88
	var ps: Array = v._pose_mm[n]
	return Transform3D(ps[3] as Basis, ps[0] as Vector3) * AABB(-s * 0.5, s)

## Granat jest obok bębna (w drodze), a nie w swojej komorze: na wysokości komory wsuwa się prosto wzdłuż osi.
func _beside(v: StripView, n: String) -> bool:
	var at: Vector3 = v._pose_mm[n][0]
	var d := at - (v._pose_mm["drum"][0] as Vector3) - ((v.parts[n]["mm"] as Vector3) - (v.parts["drum"]["mm"] as Vector3))
	return Vector2(d.y, d.z).length() > 2.0

## Wymiana w gnieździe innym niż lufa (E5, strip_slot.gd): stara część wychodzi swoją drogą, obie leżą obok siebie, nowa siada; reszta broni stoi.
func _slot(key: String, before: String, after: String, slot: String) -> void:
	var by: Dictionary = StripView.layout(key)["swaps"][slot].get("by", {})
	var sws: Array = [StripView.layout(key)["swaps"][slot]] if by.is_empty() else [before, after].filter(func(id: String) -> bool: return by.has(id)).map(func(id: String) -> Dictionary: return by[id])
	var out := {}                                                # to, co odchodzi na chwilę; przy dwóch modułach z różnych miejsc broni — z obu układów
	var tags := {}
	for sw: Dictionary in sws:
		out.merge(sw.get("out", {}))
		tags.merge(sw.get("tags", {}))
	for more in SLOT_MORE[key]:
		if more.any(func(id: String) -> bool: return String(Parts.get_part(id)["slot"]) == slot):
			continue
		var what := "%s %s „%s” → „%s” %s" % [key, slot, before, after, str(more)]
		check(what + ": pokazuje ją ten widok", StripView.can_swap(key, [[slot, before, after]]) and sws.all(func(sw: Dictionary) -> bool: return StripSlot.KINDS.has(String(sw["kind"]))))
		var v := _make(key, more + ([after] if after != "" else []))
		await process_frame
		var heard := {}
		v.foley.connect(func(k: String, _a: int, _b: float, _c: float) -> void: heard[k] = true)
		v.begin_swap(before, after, 0.0, slot)
		var both: Array = [v.swap_old, v.swap_new].filter(func(n: String) -> bool: return n != "")      # tłumik P-83 i drugi bełt kuszy nie mają fabrycznego odpowiednika
		check(what + ": dwie różne części", v.swap_old != v.swap_new and (v.swap_old == "") == v._olds.is_empty() and (v.swap_new == "") == v._news.is_empty()
			and both.all(func(n: String) -> bool: return (v._olds + v._news).has(n)))
		check(what + ": układ zna swoje części", (out.keys() + tags.keys()).all(func(n: String) -> bool: return v.parts.has(n) or (v.data.get("extra", {}) as Dictionary).has(n)))
		_open(v)
		var labels: Control = StripLabels.new()
		root.add_child(labels)
		var kept := v._have([]).filter(func(n: String) -> bool: return not v._news.has(n) and not n.begins_with("cartridge"))
		var last := {}
		var through := {}                                        # sztuka kompletu przechodzi w drodze przez bęben albo przez odłożony rząd
		var jump := 0.0                                          # największy skok części między klatkami [mm]
		for i in 401:
			v.swap_progress(float(i) / 400.0)
			v.tick(1.0 / 120.0)
			if i == 0:
				check(what + ": na początku stara w gnieździe", v._olds.all(func(n: String) -> bool: return _off(v, n) < 0.01 and (v.parts[n]["node"] as Node3D).visible))
				check(what + ": nowej jeszcze nie widać", v._news.all(func(n: String) -> bool: return not (v.parts[n]["node"] as Node3D).visible))
			for n in v._olds + v._news:
				if (v.parts[n]["node"] as Node3D).visible:
					var at := (v.parts[n]["node"] as Node3D).position
					jump = maxf(jump, (at - (last.get(n, at) as Vector3)).length() * 1000.0)
					last[n] = at
			if String(v._sw["kind"]) == "row" and i % 4 == 0:
				var set := (v._olds + v._news).filter(func(n: String) -> bool: return (v.parts[n]["node"] as Node3D).visible)
				for n in set:
					for m in set.slice(set.find(n) + 1) + (["drum"] if v.parts.has("drum") else []):
						if (m != "drum" or _beside(v, n)) and _box(v, n).intersects(_box(v, m)):
							through["%s przez %s" % [n, m]] = i
			if i != 200:
				continue
			check(what + ": obie części obok siebie", both.all(func(n: String) -> bool: return (v.parts[n]["node"] as Node3D).visible))
			check(what + ": reszta broni stoi", kept.all(func(n: String) -> bool: return _off(v, n) < 0.01 or out.has(n)))
			_swap_tags(v, labels, what)
			for size: Vector2 in SCREENS:
				var fr := v.frame(size.x / size.y)
				for n in v._olds + v._news:
					var at := v.screen_rect(n, fr, size)
					check("%s %dx%d: %s w kadrze %s" % [what, size.x, size.y, n, str(at)], Rect2(Vector2.ZERO, size).encloses(at))
					check("%s %dx%d: %s nad paskiem faz" % [what, size.x, size.y, n], not Rect2(BAR.position * size, BAR.size * size).intersects(at))
				check("%s %dx%d: stara i nowa osobno" % [what, size.x, size.y], both.size() < 2 or not v.screen_rect(v.swap_old, fr, size).intersects(v.screen_rect(v.swap_new, fr, size)))
		labels.queue_free()
		check(what + ": nic nie przechodzi przez sąsiada %s" % str(through), through.is_empty())
		check(what + ": ruch bez skoków (%.1f mm na klatkę)" % jump, jump < 40.0)
		check(what + ": stara zniknęła", not v._olds.any(func(n: String) -> bool: return (v.parts[n]["node"] as Node3D).visible))
		check(what + ": na końcu złożona (%.2f mm)" % _apart(v), _apart(v) < 0.01 and v._news.all(func(n: String) -> bool: return (v.parts[n]["node"] as Node3D).visible))
		check(what + ": dźwięki wymiany", (StripSlot.SOUNDS[String(v._sw["kind"])] as Array).all(func(e: Array) -> bool: return heard.has(e[1])))
		v.end()
		_open(v)
		check(what + ": widok zamknięty", not v.shown())
		v.queue_free()
		await process_frame
