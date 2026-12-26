extends RefCounted
## Odgłosy, pył i wstrząsy ciężkich wrogów u każdego peera (raport Wolek-AAA 2026-12-18, etap 1 „Czuć masę”): kroki Wołka z fazy kroku modelu 3D
## (S1, V3), skutki uderzenia pięściami w grunt (`smash`, L6), poślizg po szarży i trafienie szarżą (L2–L3), para z nozdrzy (V3); etap 3: kontakty
## galopu na kostkach (A1, `step` z `hand`) i grzebnięcia stopą w zapowiedzi szarży (A2, `paw`). Stalker: kroki `tread` i `drag`
## (STALKER_PLAN.md ST2.2), krawędzie `climb` (ST2.5), węszenie `sniff` i przeciskanie pod skałą `squeeze` (ST6.1). Czysta kosmetyka:
## symulacji nie dotyka; bez widoku 3D (tryb headless) cząstki nie powstają (`Vfx.burst_fx`), a wstrząs kamery dostaje tylko lokalny gracz.
## Trzosek (raport Trzosek-AAA etap 3): łapy w biegu `paws`, zgrzyt w poślizgu `scrape`, upadek na bok i lądowanie `thump`.

const Vfx := preload("res://scripts/vfx.gd")

const SURFACES := ["metal", "concrete", "dirt", "water"]                ## powierzchnie z własnym dźwiękiem kroku (`step_<powierzchnia>`)
## Kolor pyłu spod stopy: ziemia brązowa, beton szary, blacha prawie bez pyłu, woda — bryzg zamiast pyłu.
const DUST := {"dirt": Color(0.5, 0.42, 0.3, 0.7), "concrete": Color(0.6, 0.6, 0.58, 0.6), "metal": Color(0.45, 0.43, 0.4, 0.4)}
const STEP_SHAKE := Vector2(0.45, 70.0)      ## wstrząs kamery od zwykłego kroku: siła (px), zasięg (px świata) z liniowym spadkiem
const CHARGE_SHAKE := Vector2(1.4, 170.0)    ## krok w szarży
const SMASH_SHAKE := Vector2(3.0, 220.0)     ## pięści w grunt
const CLEAVE_SHAKE := Vector2(2.0, 175.0)    ## tasak Rzeźnika wbija się w grunt (raport Rzeznik-AAA L6)
const SKID_SHAKE := Vector2(1.6, 150.0)      ## początek poślizgu po szarży
const TREAD_SHAKE := Vector2(0.4, 110.0)     ## krok Stalkera w polowaniu: ledwie drgnięcie, ale czuć go z ok. 9 m
const LAND_SHAKE := Vector2(1.5, 170.0)      ## lądowanie Stalkera z pełnej wysokości (ok. 7 m); z niższej słabiej
const REND_SHAKE := Vector2(0.7, 120.0)      ## cios Stalkera w deski (ST2.6)…
const RAM_SHAKE := Vector2(1.4, 170.0)       ## …i barkiem w drzwi metalowe
const STONE_SHAKE := Vector2(1.5, 200.0)     ## Stalker przebija lico muru (ST2.3), przy pękaniu słabiej
const SMASH_REACH := 15.0                    ## px przed osią: tam pięści uderzają w grunt (`enemy_motion.gd` smash: dłonie 0,98 wysokości bioder przed ciałem)
const SMASH_MARK := 2.4                      ## mnożnik średnicy śladu w gruncie (`view3d.mark_hit`)
const CLEAVE_REACH := 20.0                   ## px przed osią: linia cięcia tasaka Rzeźnika na brzegu sylwetki gracza (`stop_gap=16, reach=22`)
const CHOP_STAND := 13.0                     ## px: połowa szerokości ciała Rzeźnika — tak daleko za krawędź może wyjść jego oś, gdy jeszcze stoi
const CLEAVE_MARK := 1.6                     ## mnożnik rysy na podłożu po cięciu tasakiem
const KNUCKLE_DB := 3.0                      ## o tyle dB ciszej i trochę wyżej brzmi para kostek dłoni w galopie niż para stóp (`step`, `hand`)

static var stat_chop: Array = []             ## test: [miejsce, kierunek, powierzchnia] ostatniego uderzenia tasaka w grunt
static var stat_cleave: Array = []           ## test: [miejsce, kierunek, powierzchnia] ostatniego świstu tasaka

## Powierzchnia pod `feet` dla dźwięku i pyłu: widok 3D zna brodzenie (`view3d.feet_surface`), bez niego — kafel mapy.
static func surface(tree: SceneTree, feet: Vector2) -> String:
	if Vfx.view3d != null and is_instance_valid(Vfx.view3d):
		return String(Vfx.view3d.call("feet_surface", feet))
	var lvl: Node = tree.get_first_node_in_group("level") if tree != null else null
	if lvl != null and lvl.has_method("surface_at"):
		return to_step_surface(String(lvl.call("surface_at", feet)))
	return "dirt"

## Kafel mapy → jedna z SURFACES (błoto i olej brzmią jak woda, drewno, lód i reszta jak beton).
static func to_step_surface(s: String) -> String:
	if s in SURFACES:
		return s
	return "water" if s in ["mud", "oil"] else "concrete"

## Odległość lokalnego gracza od `pos` w px; INF bez lokalnego gracza (serwer bez postaci, narzędzia).
static func local_dist(tree: SceneTree, pos: Vector2) -> float:
	if tree == null:
		return INF
	for p in tree.get_nodes_in_group("players"):
		if not bool(p.get("is_bot")) and p.is_multiplayer_authority():
			return (p as Node2D).global_position.distance_to(pos)
	return INF

## Siła wstrząsu z odległości (`cfg` = siła, zasięg): liniowo do zera na krawędzi zasięgu.
static func shake_at(dist: float, cfg: Vector2) -> float:
	return 0.0 if dist >= cfg.y else cfg.x * (1.0 - dist / cfg.y)

static func _shake(tree: SceneTree, pos: Vector2, cfg: Vector2) -> void:
	var a := shake_at(local_dist(tree, pos), cfg)
	if a > 0.05:
		Feel.shake(a)

