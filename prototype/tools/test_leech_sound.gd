extends SceneTree
## Dźwięki Pijawki (raport Pijawka-AAA etap 5). Prawdziwa scena B1 bez okna; co zagrało, mówi `Audio._last_ms` (rodzina → czas ostatniego głosu):
##  - każde zdarzenie walki gra dokładnie te rodziny, które wybrał autor w odsłuchu 2026-12-23: część ma nowe dźwięki, a wynurzenie, chwyt, uwolnienie,
##    plucie, faza 3 i furia zostają przy dawnych (`leech_growl`, `leech_shriek`, przestrojony plusk);
##  - zapowiedź zasadzki i plucia to dwa różne dźwięki, a serwer wysyła właściwe zdarzenie i czas do ciosu;
##  - zapowiedź kończy się z ciosem na każdym poziomie trudności, w każdej fazie i w furii, a przerwana śmiercią albo porażką milknie;
##  - pętla ssania gra tylko w chwycie, pętla płynięcia tylko pod wodą; obie milkną po śmierci, porażce i zniknięciu węzła;
##  - pętla płynięcia jest tak samo głośna przy 60 i 120 klatkach na sekundę;
##  - seria trafień daje jeden skowyt na HURT_SND, a trafienie pod wodą żadnego; ryk fazy i śmierć go wyciszają, także u klienta;
##  - każda rodzina ma w manifeście tyle wariantów, ile podaje kod, i podpis dla niesłyszących; pętla wysyła swój raz, na początku.
## Odgłos padającego ciała (`leech_fall`) gra widok 3D: test_leech_motion.gd.
##   godot --headless --fixed-fps 60 --path prototype -s tools/test_leech_sound.gd -- --host --nobot --mission=z1_b1 --port=24917
##   → ostatni wiersz: [LEECH-SOUND] PASS / FAIL (n)
const Manifest := preload("res://scripts/audio_manifest.gd")
## zdarzenie → rodziny, które mają zagrać, i żadna inna
const EVENTS := {
	"windup": ["leech_windup"], "windup_spit": ["leech_spit_charge"], "surface": ["leech_growl", "step_water"], "surface2": ["step_water"],
	"grab": ["leech_shriek", "step_water"], "released": ["leech_shriek", "step_water"], "dragged": ["leech_drag"], "dive": ["leech_dive"],
	"spit": ["leech_growl", "step_water"], "phase2": ["leech_roar"], "phase3": ["leech_shriek"], "fury": ["leech_shriek"],
	"surge_warn": ["leech_surge_warn"], "surge_on": ["leech_surge_hit"], "surge_off": ["leech_surge_fall"],
}
const COUNTS := {"leech_windup": 3, "leech_spit_charge": 2, "leech_drag": 2, "leech_dive": 2, "leech_acid": 3, "leech_surge_warn": 1, "leech_surge_hit": 2,
	"leech_surge_fall": 1, "leech_hurt": 3, "leech_roar": 2, "leech_death": 2, "leech_fall": 2, "leech_growl": 2, "leech_shriek": 2}
const SHARED: Array[String] = ["step_water", "explosion", "amb_thud"]      ## wspólne dźwięki gry, którymi Pijawka grała do etapu 5
var _fails := 0
var _m: Node
var _b: Node2D
var _p: Node2D
var _audio: Node
var _mode: Dictionary
var _errors := Errors.new()

class Errors extends Logger:
	var list: Array[String] = []
	func _log_error(function: String, file: String, line: int, code: String, rationale: String, _editor: bool, type: int, _trace: Array[ScriptBacktrace]) -> void:
		if type == ErrorType.ERROR_TYPE_SCRIPT:
			list.append("%s:%d %s %s %s" % [file, line, function, code, rationale])

func _ok(cond: bool, msg: String) -> void:
	print("[LEECH-SOUND] %s  %s" % ["PASS" if cond else "FAIL", msg])
	if not cond:
		_fails += 1

func _initialize() -> void:
	OS.add_logger(_errors)
	_m = (load("res://scenes/main.tscn") as PackedScene).instantiate()
	root.add_child(_m)
	current_scene = _m
	_run()

func _frames(n: int) -> void:
	for i in n:
		await process_frame

