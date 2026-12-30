extends RefCounted
## Wybór celu [E] (pad: [B]) dla lokalnego gracza — jeden na klatkę fizyki (INTERACT_PLAN.md I1).
##
## Obiekty, które reagują na interakcję, są w grupie `interactables` i mają `interact_offer(me) -> Dictionary` (pusty słownik — teraz
## nic nie oferują). Lokalny gracz sam oferuje podnoszenie kolegi (player.gd). `update()` zbiera oferty i wybiera jedną: najpierw
## możliwe (`ok`), potem najwyższy priorytet, przy remisie mniejsza odległość, a gdy różnica odległości jest mniejsza niż FACING_TIE_PX —
## obiekt po stronie, w którą patrzy postać. Po utracie wybranej czynności nowa oferta jest tylko podpowiedzią do następnego naciśnięcia.
##
## Z wyniku czytają: obiekty (`pressed` / `held` — „czy [E] dotyczy właśnie mnie”), pasek akcji HUD (hud.gd) i znacznik celu w widoku 3D
## (interact_mark.gd). Serwer dalej sam sprawdza zasięg, życie i blokady — arbiter rozstrzyga tylko, czego chce lokalny gracz.
##
## Oferta (`offer()`): {"kind": Kind, "prio": int, "ok": bool, "muted": bool, "dist": float, "dx": float, "box": Rect2, "prog": float}
##   (opcjonalnie "pose": "kneel" | "work" — poza postaci przy trzymaniu [E], player.gd `work_pose`; bez klucza — „work”)
##   owner obsługuje ofertę. action_id rozróżnia czynności tego samego obiektu (taśma / stempel).
##   subject_id oznacza konkretny cel lokalny. Przez sieć wysyłamy identyfikatory graczy, nie identyfikatory instancji.
##   dist  odległość do gracza w px (remisy), dx — przesunięcie obiektu względem gracza w poziomie (strona przy remisie)
##   box   prostokąt obiektu w px świata (znacznik 3D); pusty — bez znacznika
##   prog  postęp przytrzymania 0..1 (−1 — brak paska)
##   (opcjonalnie "prog_state" — kto go posuwa, work_state.gd: ja / kolega / cofa się / stoi; bez klucza — ja)

enum Kind { PRESS, HOLD }

const GROUP := "interactables"
const FACING_TIE_PX := 4.0           ## przy różnicy odległości mniejszej niż tyle wygrywa obiekt po stronie spojrzenia

const REPRESS_S := 0.25              ## s trzymania klawisza, od których bezczynne [E] to pomyłka, a nie stuknięcie (`needs_repress`)

## Priorytety ofert (INTERACT_PLAN.md, tabela priorytetów). Jedno miejsce — dokumenty (CONTROLS.md) opisują tę tabelę.
const P_REVIVE := 100                ## podnoszenie kolegi, Mimik jako powalony kolega
const P_PUMP := 90                   ## pompowanie drezyny
const P_WEAPON := 80                 ## broń na ziemi, na stojaku, gablota
const P_TAPE := 70                   ## taśma odsłonięta w ścianie (K4b)
const P_PROP := 65                   ## stempel pod stropem (P2d)
const P_WORK := 60                   ## sejf, generator, barykada
const P_SEARCH := 50                 ## zwłoki
const P_STATION := 40                ## stanowiska kryjówki
const P_EXIT := 30                   ## tablica odprawy, drzwi strzelnicy

static var _frame := -1
static var _me: Node2D = null
static var _target: Node = null
static var _offer := {}
static var _down := false
static var _down_frame := 0         ## klatka fizyki, w której klawisz został wciśnięty
static var _active := {}            ## oferta zapamiętana na początku gestu
static var _serial := 0
static var _completed := -1         ## pojedyncze potwierdzenie do odebrania przez widok

## Testy: wymuszony stan klawisza (−1 — czytaj Input; 0/1 — puszczony / trzymany). Nie dotyczy `pressed` (just_pressed z Input).
static var sim_held := -1

