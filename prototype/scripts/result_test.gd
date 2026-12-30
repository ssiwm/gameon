extends Node
## Test headless raportu po akcji (RESULTS_PLAN.md, result_screen.gd):
##
##   godot --headless --path . -- --host --mission=z1_m1 --resulttest --autoquit=60
##
## 1. Model (czyste `build_model`): misja 1.1 ze wszystkimi premiami — 4 pieczątki, suma wierszy złomu = zysk, suma XP = zdobyte;
##    utracony cichy cel; warianty 1.2 / 1.3 / B1 / Nocny Dyżur (misja, koniec, porażka); awans o dwa poziomy (dwie pieczątki,
##    odblokowania z obu); drużyna (wyróżnienia przy właściwym graczu, gotowość, solo).
## 2. Na żywo: mission._success() z przebiegiem → result_info od serwera (zysk, premie, znaleziska, taśma), raport otwarty, HUD rozgrywki gaśnie;
##    próbka za cel poboczny w banku, w znaleziskach raportu i w dzienniku (`mission_end.scrap.samples`).
## 3. Sekwencja: przy t = 0,5 widać tytuł, nie pieczątki; dźwięki: jeden na sekcję, odstęp ≥ CUE_GAP; przy końcu wszystko; skip() → liczniki na wartościach końcowych;
##    „Ogranicz efekty” → stan końcowy od razu.
## 4. Spóźnione XP: etap czeka do DATA_WAIT s i rusza, gdy dane dojdą; bez danych idzie dalej po limicie.
## 5. Rekordy osobiste (Profile.map_best): pierwsze przejście, lepszy czas, gorszy czas, zapis i odczyt.
## 6. Mieszczenie: 1 i 4 graczy, angielski i polski, trzy skale UI — panel na ekranie, żaden napis nie wystaje.
## 7. Wejście: akcja w pierwszych INPUT_LOCK s nic nie robi; pierwsze naciśnięcie pomija, drugie (host) — od razu następna misja.
## 10. Śmierć całej drużyny: klient, który u serwera jeszcze leży, nie dostaje w nowej próbie upadku ani podniesienia (mission.gd `_reset_downs`).
## 9. Scena (S3): kamera lokalnego gracza odjeżdża pod raportem i wraca po zmianie mapy, sylwetka Stalkera tylko po udanej misji
##    z przebudzonym Stalkerem (poza Nocnym Dyżurem), `showing()` przy otwartym raporcie, kolumny skrótu nie wchodzą na nieśmiertelniki.
## 8. Skrót i Szczegóły (RESULTS_PLAN.md §15): nagłówek bez „AFTER-ACTION REPORT”, podpis tylko przy bossie i w Nocnym Dyżurze,
##    nagroda kafelka = premia w rozbiciu złomu, chipy XP tylko za to, czego nie ma na kafelkach, pierwsze przejście raz;
##    `result_details` w trakcie pomija, potem przełącza warstwy; skrót ≤ WORDS_MAX słów (EN i PL, 4 graczy); obie warstwy mieszczą się.
## Wynik: linie [RESULT-TEST] i kod wyjścia.

const Mission := preload("res://scripts/mission.gd")
const ResultScreen := preload("res://scripts/result_screen.gd")
const Upgrades := preload("res://scripts/upgrades.gd")
const Parts := preload("res://scripts/parts.gd")
const SessionLog := preload("res://scripts/session_log.gd")
const LOG_DIR := "user://test_result_sessions"
const WORDS_MAX := 100                ## skrót raportu przy 4 graczach (RESULTS_PLAN.md §15.1; przed 1.7.695 ok. 184 słowa)

var main: Node
var total := 0
var failed := 0

func check(label: String, ok: bool) -> void:
	total += 1
	if not ok:
		failed += 1
	print("[RESULT-TEST] %s  %s" % ["PASS" if ok else "FAIL", label])

func _finish() -> void:
	print("[RESULT-TEST] ==== %s (%d/%d) ====" % ["PASS" if failed == 0 else "FAIL", total - failed, total])
	Audio.quit_game(1 if failed > 0 else 0)

func run(m: Node) -> void:
	main = m
	await get_tree().create_timer(1.0).timeout
	check("mapa 1.1 (nieśmiertelniki)", m.mission.kind == "tags")
	_model_checks()
	_workshop_checks()
	_record_checks()
	_down_checks()
	await _live_checks()
	await _sequence_checks()
	await _late_xp_checks()
	await _fit_checks()
	await _layer_checks()
	await _input_checks()
	_finish()

# ---------------------------------------------------------------- 1. model

## Kontekst jak z ResultScreen.collect — tu złożony ręcznie.
func _ctx(over := {}) -> Dictionary:
	var c := {
		"success": true, "kind": "tags", "map_id": "z1_m1", "map_title": "1.1 LOST PATROL", "difficulty": "EASY", "elapsed": 312.0, "downs": 0,
		"attempts": 1, "goal_total": 6, "nests_total": 0, "stash_found": 2, "stash_total": 2, "peak": 41.0, "silent_counts": true,
		"silent_ok": true, "silent_cap": 60, "stealth_cap": 60, "side_done": true,
		"night": {"active": false, "stage": 1, "missions": 5, "cleared": 0, "time": 0.0, "downs": 0, "record": false, "complete": false, "best_c": 0, "best_t": 0.0},
		"scrap_enabled": true, "scrap_info": {"gain": 243, "bonus": [["clear", 30], ["side", 15], ["no_downs", 10], ["silent", 30]],
			"finds": {"parts": ["m83_pbs1"], "samples": 1, "trophy": false}, "timeline": [[12.0, "objective", 1], [95.5, "woke", 0], [300.0, "extract", 0]]},
		"xp": {"ready": true, "mission": 175, "run": 155, "rows": [["Mission cleared", 100], ["Side objective", 50], ["No downs", 25]], "end": 1810},
		"record": {"map": "z1_m1", "time": 312.0, "prev": 340.0, "best": 312.0, "new": true, "first": false},
		"gains": {"mastery": [["m83", 3, 4]], "beasts": ["rzeznik"]},
		"players": [{"id": 1, "call": "macvv", "slot": 0, "kills": 40, "downs": 0, "revives": 0, "me": true, "host": true, "ready": false, "gone": false}],
		"awards": [["ghost", "macvv", 0.0, 1], ["butcher", "macvv", 40.0, 1]], "levels": {}, "timeline": [[12.0, "objective", 1], [95.5, "woke", 0]],
		"companion": false, "server": true, "local_ready": false, "demo_last": false,
	}
	for k in over:
		c[k] = over[k]
	return c

