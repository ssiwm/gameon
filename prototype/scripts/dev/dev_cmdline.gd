extends Node
## Flagi deweloperskie: testy, pomiary, zrzuty i podmiany (spis: README.md i TESTS.md). Węzeł „Dev”, dziecko main.gd — powstaje tylko wtedy,
## gdy gra dostała jakąkolwiek flagę. Większe części (dev_net.gd, dev_perf.gd…) i skrypty `*_test.gd` wczytują się dopiero na swoją flagę,
## więc zwykły start gry ich nie czyta (dawniej 26 testów w `preload` main.gd: ok. 6,6 s wczytywania ze źródeł).
## Nowy test: wpis w `TESTS` (węzeł z `run(main)`) albo funkcja w odpowiedniej części i warunek w `after_session`.

const MAIN := preload("res://scripts/main.gd")
const Sprites := preload("res://scripts/sprites.gd")
const Tapes := preload("res://scripts/tapes.gd")
const WEATHER_FX := preload("res://scripts/weather_fx.gd")
const VIEW3D := preload("res://scripts/view3d.gd")
const Weather := preload("res://scripts/weather.gd")

## Testy jako węzły: flaga → [nazwa węzła, skrypt, wejście z argumentem `main`]. Kolejność = kolejność uruchamiania.
const TESTS := {
	"--rangetest": ["RangeTest", "res://scripts/range3d/range_test.gd"],
	"--workshoptest": ["WorkshopTest", "res://scripts/workshop_test.gd"],
	"--stalkertest": ["StalkerTest", "res://scripts/stalker_test.gd"],
	"--hitchtest": ["HitchTest", "res://scripts/hitch_test.gd"],
	"--bottest": ["BotTest", "res://scripts/bot_test.gd"],
	"--nobottest": ["NobotTest", "res://scripts/nobot_test.gd"],
	"--actionbartest": ["ActionBarTest", "res://scripts/action_bar_test.gd"],
	"--resulttest": ["ResultTest", "res://scripts/result_test.gd"],
	"--funtest": ["FunTest", "res://scripts/fun_test.gd"],
	"--veintest": ["VeinTest", "res://scripts/vein_test.gd"],
	"--batterytest": ["BatteryTest", "res://scripts/battery_test.gd"],
	"--corpsetest": ["CorpseTest", "res://scripts/corpse_test.gd"],
	"--mimiccorpsetest": ["MimicCorpseTest", "res://scripts/mimic_corpse_test.gd"],
	"--dragtest": ["DragTest", "res://scripts/drag_test.gd"],
	"--collapseviewtest": ["CollapseViewTest", "res://scripts/collapse_view_test.gd"],
	"--destructiontest": ["DestructionTest", "res://scripts/destruction_test.gd"],
	"--fogshadowtest": ["FogShadowTest", "res://scripts/fog_shadow_test.gd"],
	"--fxtest": ["FxTest", "res://scripts/fx_test.gd"],
	"--digtest": ["DigTest", "res://scripts/dig_test.gd"],
	"--tapetest": ["TapeTest", "res://scripts/tape_test.gd"],
	"--geodetest": ["GeodeTest", "res://scripts/geode_test.gd"],
	"--enemytest": ["EnemyTest", "res://scripts/enemy_test.gd"],
	"--contacttest": ["ContactTest", "res://scripts/dev/contact_test.gd"],
	"--aheadtest": ["AheadTest", "res://scripts/dev/ahead_test.gd"],
}
## Testy sieci: flaga `--X=S` → krok w dev_net.gd po S sekundach od startu.
const NET_STEPS := {
	"--printsquad": "_print_squad",             # etykiety drużyny — kryptonimy, „(2)”, czyszczenie
	"--resultnet": "_result_net_step",          # raport po akcji — host kończy misję po N s, klient po N s zgłasza gotowość
	"--chargernet": "_charger_net_step",        # ładowarka — klient ładuje się u siebie, serwer widzi, że pracuje
	"--mimicnet": "_mimic_net_step",            # Mimik-zwłoki — to samo gniazdo u hosta, klienta i dołączającego
	"--corpsenet": "_corpse_net_step",          # zwłoki — klient przeszukuje, serwer rozstrzyga, dołączający dostaje stan
	"--stationnet": "_station_net_step",        # praca przy stanowisku warsztatu (R2) — `station` i dźwięk u kolegi
	"--batterynet": "_battery_net_step",        # bateria 4,5 V — klient słaby, serwer daje mu baterię z ziemi
	"--hitnet": "_hit_net_step",                # trafienia dla reakcji modelu 3D (A1) — hit_seq / hit_from / hit_kind u wszystkich
}
## Zniszczenia u wszystkich: flaga `--X=S` → mapa (rany, rozbicie, punkt kontrolny i wipe).
const DESTRUCTION_NET := {"--destructionnet": "", "--cavenet": "t_mine", "--dignet": "t_dig"}
## Flagi testów zakładające mapę 1.3 (gniazda, boss), chyba że `--mission` wskaże inną.
const START_M3 := ["--stealthtest", "--wipetest", "--missiontest", "--shifttest", "--weapontest", "--weaponshots", "--weaptestnet", "--weaptestclient",
		"--stalkertest", "--bottest", "--enemytest", "--funtest", "--veintest"]