## Krok ciężkiego wroga (S1 + V3): stąpnięcie po powierzchni, głuche tąpnięcie ciężaru i pył spod stopy (tylko w kadrze). W szarży głośniej,
## z grudkami spod stopy i mocniejszym wstrząsem. `cfg` — SPEC `steps` modelu (`db`, `pitch`, `thud` dB tąpnięcia względem kroku).
## `hand`: para kostek dłoni w galopie (A1) — ciszej, mniej pyłu, bez grudek.
static func step(parent: Node, feet: Vector2, surf: String, cfg: Dictionary, charging: bool, dir: float, on_screen: bool, hand := false) -> void:
	var db := float(cfg.get("db", -9.0)) + (4.0 if charging else 0.0) - (KNUCKLE_DB if hand else 0.0)
	var pitch := float(cfg.get("pitch", 0.62)) * (1.12 if hand else 1.0)
	Audio.play_variant_at("step_" + surf, 5, feet, Audio.BUS_WORLD, db, pitch, 0.07)
	if surf != "water":
		Audio.play_at("land_hard", feet, Audio.BUS_WORLD, db + float(cfg.get("thud", -3.0)), pitch * 1.1 * randf_range(0.95, 1.05))
	if parent != null and on_screen:
		if cfg.has("smear"):
			_smear_dust(parent, feet, surf, float(cfg["smear"]), -dir)
		else:
			_step_dust(parent, feet, surf, (0.7 if hand else 1.0) if charging else 0.55, dir)
		if charging and surf == "dirt" and not hand:
			Vfx.chips(parent, feet, Vector2(-dir, -1.4).normalized(), Color(0.3, 0.23, 0.16), 3, "chip", 70.0, Vector2(0.5, 1.0))
	if float(cfg.get("shake", 1.0)) > 0.0:                          # człowiek (Mimik) nie trzęsie ziemią
		_shake(parent.get_tree() if parent != null else null, feet, CHARGE_SHAKE if charging else STEP_SHAKE)

## Szurnięcie ciała ciągniętego przez Żercę, co krok (raport Zerca-AAA etap 2): nisko przestrojony krok po tej samej powierzchni i pył po ziemi
## za ciałem, a na wierzchu tkanina i kamyki (`body`, etap 5). `side` — strona ciała względem Żercy.
static func haul(parent: Node, at: Vector2, surf: String, cfg: Dictionary, side: float, on_screen: bool) -> void:
	Audio.play_variant_at("step_" + surf, 5, at, Audio.BUS_WORLD, float(cfg.get("haul", -14.0)), 0.5, 0.08)
	var body: Array = cfg.get("body", [])
	if not body.is_empty():
		Audio.play_variant_at(String(body[0]), int(body[1]), at, Audio.BUS_WORLD, float(body[2]))
	if parent != null and on_screen:
		_smear_dust(parent, at, surf, 10.0, side)

## Rzadki pył przy samej ziemi na szerokości `half` px w obie strony, rodzący się w czasie — bez chmurki z jednego punktu, która w świetle latarki
## wyglądała jak jasna kula (Żerca: SPEC `steps.smear`).
static func _smear_dust(parent: Node, at: Vector2, surf: String, half: float, way: float) -> void:
	if surf == "water":
		Vfx.splash(parent, at, 0.35)
		return
	var dust: Color = DUST.get(surf, DUST["dirt"])
	Vfx.burst(parent, at + Vector2(0.0, -1.0), Color(dust, dust.a * 0.16), int(round(3.0 + half * 0.5)), 5.0, 20.0, Vector2(way * 0.8, -0.45).normalized(), 50.0, -4.0,
		0.9, Vector2(2.0, 5.0), false, true, {"fade": true, "explosiveness": 0.35, "box": Vector2(half, 1.0)})

## Niski, szeroki obłoczek pyłu spod stopy (`k` 0..1 — siła), w wodzie bryzg. Cieniowany: nocą widać go tylko w świetle; rośnie i rozwiewa się.
static func _step_dust(parent: Node, feet: Vector2, surf: String, k: float, dir: float) -> void:
	if surf == "water":
		Vfx.splash(parent, feet, 0.35 + 0.4 * k)
		return
	var col: Color = DUST.get(surf, DUST["dirt"])
	Vfx.burst(parent, feet + Vector2(0, -1), col, int(round(3.0 + 4.0 * k)), 6.0, 26.0 * k, Vector2(-dir * 0.4, -1.0).normalized(), 70.0, 30.0,
		0.6 + 0.4 * k, Vector2(1.6, 3.0) * (0.8 + 0.4 * k), false, true, {"fade": true, "explosiveness": 0.9})

## Stąpnięcie Stalkera w chwili kontaktu stopy (ST2.2): głos stwora (SPEC `steps.voice`: mokre cielsko i ciężar) i pod nim odgłos podłoża
## (`ground` dB względem głosu, nisko przestrojony). `light` — prawa, ciągnięta stopa: 3 dB ciszej i trochę wyżej, więc krok jest nierówny.
## `k` — głośność z kontraktu widoku (`tread`), `shown` — ciało albo jego cień widać w kadrze (bez tego ani pyłu, ani bryzgu: nie zdradzają go).
static func tread(parent: Node, feet: Vector2, surf: String, cfg: Dictionary, light: bool, k: float, dir: float, shown: bool) -> void:
	var db := float(cfg.get("db", -8.0)) + linear_to_db(clampf(k, 0.02, 1.0)) - (3.0 if light else 0.0)
	var pitch := float(cfg.get("pitch", 0.86)) * (1.08 if light else 1.0)
	Audio.play_variant_at(String(cfg["voice"]), 3, feet, Audio.BUS_STALKER, db, pitch, 0.04)
	Audio.play_variant_at("step_" + surf, 5, feet, Audio.BUS_STALKER, db + float(cfg.get("ground", 0.0)), pitch * 0.76, 0.05)
	if parent != null and shown:
		_step_dust(parent, feet, surf, 0.3 if light else 0.5, dir)
	_shake(parent.get_tree() if parent != null else null, feet, Vector2(TREAD_SHAKE.x * k * (0.6 if light else 1.0), TREAD_SHAKE.y))