## Rodziny Pijawki i wspólne, które zagrały od ostatniego `_mute()`, alfabetycznie.
func _heard() -> Array:
	var got: Array = (_audio.get("_last_ms") as Dictionary).keys().filter(func(f: String) -> bool: return f.begins_with("leech_") or SHARED.has(f))
	got.sort()
	return got

func _mute() -> void:
	(_audio.get("_last_ms") as Dictionary).clear()

func _loop(key: String) -> bool:
	return bool(_audio.call("loop_playing", _b.call("_loop_id", key)))

func _hold(mode: int) -> void:
	_b.set("mode", mode)
	_b.set("_grab_victim", _p if mode == int(_mode["GRAB"]) else null)
	_b.set("_grab_dmg", 0.0)
	_b.set("_t_mode", 99.0)
	_b.set("_cd", 99.0)

func _run() -> void:
	await _frames(60)
	root.get_node("Feel").set("_hitstop_ready_at_ms", 1 << 60)      # bez hitstopu: trwa w czasie zegara, więc na szybkiej maszynie zjadał klatki, które liczy test
	_audio = root.get_node("Audio")
	_b = get_first_node_in_group("boss")
	for q in get_nodes_in_group("players"):
		if not bool(q.get("is_bot")):
			_p = q
	if _b == null or _p == null:
		_ok(false, "scena: boss %s, gracz %s" % [_b, _p])
		_end()
		return
	_mode = _b.get("Mode")
	root.get_node("Director").set_process(false)
	_ok(int(_b.get("state")) != int((_b.get("State") as Dictionary)["AWAKE"]) and not _loop("leech_swim_loop") and not _loop("leech_suck_loop"), "uśpiona: cisza (stan %s)" % str(_b.get("state")))
	_p.set("global_position", Vector2(_b.global_position.x - 120.0, 27.0 * 16.0 - 1.0))
	_p.set("_invuln", 999.0)
	await _frames(10)
	_test_manifest()
	get_first_node_in_group("mission").call("_start_boss")
	_b.set("_surge_cd", 9999.0)
	await _test_events()
	_test_acid()
	await _test_warning()
	_test_windows()
	_test_seek()
	await _test_cut()
	await _test_loops()
	await _test_swim()
	await _test_hurt()
	await _test_gone()
	_ok(_errors.list.is_empty(), "bez błędów skryptu %s" % str(_errors.list.slice(0, 3)))
	_end()

func _end() -> void:
	print("[LEECH-SOUND] %s" % ("PASS" if _fails == 0 else "FAIL (%d)" % _fails))
	_audio.call("quit_game", 0 if _fails == 0 else 1)

func _test_manifest() -> void:
	var bad: Array[String] = []
	for fam: String in COUNTS:
		var n := 0
		while Manifest.PATHS.has("%s_%d" % [fam, n + 1]):
			n += 1
		if n != int(COUNTS[fam]):
			bad.append("%s: %d zamiast %d" % [fam, n, COUNTS[fam]])
		if not Manifest.CAPTIONS.has(fam):
			bad.append("%s bez podpisu" % fam)
	for key in ["leech_suck_loop", "leech_swim_loop"]:
		if not Manifest.PATHS.has(key) or not Manifest.CAPTIONS.has(key):
			bad.append("brak %s albo jej podpisu" % key)
	_ok(bad.is_empty(), "manifest: warianty, pętle i podpisy (%d rodzin) %s" % [COUNTS.size(), str(bad)])

func _test_events() -> void:
	for ev: String in EVENTS:
		_hold(int(_mode["SUB"]))
		await _frames(2)
		_mute()
		_b.call("_event", ev)
		var got := _heard()
		_ok(got == EVENTS[ev], "zdarzenie „%s”: %s%s" % [ev, EVENTS[ev], "" if got == EVENTS[ev] else ", a zagrało %s" % str(got)])
	_b.set("surge_state", "idle")

## Kwas o ziemię: prawdziwy pocisk, nie samo zdarzenie.
func _test_acid() -> void:
	var a: Node2D = (load("res://scripts/acid_spit.gd") as Script).new()
	_b.get_parent().add_child(a)
	a.global_position = _b.global_position
	_mute()
	a.call("_splash")
	_ok(_heard() == ["leech_acid"], "kwas o ziemię: %s" % str(_heard()))

