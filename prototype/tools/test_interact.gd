extends SceneTree
## Wybór celu [E] (INTERACT_PLAN.md I0–I4, interact.gd): reguły wyboru (możliwe przed niemożliwymi, priorytet, odległość, strona spojrzenia
## przy remisie, blokada trzymanego celu), prawdziwe obiekty obok siebie (sejf i zwłoki — jedno [E] to jedna akcja, broń wygrywa z sejfem
## i stanowiskiem, martwy gracz bez celu), odstępy zasięgów stanowisk w kryjówce (z1_hub), oględziny przytrzymaniem na padzie
## (Actions.inspect_by_hold), kto pracuje (work_state.gd) i prośba o ponowne naciśnięcie, ramka znacznika z rzutu bryły modelu (interact_mark.project_box; gablota zostaje przy ramce szafy), podpowiedź od
## obiektu (interact_hint), napis przy podejściu do stanowisk ze stanem i kolorem (STATION_UX_PLAN.md S2) i wiersze
## tłumaczeń nowych podpowiedzi.
##   godot --headless --path prototype -s tools/test_interact.gd     → ostatni wiersz: [INTERACT] PASS / FAIL

var _fails := 0
var _root: Node2D
var I: GDScript


func _check(name: String, ok: bool) -> void:
	print("[INTERACT] %s  %s" % ["PASS" if ok else "FAIL", name])
	if not ok:
		_fails += 1


func _initialize() -> void:
	_run.call_deferred()


static func _o(prio: int, dist: float, dx: float, ok := true, kind := 0) -> Dictionary:
	return {"kind": kind, "prio": prio, "ok": ok, "muted": not ok, "dist": dist, "dx": dx, "box": Rect2(), "prog": -1.0}


## Atrapa lokalnego gracza: tylko to, czego potrzebują oferty (pozycja, życie, kierunek spojrzenia, bot / właściciel).
func _fake_player(x: float) -> Node2D:
	var gs := GDScript.new()
	gs.source_code = "extends Node2D\nvar dead := false\nvar is_bot := false\nvar aim_dir := Vector2.RIGHT\nvar weapons: Object = null\n"
	gs.reload()
	var p := Node2D.new()
	p.set_script(gs)
	p.name = "FakePlayer"
	p.add_to_group("players")
	p.position = Vector2(x, 100.0)
	_root.add_child(p)
	return p


func _add(script_path: String, n: String, x: float) -> Node2D:
	var s: GDScript = load(script_path)
	var node: Node2D = s.new()
	node.name = n
	node.position = Vector2(x, 100.0)
	_root.add_child(node)
	node.set_physics_process(false)            # bez własnych klatek: oferty liczy arbiter, stan ustawia test
	node.set_process(false)
	return node