## Szurnięcie ciągniętej stopy Stalkera (ST2.2): w wodzie cichy plusk, na metalu wyżej.
static func drag(feet: Vector2, surf: String, cfg: Dictionary, k: float) -> void:
	var db := float(cfg.get("db", -8.0)) + linear_to_db(clampf(k, 0.02, 1.0))
	if surf == "water":
		Audio.play_variant_at("step_water", 5, feet, Audio.BUS_STALKER, db - 5.0, 0.7, 0.06)
	else:
		Audio.play_variant_at("stalker_drag", 2, feet, Audio.BUS_STALKER, db, 1.15 if surf == "metal" else 1.0, 0.08)

## Zdarzenie ruchu Stalkera po krawędzi (ST2.5, stalker_climb.gd `Act.cues`) w miejscu podpory `at`: `foot` — stopa staje, `claw` — pazury łapią
## krawędź, `scrape` — stopa drze po ścianie, `push` — wybicie, `land` — lądowanie (ciężar, pył na boki, wstrząs z odległości). `k` — siła razem
## z głośnością z kontraktu (w czatowaniu ciszej), `wood` — deski zamiast betonu, `shown` jak w `tread`.
static func climb(parent: Node, at: Vector2, surf: String, wood: bool, cfg: Dictionary, cue: String, k: float, dir: float, shown: bool) -> void:
	var db := linear_to_db(clampf(k, 0.02, 1.0))
	match cue:
		"foot":
			tread(parent, at, surf, cfg, false, k, dir, shown)
		"claw":
			Audio.play_variant_at("stalker_climb_wood" if wood else "stalker_climb", 2 if wood else 3, at, Audio.BUS_STALKER, db - 4.0, 1.0, 0.06)
			if parent != null and shown and surf != "water":
				Vfx.chips(parent, at, Vector2(-dir * 0.7, -0.6).normalized(), Color(0.32, 0.23, 0.14) if wood else (DUST.get(surf, DUST["dirt"]) as Color).darkened(0.35),
					2, "chip", 45.0, Vector2(0.35, 0.7))
		"scrape":
			Audio.play_variant_at("stalker_climb", 3, at, Audio.BUS_STALKER, db - 9.0, 0.8, 0.06)
			if parent != null and shown:
				_step_dust(parent, at, surf, 0.25, dir)
		"push":
			drag(at, surf, cfg, k)
		"land":
			Audio.play_variant_at("stalker_land", 2, at, Audio.BUS_STALKER, db - 3.0, 1.0, 0.05)
			Audio.play_variant_at("step_" + surf, 5, at, Audio.BUS_STALKER, db - 4.0, 0.62, 0.05)
			if parent != null and shown:
				_step_dust(parent, at, surf, k, -1.0)
				if surf != "water":
					_step_dust(parent, at, surf, k, 1.0)
			_shake(parent.get_tree() if parent != null else null, at, Vector2(LAND_SHAKE.x * k, LAND_SHAKE.y))

## Stalker w litej ścianie (ST2.3–ST2.4, stalker_climb.gd `Act.cues`) w punkcie jej lica `at`; `air` — strona świata z powietrzem. `emerge`
## i `sink` to po jednym dźwięku na całe wyjście i wejście, `crack` — mur pęka, zanim cokolwiek z niego wyjdzie, `breach` — pazury albo głowa
## przechodzą przez lico, `seep` — pył, gdy się za nim zamyka. Mur pyli na oczach, choć samego ciała jeszcze nie widać.
static func stone(parent: Node, at: Vector2, surf: String, cue: String, k: float, air: float, on_screen: bool) -> void:
	if cue == "emerge" or cue == "sink":
		Audio.play_variant_at("stalker_" + cue, 2, at, Audio.BUS_STALKER, -1.0 if cue == "emerge" else -5.0, 1.0, 0.0)
		return
	var col: Color = DUST.get(surf, DUST["dirt"])
	var out := Vector2(air, -0.3).normalized()
	if parent != null and on_screen:
		# Pył ma zniknąć, zanim w tym miejscu pojawi się twarz: z pęknięcia sypie się w dół, z wyłomu leci w bok. Obłok `Vfx.puff` wisi 1,5 s
		# i zakrywał głowę od chwili, gdy przeszła przez mur, aż do kroku na podłogę.
		if cue == "seep":
			Vfx.puff(parent, at, out, col, 0.9 * (0.6 + k))
		elif cue == "crack":
			Vfx.burst(parent, at + Vector2(air, 2.0), col, roundi(3.0 + 5.0 * k), 2.0, 16.0, Vector2(air * 0.35, 1.0).normalized(), 30.0, 70.0, 0.8, Vector2(1.2, 2.4), false, true,
				{"fade": true, "explosiveness": 0.3, "box": Vector2(0.5, 4.0)})
		else:
			Vfx.burst(parent, at + Vector2(air * 2.0, 2.0), col, roundi(4.0 + 5.0 * k), 26.0, 70.0, Vector2(air, 0.3).normalized(), 55.0, 60.0, 0.5, Vector2(1.6, 3.0), false, true,
				{"fade": true, "explosiveness": 0.95})
		if cue != "seep":
			Vfx.chips(parent, at, out, col.darkened(0.4), roundi(2.0 + (3.0 if cue == "crack" else 9.0) * k), "chip", 55.0 + 75.0 * k, Vector2(0.5, 0.9 + 0.7 * k))
		if cue == "breach" and k > 0.8:
			# głowa i barki: chmura od piersi w dół, a z sufitu obok sypie się pył
			Vfx.burst(parent, at + Vector2(air * 2.0, 24.0), col, 12, 8.0, 40.0, Vector2(air, -0.05).normalized(), 40.0, 16.0, 1.2, Vector2(2.2, 4.0), false, true,
				{"fade": true, "explosiveness": 0.9, "box": Vector2(1.0, 11.0)})
			Vfx.quake(at, 70.0, 0.4)
	if cue != "seep":
		_shake(parent.get_tree() if parent != null else null, at, Vector2(STONE_SHAKE.x * k * (0.35 if cue == "crack" else 1.0), STONE_SHAKE.y))

