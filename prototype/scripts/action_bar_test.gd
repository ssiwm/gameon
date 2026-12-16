extends Node
## Test headless paska akcji (hud.gd `_prompt_candidates` / `_drive_prompt`):
##
##   godot --headless --path . -- --host --mission=z1_m2 --actionbartest --autoquit=90
##
## Wybrane narzędzie (apteczka, defibrylator, skaner, zestaw czyszczący) nie zasłania opisu generatora ani broni na ziemi; jego opis wraca, gdy
## przed graczem nic nie ma, i ustępuje ładowarce. Narzędzie w użyciu wygrywa z celem. Skończona i porzucona czynność znika z paska od razu,
## a komunikat ładowarki zostaje. Kto pracuje (work_state.gd): ja, kolega, cofanie; [E] trzymane bez skutku — „puść, potem przytrzymaj”. Ratowanie: zachęta → „Podnosisz…”, bot nazwany po polsku tak samo jak Mimik, który go udaje.
## Napis: rozmiar bez MSG_SCALE i najdłuższe teksty w kadrze przy UI LARGE. Napis przy podejściu do stanowiska (STATION_UX_PLAN.md S2): pasek
## pokazuje tekst `interact_hint` w stylu stanu. Wynik: linie [ACTIONBAR-TEST] i kod wyjścia.

const Interact := preload("res://scripts/interact.gd")
const Throwables := preload("res://scripts/throwables.gd")
const UiTheme := preload("res://scripts/ui_theme.gd")
const Actions := preload("res://scripts/actions.gd")
const Player := preload("res://scripts/player.gd")
const Weapons := preload("res://scripts/weapons.gd")
const NightShift := preload("res://scripts/night_shift.gd")

const TOOLS := ["medkit", "defib", "scanner", "cleankit"]

var main: Node2D
var level: Node2D
var player: CharacterBody2D
var bot: Node2D
var hud: Control
var failed := 0
var total := 0

func check(label: String, ok: bool, detail := "") -> void:
	total += 1
	if not ok:
		failed += 1
	print("[ACTIONBAR-TEST] %s  %s%s" % ["PASS" if ok else "FAIL", label, "" if ok or detail == "" else "  (%s)" % detail])

func run(m: Node2D) -> void:
	main = m
	Profile.persist = false
	Scrap.persist = false
	await get_tree().create_timer(1.0).timeout
	level = get_tree().get_first_node_in_group("level")
	player = m.get_node("Players").get_node_or_null("1")
	hud = m.get_node("UI").find_child("HUD", false, false)
	for e in get_tree().get_nodes_in_group("enemies"):
		e.set_physics_process(false)
		e.global_position = Vector2(-4000.0, -4000.0)
	if not get_tree().get_nodes_in_group("players").any(func(p: Node) -> bool: return p.is_bot):
		main._spawn_bot()
		await _frames(5)
	for p in get_tree().get_nodes_in_group("players"):
		if p.is_bot:
			bot = p
	check("jest gracz, bot i HUD", player != null and bot != null and hud != null)
	if player == null or bot == null or hud == null:
		_finish()
		return
	bot.set_physics_process(false)
	Settings.reliability_idx = 1                     # zestaw czyszczący ma opis tylko przy włączonym zużyciu broni
	await _tools_yield()
	await _tool_in_use()
	await _no_ghosts()
	await _work_states()
	await _revive()
	await _station_cue()
	_texts()
	await _size()
	_finish()

func _finish() -> void:
	Input.action_release("interact")
	Input.action_release("throw")
	print("[ACTIONBAR-TEST] ==== %s (%d/%d) ====" % ["PASS" if failed == 0 else "FAIL", total - failed, total])
	Audio.quit_game(1 if failed > 0 else 0)

func _frames(n: int) -> void:
	for _i in n:
		await get_tree().physics_frame
		await get_tree().process_frame

## Tekst, który widać w pasku.
func _bar() -> String:
	return String(Msg.current(Msg.Ch.ACTION).get("text", ""))

func _stand(at: Vector2) -> void:
	player.velocity = Vector2.ZERO
	player.global_position = at
	await _frames(3)

func _generator() -> Node2D:
	for g in get_tree().get_nodes_in_group("generators"):
		if not bool(g.running):
			return g
	return null