## Prawdziwa zapowiedź plucia z serwera, nie samo zdarzenie.
func _test_warning() -> void:
	_hold(int(_mode["SUB"]))
	await _frames(2)
	_mute()
	_b.call("_begin_spit", _p, 1.0)
	_ok(_heard().has("leech_spit_charge") and not _heard().has("leech_windup"), "zapowiedź plucia brzmi inaczej niż zasadzka (%s)" % str(_heard()))
	_ok(is_equal_approx(_pitch("leech_spit_charge"), 0.88), "zapowiedź plucia dostaje czas do ciosu (1 s: tempo %.2f)" % _pitch("leech_spit_charge"))
	_b.call("_clear_spit_mark")
	# zasadzka z prawdziwego kroku symulacji, w fazie 3 także z drugiego punktu
	_hold(int(_mode["SUB"]))
	_b.set("_spit_pending", false)
	_b.set("phase", 3)
	_b.set("hp", float(_b.get("max_hp")) * 0.3)
	var home := _p.global_position
	_p.global_position = Vector2(_b.global_position.x, float(_b.get("surf_y")) - 1.0)
	_b.set("_cd", 0.0)
	_mute()
	var since := Time.get_ticks_msec()
	_b.call("_tick_mode", 1.0 / 60.0)
	var voices := 0
	for q: AudioStreamPlayer2D in _audio.get("_pos_pool"):
		voices += int(q.playing and q.get_meta("fam", "") == "leech_windup" and int(q.get_meta("t0", 0)) >= since)
	var want := 2 if bool(_b.call("second_geyser", _b.get("second_x"))) else 1
	_ok(int(_b.get("mode")) == int(_mode["WIND"]) and _heard() == ["leech_windup"] and is_equal_approx(_pitch("leech_windup"), 1.2) and voices == want,
		"zasadzka w fazie 3: bąble w tempie okna (%.2f), głosów %d z %d (drugi punkt)" % [_pitch("leech_windup"), voices, want])
	# gracz na drugim punkcie: ten głos jest głośniejszy, a napis idzie stamtąd
	var bad: Array[String] = []
	var from: Array[Vector2] = []
	var spot_heard := func(text: String, at: Vector2, _prio: int) -> void:
		if text == String(Manifest.CAPTIONS["leech_windup"][0]):
			from.append(at)
	_audio.connect("caption", spot_heard)
	var far := _b.global_position.x + 200.0
	for near_second in [false, true]:
		_b.call("_stop_warn")
		await _frames(12)
		(_audio.get("_last_caption") as Dictionary).clear()
		from.clear()
		_audio.set("_listener_pos", Vector2(far if near_second else _b.global_position.x, _b.global_position.y))
		_b.call("_event", "windup", 0, false, far, 0.55)
		var loud := Vector2(-INF, 0.0)                          # głośność i miejsce głośniejszego głosu
		for q: AudioStreamPlayer2D in _audio.get("_pos_pool"):
			if q.playing and not q.has_meta("fade") and q.get_meta("fam", "") == "leech_windup" and (q.get_meta("rise") as Tween).is_valid():
				var plan_db := q.volume_db
				if plan_db > loud.x:
					loud = Vector2(plan_db, q.position.x)
		var where := far if near_second else _b.global_position.x
		if from.size() != 1 or absf(from[0].x - where) > 1.0 or absf(loud.y - where) > 60.0:
			bad.append("gracz %s: napis z %s, głośniej z %.0f" % ["na drugim punkcie" if near_second else "przy bossie", from, loud.y])
	_audio.disconnect("caption", spot_heard)
	_ok(bad.is_empty(), "dwa punkty zasadzki: głośniejszy i z napisem ten bliżej gracza %s" % str(bad))
	_p.global_position = home
	_b.set("phase", 1)
	_b.set("second_x", -1.0)
	_b.call("_stop_warn")
	_hold(int(_mode["SUB"]))
	await _frames(12)
	# ostrzeżenie przed falą na EASY: okno dłuższe niż dźwięk, więc rusza później, a napis idzie od razu
	var said: Array[String] = []
	var hear := func(text: String, _pos: Vector2, _prio: int) -> void: said.append(text)
	_audio.connect("caption", hear)
	(_audio.get("_last_caption") as Dictionary).clear()        # ten sam napis nie wraca przez 1,2 s
	var level: int = root.get_node("Difficulty").get("level")
	root.get_node("Difficulty").call("set_level", 0)
	_b.set("phase", 2)
	_b.set("surge_state", "idle")
	_b.set("_surge_cd", 0.0)
	_mute()
	_b.call("_tick_surge", 1.0 / 60.0)
	var quiet := not _heard().has("leech_surge_warn") and said.has(String(Manifest.CAPTIONS["leech_surge_warn"][0]))
	await _frames(40)
	_ok(quiet and _heard().has("leech_surge_warn"), "fala na EASY: napis od razu, dźwięk po chwili")
	_audio.disconnect("caption", hear)
	root.get_node("Difficulty").call("set_level", level)
	_b.call("_stop_warn")
	_b.set("surge_state", "idle")
	_b.set("_surge_cd", 9999.0)
	_b.set("phase", 1)
	await _frames(12)