## Węszenie Stalkera (ST6.1) przy jego pysku `at`: `air` — jeden długi wdech nosem w nasłuchu; bez niego seria trzech krótkich w rytmie głowy,
## na przystanku w szukaniu (`k` 0) albo nad obwąchiwanym graczem (`k` 1: głośniej, tuż przy uchu).
static func sniff(at: Vector2, air: bool, k: float) -> void:
	if air:
		Audio.play_variant_at("stalker_sniff_air", 2, at, Audio.BUS_STALKER, -6.0, 1.0, 0.04)
	else:
		Audio.play_variant_at("stalker_sniff", 3, at, Audio.BUS_STALKER, lerpf(-6.0, -2.0, k), 1.0, 0.02)

## Stalker przeciska się pod skałą (ST6.1): mokre tarcie grzbietu o kamień w punkcie `at` pod stropem, a gdy go widać — pył i okruchy.
static func squeeze(parent: Node, at: Vector2, surf: String, shown: bool) -> void:
	Audio.play_variant_at("stalker_squeeze", 3, at, Audio.BUS_STALKER, -7.0, 1.12 if surf == "metal" else 1.0, 0.05)
	if parent == null or not shown:
		return
	var col: Color = DUST.get(surf, DUST["dirt"])
	Vfx.burst(parent, at + Vector2(0.0, 3.0), col, 6, 2.0, 14.0, Vector2.DOWN, 35.0, 80.0, 0.9, Vector2(1.2, 2.4), false, true,
		{"fade": true, "explosiveness": 0.2, "box": Vector2(8.0, 1.0)})
	if surf != "metal":
		Vfx.chips(parent, at + Vector2(0.0, 2.0), Vector2.DOWN, col.darkened(0.4), 2, "chip", 30.0, Vector2(0.5, 0.9))

## Cios Stalkera w barykadę (ST2.6) w punkcie uderzenia `at`: `swing` — świst zamachu, `hit` — pazury w drewno albo bark w blachę (`ram`),
## drzazgi w jego stronę i wstrząs z odległości. Stuk przegrody, kurz i spadające deski robi breakable.gd.
static func rend(parent: Node, at: Vector2, cue: String, ram: bool, dir: float, shown: bool) -> void:
	if cue == "swing":
		Audio.play_variant_at("stalker_swipe", 2, at, Audio.BUS_STALKER, -13.0 if ram else -9.0, 0.8 if ram else 0.92, 0.05)
		return
	if ram:
		Audio.play_at("land_hard", at, Audio.BUS_STALKER, -4.0, 0.62)
	else:
		Audio.play_variant_at("stalker_climb_wood", 2, at, Audio.BUS_STALKER, -2.0, 0.94, 0.06)
	if parent != null and shown:
		if ram:
			Vfx.dust(parent, at + Vector2(0.0, 14.0), 0.5, true)
		else:
			Vfx.chips(parent, at, Vector2(-dir, -0.45).normalized(), Color(0.45, 0.34, 0.21), 5, "chip", 95.0, Vector2(0.5, 1.3))
	_shake(parent.get_tree() if parent != null else null, at, RAM_SHAKE if ram else REND_SHAKE)

## Pięści w grunt (L6): huk, pył i okruchy na powierzchni, ślad w gruncie, pył ze stropu i rozbujane lampy wokół (`Vfx.quake`), wstrząs z odległości.
## `at` — punkt uderzenia na gruncie (px), `dir` — zwrot Wołka.
static func smash(parent: Node, at: Vector2, dir: float, surf: String) -> void:
	Audio.play_variant_at("impact_hard", 3, at, Audio.BUS_WORLD, -2.0, 0.46, 0.05)
	Audio.play_at("land_hard", at, Audio.BUS_WORLD, -4.0, 0.58)
	if parent != null:
		if surf == "water":
			Vfx.splash(parent, at, 1.3)
		else:
			Vfx.impact(parent, at + Vector2(0, -1), Vector2.UP, surf, true, true, Vector2.ZERO, SMASH_MARK)
			var col: Color = DUST.get(surf, DUST["dirt"])
			Vfx.burst(parent, at + Vector2(0, -1), col, 12, 20.0, 85.0, Vector2.UP, 150.0, 70.0, 0.9, Vector2(2.0, 3.6), false, true,
				{"fade": true, "explosiveness": 0.95, "box": Vector2(9.0, 1.0)})          # pierścień pyłu rozchodzi się na boki
			Vfx.chips(parent, at, Vector2(dir * 0.5, -1.0).normalized(), col.darkened(0.45), 6, "chip", 120.0, Vector2(0.6, 1.3))
	Vfx.quake(at, 70.0, 0.45)
	var tree := parent.get_tree() if parent != null else null
	var d := local_dist(tree, at)
	var a := shake_at(d, SMASH_SHAKE)
	if a > 0.05:
		Feel.shake(a)
		Feel.kick(Vector2(0.0, 2.0 * a / SMASH_SHAKE.x))                 # ziemia podskakuje pod kamerą

