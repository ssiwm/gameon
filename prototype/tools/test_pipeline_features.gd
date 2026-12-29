extends SceneTree
## Strażnik liczby potoków karty (FIRST_LAUNCH_PLAN.md E1):
##   godot --headless --path prototype -s tools/test_pipeline_features.gd
## Niektóre funkcje Godota (Forward+) każą skompilować dodatkowy wariant potoku KAŻDEGO materiału w grze, choćby użył ich jeden obiekt.
## Tak było z rozpraszaniem podpowierzchniowym w skórze gracza (1.7.706–1.7.844): wczytywanie map trwało dwa razy dłużej, a efektu
## nie było widać. Test przegląda skrypty, sceny, materiały i ustawienia projektu; nowe użycie takiej funkcji to FAIL, dopóki nie trafi do
## ALLOW z powodem — a przedtem trzeba zmierzyć wczytywanie 1.1 przed i po (README „Ile trwa wczytywanie i jak je mierzyć”).
## Lista funkcji: docs.godotengine.org, „Reducing stutter from shader (pipeline) compilations”.

const DIRS := ["res://scripts", "res://scenes", "res://art", "res://shaders"]
const EXT := ["gd", "gdshader", "gdshaderinc", "tscn", "tres", "material"]
## funkcja → [wzorzec, przykład, który musi pasować (wzorzec, który niczego nie łapie, nie pilnuje niczego)]
## Sonda odbić działa z opóźnieniem: wariant dla wszystkich materiałów powstaje dopiero, gdy pierwsza sonda wejdzie w kadr, a razem z nim
## atlas na 64 sondy, ok. 0,5 GB pamięci karty do końca gry. Jedna sonda gablot robiła to do 1.7.1134 przy przypadkowym powrocie do kryjówki.
const RULES := {
	"SSS (osobny bufor połysku)": ["SSS_STRENGTH|SSS_TRANSMITTANCE|subsurf_scatter_enabled\\s*=\\s*true", "\tSSS_STRENGTH = 0.3;"],
	"TAA (wektory ruchu)": ["use_taa\\s*=\\s*true", "vp.use_taa = true"],
	"FSR 2 / MetalFX (wektory ruchu)": ["SCALING_3D_MODE_(FSR2|METALFX_TEMPORAL)|scaling_3d[/_]mode\\s*=\\s*[24]", "vp.scaling_3d_mode = Viewport.SCALING_3D_MODE_FSR2"],
	"SDFGI": ["sdfgi_enabled\\s*=\\s*true", "env.sdfgi_enabled = true"],
	"VoxelGI": ["\\bVoxelGI\\b", "var gi := VoxelGI.new()"],
	"LightmapGI": ["\\bLightmapGI\\b", "type=\"LightmapGI\""],
	"cienie 32-bitowe": ["atlas_16_bits\\s*=\\s*false|size_16_bits\\s*=\\s*false|shadow_atlas_16_bits\\s*=\\s*false|/16_bits\\s*=\\s*false", "positional_shadow_atlas_16_bits = false"],
	"sonda odbić": ["\\bReflectionProbe\\.new\\(|type=\"ReflectionProbe\"", "var p := ReflectionProbe.new()"],
	"SSAO / SSIL / SSR (bufor normalnych)": ["ss(ao|il|r)_enabled\\s*=\\s*+(?!false)", "env.ssao_enabled = true"],
	"MSAA widoku świata": ["msaa_3d\\s*=(?!=)", "_vp_bg.msaa_3d = Viewport.MSAA_2X"],
}
## Użycia z powodem; wpis, którego już nie ma w kodzie, też jest błędem (lista ma mówić prawdę).
const ALLOW := {
	"SSAO / SSIL / SSR (bufor normalnych)": {
		"res://scripts/atmos3d.gd": "SSAO wszędzie, SSIL na HIGH — wygląd świata, koszt zmierzony",
		"res://scripts/menu_forest.gd": "tło menu: odbicia na mokrej ścieżce i SSAO",
		"res://scripts/range3d/range_view.gd": "SSAO w tunelu strzelnicy",
		"res://scripts/gpu_probe.gd": "scena odniesienia karty: koszt jak w misji; pierwsze wczytanie 1.1 na nowym komputerze 43 s i 485 potoków, bez niej 46 s i 477",
	},
	"MSAA widoku świata": {
		"res://project.godot": "domyślne MSAA okna, 2X jak świat",
		"res://scripts/view3d.gd": "świat i warstwa graczy 2X — oba tak samo (sprawdzane niżej)",
		"res://scripts/char3d.gd": "podgląd postaci 2X jak świat, na LOW bez MSAA",
		"res://scripts/menu_forest.gd": "tło menu bez MSAA (obraz rozmyty)",
		"res://scripts/gun_preview.gd": "mały podgląd broni 4X",
		"res://scripts/gun_stage.gd": "broń na stanowisku 4X",
		"res://scripts/weapon_inspect.gd": "oględziny broni 4X",
		"res://scripts/range3d/range_view.gd": "strzelnica FPP 4X: przyrządy celownicze z bliska",
		"res://scripts/dev/dev_perf.gd": "pomiar kosztu GPU (`--perf`), tylko dev",
		"res://scripts/gpu_probe.gd": "scena odniesienia karty 2X jak świat (wczytywanie 1.1 jak wyżej)",
	},
}
const WORLD_MSAA := ["_vp_bg", "_vp_fg"]     ## viewporty widoku świata (view3d.gd): różne MSAA = dwa zestawy potoków całej mapy