func _run() -> void:
	TranslationServer.set_locale("en")       # teksty podpowiedzi porównujemy po angielsku — bez tego test brał język z ustawień gracza (np. pl)
	I = load("res://scripts/interact.gd")
	_root = Node2D.new()
	root.add_child(_root)
	var nA := Node.new()
	var nB := Node.new()

	# ---------------------------------------------------------------- reguły wyboru (czysta funkcja)
	var c1 := [{"node": nA, "offer": _o(I.P_STATION, 2.0, -2.0)}, {"node": nB, "offer": _o(I.P_WEAPON, 20.0, 20.0)}]
	_check("wyższy priorytet wygrywa mimo większej odległości (broń 20 px > stanowisko 2 px)", I.choose(c1, 1.0) == 1)
	var c2 := [{"node": nA, "offer": _o(I.P_WORK, 5.0, 5.0, false)}, {"node": nB, "offer": _o(I.P_SEARCH, 15.0, 15.0)}]
	_check("możliwa oferta wygrywa z niemożliwą o wyższym priorytecie (zwłoki zamiast barykady bez desek)", I.choose(c2, 1.0) == 1)
	var c3 := [{"node": nA, "offer": _o(I.P_WORK, 5.0, 5.0, false)}]
	_check("sama niemożliwa oferta jest celem do podpowiedzi", I.choose(c3, 1.0) == 0)
	var c4 := [{"node": nA, "offer": _o(I.P_WORK, 18.0, -18.0)}, {"node": nB, "offer": _o(I.P_WORK, 10.0, 10.0)}]
	_check("ten sam priorytet: bliższy wygrywa", I.choose(c4, -1.0) == 1)
	var c5 := [{"node": nA, "offer": _o(I.P_WORK, 9.0, -9.0)}, {"node": nB, "offer": _o(I.P_WORK, 11.0, 11.0)}]
	_check("remis poniżej %.0f px: obiekt po stronie spojrzenia (w prawo → prawy, w lewo → lewy)" % I.FACING_TIE_PX,
		I.choose(c5, 1.0) == 1 and I.choose(c5, -1.0) == 0)
	_check("tabela priorytetów: ratowanie > drezyna > broń > taśma > stempel > prace > zwłoki > stanowiska > wyjścia",
		I.P_REVIVE > I.P_PUMP and I.P_PUMP > I.P_WEAPON and I.P_WEAPON > I.P_TAPE and I.P_TAPE > I.P_PROP and I.P_PROP > I.P_WORK
		and I.P_WORK > I.P_SEARCH and I.P_SEARCH > I.P_STATION and I.P_STATION > I.P_EXIT)
	nA.free()
	nB.free()

	# ---------------------------------------------------------------- prawdziwe obiekty obok siebie (misja, przykład z planu)
	var me := _fake_player(168.0)
	var box := _add("res://scripts/strongbox.gd", "Strongbox1", 150.0)
	var body := _add("res://scripts/corpse.gd", "Corpse1", 188.0)
	I.reset()
	I.update(self, true)
	var ob: Dictionary = box.interact_offer(me)
	var oc: Dictionary = body.interact_offer(me)
	_check("sejf i zwłoki w zasięgu oferują [E] (przytrzymanie, z prostokątem znacznika)",
		not ob.is_empty() and not oc.is_empty() and int(ob["kind"]) == I.Kind.HOLD and (ob["box"] as Rect2).size.x > 0.0)
	_check("jedno [E] to jedna akcja: celem jest sejf (P_WORK), nie zwłoki", I.target(box) == box and not I.is_target(body))
	var hb: Dictionary = box.interact_hint(me)
	var hc: Dictionary = body.interact_hint(me)
	box.progress = 0.4
	box.work.tick(1.0 / 60.0, box.progress, true)
	var hb2: Dictionary = box.interact_hint(me)
	box.progress = 0.0
	box.work.tick(1.0 / 60.0, box.progress, false)
	_check("podpowiedź podaje cel (I2): sejf „%s”, w trakcie „%s” (postęp %.1f), zwłoki „%s”" % [hb.get("text"), hb2.get("text"), float(hb2.get("prog", -1.0)), hc.get("text")],
		String(hb.get("text", "")).contains("strongbox") and float(hb.get("prog", -1.0)) < 0.0 and is_equal_approx(float(hb2.get("prog", -1.0)), 0.4)
		and String(hb2.get("text", "")) != String(hb.get("text", "")) and String(hc.get("text", "")).contains("body") and hb.get("col") is Color)
	var no_hint: Array = []
	for sp in ["generator.gd", "strongbox.gd", "corpse.gd", "barricade_spot.gd", "workshop.gd", "lathe_bench.gd", "lab_bench.gd", "pyro_bench.gd",
			"press_bench.gd", "service_bench.gd", "locker_station.gd", "board.gd", "range3d/range_door.gd", "pickup.gd"]:
		var gs: GDScript = load("res://scripts/" + sp)
		if not gs.get_script_method_list().any(func(md: Dictionary) -> bool: return String(md["name"]) == "interact_hint"):
			no_hint.append(sp)
	_check("każdy obiekt z podpowiedzią w pasku akcji ma interact_hint %s" % str(no_hint), no_hint.is_empty())
	I.sim_held = 1
	I.update(self, true)
	_check("pierwsze przytrzymanie otwiera sejf", I.held(box))
	box.opened = true
	I.update(self, true)
	_check("po otwarciu sejfu podpowiedź wskazuje ciało, ale praca nie rusza", I.is_target(body) and not I.held(body) and I.held_offer(body).is_empty())
	I.sim_held = 0
	I.update(self, true)
	I.sim_held = 1
	I.update(self, true)
	_check("nowe naciśnięcie rozpoczyna przeszukanie", I.held(body))
	box.opened = false                                         # sejf znów dostępny (test), [E] wciąż trzymane przy zwłokach
	I.update(self, true)
	_check("trzymane [E] zostaje przy zwłokach, choć sejf ma wyższy priorytet", I.is_target(body) and I.held(body))
	I.sim_held = 0
	I.update(self, true)
	_check("po puszczeniu celem znowu jest sejf", I.is_target(box))
	I.sim_held = 1
	I.update(self, true)
	var old_gesture: int = I.current(me).gesture
	box._set_open(true, box.value)
	_check("sejf potwierdza gest dokładnie raz", I.take_completion() == old_gesture and I.take_completion() == -1)
	I.update(self, true)
	_check("potwierdzenie nie przenosi gestu na ciało", I.is_target(body) and not I.held(body))
	I.sim_held = 0
	box.opened = false
	var gun: Node2D = load("res://scripts/pickup.gd").new()
	gun.name = "Item1"
	gun.kind = "weapon"
	gun.arg = 1
	gun.rounds = 0
	gun.static_display = true
	gun.position = Vector2(176.0, 102.0)
	_root.add_child(gun)
	gun.set_physics_process(false)
	I.update(self, true)
	_check("broń w zasięgu wygrywa z sejfem (P_WEAPON)", I.target(gun) == gun and not bool(I.current(gun).get("muted", true)))
	box.opened = true
	var gen := _add("res://scripts/generator.gd", "Gen", 160.0)
	I.update(self, true)
	_check("wspólny zasięg przedmiotu i generatora zachowuje priorytet przedmiotu", I.target(me) == gun and not gen.interact_offer(me).is_empty())
	me.position.x = 132.0
	I.sim_held = 1
	I.update(self, true)
	_check("krok poza zasięg przedmiotu pozwala uruchomić generator", I.held(gen))
	me.position.x = 168.0
	I.update(self, true)
	_check("powrót w zasięg przedmiotu nie przerywa pracy przy generatorze", I.held(gen))
	gen.free()
	I.sim_held = 0
	me.dead = true
	I.update(self, true)
	_check("powalony gracz nie ma celu", I.target(box) == null)
	me.dead = false
	gun.free()
	box.free()
	body.free()

	# ---------------------------------------------------------------- stanowisko ustępuje broni
	var bench := _add("res://scripts/pyro_bench.gd", "PyroBench1", 160.0)
	I.update(self, true)
	_check("stanowisko w zasięgu jest celem (naciśnięcie)", I.is_target(bench) and int(I.current(bench)["kind"]) == I.Kind.PRESS)
	var gun2: Node2D = load("res://scripts/pickup.gd").new()
	gun2.name = "Item2"
	gun2.kind = "weapon"
	gun2.arg = 1
	gun2.static_display = true
	gun2.position = Vector2(170.0, 102.0)
	_root.add_child(gun2)
	gun2.set_physics_process(false)
	I.update(self, true)
	_check("broń obok stanowiska: [E] bierze broń, nie otwiera stanowiska", not I.is_target(bench) and I.target(bench) == gun2)
	gun2.free()
	bench.free()
	_work_checks(me)
	me.free()
	I.reset()

	# ---------------------------------------------------------------- odstępy zasięgów stanowisk w kryjówce
	var hub: GDScript = load("res://scripts/maps/z1_hub.gd")
	var rows: Array = hub.get_script_constant_map()["MAP"]
	var reach := {"p": "res://scripts/locker_station.gd", "j": "res://scripts/service_bench.gd", "h": "res://scripts/workshop.gd",
		"x": "res://scripts/press_bench.gd", "z": "res://scripts/pyro_bench.gd", "c": "res://scripts/lab_bench.gd", "d": "res://scripts/lathe_bench.gd",
		"n": "res://scripts/board.gd"}
	var bands := {}                                            # wiersz → [[x0, x1, znak]]
	for r in rows.size():
		var line := String(rows[r])
		for c in line.length():
			var ch := line[c]
			if reach.has(ch):
				var rx := float((load(reach[ch]) as GDScript).get_script_constant_map()["REACH_X"])
				var cx := c * 16.0 + 8.0
				if not bands.has(r):
					bands[r] = []
				bands[r].append([cx - rx, cx + rx, ch])
	var rd: Array = hub.get_script_constant_map()["RANGE_DOOR"]
	var rdx := float((load("res://scripts/range3d/range_door.gd") as GDScript).get_script_constant_map()["REACH_X"])
	var rdr := int(rd[1]) - 1                                  # wiersz znacznika = wiersz podłogi − 1
	if not bands.has(rdr):
		bands[rdr] = []
	bands[rdr].append([int(rd[0]) * 16.0 + 8.0 - rdx, int(rd[0]) * 16.0 + 8.0 + rdx, "range"])
	var overlaps: Array = []
	var gaps: Array = []
	for r in bands:
		var b: Array = bands[r]
		b.sort_custom(func(a: Array, q: Array) -> bool: return float(a[0]) < float(q[0]))
		for i in b.size() - 1:
			var g := float(b[i + 1][0]) - float(b[i][1])
			gaps.append("%s|%s %.0f" % [b[i][2], b[i + 1][2], g])
			if g < 0.0:
				overlaps.append("%s|%s %.0f px" % [b[i][2], b[i + 1][2], g])
	print("[INTERACT] odstępy zasięgów kryjówki: %s" % ", ".join(gaps))
	_check("kryjówka: zasięgi stanowisk się nie nakładają %s" % str(overlaps), overlaps.is_empty() and not gaps.is_empty())

	# ---------------------------------------------------------------- pad: oględziny przytrzymaniem
	var A: GDScript = load("res://scripts/actions.gd")
	A.register()
	A.pad_mode = true
	var hold_pad: bool = A.inspect_by_hold()
	var pad_inspect: bool = A.bound("inspect_weapon")
	var pad_close: String = A.fmt("[{inspect_weapon}] [{pause}]  Close")
	A.pad_mode = false
	var key_close: String = A.fmt("[{inspect_weapon}] [{pause}]  Close")
	_check("stopka oględzin bez „[—]”: pad „%s”, klawiatura „%s”" % [pad_close, key_close],
		not pad_close.contains("—") and pad_close.begins_with("[") and pad_close.ends_with("Close")
		and key_close.begins_with("[%s] [" % A.key("inspect_weapon")))
	var hold_key: bool = A.inspect_by_hold()
	_check("pad (Classic, oględziny bez przycisku): oględziny przytrzymaniem [B]; klawiatura — [H] (%s)" % A.key("inspect_weapon"),
		hold_pad and not pad_inspect and not hold_key and A.bound("inspect_weapon") and A.INSPECT_HOLD_S > 0.2 and A.INSPECT_HOLD_S < 0.8)

	# ---------------------------------------------------------------- ramka z bryły modelu (interact_mark.gd project_box)
	var M: GDScript = load("res://scripts/interact_mark.gd")
	var L3: GDScript = load("res://scripts/level3d.gd")
	var px: float = L3.PX
	var eye := Vector3(10.0 * px, -10.0 * px, 12.0)
	var flat: Rect2 = M.project_box([AABB(Vector3(0.0, -8.0 * px, 0.0), Vector3(20.0 * px, 8.0 * px, 0.0))], eye)
	var deep: Rect2 = M.project_box([AABB(Vector3(0.0, -8.0 * px, -1.0), Vector3(20.0 * px, 8.0 * px, 0.0))], eye)
	var thick: Rect2 = M.project_box([AABB(Vector3(0.0, -8.0 * px, -1.0), Vector3(20.0 * px, 8.0 * px, 1.0))], eye)
	var near := func(a: Rect2, b: Rect2) -> bool: return a.position.distance_to(b.position) < 0.01 and a.size.distance_to(b.size) < 0.01
	var ctr_d: Vector2 = deep.get_center() - flat.get_center()
	_check("rzut bryły: w płaszczyźnie gry bez zmian %s, w głębi mniejszy i bliżej osi oka %s, gruba = obrys obu %s" % [flat, deep, thick],
		near.call(flat, Rect2(0.0, 0.0, 20.0, 8.0)) and deep.size.x < 20.0 and deep.size.x > 18.0 and ctr_d.y > 0.0 and absf(ctr_d.x) < 0.01
		and near.call(thick, flat.merge(deep)) and M.project_box([], eye) == Rect2()
		and M.project_box([AABB(Vector3(0.0, 0.0, 13.0), Vector3.ONE)], eye) == Rect2())
	var cab_gun := _add("res://scripts/pickup.gd", "GunCab", 500.0)
	cab_gun.kind = "weapon"
	var me2 := _fake_player(500.0)
	var og: Dictionary = cab_gun.interact_offer(me2)
	cab_gun.set_meta("cab_x", 500.0)
	var oc2: Dictionary = cab_gun.interact_offer(me2)
	_check("broń na ziemi: ramka z modelu (fit), gablota: ramka szafy z oferty (bez fit)",
		bool(og.get("fit", false)) and (oc2.is_empty() or not bool(oc2.get("fit", true))))
	var A2: GDScript = load("res://scripts/actions.gd")
	_check("oferta broni dla znacznika: [H] przy przypisanych oględzinach (alt), pad Classic — przytrzymanie [B] (alt_hold), gablota bez przytrzymania",
		String(og.get("alt", "?")) == ("inspect_weapon" if A2.bound("inspect_weapon") else "")
		and bool(og.get("alt_hold", true)) == (String(og["alt"]) == "" and A2.inspect_by_hold())
		and (oc2.is_empty() or not bool(oc2.get("alt_hold", true)) or not cab_gun.has_meta("cabinet")))
	cab_gun.set_meta("cabinet", 0)
	var oc3: Dictionary = cab_gun.interact_offer(me2)
	_check("gablota: sam klawisz [E] bez [H] (oba otwierają ten sam panel), bez przytrzymania [B]",
		not oc3.is_empty() and String(oc3.get("alt", "?")) == "" and not bool(oc3.get("alt_hold", true)))
	cab_gun.free()
	me2.free()

	# ---------------------------------------------------------------- znacznik [E] (INTERACT_KEY_PLAN.md, interact_mark.gd)
	_mark_checks(M)
	_down_plate_checks(M)
	await _gesture_checks()

	_approach_checks()

	# ---------------------------------------------------------------- tłumaczenia nowych podpowiedzi
	var csv := FileAccess.get_file_as_string("res://translations/ui.csv")
	var need := ["[%s]  Take %s  (drops %s)   ·   Hold [%s]  Inspect", "[%s]  Take ammo for %s   ·   Hold [%s]  Inspect",
		"LOCKED  ·  %s   ·   Hold [%s]  Inspect", "[%s]  Take %s  (drops %s)", "[%s]  Take ammo for %s", "Healing %s…", "Interaction highlight",
		"A teammate is working  ·  hold [{interact}] to help", "A teammate is working…", "Hold [{interact}] to resume", "Release [{interact}], then hold again",
		"[%s]  Reloading press  ·  %s: %d rounds to collect", "[%s]  Reloading press  ·  %d deliveries to collect", "[%s]  Reloading press  ·  special ammo batches",
		"[%s]  Pyrotechnics  ·  %s: %d rounds to collect", "[%s]  Pyrotechnics  ·  %d deliveries to collect", "[%s]  Pyrotechnics  ·  %s %d / %d",
		"[%s]  Maintenance  ·  %s: %s", "[%s]  Lathe and grinder  ·  %s: edge %d%%", "[%s]  Locker  ·  free perk slot",
		"[%s]  Lab  ·  %s: schematic after the mission", "[%s]  Lab  ·  %d schematics after the mission", "P%d · −%s scrap", "P%d · %s · −%d scrap", "order: %s"]
	var missing: Array = need.filter(func(k: String) -> bool: return not csv.contains("\n\"%s\"," % k))
	_check("wiersze ui.csv dla nowych podpowiedzi %s" % str(missing), missing.is_empty())

	print("[INTERACT] %s" % ("PASS" if _fails == 0 else "FAIL (%d)" % _fails))
	root.get_node("Audio").quit_game(1 if _fails > 0 else 0)