## Cięcie tasakiem Rzeźnika w klatce kontaktu (raport Rzeznik-AAA L6, `view3d.gd` z `attack_seq` dla `cleave` — identycznie u hosta
## i klientów sieciowych): ciężki świst stali, smuga cieniowanego pyłu po skosie łuku i lekkie szarpnięcie kamery w stronę cięcia. Uderzenie
## w grunt to osobne zdarzenie modelu (`chop`). Czysta kosmetyka.
static func cleave(parent: Node, at: Vector2, dir: float, surf: String) -> void:
	stat_cleave = [at, dir, surf]
	Audio.play_variant_at("rzeznik_swing", 3, at + Vector2(0.0, -16.0), Audio.BUS_WORLD, -4.5, 1.0, 0.05)
	if parent == null:
		return
	# nocą smugę widać tylko w świetle sceny albo latarki
	var slash_col := Color((DUST.get(surf, DUST["dirt"]) as Color).lightened(0.28), 0.55)
	Vfx.burst(parent, at + Vector2(-dir * 3.0, -24.0), slash_col, 7, 18.0, 62.0, Vector2(dir * 0.72, 1.0).normalized(), 22.0, 20.0, 0.34,
		Vector2(1.4, 2.6), false, true, {"fade": true, "explosiveness": 0.92, "box": Vector2(2.5, 7.0)})
	var a := shake_at(local_dist(parent.get_tree(), at), CLEAVE_SHAKE)
	if a > 0.05:
		Feel.kick(Vector2(dir * 0.8, 0.4) * a / CLEAVE_SHAKE.x)

## Czy pod punktem `at` (px, poziom stóp) jest podłoga, w którą może uderzyć ostrze: wróg na krawędzi pomostu tnie za nią powietrze, bez iskier
## i huku. Gdy pod całym ciałem wroga (`feet` ± CHOP_STAND) nie ma kafla mapy (stoi na skrzyni, drezynie), mapa nic nie mówi — cios liczy się
## jak w grunt.
static func chop_lands(level: Node, feet: Vector2, at: Vector2) -> bool:
	if level == null or not level.has_method("has_floor"):
		return true
	for dx in [0.0, -CHOP_STAND, CHOP_STAND]:
		if bool(level.call("has_floor", feet + Vector2(dx, 0.0))):
			return bool(level.call("has_floor", at))
	return true

## Ostrze tasaka wbija się w grunt (zdarzenie `chop` z zegara klipu, enemy3d.gd CHOP_T s po kontakcie; `at` — najniższy punkt ostrza): huk,
## na betonie i blasze brzęk i snop iskier w przód, rysa, pył, okruchy, zakołysane lampy i wstrząs. Dźwięk także zza kadru (`shown`).
static func chop(parent: Node, at: Vector2, dir: float, surf: String, shown: bool) -> void:
	stat_chop = [at, dir, surf]
	var hard := surf in ["metal", "concrete"]
	if surf == "water":
		Audio.play_variant_at("step_water", 5, at, Audio.BUS_WORLD, -3.0, 0.6)
		Audio.play_variant_at("rzeznik_chop", 3, at, Audio.BUS_WORLD, -13.0, 0.9, 0.05)
	elif hard:
		Audio.play_variant_at("rzeznik_clang", 3, at, Audio.BUS_WORLD, -6.5, 1.0, 0.05)
	else:
		Audio.play_variant_at("rzeznik_chop", 3, at, Audio.BUS_WORLD, -7.0, 1.0, 0.05)
	if shown and parent != null:
		if surf == "water":
			Vfx.splash(parent, at, 1.1)
		else:
			var dust_col: Color = DUST.get(surf, DUST["dirt"])
			Vfx.impact(parent, at + Vector2(0.0, -1.0), Vector2.UP, surf, false, true, Vector2(dir, 0.0), CLEAVE_MARK)
			Vfx.burst(parent, at + Vector2(0.0, -1.0), dust_col, 8, 16.0, 68.0, Vector2(dir * 0.65, -0.75).normalized(), 65.0, 60.0, 0.65,
				Vector2(1.5, 2.8), false, true, {"fade": true, "explosiveness": 0.95, "box": Vector2(5.0, 1.0)})
			Vfx.chips(parent, at, Vector2(dir * 0.75, -0.9).normalized(), dust_col.darkened(0.4), 4, "chip", 105.0, Vector2(0.45, 1.0))
			if hard:
				Vfx.sparks(parent, at + Vector2(0.0, -2.0), Vector2(-dir * 0.75, 0.66).normalized())  # `sparks` strzela w `-dir` (w przód i w górę)
		Vfx.quake(at, 55.0, 0.30)
	_shake(parent.get_tree() if parent != null else null, at, CLEAVE_SHAKE)

## Początek poślizgu po szarży (L3): zgrzyt pazurów i żwiru, fontanna pyłu i grudek przed stopami, wstrząs.
## `own` — własny dźwięk rodzaju (`voice.skid`: Rzeźnik szoruje butami i wlecze łańcuch) zamiast pazurów i żwiru.
static func skid(parent: Node, feet: Vector2, dir: float, surf: String, own: Array = []) -> void:
	if own.is_empty():
		Audio.play_variant_at("claw_scrape", 3, feet, Audio.BUS_WORLD, -4.0, 0.55, 0.05)
	else:
		Audio.play_variant_at(String(own[0]), int(own[1]), feet, Audio.BUS_WORLD, float(own[2]), float(own[3]), 0.05)
	if surf == "water":
		Audio.play_variant_at("step_water", 5, feet, Audio.BUS_WORLD, -4.0, 0.55)
	elif own.is_empty():
		Audio.play_variant_at("dig_gravel", 3, feet, Audio.BUS_WORLD, -7.0, 0.8)
	if parent != null:
		if surf == "water":
			Vfx.splash(parent, feet + Vector2(dir * 8.0, 0.0), 1.2)
		else:
			var col: Color = DUST.get(surf, DUST["dirt"])
			Vfx.burst(parent, feet + Vector2(dir * 9.0, -1.0), col, 12, 20.0, 75.0, Vector2(dir * 0.8, -1.0).normalized(), 40.0, 90.0, 0.85, Vector2(1.8, 3.4),
				false, true, {"fade": true, "explosiveness": 0.45, "box": Vector2(6.0, 1.0)})      # ciągła fontanna przez połowę poślizgu
			if surf in ["dirt", "concrete"]:
				Vfx.chips(parent, feet + Vector2(dir * 8.0, 0.0), Vector2(dir, -1.0).normalized(), col.darkened(0.45), 7, "chip", 110.0, Vector2(0.5, 1.1))
	_shake(parent.get_tree() if parent != null else null, feet, SKID_SHAKE)