func _sum(rows: Array) -> int:
	var n := 0
	for r in rows:
		n += int(r[1])
	return n

func _model_checks() -> void:
	var md: Dictionary = ResultScreen.build_model(_ctx())
	var tiles: Array = md["tiles"]
	check("1.1 z premiami: 4 pieczątki zaliczone (%d)" % tiles.size(), tiles.size() == 4 and tiles.all(func(t: Dictionary) -> bool: return bool(t["ok"])))
	check("suma wierszy złomu = zysk (%d = 243)" % _sum(md["scrap"]["rows"]), _sum(md["scrap"]["rows"]) == 243 and int(md["scrap"]["total"]) == 243)
	check("suma wierszy XP = zdobyte (%d = 330)" % _sum(md["xp"]["rows"]), _sum(md["xp"]["rows"]) == 330 and int(md["xp"]["earned"]) == 330)
	check("awans 5 → 6 przy 1480 → 1810 XP (%s)" % str((md["xp"]["levels"] as Array).map(func(l: Dictionary) -> int: return int(l["lv"]))),
		(md["xp"]["levels"] as Array).size() == Profile.level_of(1810) - Profile.level_of(1480))
	var times: Array = tiles.map(func(t: Dictionary) -> float: return float(t["t"]))
	check("pieczątki po kolei co TILE_GAP", is_equal_approx(float(times[1]) - float(times[0]), ResultScreen.TILE_GAP))
	check("znaleziska: rekord, część, próbka, wprawa, kodeks (%d)" % (md["finds"] as Array).size(), (md["finds"] as Array).size() == 5)
	check("taśma przebiegu z dwoma znakami", bool(md["timeline"]["show"]) and (md["timeline"]["marks"] as Array).size() == 2)
	check("koniec sekwencji ≥ T_DONE i po ostatniej pieczątce", float(md["end_t"]) >= ResultScreen.T_DONE)
	check("host: kryjówka i od razu następna misja", (md["prompts"] as Array).size() == 2 and String(md["prompts"][1]["kind"]) == "next")
	check("solo: bez napisu statusu, dwa wyróżnienia na karcie", String(md["squad"][0]["status"]) == "" and (md["squad"][0]["awards"] as Array).size() == 2)
	check("nagłówek bez „AFTER-ACTION REPORT”, czas bez „TIME”, próba dopiero od drugiej (%s | %s)" % [md["header_l"], md["header_r"]],
		not String(md["header_l"]).contains(tr("AFTER-ACTION REPORT").to_upper()) and String(md["header_r"]) == "5:12"
		and String(ResultScreen.build_model(_ctx({"attempts": 2}))["header_r"]).contains("2"))
	check("wpis radiowy: baza odebrała, kanał stały dla mapy (%s)" % md["radio"]["text"], bool(md["radio"]["ok"])
		and String(md["radio"]["text"]) == String(ResultScreen.build_model(_ctx())["radio"]["text"]) and String(md["radio"]["text"]).contains(" · "))
	check("nieśmiertelnik: portret ze stroju gracza (%s)" % md["squad"][0]["portrait"], String(md["squad"][0]["portrait"]) != ""
		and ResourceLoader.exists(String(md["squad"][0]["portrait"])))
	var ep_m2 := String(ResultScreen.build_model(_ctx({"map_id": "z1_m2", "kind": "generators"}))["epilogue"])
	var ep_m3 := String(ResultScreen.build_model(_ctx({"map_id": "z1_m3", "kind": "nests"}))["epilogue"])
	var md_b1 := ResultScreen.build_model(_ctx({"map_id": "z1_b1", "kind": "boss", "silent_counts": false}))
	var md_unk := ResultScreen.build_model(_ctx({"map_id": "t_mine"}))
	check("podpis w skrócie (D1): 1.1 bez, B1 z podpisem; epilogi 1.1–B1 różne, mapa testowa bez",
		String(md["sub"]) == "" and String(md_b1["sub"]) != ""
		and String(md["epilogue"]) != "" and ep_m2 != "" and ep_m3 != "" and String(md_b1["epilogue"]) != "" and String(md_unk["epilogue"]) == ""
		and String(md["epilogue"]) != ep_m2 and ep_m2 != ep_m3 and ep_m3 != String(md_b1["epilogue"]))
	var bonus_of := {}
	for b in Array(_ctx()["scrap_info"]["bonus"]):
		bonus_of[String(b[0])] = int(b[1])
	var tile_bonus := {"main": "clear", "side": "side", "no_downs": "no_downs", "silent": "silent"}
	var same := true
	for tl in tiles:
		same = same and int(tl["reward_scrap"]) == int(bonus_of.get(tile_bonus.get(String(tl["id"]), ""), 0))
	check("nagroda złomu na kafelku = premia w rozbiciu (każdy kafelek)", same)
	check("chipy XP: tylko walka (+155), bez wierszy z kafelków (%s)" % str(md["xp"]["chips"]),
		(md["xp"]["chips"] as Array).size() == 1 and String(md["xp"]["chips"][0]["text"]) == tr("combat +%d") % 155)
	var fc := _ctx({"record": {"map": "z1_m1", "time": 312.0, "prev": 0.0, "best": 312.0, "new": true, "first": true}})
	fc["xp"] = {"ready": true, "mission": 275, "run": 0, "rows": [["Mission cleared", 100], ["Side objective", 50], ["No downs", 25], ["First clear", 100]], "end": 1810}
	var mfc: Dictionary = ResultScreen.build_model(fc)
	check("pierwsze przejście raz: pieczątka przy XP „FIRST CLEAR +100”, nie w znaleziskach",
		(mfc["xp"]["chips"] as Array).any(func(c: Dictionary) -> bool: return bool(c["stamp"]) and String(c["text"]).contains("+100"))
		and not (mfc["finds"] as Array).any(func(f: Dictionary) -> bool: return String(f["text"]) == tr("FIRST CLEAR")))
	var parts: Array = (md["finds"] as Array).filter(func(f: Dictionary) -> bool: return f.has("icon") and String(f["icon"]).contains("m83_pbs1"))
	check("znalezisko części z ikoną modelu (art/hud/parts) i samą nazwą", parts.size() == 1 and ResourceLoader.exists(String(parts[0]["icon"]))
		and not String(parts[0]["text"]).contains(":"))
	# utracony cichy cel
	var lost := _ctx({"silent_ok": false, "peak": 78.0})
	lost["scrap_info"] = {"gain": 213, "bonus": [["clear", 30], ["side", 15], ["no_downs", 10]], "finds": {}, "timeline": []}
	var ml: Dictionary = ResultScreen.build_model(lost)
	var sil: Dictionary = (ml["tiles"] as Array).filter(func(t: Dictionary) -> bool: return String(t["id"]) == "silent")[0]
	check("cichy cel stracony: ✕ ze szczytem 78 / 60, przekreślone +30, bez +30 w złomie", not bool(sil["ok"]) and String(sil["value"]) == "78 / 60"
		and _sum(ml["scrap"]["rows"]) == 213 and int(sil["reward_scrap"]) == 30 and int(ml["scrap"]["bonus"]) == 55)
	# warianty
	var gen: Dictionary = ResultScreen.build_model(_ctx({"kind": "generators", "silent_counts": false, "side_done": false, "peak": 77.0}))
	check("1.2: pieczątka UKRYCIE stracona (szczyt 77)", (gen["tiles"] as Array).size() == 3 and String(gen["tiles"][1]["id"]) == "side" and not bool(gen["tiles"][1]["ok"]))
	var nests: Dictionary = ResultScreen.build_model(_ctx({"kind": "nests", "nests_total": 4, "silent_counts": false, "stash_found": 1, "side_done": false}))
	check("1.3: gniazda, Żyła, skrytki 1 / 2 (niezaliczone), bez upadków", (nests["tiles"] as Array).map(func(t: Dictionary) -> String: return String(t["id"])) == ["main", "vein", "side", "no_downs"]
		and String(nests["tiles"][2]["value"]) == "1 / 2" and not bool(nests["tiles"][2]["ok"]))
	var nests0: Dictionary = ResultScreen.build_model(_ctx({"kind": "nests", "nests_total": 4, "silent_counts": false, "stash_total": 0, "stash_found": 0}))
	check("1.3 bez skrytek (Nocny Dyżur, stary zapis): gniazda, Żyła, bez upadków", (nests0["tiles"] as Array).map(func(t: Dictionary) -> String: return String(t["id"])) == ["main", "vein", "no_downs"])
	var boss: Dictionary = ResultScreen.build_model(_ctx({"kind": "boss", "silent_counts": false}))
	check("B1: tytuł o Pijawce, dwie pieczątki", String(boss["title"]) == tr("THE LEECH IS DEAD") and (boss["tiles"] as Array).size() == 2
		and int(boss["tiles"][0]["xp"]) == Profile.XP_MISSION + Profile.XP_BOSS)
	var night := _ctx({"scrap_enabled": false})
	night["night"] = {"active": true, "stage": 3, "missions": 5, "cleared": 3, "time": 900.0, "downs": 2, "record": false, "complete": false, "best_c": 4, "best_t": 0.0}
	var mn: Dictionary = ResultScreen.build_model(night)
	check("Nocny Dyżur: drabinka 5 misji, 3 zaliczone, bez złomu", bool(mn["ladder"]) and (mn["tiles"] as Array).size() == 5
		and (mn["tiles"] as Array).filter(func(t: Dictionary) -> bool: return bool(t["ok"])).size() == 3 and not bool(mn["scrap"]["show"]))
	night["success"] = false
	night["night"]["cleared"] = 2
	var mf: Dictionary = ResultScreen.build_model(night)
	check("Nocny Dyżur, porażka: wpis radiowy „cisza w eterze”", not bool(mf["radio"]["ok"]) and String(mf["radio"]["text"]) != String(mn["radio"]["text"]))
	check("Nocny Dyżur, porażka: SERIA PRZERWANA na czerwono, bez XP", String(mf["title"]) == tr("SERIES BROKEN") and Color(mf["color"]) == ResultScreen.UiTheme.DANGER
		and not bool(mf["xp"]["show"]) and String(mf["prompts"][0]["kind"]) == "continue")
	night["success"] = true
	night["night"]["complete"] = true
	night["night"]["cleared"] = 5
	night["night"]["record"] = true
	var mc: Dictionary = ResultScreen.build_model(night)
	check("Nocny Dyżur, cała seria: DYŻUR ZAKOŃCZONY i NOWY REKORD", String(mc["title"]) == tr("SHIFT COMPLETE") and (mc["finds"] as Array).size() == 1)
	# awans o dwa poziomy: L1 → L3 (0 → 450 XP)
	var two := _ctx({"xp": {"ready": true, "mission": 300, "run": 150, "rows": [["Mission cleared", 100], ["Boss", 200]], "end": 450}})
	var m2: Dictionary = ResultScreen.build_model(two)
	var lvs: Array = m2["xp"]["levels"]
	check("awans 1 → 3: dwie pieczątki, czasy rosną (%s)" % str(lvs.map(func(l: Dictionary) -> int: return int(l["lv"]))),
		lvs.size() == 2 and float(lvs[1]["t"]) > float(lvs[0]["t"]) and float(lvs[1]["t"]) <= ResultScreen.T_XP + ResultScreen.XP_DUR + 0.01)
	check("poziom 2 odblokowuje slot perka", (lvs[0]["unlocks"] as Array).any(func(u: String) -> bool: return u.contains("1")) and not (lvs[0]["unlocks"] as Array).is_empty())
	# drużyna
	var team := _ctx()
	team["players"] = [
		{"id": 1, "call": "macvv", "slot": 0, "kills": 40, "downs": 0, "revives": 0, "me": true, "host": true, "ready": false, "gone": false},
		{"id": 7, "call": "Wilk", "slot": 1, "kills": 22, "downs": 1, "revives": 0, "me": false, "host": false, "ready": true, "gone": false},
		{"id": 9, "call": "Kos", "slot": 2, "kills": 9, "downs": 1, "revives": 0, "me": false, "host": false, "ready": false, "gone": false},
		{"id": 12, "call": "Sowa", "slot": 3, "kills": 14, "downs": 0, "revives": 2, "me": false, "host": false, "ready": false, "gone": true}]
	team["awards"] = [["medic", "Sowa", 2.0, 12], ["butcher", "macvv", 40.0, 1]]
	team["levels"] = {7: [4, 5]}
	var mt: Dictionary = ResultScreen.build_model(team)
	var sq: Array = mt["squad"]
	check("drużyna: SANITARIUSZ u Sowy, RZEŹNIK u hosta", (sq[3]["awards"] as Array).size() == 1 and (sq[0]["awards"] as Array).size() == 1
		and String(sq[3]["awards"][0]["title"]) == tr("MEDIC"))
	check("awans kolegi na jego karcie (Wilk 4 → 5)", (sq[1]["awards"] as Array).any(func(a: Dictionary) -> bool: return String(a["kind"]) == "level"))
	check("gotowość: Wilk GOTOWY, Kos bez napisu, Sowa rozłączony, host bez napisu; host widzi 1 / 2", String(sq[1]["status"]) == tr("READY")
		and String(sq[2]["status"]) == "" and String(sq[0]["status"]) == "" and String(sq[3]["status"]) == tr("disconnected")
		and String(mt["ready_note"]) == tr("%d / %d ready") % [1, 2])
	var client := _ctx({"server": false})
	check("klient: jedna akcja — Gotowy", (ResultScreen.build_model(client)["prompts"] as Array).size() == 1)
	client["local_ready"] = true
	var mcl: Dictionary = ResultScreen.build_model(client)
	check("klient po zgłoszeniu: czeka na hosta, bez akcji", (mcl["prompts"] as Array).is_empty() and String(mcl["ready_note"]) == tr("Waiting for the host to continue…"))