## Napis przy podejściu (STATION_UX_PLAN.md S2, D7a): każde stanowisko wybiera jedną rzecz — do odebrania → pilne → cel → opis — z kolorem
## (OK / DANGER / ACCENT) i polem `cue` (też `approach_cue` do dziennika), a bez stanu wraca do opisu. Stan gry ustawiany wprost i przywracany
## na końcu (headless nie zapisuje profilu ani warsztatu).
func _approach_checks() -> void:
	var UiTheme: GDScript = load("res://scripts/ui_theme.gd")
	var Weapons: GDScript = load("res://scripts/weapons.gd")
	var Throwables: GDScript = load("res://scripts/throwables.gd")
	var Parts: GDScript = load("res://scripts/parts.gd")
	var Kit: GDScript = load("res://scripts/station_kit.gd")
	var Scrap = root.get_node("Scrap")               # skrypt -s kompiluje się przed autoloadami — nazwy globalne tylko z drzewa
	var Arsenal = root.get_node("Arsenal")
	var Profile = root.get_node("Profile")
	var SC: Dictionary = (load("res://scripts/scrap.gd") as GDScript).get_script_constant_map()
	var keep := [Scrap.deliveries.duplicate(), Scrap.orders.duplicate(), Scrap.research.duplicate(), Scrap.geodes, Scrap.bank, Arsenal.stock.duplicate(),
		Arsenal.throw_sel, Profile.edge.duplicate(), Profile.cond.duplicate(), Profile.worn.duplicate(), Profile.equipped.duplicate(), Profile.xp,
		Profile.target, Scrap.schematics.duplicate(), Scrap.parts.duplicate(), Scrap.lathe.duplicate(), Profile.fits.duplicate()]
	var gs := GDScript.new()
	gs.source_code = "extends RefCounted\nvar loadout: Array = []\nvar melee_id := -1\n"
	gs.reload()
	var gear: RefCounted = gs.new()
	gear.set("loadout", [Weapons.M83])
	gear.set("melee_id", Weapons.MACZETA)
	var me := _fake_player(4000.0)
	me.set("weapons", gear)
	Scrap.deliveries = {}
	Scrap.orders = []
	Scrap.research = []
	Scrap.geodes = 0
	Scrap.bank = 0
	Scrap.lathe = []
	Arsenal.stock = {}
	Arsenal.throw_sel = Throwables.ORDER.find("smoke")
	Profile.edge = {}
	Profile.cond = {}
	Profile.worn = {}
	Profile.equipped = ["", ""]
	Profile.xp = 0
	Profile.target = ""
	var st := {}
	for sp in ["press_bench", "pyro_bench", "service_bench", "lathe_bench", "locker_station", "lab_bench", "workshop"]:
		st[sp] = _add("res://scripts/%s.gd" % sp, "S2_" + sp, 4000.0)
	var k: String = load("res://scripts/actions.gd").key("interact")
	var idle := {}
	var bad: Array = []
	for sp in st:
		var h: Dictionary = st[sp].interact_hint(me)
		idle[sp] = String(h.get("text", ""))
		if String(h.get("cue", "")) != "idle" or h.get("col") != UiTheme.ACCENT or String(st[sp].approach_cue(me)) != "idle" or idle[sp] == "":
			bad.append(sp)
	_check("podejście bez stanu: opis mebla, cue idle, kolor ACCENT (zły: %s)" % str(bad), bad.is_empty()
		and idle["press_bench"] == tr("[%s]  Reloading press  ·  special ammo batches") % k
		and idle["locker_station"] == tr("[%s]  Locker  ·  perks and look") % k)
	var same := func(sp: String, text: String, cue: String, col: Color) -> bool:
		var h: Dictionary = st[sp].interact_hint(me)
		var ok: bool = String(h.get("text", "")) == text and String(h.get("cue", "")) == cue and h.get("col") == col and String(st[sp].approach_cue(me)) == cue
		if not ok:
			print("[INTERACT]   %s: %s / %s (chciano %s / %s)" % [sp, h.get("text", ""), h.get("cue", ""), text, cue])
		return ok
	var back := func(sp: String) -> bool:
		return same.call(sp, idle[sp], "idle", UiTheme.ACCENT)

	# prasa: dostawa do odebrania (zapas niepełny) → kilka dostaw → partie w toku; pełny zapas — nic do odebrania
	Scrap.deliveries = {"ammo_slug": 30}
	var press_one: bool = same.call("press_bench", tr("[%s]  Reloading press  ·  %s: %d rounds to collect") % [k, tr("12 SLUG"), 30], "collect", UiTheme.OK)
	Arsenal.stock["ammo_slug"] = int(Throwables.KINDS["ammo_slug"]["max"])
	var press_full: bool = back.call("press_bench")
	Arsenal.stock.erase("ammo_slug")
	Scrap.deliveries = {"ammo_slug": 30, "ammo_bz": 30, "ammo_40buck": 6}
	var press_two: bool = same.call("press_bench", tr("[%s]  Reloading press  ·  %d deliveries to collect") % [k, 2], "collect", UiTheme.OK)
	var pyro_40: bool = same.call("pyro_bench", tr("[%s]  Pyrotechnics  ·  %s: %d rounds to collect") % [k, tr(String(Throwables.KINDS["ammo_40buck"]["name"])), 6], "collect", UiTheme.OK)
	Scrap.deliveries = {}
	Scrap.orders = ["ammo_slug"]
	var press_job: bool = same.call("press_bench", tr("[%s]  Reloading press  ·  %d / %d batches ordered") % [k, 1, int(SC["PRESS_SLOTS"])], "idle", UiTheme.ACCENT)
	Scrap.orders = []
	_check("prasa: dostawa do odebrania (OK), pełny zapas bez napisu, dwie dostawy, 40 mm na pirotechnice, partie w toku, potem opis",
		press_one and press_full and press_two and pyro_40 and press_job and back.call("press_bench") and back.call("pyro_bench"))

	# pirotechnika: wybrany rodzaj z pustym zapasem, a złomu starczy na sztukę → pilne; brak złomu albo rodzaj spoza stołu — opis
	Scrap.bank = Throwables.price_of("smoke")
	var pyro_on: bool = same.call("pyro_bench", tr("[%s]  Pyrotechnics  ·  %s %d / %d") % [k, tr("SMOKE"), 0, int(Throwables.KINDS["smoke"]["max"])], "urgent", UiTheme.DANGER)
	Scrap.bank -= 1
	var pyro_poor: bool = back.call("pyro_bench")
	Scrap.bank += 1
	Arsenal.stock["smoke"] = 1
	var pyro_stock: bool = back.call("pyro_bench")
	Arsenal.stock.erase("smoke")
	Arsenal.throw_sel = Throwables.ORDER.find("medkit")
	var pyro_other: bool = back.call("pyro_bench")
	Arsenal.throw_sel = Throwables.ORDER.find("smoke")
	Scrap.bank = 0
	_check("pirotechnika: DYM 0 / %d przy złomie na sztukę (DANGER), bez złomu, z zapasem i dla apteczki — opis" % int(Throwables.KINDS["smoke"]["max"]),
		pyro_on and pyro_poor and pyro_stock and pyro_other)

	# konserwacja: noszona M-83 w stanie 35% (zalecenie poziomu 2) → pilne; drobny brud albo broń nie przy sobie — opis
	Profile.cond["m83"] = 35.0
	var adv: Dictionary = Kit.service_advice(Weapons.M83)
	var svc_on: bool = same.call("service_bench", tr("[%s]  Maintenance  ·  %s: %s") % [k, "M-83", tr("clean (%d%%)") % 35], "urgent", UiTheme.DANGER)
	gear.set("loadout", [Weapons.P64])
	var svc_away: bool = back.call("service_bench")
	gear.set("loadout", [Weapons.M83])
	Profile.cond["m83"] = 95.0
	var svc_dust: bool = back.call("service_bench") and int(Kit.service_advice(Weapons.M83)["level"]) == 0
	Profile.cond = {}
	_check("konserwacja: M-83 35%% przy sobie — „%s” (poziom %d, DANGER), broń nie przy sobie i drobny brud — opis" % [String(adv.get("short", "")), int(adv.get("level", -9))],
		int(adv.get("level", -9)) == 2 and svc_on and svc_away and svc_dust and back.call("service_bench"))

	# tokarka: tępa maczeta przy sobie → pilne; tępszy kilof wygrywa; ostre — opis z liczbą schematów
	Profile.edge["maczeta"] = 62.0
	var lathe_on: bool = same.call("lathe_bench", tr("[%s]  Lathe and grinder  ·  %s: edge %d%%") % [k, tr("MACHETE"), 62], "urgent", UiTheme.DANGER)
	Profile.edge["kilof"] = 40.0
	var lathe_pick: bool = same.call("lathe_bench", tr("[%s]  Lathe and grinder  ·  %s: edge %d%%") % [k, tr("PICKAXE"), 40], "urgent", UiTheme.DANGER)
	Profile.edge = {}
	_check("tokarka: maczeta 62% (DANGER), tępszy kilof przed maczetą, ostre — opis", lathe_on and lathe_pick and back.call("lathe_bench"))

	# szafka: slot perku otwarty i pusty → do odebrania; pełne sloty albo poziom bez slotu — opis
	Profile.xp = Profile.xp_for_level(2)
	var lock_on: bool = same.call("locker_station", tr("[%s]  Locker  ·  free perk slot") % k, "collect", UiTheme.OK)
	Profile.equipped = ["quiet_steps", ""]
	var lock_full: bool = back.call("locker_station")
	Profile.equipped = ["", ""]
	Profile.xp = 0
	_check("szafka: wolny slot perku na poziomie 2 (OK), zajęty slot i brak slotu — opis", lock_on and lock_full and back.call("locker_station"))

	# pracownia: geody do odebrania → badanie w toku (jedno, dwa) → opis
	Scrap.geodes = 2
	var lab_geo: bool = same.call("lab_bench", tr("[%s]  Lab  ·  %d geodes to crack open") % [k, 2], "collect", UiTheme.OK)
	Scrap.geodes = 0
	var lp := String(Parts.of(String(SC["LAB_WEAPONS"][0]))[0]["id"])
	Scrap.research = [lp]
	var lab_one: bool = same.call("lab_bench", tr("[%s]  Lab  ·  %s: schematic after the mission") % [k, tr(String(Parts.get_part(lp)["name"]))], "idle", UiTheme.ACCENT)
	Scrap.research = [lp, lp]
	var lab_two: bool = same.call("lab_bench", tr("[%s]  Lab  ·  %d schematics after the mission") % [k, 2], "idle", UiTheme.ACCENT)
	Scrap.research = []
	_check("pracownia: geody (OK), schemat po misji, dwa schematy, potem opis", lab_geo and lab_one and lab_two and back.call("lab_bench"))

	# cel ulepszeń: ława z celem do kupienia → goal (ACCENT); pilne wygrywa z celem na tokarce; cel nie zmienia innych stanowisk
	var wp := String(Parts.of("m83")[0]["id"])
	Scrap.parts.erase(wp)
	Profile.fits = {}
	Scrap.bank = 5000
	Profile.target = wp
	var goal_bench: bool = same.call("workshop", idle["workshop"].replace(" %d" % 0, " %d" % 5000), "goal", UiTheme.ACCENT) \
		and bool(st["workshop"].interact_hint(me).get("station", false))
	var goal_other: bool = back.call("press_bench")
	Scrap.schematics[lp] = true
	Profile.target = lp
	var goal_lathe: bool = String(st["lathe_bench"].interact_hint(me).get("cue", "")) == "goal"
	Profile.edge["maczeta"] = 50.0
	var urgent_wins: bool = String(st["lathe_bench"].interact_hint(me).get("cue", "")) == "urgent"
	_check("cel: ława z celem (goal, ACCENT, nadal „station”), prasa bez celu — opis, tokarka ze schematem celu — goal, tępe ostrze — urgent przed celem",
		goal_bench and goal_other and goal_lathe and urgent_wins)

	for sp in st:
		st[sp].free()
	me.free()
	Scrap.deliveries = keep[0]
	Scrap.orders = keep[1]
	Scrap.research = keep[2]
	Scrap.geodes = keep[3]
	Scrap.bank = keep[4]
	Arsenal.stock = keep[5]
	Arsenal.throw_sel = keep[6]
	Profile.edge = keep[7]
	Profile.cond = keep[8]
	Profile.worn = keep[9]
	Profile.equipped = keep[10]
	Profile.xp = keep[11]
	Profile.target = keep[12]
	Scrap.schematics = keep[13]
	Scrap.parts = keep[14]
	Scrap.lathe = keep[15]
	Profile.fits = keep[16]