## Grzebnięcie stopą przed szarżą (A2): zgrzyt i grudki ziemi wyrzucone w tył spod stopy, niski obłoczek; bez wstrząsu kamery.
## `at` — stopa na gruncie (px), `dir` — zwrot Wołka (grudki lecą przeciwnie).
static func paw(parent: Node, at: Vector2, dir: float, surf: String) -> void:
	if surf == "water":
		Audio.play_variant_at("step_water", 5, at, Audio.BUS_WORLD, -8.0, 0.6)
	else:
		Audio.play_variant_at("dig_gravel", 3, at, Audio.BUS_WORLD, -9.0, 0.7, 0.06)
		Audio.play_variant_at("step_" + surf, 5, at, Audio.BUS_WORLD, -10.0, 0.5, 0.05)
	if parent == null:
		return
	if surf == "water":
		Vfx.splash(parent, at, 0.5)
		return
	var col: Color = DUST.get(surf, DUST["dirt"])
	Vfx.burst(parent, at + Vector2(0, -1), col, 5, 6.0, 40.0, Vector2(-dir * 0.9, -0.6).normalized(), 70.0, 40.0, 0.7, Vector2(1.4, 2.6), false, true,
		{"fade": true, "explosiveness": 0.8})
	if surf in ["dirt", "concrete"]:
		Vfx.chips(parent, at, Vector2(-dir, -1.1).normalized(), col.darkened(0.45), 4, "chip", 85.0, Vector2(0.5, 1.0))

## Skoczek przekłada łapę po stropie w poruszeniu (raport Skoczek-AAA L1, S2): ciche skrobnięcie pazurów i chrzęst okruchów, pył i okruchy
## w dół. Okruchy lecą szybko do podłogi (`fall` px), więc wpadają w kadr także spod stropu wysokiej hali, nad górną krawędzią ekranu (L6).
## Bez hałasu w NoiseMgr: zgrzyt słyszy gracz, nie inni wrogowie. `k` — dłoń 1, stopa ciszej.
static func grip(parent: Node, at: Vector2, k: float, fall: float) -> void:
	Audio.play_variant_at("claw_scrape", 3, at, Audio.BUS_WORLD, -16.0 + 3.0 * k, 1.4, 0.1)
	Audio.play_variant_at("dig_gravel", 3, at, Audio.BUS_WORLD, -24.0 + 3.0 * k, 1.5, 0.1)
	if parent == null:
		return
	var g := 520.0
	var life := clampf(sqrt(2.0 * fall / g), 0.2, 1.0)
	# strużka pyłu spod pazura: cieniowana (w mroku nie świeci), drobna — większy obłok w świetle czołówki wyglądał jak plamy światła na ciele
	Vfx.burst(parent, at + Vector2(0.0, 1.0), Color(0.52, 0.49, 0.44, 0.6), int(round(3.0 + 2.0 * k)), 2.0, 10.0, Vector2.DOWN, 30.0, 24.0, 1.1,
		Vector2(0.9, 1.8), false, true, {"fade": true, "explosiveness": 0.8})
	# okruchy lecą do podłogi: w kadrze przy stropie poza ekranem (L6)
	Vfx.burst(parent, at, Color(0.4, 0.36, 0.31), int(round(2.0 + 1.0 * k)), 0.0, 16.0, Vector2.DOWN, 22.0, g, life, Vector2(0.9, 1.6), false, false, {"mesh": "chip"})

## Kropla z pyska wiszącego Skoczka (V3, S2): spada do podłogi (`fall` px) i cicho kapie; słychać ją tylko z bliska (ok. 6 m), widać w świetle.
static func drip(parent: Node, at: Vector2, fall: float) -> void:
	var g := 480.0
	var t := sqrt(2.0 * fall / g)
	if parent != null:
		Vfx.burst(parent, at, Color(0.55, 0.6, 0.5, 0.8), 1, 0.0, 2.0, Vector2.DOWN, 4.0, g, clampf(t, 0.1, 1.2), Vector2(0.35, 0.5), false, true,
			{"explosiveness": 1.0})
	var tree := parent.get_tree() if parent != null and parent.is_inside_tree() else Engine.get_main_loop() as SceneTree
	var floor_at := at + Vector2(0.0, fall)
	if local_dist(tree, floor_at) < DRIP_HEAR and tree != null:
		tree.create_timer(t).timeout.connect(func() -> void:
			Audio.play_variant_at("drip", 3, floor_at, Audio.BUS_WORLD, -20.0, 1.15, 0.12))

const DRIP_HEAR := 75.0                      ## px (ok. 6 m): dalej kropli nie słychać

## Pazury Skoczka na ziemi (raport Skoczek-AAA S3): szybki, suchy stukot — jeden kontakt to para pazurów (`cfg.claws`, SPEC `steps`). Na blasze
## wyżej i głośniej, w ziemi ciszej i głucho, w wodzie chlupnięcie zamiast stukotu. `light` — druga para łap cykl: ciszej, `run` — bieg: głośniej.
## Bez wstrząsu kamery i bez hałasu w NoiseMgr; pył tylko w biegu, w kadrze, co drugi kontakt. Bosy Ślepiec ma w `cfg` własne `run` (dB w biegu),
## `dirt` i `water` ([dB, wysokość]): jest cięższy, więc w ziemi słychać go lepiej, a w wodzie niżej; `even` — obie nogi tak samo głośno.
static func claws(parent: Node, feet: Vector2, surf: String, cfg: Dictionary, light: bool, run: bool, dir: float, on_screen: bool) -> void:
	var db := float(cfg.get("db", -5.0)) + (float(cfg.get("run", 2.0)) if run else 0.0) - (1.5 if light else 0.0)
	var pitch := float(cfg.get("pitch", 1.0)) * (1.04 if light else 1.0)
	if light and cfg.get("even", false):
		db += 1.5
		pitch /= 1.04
	var soft: Array = cfg.get("dirt", [-5.0, 0.82])
	var wet: Array = cfg.get("water", [-6.0, 1.45])
	match surf:
		"water":
			Audio.play_variant_at("step_water", 5, feet, Audio.BUS_WORLD, db + float(wet[0]), float(wet[1]), 0.08)
		"dirt":
			Audio.play_variant_at(String(cfg["claws"]), 5, feet, Audio.BUS_WORLD, db + float(soft[0]), pitch * float(soft[1]), 0.06)
		"metal":
			Audio.play_variant_at(String(cfg["claws"]), 5, feet, Audio.BUS_WORLD, db + 1.5, pitch * 1.16, 0.06)
		_:
			Audio.play_variant_at(String(cfg["claws"]), 5, feet, Audio.BUS_WORLD, db, pitch, 0.06)
	if parent != null and on_screen and run and not light:
		_low_dust(parent, feet, surf, 3.0, 0.15, -dir)