# ---------------------------------------------------------------- 5. rekordy

func _record_checks() -> void:
	var keep_best: Dictionary = Profile.map_best.duplicate(true)
	var keep_done: Dictionary = Profile.completed.duplicate()
	var keep_xp: int = Profile.xp
	Profile.map_best.erase("z1_test")
	Profile.completed.erase("z1_test")
	Profile.apply_mission_result("z1_test", false, false, false, false, 340.0)
	var r1: Dictionary = Profile.last_record.duplicate()
	Profile.apply_mission_result("z1_test", false, false, false, false, 312.0)
	var r2: Dictionary = Profile.last_record.duplicate()
	Profile.apply_mission_result("z1_test", false, false, false, false, 400.0)
	var r3: Dictionary = Profile.last_record.duplicate()
	check("pierwsze przejście: rekord i FIRST", bool(r1["first"]) and bool(r1["new"]))
	check("lepszy czas: NOWY REKORD (było 340)", bool(r2["new"]) and not bool(r2["first"]) and is_equal_approx(float(r2["prev"]), 340.0))
	check("gorszy czas: bez rekordu, najlepszy 312", not bool(r3["new"]) and is_equal_approx(float(r3["best"]), 312.0)
		and is_equal_approx(float(Profile.map_best["z1_test"]["time"]), 312.0))
	Profile.apply_mission_result("z1_test", false, false, false, true, 100.0)
	check("Nocny Dyżur nie bije rekordu kampanii", is_equal_approx(float(Profile.map_best["z1_test"]["time"]), 312.0))
	var path := "user://result_test_profile.cfg"
	Profile.save_to(path)
	Profile.map_best = {}
	Profile.load_from(path)
	DirAccess.remove_absolute(ProjectSettings.globalize_path(path))
	check("rekord przetrwał zapis i odczyt profilu", Profile.map_best.has("z1_test") and is_equal_approx(float(Profile.map_best["z1_test"]["time"]), 312.0))
	Profile.map_best = keep_best
	Profile.completed = keep_done
	Profile.xp = keep_xp

