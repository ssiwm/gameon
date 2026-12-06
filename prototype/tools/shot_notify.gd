extends Node
## Zrzuty komunikatów z grafiką (NOTIFY_ICONS_PLAN.md §6–7): na misji wysyła po kolei przykłady każdego rodzaju (toasty po trzy, alerty,
## karta tytułowa, porada) z grafiką i robi zrzut ekranu po każdej porcji — stykówka do akceptacji wyglądu w EN i PL.
## Okno, override.cfg z QA:
##
##   godot --path prototype --resolution 1920x1080 -- --host --nobot --mission=z1_m1 --lang=pl --notifyshots=C:/tmp/notify
##
## Pliki: `toasts_NN.png`, `alert_NN.png`, `title_NN.png`, `tip.png`; linia `[NOTIFY] plik` po każdym.

const Messages := preload("res://scripts/messages.gd")
const Actions := preload("res://scripts/actions.gd")
const Hints := preload("res://scripts/hints.gd")
const Upgrades := preload("res://scripts/upgrades.gd")
const S := Messages.Style

var dir := ""

func _ready() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--notifyshots="):
			dir = a.substr("--notifyshots=".length())
	DirAccess.make_dir_recursive_absolute(dir)
	_run()

func _wait(s: float) -> void:
	await get_tree().create_timer(s, true, false, false).timeout

func _shot(name: String) -> void:
	await _wait(0.7)                               # wejście kafelka (0,18 s) i wczytanie ikon w tle
	for i in 3:
		await get_tree().process_frame
	var img := get_viewport().get_texture().get_image()
	var path := dir.path_join(name + ".png")
	img.save_png(path)
	print("[NOTIFY] ", path)

func _toast(id: String, text: String, o: Dictionary) -> void:
	o["ttl"] = 60.0
	o["prio"] = 95
	Msg.post("hud.xp" if id == "xp" else "shot." + id, Msg.Ch.TOAST, text, o)   # +XP rysuje osobna karta tylko pod id gry

func _toasts() -> Array:
	var part := "kf_seismic"
	return [
		["find", tr("Found: %s") % tr("Seismic head"), {"sub": Upgrades.stage_line(part, Upgrades.Stage.FOUND), "style": S.SUCCESS, "icon": "part:" + part}],
		["banked", tr("%s unlocked for the squad") % tr("RPK drum"), {"sub": Upgrades.stage_line("m83_drum75", Upgrades.Stage.OWNED), "style": S.SUCCESS, "icon": "part:m83_drum75", "badge": "check"}],
		["learned", tr("Schematic ready: %s") % tr("Suppressor"), {"sub": Upgrades.stage_line("p64_supp", Upgrades.Stage.SCHEMATIC), "style": S.SUCCESS, "icon": "part:p64_supp"}],
		["sample", tr("Sample taken (+%d)") % 1, {"style": S.SUCCESS, "icon": "hud:specimen"}],
		["geode", tr("Geode taken (+%d)") % 1, {"sub": tr("Crack it open at the LAB bench in the safe room"), "style": S.SUCCESS, "icon": "hud:geode"}],
		["geode_open", tr("Geode cracked open"), {"style": S.SUCCESS, "icon": "hud:geode", "badge": "crack"}],
		["press", tr("Reloading press: %s ready") % "9×18", {"style": S.SUCCESS, "icon": "hud:ammo"}],
		["ore", tr("Vein ore: +%d scrap") % 14, {"sub": tr("Ore from the vein goes to the mission loot"), "style": S.SUCCESS, "icon": "hud:scrap", "coin": true}],
		["battery", tr("+%d%% BATTERY") % 40, {"sub": tr("Flat 4.5 V cell — flashlight at %d%%") % 74, "style": S.SUCCESS, "icon": "hud:battery"}],
		["notch", tr("A notch on the %s") % "M-83", {"sub": tr("%d on the stock") % 7, "style": S.SUCCESS, "icon": "hud:m83"}],
		["mastery", tr("%s  ·  MASTERY %s") % ["M-83", "III"], {"style": S.SUCCESS, "icon": "hud:m83"}],
		["power", tr("POWER WEAPON: %s") % "HKM-9", {"sub": tr("%d rounds — no reloads; your own gun comes back when it runs dry") % 60, "style": S.SUCCESS, "icon": "hud:hkm9"}],
		["locked", tr("LOCKED  ·  %s") % (tr("%d scrap at the workshop") % 300), {"style": S.WARN, "icon": "hud:lr7", "dim": 0.5, "badge": "lock"}],
		["strongbox", tr("STRONGBOX OPEN  +%d scrap") % 40, {"style": S.SUCCESS, "icon": "hud:strongbox", "coin": true}],
		["corpse", tr("Nothing useful on the body"), {"style": S.INFO, "icon": "hud:tag", "dim": 0.35}],
		["planks", tr("+%d boards for barricades") % 3, {"style": S.INFO, "icon": "hud:plank"}],
		["barrier", tr("%s: not with %s") % [tr("Metal door"), tr("a machete")], {"sub": tr("Breaks with: %s") % (tr("a pickaxe") + ", " + tr("explosives")), "style": S.WARN, "icon": "hud:kilof"}],
		["tape", tr("Tape: %s") % tr("SURVEY PIT No. 7"), {"sub": tr("New in the Archive (pause menu)"), "style": S.LORE, "icon": "hud:tape"}],
		["tape_broken", tr("Tape destroyed"), {"sub": tr("The pick crushed the cassette"), "style": S.DANGER, "icon": "hud:tape", "dim": 0.5, "badge": "crack", "card": tr("Tape"), "stamp": tr("DESTROYED")}],
		["tape_set", tr("Tape set complete: %s") % "1.1", {"style": S.LORE, "icon": "hud:tape", "badge": "check"}],
		["token", tr("LAMP TOKEN No. 214"), {"sub": tr("New in the Archive (pause menu)"), "style": S.LORE, "icon": "hud:tag"}],
		["bestiary", tr("New bestiary entry: %s") % "Mimik", {"sub": tr("%s → Bestiary") % Actions.key("pause"), "style": S.LORE, "icon": "beast:mimik"}],
		["wake1", tr("Something is scratching behind the wall"), {"sub": tr("Keep digging and it will come out"), "style": S.WARN, "icon": "beast:lupacz", "dim": 0.5}],
		["wake2", tr("It's close. It will break through"), {"sub": tr("Stop digging or get ready"), "style": S.WARN, "icon": "beast:lupacz", "dim": 0.25}],
		["wake3", tr("It broke through!"), {"style": S.DANGER, "icon": "beast:lupacz"}],
		["chamber", tr("A moth nest! The swarm is waking"), {"sub": tr("Moths fly at light: kill the flashlight"), "style": S.DANGER, "icon": "beast:cma"}],
		["lured", tr("HE TAKES THE BAIT"), {"style": S.SUCCESS, "icon": "hud:lure"}],
		["lure_light", tr("HE SAW THE LIGHT — LURE BROKEN"), {"style": S.WARN, "icon": "hud:lure", "badge": "crack"}],
		["stale", tr("They know this trick — move before you lure again"), {"style": S.WARN, "icon": "hud:lure"}],
		["breath", tr("THE NOISE FADES"), {"sub": tr("A breath, not safety — for a few seconds every sound counts half"), "style": S.INFO, "icon": "glyph:ear"}],
		["silent", tr("SILENT RUN LOST"), {"sub": tr("Attention reached 60% — the quiet bonus is gone for this attempt"), "style": S.WARN, "icon": "glyph:ear", "card": tr("SILENT RUN"), "stamp": tr("LOST")}],
		["close", tr("CLOSE CALL"), {"style": S.WARN, "icon": "glyph:heart"}],
		["level", tr("LEVEL %d") % 5 + "  —  " + tr("perk slot unlocked"), {"style": S.SUCCESS, "icon": "look:" + ResultScreen.portrait_of(-1, 0)}],
		["checkpoint", tr("CHECKPOINT"), {"sub": tr("A wipe now restarts this fight, not the mission"), "style": S.SUCCESS, "icon": "glyph:flag"}],
		["net", tr("Disconnected from the host."), {"style": S.WARN, "icon": "glyph:radio_off"}],
		["xp", "", {"amount": 25, "fmt": "+%d XP", "style": S.SUCCESS, "icon": "none", "progress": 0.7}],
	]