## Skoczek ląduje (spadek z zasadzki, doskok, odskok): chrzęst pazurów o grunt, głośniej z wyższego lotu (`k` 0..1, enemy3d.gd `_landing_strength`).
## Łoskot spadku z zasadzki gra osobno (enemy.gd `_crash_fx`, hałas w NoiseMgr); tu tylko pazury i niska smuga pyłu.
static func claws_land(parent: Node, feet: Vector2, surf: String, cfg: Dictionary, k: float, on_screen: bool) -> void:
	var db := float(cfg.get("land_db", -5.0)) + linear_to_db(lerpf(0.45, 1.0, clampf(k, 0.0, 1.0)))
	var pitch := 1.12 if surf == "metal" else (0.88 if surf == "dirt" else 1.0)
	Audio.play_variant_at(String(cfg["land"]), 2, feet, Audio.BUS_WORLD, db - (4.0 if surf == "dirt" else 0.0), pitch, 0.05)
	if surf == "water":
		Audio.play_variant_at("step_water", 5, feet, Audio.BUS_WORLD, db - 2.0, 1.1, 0.06)
	if parent != null and on_screen:
		_low_dust(parent, feet, surf, 7.0, 0.3 + 0.4 * k, 0.0)

## Para łap Trzoska na ziemi (raport Trzosek-AAA S1): pazury na betonie i blasze, miękkie poduszki w ziemi, chlupnięcie w wodzie. Dwie pary na cykl
## galopu, czyli ok. 6 uderzeń na sekundę: wilka słychać, zanim go widać. `run` — galop, w stępie ciszej o `walk` dB (SPEC `paws`); `hind` — tylna
## para, niżej i mocniej, co drugi sus z pyłem; `n` — numer kontaktu. Bez wstrząsu kamery i bez hałasu w NoiseMgr: krok wilka nikogo nie budzi.
static func paws(parent: Node, feet: Vector2, surf: String, cfg: Dictionary, run: bool, hind: bool, n: int, dir: float, on_screen: bool) -> void:
	var db := float(cfg.get("db", -8.0)) - (0.0 if run else float(cfg.get("walk", 6.0))) - (0.0 if hind else 1.5)
	_paw_sound(feet, surf, db, float(cfg.get("pitch", 1.0)) * (0.96 if hind else 1.05))
	if parent == null or not on_screen or not run or not hind:
		return
	if surf == "water":
		Vfx.splash(parent, feet, 0.2)
	elif n % 4 == 0:
		_low_dust(parent, feet, surf, 5.0, 0.3, -dir)

static func _paw_sound(at: Vector2, surf: String, db: float, pitch: float) -> void:
	if surf == "water":
		Audio.play_variant_at("step_water", 5, at, Audio.BUS_WORLD, db - 3.0, pitch * 1.35, 0.08)
	elif surf == "dirt":
		Audio.play_variant_at("trzosek_pad", 5, at, Audio.BUS_WORLD, db, pitch, 0.06)
	else:
		Audio.play_variant_at("trzosek_step", 5, at, Audio.BUS_WORLD, db, pitch * (1.15 if surf == "metal" else 1.0), 0.06)

## Trzosek hamuje albo zawraca w biegu (A4): zgrzyt pazurów i pył przed łapami, w stronę `way`, w którą jeszcze sunie. Lżejszy `skid`, bez wstrząsu.
static func scrape(parent: Node, feet: Vector2, surf: String, way: float, on_screen: bool) -> void:
	if surf == "water":
		Audio.play_variant_at("step_water", 5, feet, Audio.BUS_WORLD, -11.0, 0.9)
	elif surf == "dirt":
		Audio.play_variant_at("dig_gravel", 3, feet, Audio.BUS_WORLD, -15.0, 1.25, 0.06)
	else:
		Audio.play_variant_at("claw_scrape", 3, feet, Audio.BUS_WORLD, -15.0, 1.25 if surf == "metal" else 1.12, 0.07)
	if parent == null or not on_screen:
		return
	if surf == "water":
		Vfx.splash(parent, feet + Vector2(way * 6.0, 0.0), 0.5)
		return
	_low_dust(parent, feet + Vector2(way * 9.0, 0.0), surf, 8.0, 0.7, way)
	if surf == "dirt":
		Vfx.chips(parent, feet + Vector2(way * 8.0, 0.0), Vector2(way, -0.9).normalized(), (DUST["dirt"] as Color).darkened(0.45), 3, "chip", 70.0, Vector2(0.4, 0.8))

## Pazury Trzoska w deskach (L10): skrobnięcie i drzazgi za każdym pociągnięciem łapy, mocniej w ciosie (`big`), który liczy serwer. `low` — kopie pod
## deskami. Bez pyłu: obłoczek na wysokości desek zasłaniał pysk.
static func rake(parent: Node, at: Vector2, big: bool, low: bool, dir: float, on_screen: bool) -> void:
	Audio.play_variant_at("trzosek_rake", 5, at, Audio.BUS_WORLD, (-7.0 if big else -14.0) - (2.0 if low else 0.0), (0.92 if big else 1.06) * (0.9 if low else 1.0), 0.07)
	if parent == null or not on_screen:
		return
	Vfx.chips(parent, at + Vector2(-dir, 0.0), Vector2(-dir, 0.1 if low else -0.35).normalized(), Color(0.45, 0.34, 0.21), 5 if big else 2, "splinter", 90.0 if big else 55.0, Vector2(0.4, 1.0) if big else Vector2(0.3, 0.6))