## Znacznik celu: położenie, obrys paska, stany, para [E] + [H], przytrzymanie [B] na padzie, potwierdzenie (INTERACT_KEY_PLAN.md).
func _mark_checks(M: GDScript) -> void:
	var dt := 1.0 / 60.0
	var station_box := Rect2(Vector2(78.0, 174.0), Vector2(44.0, 26.0))               # strefa stanowiska: 44 × 26 px nad podłogą y = 200
	var props_fit := Rect2(Vector2(90.0, 150.0), Vector2(60.0, 40.0))                 # rzut mebli (z tablicą na ścianie, w głębi)
	var a: Vector2 = M.anchor_px({"box": station_box}, props_fit)
	var gun_box := Rect2(Vector2(291.0, 193.0), Vector2(18.0, 4.0))
	var ag: Vector2 = M.anchor_px({"box": gun_box}, Rect2())
	var top_gap: float = M.KEY_PX * 0.5 + M.TOP_GAP_PX
	_check("położenie: oś z rzutu mebli %.1f, wysokość z wierzchu strefy (najwyżej %.0f px nad podłogą) %.1f; broń na ziemi nad bronią; anchor oferty" % [a.x, M.SURFACE_PX, a.y],
		is_equal_approx(a.x, props_fit.get_center().x) and is_equal_approx(a.y, 200.0 - M.SURFACE_PX - top_gap)
		and is_equal_approx(ag.x, 300.0) and is_equal_approx(ag.y, 193.0 - top_gap)
		and M.anchor_px({"box": station_box, "anchor": Vector2(5.0, 6.0)}, props_fit) == Vector2(5.0, 6.0))
	_check("przytrzymanie [B] na padzie: pasek dopiero od %.2f (0,1 z 0,4 s), pełny przy 1" % M.LOOK_RING_FROM,
		M.look_ring(-1.0) < 0.0 and M.look_ring(0.2) < 0.0 and is_equal_approx(M.look_ring(M.LOOK_RING_FROM), 0.0)
		and is_equal_approx(M.look_ring(1.0), 1.0) and is_equal_approx(M.look_ring(0.625), 0.5))

	# pasek postępu: od środka góry zgodnie z zegarem, długość = postęp; pigułka dla dłuższej nazwy
	var len_of := func(pts: PackedVector2Array) -> float:
		var l := 0.0
		for i in pts.size() - 1:
			l += pts[i].distance_to(pts[i + 1])
		return l
	var full: PackedVector2Array = M.arc(20.0, 20.0, 1.0)
	var quarter: PackedVector2Array = M.arc(20.0, 20.0, 0.25)
	var pill: PackedVector2Array = M.arc(50.0, 20.0, 0.5)
	_check("pasek: start u góry, zgodnie z zegarem, ćwierć kończy się z prawej, pełny zamknięty; pigułka — połowa kończy się na dole",
		full[0].is_equal_approx(Vector2(0.0, -10.0)) and full[full.size() - 1].is_equal_approx(full[0])
		and absf(len_of.call(full) - TAU * 10.0) < 0.1 and quarter[quarter.size() - 1].distance_to(Vector2(10.0, 0.0)) < 0.05
		and absf(len_of.call(quarter) / len_of.call(full) - 0.25) < 0.001 and pill[pill.size() - 1].distance_to(Vector2(0.0, 10.0)) < 0.05
		and len_of.call(M.arc(50.0, 20.0, 0.0)) < 0.001)

	var mk: Control = M.new()
	_root.add_child(mk)
	var obj := Node2D.new()
	_root.add_child(obj)
	var base := {"box": station_box, "kind": 0, "muted": false, "prog": -1.0}
	var run := func(n: int, off: Dictionary, pressed := false, pressed_alt := false, look := -1.0) -> void:
		for i in n:
			mk.tick(dt, obj, off, true, false, props_fit, pressed and i == 0, pressed_alt and i == 0, look)
	run.call(6, base)
	var early: bool = mk.visible
	run.call(24, base)
	var pos0: Vector2 = mk.at_px
	run.call(5, base)
	var k0 = mk.keys[0]
	_check("znacznik pojawia się po %.2f s, stan „ok”, litera z wiązania „%s”, pozycja stała między klatkami (%s)" % [M.DWELL_S, k0.text, mk.at_px],
		not early and mk.visible and String(mk.state) == "ok" and mk.at_px.is_equal_approx(pos0) and not bool(mk.pair)
		and String(k0.text) == String(load("res://scripts/actions.gd").key("interact")).to_upper())
	_check("szerokość: jedna litera = krążek, dłuższa nazwa = pigułka, która mieści napis",
		is_equal_approx(mk._key_w("E", 10.0), 10.0) and mk._key_w("CIRCLE", 10.0) > 20.0 and mk._key_w("BACKSPACE", 10.0) > mk._key_w("CIRCLE", 10.0))
	run.call(1, base.merged({"muted": true}, true), true)
	_check("oferta niemożliwa: stan „muted”, [E] daje odmowę zamiast wciśnięcia",
		String(mk.state) == "muted" and float(k0.deny) > 0.0 and float(k0.press) <= 0.0)
	run.call(30, base)
	run.call(1, base, true)
	_check("naciśnięcie przy możliwej: wciśnięcie bez odmowy", float(k0.press) > 0.0 and float(k0.deny) <= 0.0)
	run.call(30, base.merged({"goal": true}, true))
	_check("stanowisko celu ulepszeń (UPGRADES_CLARITY_PLAN.md E4): stan „goal”", String(mk.state) == "goal")
	run.call(3, base.merged({"goal": true, "muted": true}, true))
	_check("cel przy niemożliwej ofercie: „muted” wygrywa z „goal”", String(mk.state) == "muted")
	run.call(60, base)
	_check("czynność na naciśnięcie: bez toru paska", not bool(k0.track) and float(k0.prog) < 0.0)
	run.call(3, base.merged({"kind": 1, "prog": 0.0}, true))
	_check("oferta przytrzymania z postępem 0 (zwłoki, sejf przed [E]): stan „ok”, cichy tor bez postępu",
		String(mk.state) == "ok" and bool(k0.track) and float(k0.prog) < 0.0)
	run.call(1, base.merged({"kind": 1, "muted": true}, true))
	_check("niemożliwa czynność na przytrzymanie: bez toru (nie zachęca do trzymania)", not bool(k0.track))
	var hold := base.merged({"kind": 1, "prog": 0.5}, true)
	run.call(3, hold)
	_check("przytrzymanie: stan „hold”, pasek w połowie", String(mk.state) == "hold" and is_equal_approx(float(k0.prog), 0.5))
	var W: GDScript = load("res://scripts/work_state.gd")
	_check("oferta bez klucza stanu: pasek zielony jak przy moim przytrzymaniu", M.RING_COL[String(mk.state)] == load("res://scripts/ui_theme.gd").OK)
	run.call(1, hold.merged({"prog_state": W.ALLY}))
	var ally_ok: bool = String(mk.state) == "ally" and is_equal_approx(float(k0.prog), 0.5)
	run.call(1, hold.merged({"prog_state": W.DECAY}))
	var decay_ok: bool = String(mk.state) == "decay" and is_equal_approx(float(k0.prog), 0.5)
	run.call(1, hold.merged({"prog_state": W.IDLE}))
	var ring_cols := {}
	for s in [W.HOLD, W.ALLY, W.DECAY]:
		ring_cols[M.RING_COL[s]] = true
	_check("kolega i cofanie: własny stan i kolor paska; postęp, który stoi — jak przed rozpoczęciem (tor bez paska)",
		ally_ok and decay_ok and ring_cols.size() == 3 and String(mk.state) == "ok" and float(k0.prog) < 0.0 and bool(k0.track))
	run.call(20, base.merged({"kind": 1, "prog": 1.0, "prog_state": W.STEADY}, true))
	var pumped: bool = String(mk.state) == "steady" and is_equal_approx(float(k0.prog), 1.0) and is_equal_approx(float(k0.steady), 1.0)
	run.call(20, base.merged({"kind": 1}, true))
	_check("pompowanie drezyny: pełny okrąg i wciśnięty krążek, po puszczeniu wraca", pumped and float(k0.steady) <= 0.0 and String(mk.state) == "ok")
	run.call(1, base.merged({"kind": 1, "prog": -1.0}, true))
	for fraction in [0.5, 0.93, 0.99]:
		run.call(1, base.merged({"kind": 1, "prog": fraction}, true))
		run.call(1, base)
		_check("przerwanie przy %.2f bez potwierdzenia" % fraction, float(mk.done) < 0.0)
	run.call(2, hold.merged({"gesture": 11}))
	mk.tick(dt, obj, base, true, false, props_fit, false, false, -1.0, 10)
	_check("spóźnione potwierdzenie nie działa na inną czynność", float(mk.done) < 0.0)
	run.call(2, hold.merged({"gesture": 12}))
	mk.tick(dt, null, {}, true, false, Rect2(), false, false, -1.0, 12)
	_check("sukces po utracie ostatniego pakietu postępu", float(mk.done) >= 0.0)
	_check("po zniknięciu celu widać samo potwierdzenie w miejscu klawisza", mk.visible and not bool(k0.shown) and String(mk.state) == "done"
		and mk._done_px.is_equal_approx(pos0))
	for i in int(ceil(M.DONE_S / dt)) + 1:
		mk.tick(dt, null, {}, true, false)
	_check("potwierdzenie gaśnie po %.2f s" % M.DONE_S, not mk.visible and String(mk.state) == "hidden")
	run.call(80, base)

	var gun := {"box": gun_box, "kind": 0, "muted": false, "prog": -1.0, "alt": "inspect_weapon", "alt_hold": false}
	run.call(3, gun)
	var k1 = mk.keys[1]
	_check("broń z przypisanymi oględzinami: para [E] + [H], [H] z wiązania „%s”" % k1.text,
		bool(mk.pair) and bool(k1.shown) and String(k1.action) == "inspect_weapon" and String(k1.text) != "")
	run.call(1, gun, false, true)
	_check("[H] wciśnięte: wciśnięcie [H], [E] bez zmian", float(k1.press) > 0.0 and float(k0.press) <= 0.0)
	run.call(30, gun)
	run.call(1, gun.merged({"muted": true}, true), true)
	_check("broń zablokowana: [E] szary z odmową, [H] aktywny",
		String(k0.state) == "muted" and float(k0.deny) > 0.0 and String(k1.state) == "ok")
	run.call(30, gun)

	var pad := gun.merged({"alt": "", "alt_hold": true}, true)
	run.call(3, pad)
	_check("pad Classic: jeden klawisz [B] (bez pary), bez toru — stuknięcie bierze broń", not bool(mk.pair) and not bool(k1.shown) and not bool(k0.track))
	run.call(1, pad, true, false, 0.1)
	var pressed_early: bool = float(k0.press) > 0.0
	run.call(2, pad, false, false, 0.15)
	var ring_early: bool = float(k0.prog) >= 0.0
	mk.tick(dt, obj, pad, true, false, props_fit, false, false, -1.0, -1, true)
	_check("pad Classic: [B] wciśnięte nie reaguje od razu, krótkie stuknięcie bez paska, puszczenie = wzięcie (wciśnięcie)",
		not pressed_early and not ring_early and float(k0.press) > 0.0)
	run.call(30, pad)
	run.call(1, pad, false, false, 0.7)
	var ring_hold: bool = float(k0.prog) > 0.5
	run.call(1, pad.merged({"gesture": 13}), false, false, 0.99)
	mk.tick(dt, null, {}, false, false, Rect2(), false, false, -1.0, 13)
	_check("pad Classic: przytrzymanie — pasek, otwarcie oględzin — potwierdzenie", ring_hold and float(mk.done) >= 0.0 and mk.visible)
	mk.free()
	obj.free()