# ---------------------------------------------------------------- 10. upadki po śmierci całej drużyny

## Klient po restarcie próby jeszcze chwilę leży u serwera, bo wstaje w swojej grze. Udaje go tu postać hosta: `on_restart` bez `request_full_reset`.
## Wszystko w jednej klatce, żeby własny krok misji niczego nie policzył pomiędzy.
func _down_checks() -> void:
	var m: Node = main.mission
	var p: Node = main.get_node("Players").get_node("1")
	var first: int = p._down_seq
	for restart: Callable in [m.on_restart.bind(false), m.on_checkpoint, m.on_restart.bind(true)]:
		for case: Array in [
				["liczy się dopiero upadek i wstanie po pierwszym wstaniu", [[true, 0], [true, 0], [false, 0], [false, 0], [true, 1], [false, 1]], [0, 0, 0, 0, 1, 1], [0, 0, 0, 0, 0, 1]],
				["nowy numer upadku liczy się, choć wstania nie było widać", [[true, 0], [true, 1], [true, 1], [false, 1]], [0, 1, 1, 1], [0, 0, 0, 1]]]:
			var seen := []
			p.dead = true
			m._track_downs()
			var fell: int = m.downs
			restart.call()
			var base: int = m.downs                          # nowa misja zeruje licznik, nowa próba zostawia go
			for step: Array in case[1]:                      # [leży, numer upadku]
				p.dead = step[0]
				p._down_seq = first + step[1]
				m._track_downs()
				seen.append([m.downs - base, int(m._stat(p)["revived"])])
			check("po restarcie (%s) %s: %s" % [restart.get_method(), case[0], seen],
				fell == 1 and seen.map(func(s: Array) -> int: return s[0]) == case[2]
				and seen.map(func(s: Array) -> int: return s[1] - seen[0][1]) == case[3])
			p._down_seq = first
			m.on_restart(true)

# ---------------------------------------------------------------- 2. na żywo

func _report() -> Node:
	return get_tree().root.find_child("ResultScreen", true, false)