## Narzędzie wybrane i gotowe do użycia: ranny gracz (apteczka), leżący bot kawałek dalej (defibrylator), brudna broń (zestaw).
func _select(kind: String) -> void:
	Arsenal.stock[kind] = 1
	Arsenal._push_stock()
	Arsenal.throw_sel = Throwables.ORDER.find(kind)
	player.hp = 1 if kind == "medkit" else player.max_hp()
	bot.global_position = player.global_position + Vector2(64.0, 0.0)
	if kind == "defib" and not bot.dead:
		bot._go_down()
	elif kind != "defib" and bot.dead:
		bot.full_reset(true, true)
	if bot.dead:
		bot.bleed_left = bot.bleed_time()
	Profile.cond[String(player.weapons.cur().key)] = 50.0 if kind == "cleankit" else 100.0
	await _frames(3)

# ---------------------------------------------------------------- kolejność

func _tools_yield() -> void:
	var gen := _generator()
	check("mapa ma niewłączony generator", gen != null)
	if gen == null:
		return
	# broń na ziemi, z dala od generatora i innych obiektów
	var free_at := _free_spot()
	level.spawn_item("weapon", Weapons.SPREAD12, free_at + Vector2(0.0, -4.0), 0)
	await _frames(20)
	var gun: Node2D
	for p in get_tree().get_nodes_in_group("pickups"):
		if p.kind == "weapon" and absf(p.global_position.x - free_at.x) < 24.0:
			gun = p
	check("broń leży na ziemi", gun != null)
	for kind in TOOLS:
		await _stand(gen.global_position + Vector2(-8.0, -1.0))
		await _select(kind)
		var own: String = player.gear_text
		check("%s: opis narzędzia istnieje" % kind, own != "")
		check("%s: przy generatorze pasek opisuje generator" % kind, _bar() == String(gen.interact_hint(player)["text"]), _bar())
		if gun != null:
			await _stand(gun.global_position + Vector2(-4.0, 0.0))
			await _select(kind)
			check("%s: przy broni na ziemi pasek opisuje broń" % kind, Interact.target(player) == gun and _bar() == String(gun.interact_hint(player)["text"]), _bar())
	if gun != null:
		gun.queue_free()
		await _frames(2)
		await _stand(free_at)
		for kind in TOOLS:
			await _select(kind)
			check("%s: z dala od celów wraca opis narzędzia" % kind, player.gear_text != "" and _bar() == player.gear_text, _bar())
		await _select("medkit")
		Msg.hold("charger.local", Msg.Ch.ACTION, "LADOWARKA", {"prio": 40})
		check("ładowarka wygrywa z opisem narzędzia", player.gear_text != "" and _bar() == "LADOWARKA", _bar())
		Msg.withdraw("charger.local")

## Miejsce na podłodze bez celu [E], drzwi, wykopu i drezyny w pobliżu.
func _free_spot() -> Vector2:
	var start: Vector2 = level.spawn_for(1)
	for dx in [0.0, 60.0, 120.0, 180.0, -60.0]:
		var at := start + Vector2(dx, 0.0)
		var near := get_tree().get_nodes_in_group(Interact.GROUP).any(func(n: Node) -> bool: return (n as Node2D).global_position.distance_to(at) < 70.0)
		if not near:
			return at
	return start

func _tool_in_use() -> void:
	var gen := _generator()
	await _stand(gen.global_position + Vector2(-8.0, -1.0))
	await _select("medkit")
	Input.action_press("throw")
	await _frames(12)
	check("apteczka w użyciu wygrywa z generatorem i ma postęp", player.gear_progress > 0.0 and _bar() == player.gear_text
			and float(Msg.current(Msg.Ch.ACTION)["progress"]) > 0.0, _bar())
	Input.action_release("throw")
	await _frames(3)

# ---------------------------------------------------------------- znikanie