## Oferta obiektu `node` dla gracza `me` (pomocnik do `interact_offer`). `box` — prostokąt obiektu w pikselach świata; widok 3D zastępuje go
## rzutem bryły modelu obiektu (view3d.gd `_target_box`), a obiekt bez modelu albo z `"fit": false` w ofercie (gablota: ramka na całą szafę)
## zostaje przy `box`.
static func offer(node: Node2D, me: Node2D, kind: int, prio: int, ok := true, box := Rect2(), prog := -1.0, dist := -1.0) -> Dictionary:
	var dx := node.global_position.x - me.global_position.x
	return {"owner": node, "action_id": prio, "subject_id": node.get_instance_id(),
		"kind": kind, "prio": prio, "ok": ok, "muted": not ok, "dist": absf(dx) if dist < 0.0 else dist,
		"dx": dx, "box": box, "prog": prog, "fit": true}

## Lokalny człowiek (właściciel postaci, nie bot) albo null.
static func local_player(tree: SceneTree) -> Node2D:
	if tree == null:
		return null
	for p in tree.get_nodes_in_group("players"):
		if not p.is_bot and p.is_multiplayer_authority() and not p.is_queued_for_deletion():
			return p
	return null

## Priorytety dotyczą nowego wyboru. Trwający gest sprawdzamy wcześniej w update().
static func choose(cands: Array, facing: float) -> int:
	var best := -1
	for pass_ok in [true, false]:
		for i in cands.size():
			var o: Dictionary = cands[i]["offer"]
			if bool(o["ok"]) != pass_ok:
				continue
			if best < 0 or _better(o, cands[best]["offer"], facing):
				best = i
		if best >= 0:
			return best
	return -1

static func _better(a: Dictionary, b: Dictionary, facing: float) -> bool:
	if int(a["prio"]) != int(b["prio"]):
		return int(a["prio"]) > int(b["prio"])
	var da := float(a["dist"])
	var db := float(b["dist"])
	if absf(da - db) < FACING_TIE_PX:
		var fa := signf(float(a["dx"])) == signf(facing)
		var fb := signf(float(b["dx"])) == signf(facing)
		if fa != fb:
			return fa
	return da < db

static func _is_held() -> bool:
	if sim_held >= 0:
		return sim_held == 1
	return Input.is_action_pressed("interact")

## Zbiera oferty i wybiera cel — raz na klatkę fizyki (kolejne wywołania w tej samej klatce zwracają wynik z pamięci).
static func update(tree: SceneTree, force := false) -> void:
	var f := Engine.get_physics_frames()
	if f == _frame and not force:
		return
	_frame = f
	_target = null
	_offer = {}
	_me = local_player(tree)
	var held := _is_held()
	var start := held and not _down
	_down = held
	if start:
		_down_frame = f
	if not held or _me == null or bool(_me.get("dead")):
		_active = {}
	if _me == null or bool(_me.get("dead")):
		return
	var wc = _me.get("weapons")
	var inspecting := wc != null and is_instance_valid(wc.get("inspect_item"))
	if inspecting or _me.get("grabbed") == true or _me.get("fp") != null or _me.get("station") not in [null, ""]:
		_active = {}
		return
	var cands: Array = []
	if _me.has_method("interact_offer"):
		var own: Dictionary = _me.interact_offer(_me)
		if not own.is_empty():
			own["owner"] = _me
			cands.append({"node": _me, "offer": own})
	for n in tree.get_nodes_in_group(GROUP):
		if n == _me or n.is_queued_for_deletion() or not n.has_method("interact_offer"):
			continue
		var o: Dictionary = n.interact_offer(_me)
		if not o.is_empty():
			cands.append({"node": n, "offer": o})
	var aim = _me.get("aim_dir")
	var facing := signf((aim as Vector2).x) if aim is Vector2 and absf((aim as Vector2).x) > 0.01 else 1.0
	var i := -1
	if not _active.is_empty():
		for j in cands.size():
			var o: Dictionary = cands[j]["offer"]
			if _matches_active(o):
				i = j
				break
		if i < 0:
			_active = {}
	if i < 0:
		i = choose(cands, facing)
	if i < 0:
		return
	_target = cands[i]["node"]
	_offer = cands[i]["offer"]
	if start and _can_hold(_offer):
		_serial += 1
		_active = _offer
	if not _active.is_empty():
		_offer["gesture"] = _serial