func _live_checks() -> void:
	var mission: Node = main.mission
	mission.mark("objective", main.get_node("Players").get_node_or_null("1"))
	mission.mark("woke")
	mission.elapsed = 214.0
	mission.peak_noise = 30.0
	mission.player_stats = {NoiseMgr.local_id(): {"name": "P1", "call": "Tester", "kills": 14, "downs": 0, "revived": 0, "revives": 1, "escapes": 2, "lures": 1, "noise": 64.0},
		2: {"name": "P2", "call": "Kos", "kills": 9, "downs": 0, "revived": 1, "revives": 0, "escapes": 0, "lures": 0, "noise": 31.0}}
	mission.downs = 0
	Scrap.loot = 120
	mission.stash_total = 2                                 # cel poboczny 1.1 (komplet skrytek): próbka za cel w banku i w dzienniku
	mission.stashes_found = 2
	var samples0 := Scrap.samples
	SessionLog.enabled = true                                # dziennik w headless: osobny katalog testu, kasowany niżej
	SessionLog.dir = LOG_DIR
	SessionLog.mission_start({"map": "z1_m1", "test": "result"})
	mission._success()
	var ends := _log_rows().filter(func(r: Dictionary) -> bool: return String(r.get("ev", "")) == "mission_end")
	var logged := int((ends[-1] as Dictionary).get("scrap", {}).get("samples", -1)) if not ends.is_empty() else -1
	_cleanup_log()
	check("cel poboczny: próbka w banku (+%d) i w dzienniku (mission_end.scrap.samples %d)" % [Scrap.samples - samples0, logged],
		Scrap.samples - samples0 == Scrap.SAMPLE_SIDE and logged == Scrap.SAMPLE_SIDE and int(mission.result_info.get("finds", {}).get("samples", -1)) == Scrap.SAMPLE_SIDE)
	await get_tree().process_frame
	await get_tree().process_frame
	var info: Dictionary = mission.result_info
	var bsum := 0
	for b in Array(info.get("bonus", [])):
		bsum += int(b[1])
	check("result_info: zysk = łup + premie (%d = 120 + %d)" % [int(info.get("gain", -1)), bsum], int(info.get("gain", -1)) == 120 + bsum and bsum == mission.scrap_bonus())
	check("result_info: taśma z celem i przebudzeniem", (info.get("timeline", []) as Array).size() == 2)
	var rs := _report()
	check("raport otwarty po sukcesie", rs != null and rs.visible)
	if rs == null:
		return
	await get_tree().create_timer(0.5).timeout
	var hud: Node = rs.get_parent()
	check("HUD rozgrywki gaśnie pod raportem (karta drużyny alfa %.2f)" % float(hud._squad_card.modulate.a), float(hud._squad_card.modulate.a) < 0.05)
	check("wyróżnienia mają peer id", (Mission.awards(mission.player_stats, true)[0] as Array).size() == 4)
	check("XP od serwera doszło (rows=%d)" % (rs.model["xp"]["rows"] as Array).size(), bool(rs.model["xp"]["ready"]))

func _log_rows() -> Array:
	var out: Array = []
	if SessionLog.path == "" or not FileAccess.file_exists(SessionLog.path):
		return out
	for line in FileAccess.get_file_as_string(SessionLog.path).split("\n", false):
		var v: Variant = JSON.parse_string(line)
		if v is Dictionary:
			out.append(v)
	return out

func _cleanup_log() -> void:
	SessionLog.reset_for_test()                      # zwalnia plik (inaczej Windows nie da go skasować)
	SessionLog.enabled = false
	var d := DirAccess.open(LOG_DIR)
	if d == null:
		return
	for f in d.get_files():
		d.remove(f)
	DirAccess.remove_absolute(ProjectSettings.globalize_path(LOG_DIR))

# ---------------------------------------------------------------- 3. sekwencja

func _sequence_checks() -> void:
	var rs := _report()
	if rs == null:
		return
	var m: Node = main.mission
	rs.open(m)
	rs.t = 0.5
	rs._animate()
	var title: Control = rs._anims.filter(func(a: Dictionary) -> bool: return String(a["kind"]) == "title")[0]["node"]
	var stamps: Array = rs._anims.filter(func(a: Dictionary) -> bool: return String(a["kind"]) == "stamp")
	check("t = 0,5: tytuł widać, pieczątek nie", title.modulate.a > 0.95 and stamps.all(func(a: Dictionary) -> bool: return (a["node"] as Control).modulate.a < 0.01))
	check("t = 0,5: przycisk akcji przygaszony, podpowiedź pominięcia", rs._prompt_box.modulate.a < 0.5 and rs._skip_hint.visible)
	_cue_checks(rs)
	rs.skip()
	check("skip(): koniec sekwencji, licznik złomu na wartości końcowej (%s)" % rs._scrap_val.text,
		rs.is_done() and rs._scrap_val.text == "+%d" % int(rs.model["scrap"]["total"]) and stamps.all(func(a: Dictionary) -> bool: return (a["node"] as Control).modulate.a > 0.99))
	check("skip(): XP na wartości końcowej (%s)" % rs._xp_val.text, rs._xp_val.text == "+%d" % int(rs.model["xp"]["earned"]))
	Settings.reduce_fx = true
	rs.open(m)
	check("„Ogranicz efekty”: stan końcowy od razu", rs.is_done() and rs.hud_fade() == 0.0)
	Settings.reduce_fx = false
	rs.open(m)
	for i in 70:
		rs.advance(0.1)
	check("po 7 s sekwencja skończona", rs.is_done())

## Dźwięki raportu (1.7.680): bez sygnału tytułu i maszynopisu, jeden sygnał na sekcję, liczniki bez cykania na każdy krok,
## odstęp co najmniej CUE_GAP; przy zderzeniu zostaje ważniejszy sygnał.
func _cue_checks(rs: Node) -> void:
	var cues: Array = rs._cues
	var snds: Array = cues.map(func(c: Dictionary) -> String: return String(c["snd"]))
	print("[RESULT-TEST] sygnały raportu: %s" % str(cues.map(func(c: Dictionary) -> String: return "%.2f %s" % [float(c["t"]), String(c["snd"])])))
	check("dźwięki raportu: szum odbioru radia na początku (wpis nad tytułem)", snds.size() > 0 and snds[0] == "radio")
	check("dźwięki raportu: bez maszynopisu i bez stempla tytułu", not snds.has("type") and cues.all(func(c: Dictionary) -> bool: return float(c["t"]) > ResultScreen.T_TITLE + 0.01))
	check("dźwięki raportu: najwyżej 6 sygnałów, po jednym na sekcję (%d)" % cues.size(), cues.size() <= 6 and snds.count("stamp") <= 3 and snds.count("levelup") <= 1 and snds.count("tick") <= 2)
	var gap_ok := true
	for i in range(1, cues.size()):
		gap_ok = gap_ok and float(cues[i]["t"]) - float(cues[i - 1]["t"]) >= ResultScreen.CUE_GAP - 0.001
	check("dźwięki raportu: odstęp ≥ %.1f s" % ResultScreen.CUE_GAP, gap_ok)
	var thin: Array = ResultScreen.thin_cues([{"t": 4.4, "snd": "tick"}, {"t": 4.7, "snd": "stamp"}, {"t": 5.0, "snd": "stamp"}, {"t": 5.6, "snd": "stamp"}, {"t": 5.8, "snd": "record"}])
	check("thin_cues: pieczątka wypiera licznik, rekord wypiera pieczątkę, równe — zostaje wcześniejszy (%s)" % str(thin),
		thin.size() == 2 and String(thin[0]["snd"]) == "stamp" and is_equal_approx(float(thin[0]["t"]), 4.7) and String(thin[1]["snd"]) == "record")