const ResultScreen := preload("res://scripts/result_screen.gd")

func _run() -> void:
	await _wait(7.0)                               # misja wczytana, karta tytułowa startu
	await _shot("title_00")
	var all := _toasts()
	var n := 0
	for i in range(0, all.size(), 3):
		Msg.clear(Msg.Ch.TOAST)
		for k in range(i, mini(i + 3, all.size())):
			var e: Array = all[k]
			_toast(String(e[0]), String(e[1]), (e[2] as Dictionary).duplicate())
		await _shot("toasts_%02d" % n)
		n += 1
	Msg.clear(Msg.Ch.TOAST)
	var alerts := [
		[tr("Something is listening…"), {"sub": tr("Above 60% noise he wakes up"), "style": S.WARN, "icon": "beast:stalker", "dim": 0.3}],
		[tr("He hears you…"), {"sub": Actions.fmt(tr("Go quiet until noise drops below 30%, or activate the lure here ({overcharge}) and move away")), "style": S.DANGER, "icon": "beast:stalker"}],
		[tr("He's chasing the lure · %d s") % 12, {"sub": tr("Move now — new noise won't turn him until the lure runs out"), "style": S.SUCCESS, "icon": "hud:lure"}],
		[tr("SQUAD DOWN"), {"sub": tr("Back to the checkpoint — the fight restarts in %d") % 5, "style": S.DANGER, "icon": "glyph:skull"}],
		["3", {"big": true, "sub": tr("Step out of the launch zone to cancel"), "style": S.SUCCESS, "icon": "none"}],
	]
	for i in alerts.size():
		var o: Dictionary = (alerts[i][1] as Dictionary).duplicate()
		o["ttl"] = 60.0
		o["prio"] = 99
		Msg.clear(Msg.Ch.ALERT)
		Msg.post("shot.alert", Msg.Ch.ALERT, String(alerts[i][0]), o)
		await _shot("alert_%02d" % i)
	Msg.clear(Msg.Ch.ALERT)
	Msg.post("shot.title", Msg.Ch.TITLE, tr("PATROL SEVEN — RADIO"), {"sub": "…", "kicker": tr("RADIO"), "style": S.DANGER, "prio": 99, "ttl": 60.0, "icon": "glyph:radio"})
	await _shot("title_01")
	Msg.clear(Msg.Ch.TITLE)
	Msg.post("shot.tip", Msg.Ch.TIP, Actions.fmt(tr(String(Hints.TIPS[0][1]))), {"prio": 99, "ttl": 60.0})
	await _shot("tip")
	print("[NOTIFY] done")
	get_tree().quit()