## Tempo ostatniego grającego głosu rodziny.
func _pitch(fam: String) -> float:
	var best := -1
	var out := 0.0
	for q: AudioStreamPlayer2D in _audio.get("_pos_pool"):
		if q.playing and q.get_meta("fam", "") == fam and int(q.get_meta("t0", 0)) > best:
			best = int(q.get_meta("t0", 0))
			out = q.pitch_scale
	return out

## Grające i nie wyciszane głosy rodzin zapowiedzi.
func _warns() -> Array[String]:
	var out: Array[String] = []
	for q: AudioStreamPlayer2D in _audio.get("_pos_pool"):
		if q.playing and not q.has_meta("fade") and (_b.get("WARN_HIT") as Dictionary).has(q.get_meta("fam", "")):
			out.append(String(q.get_meta("fam")))
	return out

## Wszystkie okna ataków (3 trudności × fazy × furia): chwila ciosu wypada w sekundzie WARN_HIT pliku, a tempo zostaje w granicach.
func _test_windows() -> void:
	var diff := root.get_node("Difficulty")
	var was: int = diff.get("level")
	var hits: Dictionary = _b.get("WARN_HIT")
	var worst := 0.0
	var n := 0
	var bad: Array[String] = []
	for lv in 3:
		diff.call("set_level", lv)
		var cd := float(diff.call("m", "boss_cd"))
		var wins: Array = [["leech_surge_warn", float(_b.get("SURGE_WARN")) * float(diff.call("m", "boss_tide"))]]
		for ph in 3:
			for k: float in [1.0, float(_b.get("FURY_TIMING"))]:
				wins.append(["leech_windup", float((_b.get("WINDUP") as Array)[ph]) * k * cd])
				if ph > 0:
					wins.append(["leech_spit_charge", float((_b.get("SPIT_WINDUP") as Array)[ph]) * k * cd])
		for w in wins:
			var hit := float(hits[w[0]])
			var plan: Vector3 = _b.call("warn_plan", hit, float(w[1]))
			var err := absf(plan.y + (hit - plan.z) / plan.x - float(w[1]))
			worst = maxf(worst, err)
			n += 1
			if err > 0.01 or plan.x < 0.849 or plan.x > 1.201 or plan.y > 0.4 or plan.z > hit * 0.65 or plan.y > 0.0 and plan.z > 0.0:
				bad.append("%s %.2f s: %s" % [w[0], w[1], plan])
	diff.call("set_level", was)
	_ok(bad.is_empty() and n == 33, "zapowiedź kończy się z ciosem w %d oknach (najdalej %.3f s) %s" % [n, worst, str(bad)])

## Start od środka pliku: próbka jest skompresowana, więc sprawdzamy, że odtwarzacz naprawdę daje dalszą część dźwięku.
func _test_seek() -> void:
	var s: AudioStream = _audio.call("stream", "leech_windup_1")
	var a := s.instantiate_playback()
	a.start(0.0)
	var whole := a.mix_audio(1.0, int(AudioServer.get_mix_rate() * 0.7))
	var b := s.instantiate_playback()
	b.start(0.4)
	var part := b.mix_audio(1.0, int(AudioServer.get_mix_rate() * 0.2))
	var skip := int(AudioServer.get_mix_rate() * 0.4)
	var num := 0.0
	var ea := 0.0
	var eb := 0.0
	for i in range(256, part.size() - 256):
		num += whole[skip + i].x * part[i].x
		ea += whole[skip + i].x * whole[skip + i].x
		eb += part[i].x * part[i].x
	var same := num / maxf(sqrt(ea * eb), 1e-9)
	_ok(same > 0.9, "start od środka pliku gra jego dalszą część (zgodność %.2f)" % same)