func _no_ghosts() -> void:
	Arsenal.throw_sel = 0
	var gen := _generator()
	var work := tr("Starting the generator…")
	await _stand(gen.global_position + Vector2(-8.0, -1.0))
	Input.action_press("interact")
	await _frames(20)
	check("trzymanie: pasek pokazuje czynność", _bar() == work, _bar())
	Msg.hold("charger.local", Msg.Ch.ACTION, "LADOWARKA", {"prio": 40})
	player.global_position = _free_spot()
	var t0 := Time.get_ticks_msec()
	await _frames(2)
	var left := Time.get_ticks_msec() - t0
	check("odejście: opis znika w %d ms (dzierżawa %d ms), ładowarka zostaje" % [left, int(Msg.LEASE_S * 1000.0)], _bar() == "LADOWARKA" and left < int(Msg.LEASE_S * 1000.0), _bar())
	Msg.withdraw("charger.local")
	Input.action_release("interact")
	await _frames(2)
	await _stand(gen.global_position + Vector2(-8.0, -1.0))
	Input.action_press("interact")
	var until := Time.get_ticks_msec() + 12000
	while not bool(gen.running) and Time.get_ticks_msec() < until:
		await get_tree().physics_frame
	await _frames(2)
	check("ukończenie: „%s” znika od razu" % work, bool(gen.running) and not _bar().begins_with(work.trim_suffix("…")), _bar())
	Input.action_release("interact")
	await _frames(2)

# ---------------------------------------------------------------- kto pracuje

func _work_states() -> void:
	var gen := _generator()
	check("jest drugi niewłączony generator", gen != null)
	if gen == null:
		return
	var key := "[%s]" % Actions.key("interact")
	var idle := ""
	await _stand(gen.global_position + Vector2(-8.0, -1.0))
	idle = _bar()
	Input.action_press("interact")
	await _frames(50)
	check("ja: czynność z zielonym paskiem", _bar() == tr("Starting the generator…") and hud._prompt_bar.visible and hud._prompt_bar.fill == UiTheme.OK, _bar())
	Input.action_release("interact")
	await _frames(3)
	var shade: Color = hud._prompt.get_theme_color("default_color")
	check("puszczenie: zachęta do wznowienia, pasek szary, napis dalej w kolorze kości", _bar() == Actions.fmt(tr("Hold [{interact}] to resume")) and _bar().contains(key)
			and hud._prompt_bar.visible and hud._prompt_bar.fill == UiTheme.MUTED and shade == UiTheme.TEXT, _bar())
	var until := Time.get_ticks_msec() + 4000
	while gen.progress > 0.0 and Time.get_ticks_msec() < until:
		await _frames(1)
	await _frames(2)
	check("postęp cofnięty do zera: zwykła zachęta bez paska", _bar() == idle and not hud._prompt_bar.visible, _bar())
	# kolega: postęp rośnie jak z paczek serwera, a ja nie trzymam [E]
	gen.set_physics_process(false)
	for i in 5:
		gen.progress += 0.03
		for k in 6:
			gen.work.tick(1.0 / 60.0, gen.progress, false)
			await _frames(1)
	check("kolega: bursztynowy pasek i zachęta do pomocy", _bar() == Actions.fmt(tr("A teammate is working  ·  hold [{interact}] to help")) and _bar().contains(key)
			and hud._prompt_bar.visible and hud._prompt_bar.fill == UiTheme.ACCENT, _bar())
	check("pasek ma stałą długość, choć napis jest dłuższy", is_equal_approx(hud._prompt_bar.size.x, 220.0) and hud._prompt.size.x > 220.0, "pasek %.0f, napis %.0f" % [hud._prompt_bar.size.x, hud._prompt.size.x])
	gen.set_physics_process(true)
	# [E] wciśnięte, zanim gracz podszedł: nic nie rusza, pasek mówi dlaczego
	await _stand(_free_spot())
	Input.action_press("interact")
	await _frames(20)
	await _stand(gen.global_position + Vector2(-8.0, -1.0))
	await _frames(3)
	var again := Actions.fmt(tr("Release [{interact}], then hold again"))
	check("[E] trzymane bez skutku: „%s”" % again, _bar() == again and again.contains(key) and gen._workers.is_empty(), _bar())
	Input.action_release("interact")
	await _frames(3)
	check("po puszczeniu prośba znika", _bar() != again and _bar() != "", _bar())
	Input.action_press("interact")
	await _frames(6)
	check("ponowne przytrzymanie rusza pracę", _bar() == tr("Starting the generator…") and not gen._workers.is_empty(), _bar())
	Input.action_release("interact")
	until = Time.get_ticks_msec() + 4000
	while gen.progress > 0.0 and Time.get_ticks_msec() < until:
		await _frames(1)
	var locale := TranslationServer.get_locale()
	TranslationServer.set_locale("pl")
	for k in ["A teammate is working  ·  hold [{interact}] to help", "A teammate is working…", "Hold [{interact}] to resume", "Release [{interact}], then hold again"]:
		check("pl: wiersz „%s”" % k, tr(k) != k)
	TranslationServer.set_locale(locale)
	await _frames(2)