var _fail := 0

func _check(ok: bool, what: String) -> void:
	print("[PIPELINES] %s  %s" % ["PASS" if ok else "FAIL", what])
	if not ok:
		_fail += 1

func _initialize() -> void:
	var files: Array[String] = ["res://project.godot"]
	for d in DIRS:
		_walk(d, files)
	_check(files.size() > 100, "przejrzane pliki: %d" % files.size())
	var res := {}
	for rule in RULES:
		var re := RegEx.create_from_string(RULES[rule][0])
		res[rule] = re
		_check(re.is_valid() and re.search(_code(RULES[rule][1], "gd")) != null, "wzorzec „%s” łapie przykład" % rule)
	_check(RegEx.create_from_string(RULES["SSS (osobny bufor połysku)"][0]).search(_code("## dawniej SSS_STRENGTH", "gd")) == null, "komentarz nie jest użyciem")
	_check((res["SSAO / SSIL / SSR (bufor normalnych)"] as RegEx).search("env.ssao_enabled = false") == null, "wyłączenie nie jest użyciem")
	var found := {}                                # funkcja → {plik: [wiersze]}
	for f in files:
		var n := 0
		for line in FileAccess.get_file_as_string(f).split("\n"):
			n += 1
			var code := _code(line, f.get_extension())
			if code.strip_edges() == "":
				continue
			for rule in RULES:
				if (res[rule] as RegEx).search(code) != null:
					var at: Dictionary = found.get_or_add(rule, {})
					(at.get_or_add(f, []) as Array).append(n)
	for rule in RULES:
		var allow: Dictionary = ALLOW.get(rule, {})
		var at: Dictionary = found.get(rule, {})
		var extra := []
		for f in at:
			if not allow.has(f):
				extra.append("%s:%s" % [f, str(at[f])])
		_check(extra.is_empty(), "%s: %s" % [rule, "bez nowych użyć" if extra.is_empty() else "NOWE UŻYCIE %s — zmierz wczytywanie 1.1 i dopisz powód do ALLOW" % ", ".join(extra)])
		for f in allow:
			_check(at.has(f), "%s: wyjątek %s nadal w kodzie (%s)" % [rule, f.get_file(), allow[f]])
	_world_msaa()
	print("[PIPELINES] %s" % ("PASS" if _fail == 0 else "FAIL (%d)" % _fail))
	quit(1 if _fail > 0 else 0)

## Świat i warstwa graczy mają to samo MSAA.
func _world_msaa() -> void:
	var src := FileAccess.get_file_as_string("res://scripts/view3d.gd")
	var vals := {}
	for v in WORLD_MSAA:
		for m in RegEx.create_from_string("(?m)^\\s*%s\\.msaa_3d\\s*=\\s*(\\S+)" % v).search_all(src):
			vals.get_or_add(m.get_string(1), []).append(v)
	_check(vals.size() == 1 and (vals.values()[0] as Array).size() == WORLD_MSAA.size(), "świat i warstwa graczy z tym samym MSAA: %s" % str(vals))

## Wiersz bez komentarza: `#` w skryptach (nie w napisie) i `//` w shaderach, także tych wpisanych w napis skryptu.
func _code(line: String, ext: String) -> String:
	if ext == "gd":
		var i := line.find("#")
		while i >= 0:
			if line.substr(0, i).count("\"") % 2 == 0:
				line = line.substr(0, i)
				break
			i = line.find("#", i + 1)
	if ext in ["gd", "gdshader", "gdshaderinc"]:
		var s := line.find("//")
		while s >= 0:
			if s == 0 or line[s - 1] != ":":                   # nie „res://”
				return line.substr(0, s)
			s = line.find("//", s + 2)
	return line

func _walk(dir: String, out: Array[String]) -> void:
	var d := DirAccess.open(dir)
	if d == null:
		return
	for s in d.get_directories():
		_walk(dir + "/" + s, out)
	for f in d.get_files():
		if f.get_extension() in EXT:
			out.append(dir + "/" + f)