## Pył Trzoska: niska, rzadka smuga na `half` px w obie strony, wleczona w stronę `way` (0 — rozchodzi się na boki). Obłoczek z jednego punktu
## (`_step_dust`) był przy tak lekkim zwierzęciu jednym szarym krążkiem. W wodzie bryzg.
static func _low_dust(parent: Node, feet: Vector2, surf: String, half: float, k: float, way: float) -> void:
	if surf == "water":
		Vfx.splash(parent, feet, 0.35 + 0.4 * k)
		return
	var dust: Color = DUST.get(surf, DUST["dirt"])
	var col := Color(dust.lightened(0.35), dust.a * (0.34 + 0.16 * k))
	Vfx.burst(parent, feet + Vector2(0.0, -1.5), col, int(round(8.0 + 10.0 * k)), 3.0, 10.0 + 22.0 * k, Vector2(way * 0.9, -0.35).normalized(), 30.0 if way != 0.0 else 85.0, -6.0,
		0.55 + 0.35 * k, Vector2(2.0, 4.2) * (0.8 + 0.3 * k), false, true, {"fade": true, "explosiveness": 0.8, "box": Vector2(half, 1.5)})

## Trzosek spada na ziemię: `side` — ciężko trafiony pada na bok (A6), bez niego ląduje ze skoku na łapach (A5). `k` 0..1 — siła; pył na obie strony.
static func thump(parent: Node, feet: Vector2, surf: String, cfg: Dictionary, k: float, side: bool, on_screen: bool) -> void:
	if side:
		Audio.play_at("land_hard", feet, Audio.BUS_WORLD, -8.0, 1.28 * randf_range(0.95, 1.05))
		Audio.play_variant_at("impact_flesh", 3, feet, Audio.BUS_WORLD, -13.0, 0.72, 0.05)
	else:
		Audio.play_at("land_hard", feet, Audio.BUS_WORLD, -19.0 + 7.0 * k, 1.5 * randf_range(0.95, 1.05))
	_paw_sound(feet, surf, float(cfg.get("db", -8.0)) + 3.0 * k, 0.9)
	if parent != null and on_screen:
		_low_dust(parent, feet, surf, 13.0 if side else 8.0, 0.4 + 0.6 * k, 0.0)

## Gracz trafiony szarżą (L2): głuchy łomot ciała o ciało i pył spod nóg Wołka (sam gracz ma swój krzyk, krew i wstrząs w `apply_hit`).
static func charge_hit(parent: Node, at: Vector2) -> void:
	Audio.play_variant_at("impact_hard", 3, at, Audio.BUS_WORLD, -1.0, 0.62, 0.05)
	Audio.play_variant_at("impact_flesh", 3, at, Audio.BUS_WORLD, -6.0, 0.7, 0.05)
	if parent != null:
		Vfx.dust(parent, at, 1.2)

## Para z nozdrzy (V3): blady, cieniowany obłoczek przed pyskiem — widać go tylko w świetle sceny (snop latarki, lampa), jak prawdziwy oddech w zimnie.
## `strength` 0,5 spoczynek … 1,5 zadyszka po szarży. `jet` 0 = obłoczek wisi przy pysku (jak dotąd), 1 = gęsty strumień wyrzucony rykiem (Rzeźnik).
static func breath(parent: Node, mouth: Vector2, dir: float, strength := 1.0, jet := 0.0) -> void:
	if parent == null:
		return
	Vfx.burst(parent, mouth, Color(0.78, 0.78, 0.76, 0.22 + 0.08 * strength), int(round(2.0 + 2.0 * strength)), 4.0 + 26.0 * jet, 12.0 + 8.0 * strength + 46.0 * jet,
		Vector2(dir, 0.25).normalized(), 25.0, -14.0, 0.9 + 0.3 * strength, Vector2(1.2, 2.4) * (0.8 + 0.3 * strength), false, true,
		{"fade": true, "explosiveness": 0.6})

## Ślepiec wpada na ścianę w szarży (raport Slepiec-AAA L1): łomot ciała i kości o mur, pył strząśnięty z lica ściany na wysokości barków
## i okruchy, które się po niej sypią. Pył z pionowego pasa, nie z jednego punktu (wyglądałby jak szara tarcza). `side` — strona ściany.
const SLAM_SHAKE := Vector2(1.6, 170.0)      ## siła, zasięg (px)
static func body_slam(parent: Node, feet: Vector2, side: float) -> void:
	Audio.play_variant_at("impact_flesh", 3, feet, Audio.BUS_WORLD, -2.0, 0.72, 0.05)
	Audio.play_variant_at("impact_hard", 3, feet, Audio.BUS_WORLD, -7.0, 0.85, 0.05)
	if parent == null:
		return
	var tree := parent.get_tree()
	var surf := surface(tree, feet)
	var col: Color = DUST["concrete"] if surf == "water" else DUST.get(surf, DUST["dirt"])
	var face := feet + Vector2(side * 7.5, -15.0)
	Vfx.burst(parent, face, col, 12, 6.0, 34.0, Vector2(-side, -0.25).normalized(), 55.0, 46.0, 1.0, Vector2(1.4, 3.0), false, true,
		{"fade": true, "explosiveness": 0.9, "box": Vector2(0.8, 10.0)})
	Vfx.burst(parent, face + Vector2(0.0, -4.0), col.darkened(0.4), 6, 30.0, 70.0, Vector2(-side, -0.6).normalized(), 60.0, 520.0, 0.55, Vector2(0.5, 1.1),
		false, true, {"mesh": "chip"})      # bryłki ciemniejsze od pyłu, dlatego nie `Vfx.chips`: ten bierze kolor bez przyciemnienia i okruchy były jaśniejsze od ściany
	_shake(tree, feet, SLAM_SHAKE)