## Klatki fizyki dłuższe niż próg „trzymane, ale nic nie robi” (interact.gd REPRESS_S).
func _hold_frames() -> void:
	for i in int(ceil(I.REPRESS_S * Engine.physics_ticks_per_second)) + 2:
		await physics_frame


## Kto pracuje (work_state.gd) na prawdziwych obiektach: puszczenie daje cofanie, cudza praca — kolegę, postęp, który stoi — zwykłą zachętę.
## Postęp i [E] podaje test, jak klientowi paczki z serwera (co 0,1 s).
func _work_checks(me: Node2D) -> void:
	var W: GDScript = load("res://scripts/work_state.gd")
	var T: GDScript = load("res://scripts/ui_theme.gd")
	var dt := 1.0 / 60.0
	for sp in ["generator", "strongbox", "corpse"]:
		var o := _add("res://scripts/%s.gd" % sp, "W_" + sp, me.position.x + 4.0)
		var feed := func(step: float, packets: int, mine: bool) -> void:
			for p in packets:
				o.progress = clampf(o.progress + step, 0.0, 1.0)
				for i in 6:
					o.work.tick(dt, o.progress, mine)
		var read := func() -> Array:
			var h: Dictionary = o.interact_hint(me)
			return [String(o.interact_offer(me)["prog_state"]), String(h["text"]), float(h.get("prog", -1.0)), h["col"]]
		var idle: Array = read.call()
		_check("%s: spoczynek — zachęta bez paska" % sp, idle[0] == W.IDLE and float(idle[2]) < 0.0 and idle[3] == T.ACCENT)
		if sp != "corpse":                                        # zwłoki nie cofają postępu, od razu wracają do zera
			for at in [0.25, 0.75, 0.95]:
				o.progress = at - 0.02
				feed.call(0.02, 1, true)
				var mine: Array = read.call()
				feed.call(-0.05, 1, false)
				var back: Array = read.call()
				_check("%s: puszczenie przy %.0f%% — z „ja” na „cofa się” (%s)" % [sp, at * 100.0, back[1]], mine[0] == W.HOLD and mine[3] == T.OK
					and back[0] == W.DECAY and back[3] == T.MUTED and String(back[1]).contains("resume") and is_equal_approx(float(back[2]), o.progress))
		o.progress = 0.3
		feed.call(0.0, 5, false)
		var stall: Array = read.call()
		_check("%s: postęp stoi (zgubiona ostatnia paczka) — zwykła zachęta" % sp, stall[0] == W.IDLE and stall[1] == idle[1] and float(stall[2]) < 0.0)
		feed.call(0.03, 2, false)
		var ally: Array = read.call()
		_check("%s: postęp rośnie, a ja nie trzymam — kolega (%s)" % [sp, ally[1]], ally[0] == W.ALLY and ally[3] == T.ACCENT
			and String(ally[1]).contains("teammate") and String(ally[1]).contains("help") == (sp != "corpse") and float(ally[2]) > 0.3)
		feed.call(0.03, 1, true)
		var both: Array = read.call()
		var flash := false
		for p in 3:                                               # paczki z mojej pracy, które jeszcze idą po puszczeniu
			o.progress += 0.02
			for i in 6:
				o.work.tick(dt, o.progress, false)
				flash = flash or String(o.work.state()) == W.ALLY
		_check("%s: dołączam — „ja”; po puszczeniu bez błysku „kolega pracuje”" % sp, both[0] == W.HOLD and both[3] == T.OK and not flash)
		feed.call(0.02, 4, false)
		_check("%s: kolega pracuje dalej — po %.1f s widać jego pracę" % [sp, W.GRACE_S], String(o.work.state()) == W.ALLY and o.work.rising())
		o.free()