static func _matches_active(o: Dictionary) -> bool:
	return o.owner == _active.owner and o.action_id == _active.action_id and o.subject_id == _active.subject_id \
		and o.get("cost", 0) == _active.get("cost", 0) and _can_hold(o)

static func _can_hold(o: Dictionary) -> bool:
	return (bool(o.ok) and int(o.kind) == Kind.HOLD) or bool(o.get("alt_hold", false))

## Odczyt podczas budowania ofert — bez ponownego wejścia w update().
static func active_subject(owner: Node, action: int, fallback: Variant = null) -> Variant:
	if _active.get("owner") == owner and _active.get("action_id") == action:
		return _active.subject_id
	return fallback

## Sukces pochodzi z obiektu. Nie próbujemy odgadywać go ze zniknięcia paska postępu.
static func complete(owner: Node, action: int, repeat := false) -> void:
	if _active.get("owner") != owner or _active.get("action_id") != action:
		return
	_completed = _serial
	if not repeat:
		_active = {}

static func take_completion() -> int:
	var id := _completed
	_completed = -1
	return id

## Cel [E] lokalnego gracza w tej klatce albo null.
static func target(from: Node) -> Node:
	if from == null or not from.is_inside_tree():
		return null
	update(from.get_tree())
	return _target if is_instance_valid(_target) and _target.is_inside_tree() and not _target.is_queued_for_deletion() else null

## Oferta celu (kopia) albo {}.
static func current(from: Node) -> Dictionary:
	return _offer.duplicate() if target(from) != null else {}

## Czy `n` jest celem podpowiedzi (także niedostępnej).
static func is_target(n: Node) -> bool:
	return n != null and target(n) == n

## [E] wciśnięte w tej klatce i dotyczy `n` (oferta możliwa). Naciśnięcie czeka na krok fizyki, a menu otwarte przed nim wycina akcje gry
## (Settings.block_game_input): akcja bez zdarzeń nie należy już do gry i karta stanowiska otworzyłaby się pod menu.
static func pressed(n: Node) -> bool:
	return is_target(n) and bool(_offer.get("ok", false)) and Input.is_action_just_pressed("interact") and not InputMap.action_get_events("interact").is_empty()

## [E] trzymane i dotyczy `n` (oferta możliwa; cel trzymany nie zmienia się do puszczenia).
static func held(n: Node) -> bool:
	return is_target(n) and _active.get("owner") == n and int(_offer.kind) == Kind.HOLD and _is_held()

## [E] jest trzymane, ale nic nie robi: czynność się skończyła, cel się zmienił albo klawisz był wciśnięty wcześniej. Gest zaczyna się
## od naciśnięcia (`update`), więc trzeba puścić i przytrzymać jeszcze raz — pasek akcji mówi to zamiast zachęty (hud.gd `_hold_text`).
static func needs_repress(from: Node) -> bool:
	if target(from) == null or not _down or not _active.is_empty() or not bool(_offer.ok) or int(_offer.kind) != Kind.HOLD:
		return false
	return float(Engine.get_physics_frames() - _down_frame) / float(Engine.physics_ticks_per_second) >= REPRESS_S

## Oferta celu, który lokalny gracz właśnie trzyma [E] (rodzaj HOLD, możliwa), z węzłem pod "node" — albo {}. Z niej player.gd wybiera
## pozę pracy (`work_pose`) i stronę, w którą postać się zwraca (środek `box`).
static func held_offer(from: Node) -> Dictionary:
	var t := target(from)
	if t == null or not held(t):
		return {}
	var o := _offer.duplicate()
	o["node"] = t
	return o

## Czy trzymana czynność dotyczy `n`: obiekt, a przy ratowaniu ranny (oferta należy wtedy do ratującego, ranny jest w `subject_id`).
static func held_subject(n: Node) -> bool:
	var o := held_offer(n)
	return not o.is_empty() and int(o["subject_id"]) == n.get_instance_id()

## Testy i zmiana mapy: zapomina cel i blokadę.
static func reset() -> void:
	_frame = -1
	_me = null
	_target = null
	_offer = {}
	_active = {}
	_down = Input.is_action_pressed("interact")
	_down_frame = Engine.get_physics_frames()
	_completed = -1
	sim_held = -1