## Zapowiedź przerwana śmiercią, porażką (serwer i klient): ciosu nie będzie, więc wszystkie milkną, także odłożona.
func _test_cut() -> void:
	var st: Dictionary = _b.get("State")
	for how in ["śmierć", "porażka", "porażka u klienta"]:
		_hold(int(_mode["WIND"]))
		_b.set("phase", 3)                                             # od razu ostatnia faza: śmierć nie woła po drodze krzyku następnej
		_b.call("_event", "surge_warn", 0, false, -1.0, 2.2)
		_b.call("_event", "windup", 0, false, -1.0, 0.85)
		_b.call("_event", "windup_spit", 0, false, -1.0, 1.3)          # odłożona o ok. 0,26 s
		await _frames(3)
		var before := _warns()
		_mute()
		match how:
			"śmierć":
				_b.call("_hit", 99999.0, false)
			"porażka":
				_b.call("reset_enemy")
			_:
				_b.call("_sync", int(st["DORMANT"]), 1.0, 1.0, int(_mode["SUB"]), false, 1, _b.global_position.x, 0, 0.0, 0.0, -1.0, Vector2.INF)
		var got := _heard()
		await _frames(30)
		_ok(before.has("leech_surge_warn") and before.has("leech_windup") and _warns().is_empty() and not _heard().has("leech_spit_charge"), "%s w zapowiedzi: wszystkie milkną (grały %s, zostały %s)" % [how, before, _warns()])
		if how == "śmierć":
			_ok(got == ["leech_death"], "śmierć w ostrzeżeniu: bez odpływu fali, która nie przyszła (%s)" % str(got))
		_b.call("reset_enemy")
		_b.call("awaken")
		_b.set("_surge_cd", 9999.0)

## Położenie zmienia się w kroku fizyki, a klatek obrazu bywa więcej: pętla ma być tak samo głośna.
func _test_swim() -> void:
	var out: Array[float] = []
	var was := Engine.physics_ticks_per_second
	for ticks in [60, 30]:                                    # 60 klatek na sekundę: jedna i dwie klatki na krok fizyki
		Engine.physics_ticks_per_second = ticks
		_hold(int(_mode["SUB"]))
		_b.set("phase", 1)
		_b.set("hp", _b.get("max_hp"))
		_b.global_position.x = float(_b.get("pool_x0"))
		_p.global_position = Vector2(float(_b.get("pool_x1")) - 4.0, float(_b.get("surf_y")) - 1.0)
		await _frames(70)
		var sum := 0.0
		for i in 20:
			await process_frame
			sum += float(((_audio.get("_pos_loops") as Dictionary)[_b.call("_loop_id", "leech_swim_loop")] as AudioStreamPlayer2D).volume_db)
		out.append(sum / 20.0)
	Engine.physics_ticks_per_second = was
	_ok(absf(out[0] + 3.0) < 0.5 and absf(out[0] - out[1]) < 0.3, "płynąca słychać tak samo przy 60 klatkach (%.1f dB) i przy dwóch klatkach na krok fizyki (%.1f dB)" % [out[0], out[1]])

func _test_loops() -> void:
	var bad: Array[String] = []
	var said: Array[String] = []
	var hear := func(text: String, _pos: Vector2, _prio: int) -> void: said.append(text)
	_audio.connect("caption", hear)
	(_audio.get("_last_caption") as Dictionary).clear()
	_b.set("_swim_said", -99999)
	for nm in ["SUB", "WIND", "UP", "GRAB", "SUB"]:
		_hold(int(_mode[nm]))
		await _frames(3)
		(_audio.get("_last_caption") as Dictionary).clear()
		if said.count(String(Manifest.CAPTIONS["leech_swim_loop"][0])) != 1 or nm == "GRAB" and said.count(String(Manifest.CAPTIONS["leech_suck_loop"][0])) != 1:
			bad.append("%s: napisy pętli %s" % [nm, said])
		if _loop("leech_swim_loop") != (nm == "SUB") or _loop("leech_suck_loop") != (nm == "GRAB"):
			bad.append("%s: płynięcie %s, ssanie %s" % [nm, _loop("leech_swim_loop"), _loop("leech_suck_loop")])
	_audio.disconnect("caption", hear)
	_ok(bad.is_empty(), "pętle i ich napisy zgodne z trybem w 4 trybach %s" % str(bad))
	_hold(int(_mode["GRAB"]))
	await _frames(3)
	var before := _loop("leech_suck_loop")
	_b.call("reset_enemy")
	await _frames(3)
	_ok(before and not _loop("leech_suck_loop") and not _loop("leech_swim_loop"), "porażka w chwycie: obie pętle milkną")
	_b.call("awaken")
	_b.set("_surge_cd", 9999.0)