# ---------------------------------------------------------------- 4. spóźnione XP

func _late_xp_checks() -> void:
	var rs := _report()
	if rs == null:
		return
	var keep: int = Profile.result_ms
	Profile.result_ms = 0
	rs.open(main.mission)
	check("bez XP od serwera: etap XP niegotowy", not bool(rs.model["xp"]["ready"]))
	while rs.t < ResultScreen.T_XP:
		rs.advance(0.05)
	rs.advance(1.0)
	check("etap XP czeka (t = %.2f)" % rs.t, rs.t < ResultScreen.T_XP + 0.06)
	Profile.result_ms = Time.get_ticks_msec()
	rs._ctx_t = 0.0
	rs.refresh(0.05)
	rs.advance(0.3)
	check("XP doszło: etap rusza (t = %.2f), licznik liczy" % rs.t, bool(rs.model["xp"]["ready"]) and rs.t > ResultScreen.T_XP + 0.2)
	Profile.result_ms = 0
	rs.open(main.mission)
	while rs.t < ResultScreen.T_XP:
		rs.advance(0.05)
	for i in 25:
		rs.advance(0.1)
	check("XP nie doszło: po DATA_WAIT sekwencja idzie dalej (t = %.2f), licznik „…”" % rs.t, rs.t > ResultScreen.T_XP + 0.5 and rs._xp_val.text == "…")
	Profile.result_ms = keep

# ---------------------------------------------------------------- 6. mieszczenie

func _fit_checks() -> void:
	var rs := _report()
	if rs == null:
		return
	var m: Node = main.mission
	var keep_stats: Dictionary = m.player_stats.duplicate(true)
	var four := {}
	for i in 4:
		four[i + 1 if i == 0 else 100 + i] = {"name": "P%d" % (i + 1), "call": ["Hieronim", "Wilk-Kowalczyk", "Kos", "Sowa"][i], "kills": 40 - i,
			"downs": i, "revived": 0, "revives": i, "escapes": i, "lures": 1, "noise": 10.0 * i}
	var keep_loc := TranslationServer.get_locale()
	var keep_ui: int = Settings.ui_idx
	var keep_info: Dictionary = (m.result_info as Dictionary).duplicate(true)
	m.result_info["jobs"] = {"machined": ["lr7_coil"], "learned": ["lr7_lens", "lr7_cell"], "lathe": ["lr7_lens"], "queued": ["lr7_cell"]}   # E5: z sekcją WARSZTAT
	var hud: Node = rs.get_parent()
	for ui in Settings.UI_MULT.size():
		Settings.ui_idx = ui                       # skala UI: SMALL / NORMAL / LARGE (logiczny ekran ma zawsze 640×360)
		hud._apply_scale()
		for loc in ["en", "pl"]:
			TranslationServer.set_locale(loc)
			for squad in [keep_stats, four]:
				m.player_stats = squad
				for det in [false, true]:
					ResultScreen.details_pref = det
					rs.open(m)
					rs.skip()
					await get_tree().process_frame
					rs._animate()
					_fit_one(rs, "%s skala UI %d, %d graczy, %s" % [loc, ui, (squad as Dictionary).size(), "Szczegóły" if det else "skrót"])
				ResultScreen.details_pref = false
	TranslationServer.set_locale(keep_loc)
	Settings.ui_idx = keep_ui
	hud._apply_scale()
	m.result_info = keep_info
	m.player_stats = keep_stats
	rs.open(m)

func _fit_one(rs: Node, what: String) -> void:
	var panel: Control = rs._panel
	var vp := Rect2(Vector2.ZERO, rs.get_viewport_rect().size)
	var pr := panel.get_global_rect()
	var on_screen := vp.grow(1.0).encloses(pr)
	var bad: Array = []
	for n in panel.find_children("*", "Label", true, false):
		var l := n as Label
		if not l.is_visible_in_tree() or l.text == "" or l.clip_text or l.autowrap_mode != TextServer.AUTOWRAP_OFF:
			continue
		var need := l.get_theme_font("font").get_string_size(l.text, HORIZONTAL_ALIGNMENT_LEFT, -1, l.get_theme_font_size("font_size")).x
		if need > l.size.x + 1.5:
			bad.append("„%s” %.0f > %.0f" % [l.text.left(30), need, l.size.x])
	bad.append_array(rs.scene_overlaps())                 # skrót jako scena: kolumny nie wchodzą na nieśmiertelniki
	for n in panel.find_children("*", "Control", true, false):
		var c := n as Control
		if c.is_visible_in_tree() and c.get_global_rect().end.x > pr.end.x + 1.5:
			bad.append("%s poza panelem" % c.get_class())
			break
	check("mieszczenie %s: panel na ekranie (%s w %s), %d wystających" % [what, pr, vp.size, bad.size()] + ("" if bad.is_empty() else " — " + ", ".join(bad.slice(0, 3))),
		on_screen and bad.is_empty())