var main: MAIN
var _parts := {}

## Część trybu dev (`dev_net`, `dev_perf`…): węzeł obok, wczytany przy pierwszym użyciu.
func part(id: String) -> Node:
	if not _parts.has(id):
		var n: Node = load("res://scripts/dev/%s.gd" % id).new()
		n.name = id
		n.main = main
		add_child(n)
		_parts[id] = n
	return _parts[id]

## Wartość flagi `p=wartość` albo „” (gdy jej nie ma).
static func _value(args: PackedStringArray, p: String) -> String:
	var v := ""
	for a in args:
		if a.begins_with(p + "="):
			v = a.substr(p.length() + 1)
	return v

static func _has_value(args: PackedStringArray, p: String) -> bool:
	for a in args:
		if a.begins_with(p + "="):
			return true
	return false

## Przed hostowaniem: kroki testów sieci (liczą czas od startu procesu), podmiany grafiki i pogody, mapa testu.
func before_session(args: PackedStringArray) -> void:
	_net_steps(args)
	if args.has("--pipeguard") or _has_value(args, "--pipeguard") or args.has("--contacttest"):
		part("pipe_guard").file = _value(args, "--pipeguard")                                     # wyglądy, które karta skompiluje dopiero w grze
	if _has_value(args, "--pipebook"):
		part("pipe_book_make").file = _value(args, "--pipebook")                                  # spis shaderów wszystkich map (eksport, pipe_book.gd)
	for a in args:
		if a == "--newworld":
			Sprites.newworld = true                                                                # teren i tła HD (art/world/)
		if a.begins_with("--look="):
			Profile.look = int(a.substr("--look=".length()))                                     # dev: wygląd bez odblokowania (nie zapisywany: --shot*/--perf ustawiają persist=false)
			Profile.persist = false
		if a == "--nocompress":
			Sprites.compress_hd = false                                                            # dev: bez kompresji S3TC tekstur HD (porównanie)
		if a == "--newmon":
			Sprites.newmon = true                                                                  # dev: wrogowie HD (<rodzaj>_hd)
		if a == "--newitem":
			Sprites.newitem = true                                                                 # dev: przedmioty i rekwizyty HD (art/items/)
		if a.begins_with("--shotweather="):
			Weather.dev_id = a.substr("--shotweather=".length())                                  # dev: wymuś pogodę (clear|rain|storm|fog) do zrzutów
		if a == "--shotflash":
			WEATHER_FX.dev_flash = 1.0                                                             # dev: błysk błyskawicy na stałe
		elif a.begins_with("--shotflash="):
			WEATHER_FX.dev_flash = clampf(float(a.substr("--shotflash=".length())), 0.0, 1.0)     # dev: stała siła błysku 0..1 (0 = bez błysków; pomiary A/B)
		if a == "--shotbolt":
			VIEW3D.dev_bolt = true                                                                 # dev: kanał pioruna na niebie przy --shotflash ≥ 0,5 (W4, zrzuty)
		if a.begins_with("--weatherseed="):
			Weather.dev_seed = maxi(int(a.substr("--weatherseed=".length())), 0)                 # dev: stałe ziarno pogody (powtarzalne zrzuty frontów i błyskawic)
		if a.begins_with("--weathert="):
			WEATHER_FX.dev_t = maxf(float(a.substr("--weathert=".length())), 0.0)                 # dev: zegar pogody przesunięty o S s (WEATHER_PLAN.md W0: zrzut chwili frontu)
		if a == "--char3d-lq":
			Sprites.char3d = true                                                                  # dev: postać 3D w niskiej jakości (SS 2, bez MSAA) — test kosztu na słabszym GPU
			load("res://scripts/char3d.gd").set_low_quality(true)
		if a.begins_with("--charset="):
			load("res://scripts/char3d.gd").charset = a.substr("--charset=".length())              # dev: zestaw modeli postaci (mpfb — domyślny, tripo — stare stylizowane) — porównania
		if a == "--noclips":
			load("res://scripts/char_clips.gd").enabled = false                                    # dev: bez klipów animacji postaci (same pozy z kodu) — porównania
		if a in ["--char3d", "--char3dheadless"]:
			Sprites.char3d = true                                                                  # dev: modele 3D graczy; `--char3dheadless` także w testach bez okna (char3d.gd `available`)
		if a == "--newgun":
			Sprites.newgun = true                                                                  # dev: sprite HD broni (gunhd_*.png)
		if a == "--newchar" or a.begins_with("--newchar="):
			Sprites.newchar = "mix" if a == "--newchar" else a.substr("--newchar=".length())     # dev: postacie 3D zamiast player_N
		if a.begins_with("--fakebuild=") and OS.is_debug_build():   # inna wersja przy łączeniu (test sprawdzenia wersji, tools/test_net_session.sh); nie w paczce dla graczy
			main._fake_build = a.substr("--fakebuild=".length())
	if main._start_map != "":
		return
	if args.has("--range3d") or args.has("--rangetest") or args.has("--workshoptest") or args.has("--cabinettest") or args.has("--cabinetnet"):
		main._start_map = "z1_hub"                       # strzelnica FPP (RANGE_FPS_PLAN.md): szpic startuje w kryjówce
		return
	for a in args:
		if a.get_slice("=", 0) in START_M3:
			main._start_map = "z1_m3"