# ---------------------------------------------------------------- ratowanie

func _revive() -> void:
	var locale := TranslationServer.get_locale()
	await _stand(_free_spot())
	for lang in ["en", "pl"]:
		TranslationServer.set_locale(lang)
		if bot.dead:
			bot.full_reset(true, true)
		bot.global_position = player.global_position + Vector2(10.0, 0.0)
		bot._go_down()
		await _frames(3)
		var who := "the bot" if lang == "en" else "bota"
		var idle := _bar()
		Input.action_press("interact")
		await _frames(15)
		var busy := _bar()
		Input.action_release("interact")
		await _frames(3)
		check("%s: zachęta z nazwą bota" % lang, idle.contains(who) and idle.contains("[%s]" % Actions.key("interact")), idle)
		check("%s: w trakcie „%s”, bez klawisza" % [lang, tr("Reviving %s…") % who], busy.begins_with(tr("Reviving %s…") % who) and not busy.contains("["), busy)
		check("%s: po puszczeniu wraca zachęta" % lang, _bar().contains("[%s]" % Actions.key("interact")), _bar())
		check("%s: wspólna nazwa bota i Mimika" % lang, Player.name_in_text(true, "BOT") == who and Player.name_in_text(false, "SZCZUR") == "SZCZUR")
	for k in ["Reviving %s…", "Healing yourself…", "Hold [%s]  Use the medkit on yourself  (%d s)"]:
		check("pl: wiersz „%s”" % k, tr(k) != k)
	TranslationServer.set_locale(locale)
	bot.full_reset(true, true)
	await _frames(2)

# ---------------------------------------------------------------- nazwy klawiszy, cel misji

## Ramka klawisza dla najdłuższych nazw z `Actions.key`; podpis celu w Nocnym Dyżurze przetłumaczony w środku złożonego wiersza.
# ---------------------------------------------------------------- napis przy podejściu (S2)

## Stanowiska stoją w kryjówce, więc test stawia prasę przy graczu na tej mapie: z dostawą do odebrania pasek pokazuje ten sam tekst co
## `interact_hint` w stylu SUCCESS (kolor OK), bez stanu — opis prasy w stylu ACTION; cel ulepszeń zdjęty, żeby nie dopisał wiersza „CEL”.
func _station_cue() -> void:
	var spot := _free_spot()
	var press: Node2D = (load("res://scripts/press_bench.gd") as GDScript).new()
	press.name = "S2Press"
	level.add_child(press)
	press.global_position = spot
	var keep := [Scrap.deliveries.duplicate(), Arsenal.stock.duplicate(), Profile.target]
	Profile.target = ""
	Scrap.deliveries = {"ammo_slug": 30}
	Arsenal.stock.erase("ammo_slug")
	await _stand(spot + Vector2(-4.0, 0.0))
	await _frames(3)
	var h: Dictionary = press.interact_hint(player)
	var m: Dictionary = Msg.current(Msg.Ch.ACTION)
	check("stanowisko: pasek = napis przy podejściu, do odebrania w stylu SUCCESS", Interact.target(player) == press and String(h.get("cue", "")) == "collect"
		and _bar() == String(h["text"]) and int(m.get("style", -1)) == Msg.Style.SUCCESS and hud._prompt_color(m.get("color", UiTheme.TEXT)) == UiTheme.OK, _bar())
	Scrap.deliveries = {}
	await _frames(3)
	h = press.interact_hint(player)
	m = Msg.current(Msg.Ch.ACTION)
	check("stanowisko bez stanu: pasek wraca do opisu prasy w stylu ACTION", String(h.get("cue", "")) == "idle" and _bar() == String(h["text"])
		and int(m.get("style", -1)) == Msg.Style.ACTION, _bar())
	Scrap.deliveries = keep[0]
	Arsenal.stock = keep[1]
	Profile.target = keep[2]
	press.queue_free()
	await _frames(2)