## Sekcja WARSZTAT (UPGRADES_CLARITY_PLAN.md E5): zlecenia z ekstrakcji, cel gracza, limit skrótu przy tłoku, warianty bez sekcji.
func _workshop_checks() -> void:
	var jobs := {"machined": ["lr7_coil"], "learned": ["lr7_lens", "lr7_cell", "lr7_diffuser"], "lathe": ["lr7_lens"], "queued": ["lr7_cell"]}
	var info: Dictionary = (_ctx()["scrap_info"] as Dictionary).duplicate(true)
	info["jobs"] = jobs
	var md: Dictionary = ResultScreen.build_model(_ctx({"scrap_info": info, "target": {"id": "lr7_lens", "done": ""}}))
	var wk: Dictionary = md["workshop"]
	var rows: Array = wk["rows"]
	var by := {}
	for r in rows:
		by[String(r["id"])] = int(r["stage"])
	check("WARSZTAT: 4 wiersze zleceń — gotowa, na tokarce, w kolejce, schemat (%s)" % str(by), rows.size() == 4
		and by.get("lr7_coil", -1) in [Upgrades.Stage.OWNED, Upgrades.Stage.FITTED] and by.get("lr7_lens", -1) == Upgrades.Stage.MACHINING
		and by.get("lr7_cell", -1) == Upgrades.Stage.QUEUED and by.get("lr7_diffuser", -1) == Upgrades.Stage.SCHEMATIC)
	var r0: Dictionary = rows[0]
	check("WARSZTAT: cel pierwszy (%s), skrót „%s”, Szczegóły „%s”" % [r0["id"], r0["text"], r0["full"]], String(r0["id"]) == "lr7_lens" and bool(r0["tgt"])
		and String(r0["text"]).contains(Upgrades.stage_word(Upgrades.Stage.MACHINING)) and String(r0["full"]).contains(Upgrades.stage_line("lr7_lens", Upgrades.Stage.MACHINING)))
	check("WARSZTAT: solo — 2 wiersze w skrócie, pełna lista odblokowań, wiersze po znaleziskach (t %.2f ≥ %.2f), koniec sekwencji po nich",
		int(wk["short_n"]) == 2 and int(wk["unlocks_short"]) == ResultScreen.UNLOCKS_SHORT
		and float(r0["t"]) >= float(((md["finds"] as Array).back() as Dictionary)["t"]) and float(md["end_t"]) >= float((rows[1] as Dictionary)["t"]))
	var md2: Dictionary = ResultScreen.build_model(_ctx({"scrap_info": info, "target": {"id": "", "done": "lr7_coil"}}))
	var t0: Dictionary = md2["workshop"]["rows"][0]
	check("WARSZTAT: cel gotowy „%s”" % t0["text"], String(t0["id"]) == "lr7_coil" and String(t0["text"]) == tr("Target ready: %s") % Upgrades.short_name("lr7_coil"))
	var other := ""
	for id in Parts.all_ids():
		if not String(id).begins_with("lr7") and not Scrap.has_part(String(id)):
			other = String(id)
			break
	var md3: Dictionary = ResultScreen.build_model(_ctx({"scrap_info": info, "target": {"id": other, "done": ""}}))
	var w3: Dictionary = md3["workshop"]
	var last: Dictionary = (w3["rows"] as Array).back()
	check("WARSZTAT: cel bez zmian w misji (%s) tylko w Szczegółach: „%s”" % [other, last["full"]], other != "" and String(last["id"]) == other
		and String(last["text"]) == "" and String(last["full"]) == Upgrades.briefing_line(other) and int(w3["short_n"]) == 2 and (w3["rows"] as Array).size() == 5)
	var four: Array = []
	for i in 4:
		four.append({"id": i + 1, "call": "P%d" % (i + 1), "slot": i, "kills": 1, "downs": 0, "revives": 0, "me": i == 0, "host": i == 0, "ready": false, "gone": false})
	var w4: Dictionary = ResultScreen.build_model(_ctx({"scrap_info": info, "players": four}))["workshop"]
	check("WARSZTAT: 4 graczy — 1 wiersz i 1 odblokowanie awansu w skrócie", int(w4["short_n"]) == 1 and int(w4["unlocks_short"]) == 1)
	var none: Dictionary = ResultScreen.build_model(_ctx())["workshop"]
	var fail_ctx := _ctx({"scrap_info": info, "success": false})
	var night := _ctx({"scrap_info": info})
	night["night"] = {"active": true, "stage": 2, "missions": 5, "cleared": 2, "time": 600.0, "downs": 0, "record": false, "complete": false, "best_c": 0, "best_t": 0.0}
	check("WARSZTAT: bez zleceń, porażka i Nocny Dyżur — bez sekcji", (none["rows"] as Array).is_empty()
		and (ResultScreen.build_model(fail_ctx)["workshop"]["rows"] as Array).is_empty() and (ResultScreen.build_model(night)["workshop"]["rows"] as Array).is_empty())

# ---------------------------------------------------------------- 8. skrót i Szczegóły

## Słowa w widocznych napisach panelu (Label i przyciski) — liczba, którą widzi gracz.
func _words(rs: Node) -> int:
	var re := RegEx.new()
	re.compile("[\\p{L}\\p{N}]+")
	var n := 0
	for c in (rs._panel as Control).find_children("*", "Control", true, false):
		if not (c as Control).is_visible_in_tree():
			continue
		var txt := ""
		if c is Label:
			txt = (c as Label).text
		elif c is Button:
			txt = (c as Button).text
		n += re.search_all(txt).size()
	return n

func _texts(rs: Node) -> Array:
	var out: Array = []
	for c in (rs._panel as Control).find_children("*", "Control", true, false):
		if (c as Control).is_visible_in_tree() and (c is Label or c is Button):
			var s: String = (c as Label).text if c is Label else (c as Button).text
			if s != "":
				out.append(s)
	return out

func night_ctx_for_lurk() -> Dictionary:
	var c := _ctx({"stalker_woke": true, "scrap_enabled": false})
	c["night"] = {"active": true, "stage": 2, "missions": 5, "cleared": 2, "time": 600.0, "downs": 0, "record": false, "complete": false, "best_c": 0, "best_t": 0.0}
	return c