func _net_steps(args: PackedStringArray) -> void:
	for a in args:
		var id := a.get_slice("=", 0)
		var val := a.substr(id.length() + 1)
		if a.contains("=") and NET_STEPS.has(id):
			get_tree().create_timer(float(val)).timeout.connect(Callable(part("dev_net"), NET_STEPS[id]))
		if a.begins_with("--stationnet="):
			get_tree().create_timer(1.0).timeout.connect(part("dev_net")._station_net_bank)
		if a.begins_with("--veinnet="):                   # hala Żyły — brama, wciąganie i stan bossa u klienta i dołączającego
			if val == "dead":
				get_tree().create_timer(2.0).timeout.connect(part("dev_net")._vein_net_dead_joiner)
			else:
				get_tree().create_timer(float(val)).timeout.connect(part("dev_net")._vein_net_step)
			part("dev_net")._vein_net_guard()
		if a.contains("=") and DESTRUCTION_NET.has(id):
			if DESTRUCTION_NET[id] == "":
				part("dev_net")._destruction_net(float(val))
			else:
				part("dev_net")._destruction_net(float(val), DESTRUCTION_NET[id])
		if a.begins_with("--cleannet="):                  # fazy czyszczenia na stole u kolegów i dołączającego (SERVICE_WORK_PLAN.md E3)
			part("dev_net")._clean_net_step(val)
		if a.begins_with("--grindnet="):                  # ostrzenie na szlifierce u kolegów i dołączającego (LATHE_CLARITY_PLAN.md L4)
			part("dev_net")._grind_net_step(val)
		if a.begins_with("--mountnet="):                  # montaż części na ławie w świecie u kolegi (SERVICE_WORK_PLAN.md E5)
			part("dev_net")._mount_net_step(val)
		if a == "--smoothnet" or a.begins_with("--smoothnet="):  # płynny obraz zdalnego gracza między paczkami (player.gd view_pos)
			part("dev_net")._smooth_net_step(val)

## Po starcie sesji: testy, pomiary i zrzuty.
func after_session(args: PackedStringArray) -> void:
	if _has_value(args, "--shottapes"):
		_dev_tapes(_value(args, "--shottapes"))
	if args.has("--leavetest"):
		part("dev_net")._leave_test.call_deferred()
	_play_tests(args)
	_perf(args)
	if main._has_arg_prefix("--notifyshots"):
		main.add_child(load("res://tools/shot_notify.gd").new())              # zrzuty komunikatów z grafiką (NOTIFY_ICONS_PLAN.md §7)
	if main._has_arg_prefix("--ekeyshots"):
		main.add_child(load("res://tools/shot_interact_key.gd").new())          # zrzuty znacznika [E] (INTERACT_KEY_PLAN.md)
	if main._has_arg_prefix("--stateshots"):
		main.add_child(load("res://tools/shot_station_state.gd").new())         # zrzuty stanu stanowisk w świecie (WORKSHOP_IMMERSION_PLAN.md R4)
	if _value(args, "--shot") != "":
		_shot(args)
	if args.has("--range3d"):
		part("dev_shots")._dev_range3d()
	for flag in TESTS:
		if args.has(flag):
			_add_test(TESTS[flag][0], TESTS[flag][1]).run(main)
	if args.has("--revivenet"):
		_add_test("", "res://scripts/revive_net_test.gd").run()
	if args.has("--worknet"):
		_add_test("", "res://scripts/work_net_test.gd").run()
	if args.has("--cabinettest") or args.has("--cabinetnet"):
		_add_test("CabinetTest", "res://scripts/cabinet_test.gd").run(main, args.has("--cabinetnet"))
	_weapon_test(args)