## Ratowanie: pasek, odliczanie i imię nad powalonym stoją nad krążkiem [E] z pełnym paskiem, przy każdym „Camera zoom”.
func _down_plate_checks(M: GDScript) -> void:
	var W: GDScript = load("res://scripts/world_bars.gd")
	var zooms: Array = load("res://scripts/settings.gd").CAM_ZOOM
	var at: Vector2 = M.anchor_px({"box": Rect2(-14.0, -10.0, 28.0, 10.0)}, Rect2())          # strefa z player.interact_offer, stopy w (0, 0)
	var ok := true
	var tops := []
	for z in zooms:
		var d: float = maxf(M.KEY_PX * float(z), M.KEY_MIN) / float(z)
		var top: float = at.y - d * (0.5 + M.RING_GAP + M.RING_W * 0.5)
		tops.append(snappedf(top, 0.1))
		ok = ok and W.DOWN_BAR.end.y < top
	_check("ratowanie: pasek nad powalonym (spód %.1f px) nad znacznikiem (wierzch %s px dla zbliżeń %s), zegar i imię wyżej" % [W.DOWN_BAR.end.y, tops, zooms],
		ok and W.DOWN_TIMER_Y < W.DOWN_BAR.position.y and W.DOWN_NAME_Y + W.NAME_SIZE < W.DOWN_TIMER_Y)