func _test_hurt() -> void:
	_hold(int(_mode["UP"]))
	_b.set("_hurt_snd", 0.0)
	await _frames(2)
	var n := 0
	for i in 10:                                    # seria: 10 trafień w ok. 0,33 s
		_mute()
		_b.call("_hit", 0.1, true)
		n += int(_heard().has("leech_hurt"))
		await _frames(2)
	_ok(n == 1, "seria 10 trafień: jeden skowyt (%d)" % n)
	_hold(int(_mode["SUB"]))
	_b.set("_hurt_snd", 0.0)
	_mute()
	_b.call("_hit", 0.1, false)
	_ok(not _heard().has("leech_hurt"), "trafienie pod wodą nie zdradza jej głosem")
	# strzał, który zmienia fazę: sam ryk
	_hold(int(_mode["UP"]))
	_b.set("_hurt_snd", 0.0)
	_b.set("phase", 1)
	_b.set("hp", float(_b.get("max_hp")) * 0.67)
	_mute()
	_b.call("_hit", float(_b.get("max_hp")) * 0.05, true)
	_ok(_heard() == ["leech_roar"], "strzał wchodzący w fazę 2: sam ryk (%s)" % str(_heard()))
	# klient: pierwsze trafienie w jednej paczce z wynurzeniem, a po śmierci już nic
	_b.set("_have_srv", true)
	_hold(int(_mode["WIND"]))
	_b.set("_hurt_snd", 0.0)
	_mute()
	_state(int((_b.get("State") as Dictionary)["AWAKE"]))
	_ok(_heard().has("leech_hurt"), "klient: skowyt przy pierwszym trafieniu po wynurzeniu")
	_hold(int(_mode["UP"]))
	_b.set("_hurt_snd", 0.0)
	_mute()
	_b.call("_event", "death")
	_state(int((_b.get("State") as Dictionary)["DEAD"]))
	_ok(_heard() == ["leech_death"], "klient: śmiertelne trafienie bez skowytu po śmierci (%s)" % str(_heard()))
	_b.set("_have_srv", false)
	_b.call("reset_enemy")
	_b.call("awaken")
	_b.set("_surge_cd", 9999.0)

## Stan z serwera u klienta: wynurzona i o jedno trafienie więcej.
func _state(state: int) -> void:
	_b.call("_sync", state, _b.get("hp"), _b.get("max_hp"), int(_mode["UP"]), false, int(_b.get("phase")), _b.global_position.x, 0, 0.0, 0.0, -1.0, Vector2.INF, -1.0, 0, 0.0, 1, 1, Vector2(4.0, -20.0), int(_b.get("_hits")) + 1)

func _test_gone() -> void:
	_hold(int(_mode["GRAB"]))
	await _frames(3)
	var before := _loop("leech_suck_loop")
	_b.set("phase", 3)
	_b.set("hp", 1.0)
	await _frames(3)
	_mute()
	_b.call("_hit", 99999.0, true)
	var got := _heard()
	await _frames(3)
	_ok(before and got == ["leech_death"], "śmierć ma własny głos (%s)" % str(got))
	_ok(not _loop("leech_suck_loop") and not _loop("leech_swim_loop"), "śmierć w chwycie: obie pętle milkną")
	_b.call("reset_enemy")
	_b.call("awaken")
	_hold(int(_mode["SUB"]))
	await _frames(3)
	var id := String(_b.call("_loop_id", "leech_swim_loop"))
	before = bool(_audio.call("loop_playing", id))
	_b.queue_free()
	await _frames(3)
	# sam dźwięk milknie razem z węzłem (odtwarzacz jest jego dzieckiem); bez `_exit_tree` w rejestrze pętli zostawałby martwy wpis
	_ok(before and not (_audio.get("_pos_loops") as Dictionary).has(id), "węzeł bossa znika: pętla nie zostaje w rejestrze")