## Testy są dziećmi main.gd, nie tego węzła: te sieciowe mają RPC, więc ścieżka musi być ta sama u wszystkich.
func _add_test(node_name: String, path: String) -> Node:
	var t: Node = load(path).new()
	if node_name != "":
		t.name = node_name
	main.add_child(t)
	return t

func _play_tests(args: PackedStringArray) -> void:
	if args.has("--stealthtest") or _has_value(args, "--stealthtest"):
		part("dev_play")._stealth_test_loop(float(_value(args, "--stealthtest")) if _has_value(args, "--stealthtest") else 20.0)
	if args.has("--wipetest") or _has_value(args, "--wipetest"):
		part("dev_play")._wipe_test(float(_value(args, "--wipetest")) if _has_value(args, "--wipetest") else 2.0)
	if args.has("--missiontest"):
		part("dev_play")._mission_test()
	if args.has("--shifttest"):
		part("dev_play")._shift_test()
	if args.has("--maptest"):
		part("dev_maps")._map_test()
	if args.has("--uifittest"):
		part("dev_play")._ui_fit_test()
	if args.has("--gentest"):
		part("dev_maps")._gen_test()
	if args.has("--tagtest"):
		part("dev_play")._tag_test()
	if args.has("--sneaktest"):
		part("dev_play")._sneak_test()
	if args.has("--passtest"):
		part("dev_play")._pass_test()
	if args.has("--finaletest"):
		part("dev_play")._finale_test()
	if args.has("--leechtest"):
		part("dev_play")._leech_test()
	if args.has("--leechsim") or _has_value(args, "--leechsim"):          # --leechsim=ACC,DPS (domyślnie 0.6,73)
		var parts := _value(args, "--leechsim").split(",")
		part("dev_play")._leech_sim(float(parts[0]) if parts.size() > 0 and parts[0] != "" else 0.6, float(parts[1]) if parts.size() > 1 else 73.0)
	if args.has("--ridetest"):
		part("dev_play")._ride_test()
	if args.has("--ridehost"):
		part("dev_play")._ride_host_test()
	if args.has("--rideclient"):
		part("dev_play")._ride_client_test()

func _perf(args: PackedStringArray) -> void:
	var secs := float(_value(args, "--perf")) if _has_value(args, "--perf") else -1.0
	var sweep := int(_value(args, "--perfsweep"))
	if args.has("--navstat"):
		part("dev_perf")._nav_stat()
	if secs > 0.0 and sweep > 0:
		part("dev_perf")._perf_sweep(secs, sweep)
	elif secs > 0.0:
		part("dev_perf")._perf_run(secs, _shot_col(args))

func _shot_col(args: PackedStringArray) -> int:
	return int(_value(args, "--shotat")) if _has_value(args, "--shotat") else -1

func _shot(args: PackedStringArray) -> void:
	var delay := float(_value(args, "--shotdelay")) if _has_value(args, "--shotdelay") else 1.5
	var result := args.has("--shotresult") or args.has("--shotresult4") or _has_value(args, "--shotresultt") \
			or args.has("--shotresultdetails") or args.has("--shotresultlurk")
	part("dev_shots")._take_shot(_value(args, "--shot"), _shot_col(args), delay, args.has("--shotdepart"), args.has("--shotflicker"),
			args.has("--shotdemo"), args.has("--shotws"), result, args.has("--shotboss"), args.has("--shotcodex"))

func _weapon_test(args: PackedStringArray) -> void:
	var mode := ""
	for a in args:                                       # przy kilku flagach wygrywa ostatnia
		if a == "--weapontest":
			mode = "unit"
		elif a.begins_with("--weaponshots="):
			mode = "shots"
		elif a == "--weaptestnet":
			mode = "net_host"
		elif a == "--weaptestclient":
			mode = "net_client"
	if mode == "":
		return
	var wt := _add_test("WeaponTest", "res://scripts/weapon_test.gd")
	match mode:
		"unit": wt.run_unit(main)
		"net_host": wt.run_net_host(main)
		"net_client": wt.run_net_client(main)
		"shots": wt.run_shots(main, _value(args, "--weaponshots"))

## Dev `--shottapes=all|none|ID,ID…` (K4, zestawy taśm): archiwum taśm profilu tylko w pamięci (bez zapisu) — zrzuty pamiątek w kwaterach.
func _dev_tapes(spec: String) -> void:
	var t := {}
	for id in (Tapes.ORDER if spec == "all" else (Array() if spec == "none" else Array(spec.split(",", false)))):
		if Tapes.has(String(id)):
			t[String(id)] = true
	Profile.tapes = t
	print("[SHOT] taśmy: %s" % ", ".join(PackedStringArray(t.keys())))