func _layer_checks() -> void:
	var rs := _report()
	if rs == null:
		return
	var m: Node = main.mission
	var keep_stats: Dictionary = m.player_stats.duplicate(true)
	var keep_loc := TranslationServer.get_locale()
	m.player_stats = {NoiseMgr.local_id(): {"name": "P1", "call": "macvv", "kills": 40, "downs": 0, "revived": 0, "revives": 0, "escapes": 0, "lures": 1, "noise": 64.0},
		2: {"name": "P2", "call": "Wilk", "kills": 22, "downs": 0, "revived": 0, "revives": 0, "escapes": 0, "lures": 0, "noise": 12.0},
		3: {"name": "P3", "call": "Kos", "kills": 9, "downs": 0, "revived": 0, "revives": 0, "escapes": 3, "lures": 0, "noise": 40.0},
		4: {"name": "P4", "call": "Sowa", "kills": 14, "downs": 0, "revived": 0, "revives": 2, "escapes": 0, "lures": 0, "noise": 30.0}}
	ResultScreen.details_pref = false
	var keep_info: Dictionary = (m.result_info as Dictionary).duplicate(true)
	m.result_info["jobs"] = {"machined": ["lr7_coil"], "learned": ["lr7_lens", "lr7_cell"], "lathe": ["lr7_lens"], "queued": ["lr7_cell"]}   # E5: WARSZTAT w skrócie
	for loc in ["en", "pl"]:
		TranslationServer.set_locale(loc)
		rs.open(m)
		rs.skip()
		await get_tree().process_frame
		rs._animate()
		var w: int = _words(rs)
		var aws := 0
		for p in Array(rs.model["squad"]):
			aws += (p["awards"] as Array).size()
		if w > WORDS_MAX:
			print("[RESULT-TEST] napisy skrótu: %s" % " | ".join(_texts(rs)))
		check("skrót %s: %d słów ≤ %d (4 graczy, %d wyróżnień, %d znalezisk)" % [loc, w, WORDS_MAX, aws, (rs.model["finds"] as Array).size()],
			w <= WORDS_MAX and aws >= 3)
		var wk0: Dictionary = rs.model["workshop"]
		var stx: Array = _texts(rs)
		check("skrót %s: WARSZTAT — %d wiersz przy 4 graczach („%s”), reszta w Szczegółach" % [loc, int(wk0["short_n"]), wk0["rows"][0]["text"]], int(wk0["short_n"]) == 1
			and stx.any(func(s: String) -> bool: return s.contains(String(wk0["rows"][0]["text"]))) and not stx.any(func(s: String) -> bool: return s.contains(String(wk0["rows"][1]["text"]))))
		rs._age = 1.0
		rs.press("details")
		await get_tree().process_frame
		rs._animate()
		var wd: int = _words(rs)
		check("Szczegóły %s: więcej treści niż skrót (%d > %d słów)" % [loc, wd, w], wd > w)
		var wrow: Dictionary = rs.model["workshop"]["rows"][0]
		var dtx: Array = _texts(rs)
		check("Szczegóły %s: sekcja WARSZTAT z %d wierszami („%s”)" % [loc, (rs.model["workshop"]["rows"] as Array).size(), wrow["full"]], dtx.has(tr("WORKSHOP"))
			and (rs.model["workshop"]["rows"] as Array).all(func(r: Dictionary) -> bool: return dtx.has(String(r["full"]))))
		ResultScreen.details_pref = false
	TranslationServer.set_locale(keep_loc)
	m.result_info = keep_info
	rs.open(m)
	rs._age = 1.0
	check("[Szczegóły] w trakcie sekwencji pomija ją, warstwa zostaje skrótem", rs.press("details") == "skipped" and rs.is_done() and not rs.details_shown())
	await get_tree().process_frame
	rs._animate()
	var top0: float = (rs._panel as Control).position.y
	check("[Szczegóły] po sekwencji przełącza na Szczegóły (rozbicie widać, drużyny nie)", rs.press("details") == "details" and rs.details_shown()
		and rs._det_box.visible and not rs._sum_box.visible)
	await get_tree().process_frame
	rs._animate()
	check("[Szczegóły] górna krawędź panelu na miejscu (%.0f → %.0f)" % [top0, (rs._panel as Control).position.y], is_equal_approx((rs._panel as Control).position.y, top0))
	check("[Szczegóły] drugi raz wraca do skrótu", rs.press("details") == "details" and not rs.details_shown() and rs._sum_box.visible)
	ResultScreen.details_pref = true
	rs.open(m)
	check("wybór Szczegółów trwa w sesji: nowy raport w trakcie sekwencji pokazuje skrót", not rs.details_shown())
	rs.skip()
	check("… a po sekwencji Szczegóły", rs.details_shown())
	ResultScreen.details_pref = false
	# 9. scena: kamera, sylwetka Stalkera, widoczność raportu
	var pl: Node = main.get_node("Players").get_node_or_null(str(NoiseMgr.local_id()))
	await get_tree().create_timer(0.3).timeout
	var cz := Settings.cam_zoom()
	check("scena: kamera pod raportem w planie drużyny — zbliżenie, które powoli odjeżdża (postęp %.2f, zoom %.2f w %.2f..%.2f)" % [float(pl.result_cam_k()),
		float(pl._camera.zoom.x), cz * pl.RESULT_CAM_ZOOM1, cz * pl.RESULT_CAM_ZOOM0], pl != null and float(pl.result_cam_k()) > 0.0
		and float(pl._camera.zoom.x) >= cz * pl.RESULT_CAM_ZOOM1 - 0.001 and float(pl._camera.zoom.x) < cz * pl.RESULT_CAM_ZOOM0)
	check("scena: raport na ekranie (celownik i plakietki schowane)", ResultScreen.showing())
	check("scena: sylwetka Stalkera tylko po przebudzeniu, nie w Nocnym Dyżurze",
		bool(ResultScreen.build_model(_ctx({"stalker_woke": true}))["lurk"]) and not bool(ResultScreen.build_model(_ctx())["lurk"])
		and not bool(ResultScreen.build_model(night_ctx_for_lurk())["lurk"]))
	var keys: Array = []
	for e in InputMap.action_get_events("result_details") if InputMap.has_action("result_details") else []:
		if e is InputEventKey:
			keys.append(maxi(int((e as InputEventKey).physical_keycode), int((e as InputEventKey).keycode)))
		elif e is InputEventJoypadButton:
			keys.append(-1 - int((e as InputEventJoypadButton).button_index))
	check("akcja result_details: V, Tab i pad X (%s)" % str(keys), keys.has(KEY_V) and keys.has(KEY_TAB) and keys.has(-1 - JOY_BUTTON_X))
	m.player_stats = keep_stats
	rs.open(m)

# ---------------------------------------------------------------- 7. wejście

func _input_checks() -> void:
	var rs := _report()
	if rs == null:
		return
	var level: Node = main.level
	var nxt: String = main._next_campaign_map()
	rs.open(main.mission)
	check("w pierwszych 0,6 s akcja zablokowana", rs.press("next") == "locked" and level.map_id == "z1_m1")
	rs._age = 1.0
	check("pierwsze naciśnięcie pomija sekwencję", rs.press("next") == "skipped" and rs.is_done())
	check("drugie (host): od razu następna misja", rs.press("next") == "act")
	await get_tree().create_timer(0.6).timeout
	check("następna misja %s załadowana, raport zamknięty" % nxt, level.map_id == nxt and main.mission.phase == Mission.Phase.OBJECTIVE and not rs.visible)
	await get_tree().process_frame
	await get_tree().process_frame
	var pl: Node = main.get_node("Players").get_node_or_null(str(NoiseMgr.local_id()))
	check("scena: po zmianie mapy kamera wraca do ustawień gracza (postęp %s, zoom %.2f)" % [str(pl.result_cam_k()) if pl else "?", float(pl._camera.zoom.x) if pl else 0.0],
		pl != null and float(pl.result_cam_k()) < 0.0 and is_equal_approx(float(pl._camera.zoom.x), Settings.cam_zoom()) and not ResultScreen.showing())