func _texts() -> void:
	var names := ["−", "+", "D-PAD ↑", "CIRCLE", "L-CTRL"]
	for code in [KEY_BACKSPACE, KEY_BRACKETLEFT, KEY_BRACKETRIGHT, KEY_APOSTROPHE, KEY_SCROLLLOCK, KEY_KP_SUBTRACT, KEY_KP_MULTIPLY, KEY_ASCIITILDE]:
		names.append(OS.get_keycode_string(code).to_upper())
	var bare := names.filter(func(n: String) -> bool: return not UiTheme.keycaps("Hold [%s]  Open" % n).contains("] %s [/color]" % n))
	check("każda nazwa klawisza ma ramkę (najdłuższa %d znaków)" % names.map(func(n: String) -> int: return n.length()).max(), bare.is_empty(), str(bare))
	var locale := TranslationServer.get_locale()
	var m: Node = main.mission
	var keep := [m.phase, NightShift.active]
	TranslationServer.set_locale("pl")
	m.phase = m.Phase.EXTRACT
	NightShift.active = false
	var plain: String = tr(m.objective_caption())
	NightShift.active = true
	var shift: String = m.objective_caption()
	m.phase = keep[0]
	NightShift.active = keep[1]
	TranslationServer.set_locale(locale)
	check("pl: ewakuacja w karcie celu, także w Nocnym Dyżurze", plain == "EWAKUACJA" and shift.ends_with("EWAKUACJA") and not shift.contains("EXTRACT"), "%s / %s" % [plain, shift])

# ---------------------------------------------------------------- rozmiar

func _size() -> void:
	var label: RichTextLabel = hud._prompt
	check("napis %d, bez pomniejszenia, obrys 4, pasek 5 px" % UiTheme.T_TITLE, label.get_theme_font_size("normal_font_size") == UiTheme.T_TITLE
			and hud._prompt_card.scale == Vector2.ONE and label.get_theme_constant("outline_size") == 4 and hud._prompt_bar.custom_minimum_size.y == 5.0)
	check("zachęta w kolorze kości, stany w swoich kolorach", hud._prompt_color(UiTheme.ACCENT) == UiTheme.TEXT and hud._prompt_color(UiTheme.OK) == UiTheme.OK
			and hud._prompt_color(UiTheme.MUTED) == UiTheme.MUTED and hud._prompt_color(UiTheme.MUTED, 0.5) == UiTheme.TEXT and hud._prompt_color(UiTheme.DANGER) == UiTheme.DANGER)
	var locale := TranslationServer.get_locale()
	var ui0: int = Settings.ui_idx
	Settings.ui_idx = Settings.UI_MULT.find(Settings.UI_MULT.max())
	var worst := 0.0
	var text := ""
	var view: Vector2 = hud.get_viewport_rect().size
	for lang in ["en", "pl"]:
		TranslationServer.set_locale(lang)
		for t in [
			tr("[%s]  Owl scanner — %d s, shows enemies through walls and metal in the rock (emits noise)") % [Throwables.key_name(), 8],
			Actions.fmt(tr("Timber prop · Pass it, then break it with gunfire, pickaxe [{tool}] or explosives to collapse the tunnel")),
			tr("You were taken — your squad must kill the creature in %ds, or you return to the start without your kit") % 20,
			tr("You're down — a teammate can revive you (bleeding out in %ds)") % 60,
			Actions.fmt(tr("Hold [{interact}]  Take the tape out by hand  (a pick would destroy it)")),
			tr("Wide ceiling — no boards for a prop (break crates, or carry %d scrap)") % 10]:
			label.text = "[center]" + UiTheme.keycaps(t) + "[/center]"
			hud._prompt_card.reset_size()
			await get_tree().process_frame
			hud._prompt_card.reset_size()
			var w: float = hud._prompt_card.size.x * hud._scale_now() / view.x
			if w > worst:
				worst = w
				text = t
	Settings.ui_idx = ui0
	TranslationServer.set_locale(locale)
	check("najdłuższy tekst mieści się przy UI LARGE (%.0f%% szerokości)" % (worst * 100.0), worst > 0.1 and worst < 0.97, text)