## Prawdziwe metody obsługi wejścia, tylko wysłanie żądania do serwera zastępujemy zapisem nazwy.
func _gesture_checks() -> void:
	var A: GDScript = load("res://scripts/actions.gd")
	print("[INTERACT] podłączone pady: ", Input.get_connected_joypads().size())
	var medic := _test_player(1)
	var first := _test_player(2)
	var second := _test_player(3)
	first.dead = true
	second.dead = true
	first.position.x = 12.0
	second.position.x = 16.0
	I.reset()
	I.sim_held = 1
	for dx in [16.0, 8.0]:
		second.position.x = dx
		I.update(self, true)
		medic._handle_revive(0.1, I.held(medic))
	_check("bliższy ranny nie przejmuje ratowania", medic._revive_target_ref == first and is_equal_approx(medic._revive_hold, 0.2))
	_check("trzymana czynność dotyczy rannego, nie ratującego ani drugiego leżącego (world_bars.gd: bez drugiego paska u ratującego)",
		I.held_subject(first) and not I.held_subject(second) and not I.held_subject(medic))
	first.position.x = 60.0
	I.update(self, true)
	medic._handle_revive(0.1, I.held(medic))
	_check("po utracie rannego drugi jest tylko podpowiedzią", I.is_target(medic) and not I.held(medic) and medic._revive_target_ref == null)
	# Dwie próby na tym samym rannym, zerwanie jednej i zakończenie drugiej.
	first.position.x = 12.0
	first.set_multiplayer_authority(1)
	first._down_seq = 7
	second.dead = false
	second.is_bot = true
	medic._server_begin_revive(first, 1)
	second._server_begin_revive(first, 1)
	medic._server_revive_tick(0.5)
	second._server_revive_tick(0.25)
	medic._server_cancel_revive()
	_check("wycofanie pierwszego ratownika zachowuje pracę drugiego", first.revive_progress > 0.0)
	medic._server_begin_revive(first, 2)
	medic._server_revive_tick(0.3)
	first._down_seq += 1
	medic._server_revive_tick(5.0)
	second._server_revive_tick(5.0)
	_check("poprzednia próba nie kończy nowego powalenia", first.dead and first.revive_progress == 0.0)
	medic._server_begin_revive(first, 3)
	second._server_begin_revive(first, 2)
	second._server_revive_tick(6.0)
	medic._server_revive_tick(6.0)
	_check("dwa równoczesne ratowania dają jeden wynik", not first.dead and first._claim_attempt == 2 and medic._server_patient == null)
	first.free()
	second.free()
	I.reset()

	var zone_script := GDScript.new()
	zone_script.source_code = """extends Node2D
const I = preload("res://scripts/interact.gd")
var action := I.P_TAPE
var cost := 0
func interact_offer(me):
	var o = I.offer(self, me, I.Kind.HOLD, action)
	o.cost = cost
	return o
"""
	zone_script.reload()
	var zone: Node2D = zone_script.new()
	_root.add_child(zone)
	zone.add_to_group(I.GROUP)
	I.sim_held = 1
	I.update(self, true)
	var tape_started: bool = I.held(zone)
	zone.action = I.P_PROP
	I.update(self, true)
	_check("taśma i stempel w jednej strefie wymagają dwóch gestów", tape_started and I.is_target(zone) and not I.held(zone))
	var early: bool = I.needs_repress(medic)
	await _hold_frames()
	I.update(self, true)
	_check("[E] trzymane, ale nic nie robi: prośba „puść, potem przytrzymaj” po %.2f s, nie od razu (stuknięcie)" % I.REPRESS_S, not early and I.needs_repress(medic))
	I.sim_held = 0
	I.update(self, true)
	var after_release: bool = I.needs_repress(medic)
	I.sim_held = 1
	I.update(self, true)
	await _hold_frames()
	I.update(self, true)
	var prop_started: bool = I.held(zone)
	_check("po puszczeniu i ponownym przytrzymaniu prośba znika, praca trwa", not after_release and prop_started and not I.needs_repress(medic))
	zone.cost = 2
	I.update(self, true)
	_check("zmiana ceny zatrzymuje przytrzymanie", prop_started and not I.held(zone))
	I.sim_held = 0
	I.update(self, true)
	I.sim_held = 1
	I.update(self, true)
	zone.queue_free()
	I.update(self, true)
	_check("usuwany obiekt znika z wyboru", I.target(medic) == null)
	I.reset()

	var gs := GDScript.new()
	gs.source_code = """extends "res://scripts/level.gd"
var asked := ""
func _ready() -> void:
	add_to_group("level")
func request_weapon_pickup(item_name: String, _slot := -1) -> void:
	asked = item_name
"""
	gs.reload()
	var lvl: Node2D = gs.new()
	lvl.process_mode = Node.PROCESS_MODE_DISABLED
	_root.add_child(lvl)
	var wc: Node = medic.weapons
	for dx in [-9, 11]:
		var item: Node2D = load("res://scripts/pickup.gd").new()
		item.kind = "weapon"
		item.name = "Left" if dx < 0 else "Right"
		item.arg = 1 if dx < 0 else 2
		item.position = Vector2(dx, -2)
		lvl.add_child(item)
	for direction in [1, -1]:
		medic.aim_dir = Vector2(direction, 0)
		Input.action_press("interact")
		await physics_frame
		wc._tick_inspect()
		var expected := "Right" if direction == 1 else "Left"
		_check("znacznik i żądanie dotyczą %s" % expected, I.target(medic).name == expected and lvl.asked == expected)
		Input.action_release("interact")
		await physics_frame
		I.update(self, true)
	medic.aim_dir = Vector2.RIGHT
	Input.action_press("inspect_weapon")
	await physics_frame
	wc._tick_inspect()
	_check("H otwiera wskazany przedmiot", wc.inspect_item == lvl.get_node("Right"))
	Input.action_release("inspect_weapon")
	wc.close_inspect()
	A.pad_mode = true
	# Przytrzymanie od początku na prawym przedmiocie, zmiana kierunku przed upływem 0,4 s.
	Input.action_press("interact")
	await physics_frame
	wc._tick_inspect()
	medic.aim_dir = Vector2.LEFT
	for frame in 30:
		await physics_frame
		wc._tick_inspect()
	_check("długie B ogląda wybrany przedmiot pomimo zmiany kierunku", wc.inspect_item == lvl.get_node("Right"))
	Input.action_release("interact")
	await physics_frame
	wc._tick_inspect()
	wc.close_inspect()
	for remove in [false, true]:
		lvl.asked = ""
		medic.aim_dir = Vector2.RIGHT
		Input.action_press("interact")
		await physics_frame
		wc._tick_inspect()
		medic.aim_dir = Vector2.LEFT
		if remove:
			lvl.get_node("Right").free()
		Input.action_release("interact")
		await physics_frame
		wc._tick_inspect()
		_check("pad Classic, cel z początku gestu, usunięty=%s" % remove, lvl.asked == ("" if remove else "Right"))
	A.pad_mode = false
	I.reset()
	lvl.free()
	medic.free()


func _test_player(id: int) -> CharacterBody2D:
	var gs := GDScript.new()
	gs.source_code = "extends 'res://scripts/player.gd'\nfunc _ready():\n\tadd_to_group('players')\n"
	gs.reload()
	var p: CharacterBody2D = gs.new()
	p.name = str(id)
	var camera := Camera2D.new()
	camera.name = "Camera2D"
	p.add_child(camera)
	p.process_mode = Node.PROCESS_MODE_DISABLED
	_root.add_child(p)
	return p
