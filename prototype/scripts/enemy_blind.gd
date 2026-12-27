extends "res://scripts/enemy_behavior.gd"
## Ślepiec (GDD §7.1): nie widzi, tylko słyszy. Idzie do źródła hałasu, po dojściu przeszukuje okolicę (`sweep`, `search` — dane rodzaju, obsługuje je rdzeń),
## a na głośny dźwięk szarżuje (mechanika „ślepiec słyszy", niżej). Dane w `enemy_defs.gd`: `lunge`.
##
## Szarża na dźwięk: głośne zdarzenie (≥ `lunge.noise`, np. rozgrzana M-83, strzelba, granat, krzyk) w `lunge.range` px po trasie sprawia, że obudzony Ślepiec staje
## na `lunge.wind` s (stan alert: odwraca się ku źródłu), a potem na `lunge.time` s pędzi `lunge.mult`× szybciej w stronę źródła — z błędem
## lokalizacji (`hear_error`) i bez sprawdzania drogi. Kontra: po głośnym strzale zejść z miejsca (szarża leci tam, gdzie był dźwięk), kucnąć albo strzelać cicho.
## Cooldown `lunge.cd` s; brak pola `lunge` = rodzaj bez szarży.
##
## Ściana (raport Slepiec-AAA L1): rozpędzony nie widzi muru, więc wpada na niego i stoi ogłuszony `lunge.crash` s (`_sp` 4, jak Wołek). Hałas tuż przy
## ścianie (do `lunge.overrun` px za źródłem) też kończy się uderzeniem: nie wyhamuje. Wabik rzucony pod mur to nagroda dla gracza.

const CRASH_RUN := 12.0      ## px rozbiegu, od których dotknięcie ściany jest uderzeniem (przy krótszym tylko staje)
const CRASH_H := 20.0        ## px nad stopami: przeszkoda musi sięgać piersi; na stopniu o kafel (16 px) tylko staje i przeskakuje go jak dotąd
const CRASH_HOLD := 0.12     ## s przyciśnięty do ściany, zanim się od niej odbije: dłonie muszą na niej leżeć wcześniej (enemy3d.gd `CRASH_IN` 0,10)
const CRASH_BOUNCE := 70.0   ## px/s odbicia od ściany (przy CRASH_BRAKE ok. 6 px)
const CRASH_BRAKE := 420.0
const STOP := 10.0           ## px od środka gracza, w których staje w walce (zasięg pazurów 14)
const NEAREST := 8.5         ## px: bliżej ustępuje krok w tył, przodem do gracza (po szarży stawał w nim, L2)
const BACK_V := 45.0
const PAIR_ROOM := 3.8        ## px: drugi Ślepiec przy tym samym graczu staje o tyle dalej (wciąż w zasięgu pazurów), żeby dwa ciała nie zlały się w jedno (A6)
const PAIR_LOOK := 0.2       ## s między sprawdzeniami, czy ktoś już tam stoi
const HARK := 0.25           ## s: po cichym dźwięku staje i podnosi głowę, zanim ruszy
const HARK_GAP := 1.5        ## s: następny taki przystanek najwcześniej po tylu
const LISTEN := 0.85         ## s nasłuchu w miejscu przed każdym zawróceniem w przeszukiwaniu, a na prostej co SEEK_LEG s marszu…
const SEEK_LEG := 2.8
const SEEK_V := 1.6          ## …marsz jest o tyle szybszy, że w całym przeszukiwaniu obejdzie tyle samo co bez postojów
const TURN_T := 0.30         ## s zwrotu w miejscu (enemy3d.gd SPEC `turn_time`); w marszu nigdy nie idzie tyłem ani bokiem
const PACE_T := 0.10         ## s rozpędu i hamowania w marszu
const PACE_BRAKE := 800.0    ## px/s²: staje po zgubieniu śladu (dalej tak samo hamuje go rdzeń, `holds_still`)
const SLOW := 8.0            ## px/s: odwraca się, dopiero gdy prawie stoi
const COIL_BRAKE := 1000.0   ## px/s²: zapowiedź szarży zaczęta w marszu hamuje o tyle mocniej, żeby zdążył się odwrócić do źródła
const LOST := 1.3            ## s: skończył szukać na niczym — stoi z opadającą głową, zanim wróci do domu
const Layers := preload("res://scripts/layers.gd")
const Mind := preload("res://scripts/blind_motion.gd").Mind
const AIM_LOCK := 0.16       ## s przed kontaktem zwrot już stoi (tyle trwa obrót modelu, enemy3d.gd TURN_TIME): kto przebiegnie za plecy, nie obrywa tyłem
const PRESS := 0.21          ## s zamachu po szarży, przez które jeszcze pędzi za graczem (`before_slide`)…
const BRAKE := 0.12          ## …ale hamuje najpóźniej tyle s przed kontaktem (krótki zamach na HARD)
const STOP_A := 1100.0       ## px/s²: szarża hamuje przed źródłem dźwięku (ok. 13 px, 0,15 s) zamiast stanąć w jednej klatce; nigdy nie sięga dalej niż dawniej
const REGAIN_A := 3400.0     ## px/s²: wyczuł kogoś w trakcie hamowania — znów nabiera pędu przez kilka klatek, nie w jednej
const STOP_V := 30.0         ## px/s: tak dochodzi ostatni piksel
const PRESS_STILL := 0.10    ## s w miejscu przed graczem, po których pęd szarży przepada (kto odejdzie wcześniej, tego dalej dogania jego prędkością)
const LEVEL_DY := 20.0       ## px różnicy wysokości, do których pilnuje odstępu
const PREY_NEAR := 24.0      ## px: dalej pazury i tak nikogo nie dosięgną
const HURT_LEAD := 90.0      ## px w stronę strzału, gdzie szuka trafiony bez śladu (L4)

const EnemyFx := preload("res://scripts/enemy_fx.gd")
const EnemyDefs := preload("res://scripts/enemy_defs.gd")

var hark_t := 0.0            ## s przystanku po usłyszeniu
var hear_n := 0              ## licznik usłyszanych dźwięków (0–3, dla obrazu), strona i piętro ostatniego
var hear_way := 1.0
var hear_up := 0
var _hark_cd := 0.0
var lost_t := 0.0            ## s postoju po zgubieniu śladu
var _sought := false         ## w poprzednim tiku przeszukiwał
var _stop_t := 0.0           ## s postoju w marszu: nasłuch i zwrot
var _walk_t := 0.0           ## s marszu bez przystanku
var _go := 0.0               ## 0–1: rozpęd marszu
var _pace_v := 0.0           ## px/s z ostatniego tiku marszu
var _paced := false          ## zwrotem rządzi `_pace`, nie przesunięcie ciała (odrzut od kuli nie obraca go tyłem)
var _pausing := false        ## stoi i nasłuchuje w przeszukiwaniu
var _listens := false        ## ten postój to nasłuch (przed zwrotem), nie sam zwrot
var crash_t := 0.0           ## s ogłuszenia po uderzeniu w ścianę (`_sp` 4)
var lunge_from := 0.0        ## x początku szarży
var _room := 0.0             ## px ustąpione drugiemu Ślepcowi (0 albo PAIR_ROOM)
var _room_t := 0.0
var _press_v := 0.0          ## px/s szarży, którą zamach jeszcze niesie (0 = zwykły zamach w miejscu)
var _press_still := 0.0
var slams := 0               ## ile razy na tym komputerze zagrało uderzenie (test sieci: raz u patrzącego, wcale u dołączającego w trakcie ogłuszenia)
var _seen := -1              ## klient: `net_bits` w chwili, którą pokazuje obraz (−1 = jeszcze nic)
var _said := -1              ## `net_bits`, dla których głosy już zagrały (−1 = jeszcze nic: dołączający nie słyszy starych zdarzeń)
var _cried := -1             ## licznik trafień, dla którego zagrał ból
var _winding := false        ## zamach z ostatniej klatki i licznik ciosów z jego początku
var _wound_seq := 0
var _rush_t := 0.0
var _click_t := 0.0          ## s, przez które klik i ból czekają na swoją chwilę (`present`)
var _cry_t := 0.0
var _throat := "off"         ## „off” (śpi), „dead” albo „on”
var _first := -1             ## klient: `net_bits` z pierwszej paczki, na czas, gdy `_seen` jeszcze nie ma
var lunge_wind := 0.0        ## s zapowiedzi szarży (stan Ai.ALERT: staje i odwraca się ku źródłu)
var lunge_t := 0.0           ## s trwania szarży (stan Ai.LUNGE: pędzi w stronę źródła dźwięku)
var lunge_dir := 1.0
var _regain := false         ## wraca do pełnej prędkości po przerwanym hamowaniu
var skids := false           ## szarża właśnie hamuje (poza, `Mind.SKID`)
var _hand := ""              ## ręka bieżącego zamachu w obrazie: ustalona na jego początku
var _claws := [0, 0]         ## trafienia prawą i lewą dłonią od ostatniego restartu (0–3): krew na pazurach w obrazie (enemy3d.gd `claw_gore`)
var _life := 0               ## licznik restartów (0–3): żywy po restarcie nie przechodzi przez `revive`, a rany mają zniknąć
var _odd := false            ## klient: parzystość ciosów z serwera (bit 11), dopóki sam żadnego nie widział
var lunge_pos := Vector2.ZERO ## dokąd (z błędem lokalizacji) leci szarża
var lunge_cd := 0.0

func reset() -> void:
	lunge_wind = 0.0
	lunge_t = 0.0
	lunge_cd = 0.0
	crash_t = 0.0
	_press_v = 0.0
	_press_still = 0.0
	_room = 0.0
	_room_t = 0.0
	_seen = -1
	hark_t = 0.0
	_hark_cd = 0.0
	lost_t = 0.0
	_sought = false
	_stop_t = 0.0
	_walk_t = 0.0
	_go = 0.0
	_pace_v = 0.0
	_paced = false
	_pausing = false
	_listens = false
	skids = false
	_regain = false
	_claws = [0, 0]
	_life = (_life + 1) % 4
	_hand = ""
	_first = -1
	_hush(THROAT)                              # restart misji ucisza też głos, którego `present` nie zdążył zobaczyć
	_said = -1
	_cried = -1
	_winding = false
	_rush_t = 0.0
	_click_t = 0.0
	_cry_t = 0.0
	_throat = "off"
	e._voiced_winding = false

func tick_prelude(delta: float) -> void:
	tick_lunge(delta)
	_hark_cd = maxf(0.0, _hark_cd - delta)
	hark_t = maxf(0.0, hark_t - delta)
	lost_t = maxf(0.0, lost_t - delta)
	if _busy():
		hark_t = 0.0
	if e._has_lead or _busy():
		lost_t = 0.0

## Walczy, szarżuje albo leży ogłuszony: cichy dźwięk ani go nie zatrzyma, ani nie odwróci mu głowy.
func _busy() -> bool:
	return e._target != null or e._claw_wall != null or lunge_wind > 0.0 or lunge_t > 0.0 or e._windup > 0.0 or e._sp != 0

func on_wake() -> void:
	if e._has_lead:
		_note(e._last_known)

## Usłyszał: obraz podnosi głowę w stronę dźwięku, a on na chwilę staje.
func _note(lead: Vector2) -> void:
	if _busy():
		return
	hear_n = (hear_n + 1) % 4
	var d: Vector2 = lead - e.global_position
	if absf(d.x) > 1.0:
		hear_way = signf(d.x)
	hear_up = 0 if absf(d.y) < LEVEL_DY else (1 if d.y < 0.0 else -1)
	if _hark_cd <= 0.0:
		_hark_cd = HARK_GAP
		hark_t = HARK

## Marsz bez celu (do dźwięku, w przeszukiwaniu, do domu): idzie tylko tam, gdzie patrzy. By zawrócić, hamuje, odwraca się w miejscu i dopiero rusza;
## w przeszukiwaniu najpierw jeszcze nasłuchuje. Do rundy 1 krytyka zawracał w jednej klatce i przez 0,3 s szedł tyłem, a stopy jechały po ziemi.
func _pace(delta: float) -> void:
	var seeks: bool = e._has_lead and e._search_t > 0.0 and e._target == null
	if _sought and not e._has_lead and not _busy():
		lost_t = LOST
		e.velocity.x = move_toward(_pace_v, 0.0, PACE_BRAKE * delta)      # rdzeń dał jeszcze krok szukania: kto już stał, dostawał szarpnięcie w środku zwrotu
	_sought = seeks
	_pausing = false
	_paced = false
	if _busy() or e._panic > 0.0 or e._alert > 0.0 or e._claw_wall != null or not e.is_on_floor() or e.velocity.y < 0.0:
		_stop_t = 0.0
		_walk_t = 0.0
		_go = 1.0
		_pace_v = e.velocity.x
		if e._target != null:
			skids = false                              # wyczuł kogoś zaraz po hamowaniu: po walce nie staje jeszcze raz na nasłuch
		return
	_paced = true
	if hark_t > 0.0 or lost_t > 0.0:
		_stop_t = 0.0
		_walk_t = 0.0
		_go = 0.0
		if hark_t > 0.0 and absf(e.velocity.x) < SLOW and hear_way != e._facing:
			e._facing = hear_way
			hark_t = maxf(hark_t, TURN_T)
		return
	var way := signf(e.velocity.x)
	if skids:                                          # wyhamował szarżę i nikogo nie wyczuł: staje tam i nasłuchuje, dopiero potem szuka dalej
		skids = false
		_walk_t = SEEK_LEG if seeks else 0.0
		_go = clampf(absf(_pace_v) / maxf(absf(e.velocity.x) * SEEK_V, 1.0), 0.0, 1.0)
	if way == 0.0:
		_walk_t = 0.0
		_go = 0.0
		_pace_v = 0.0
		return
	if _stop_t <= 0.0:
		_listens = seeks and (_walk_t > 1.0 if way != e._facing else _walk_t >= SEEK_LEG)
		if way != e._facing:
			_stop_t = TURN_T + (LISTEN if _listens else _go * PACE_T)
			if e.is_on_wall():
				_go = 0.0                              # już stoi; rozpęd w mur obracałby kierunek szukania co tik (`_sweep`)
		elif _listens:
			_stop_t = LISTEN
	if _stop_t > 0.0:
		_stop_t -= delta
		_walk_t = 0.0
		_pausing = seeks and _listens
		_go = move_toward(_go, 0.0, delta / PACE_T)
		if _stop_t <= TURN_T and _go <= 0.0 and way != e._facing:
			e._facing = way
			_stop_t = TURN_T                           # cały zwrot, także gdy kierunek zmienił się dopiero pod koniec postoju
			_listens = false
			_pausing = false
	else:
		_walk_t += delta
		_go = move_toward(_go, 1.0, delta / PACE_T)
	e.velocity.x = e._facing * absf(e.velocity.x) * _go * (SEEK_V if seeks else 1.0)
	_pace_v = e.velocity.x

## Zwrot z marszu daje `_pace`; w pogoni i szarży, jak u innych, przesunięcie ciała.
func heading(dx: float) -> float:
	return 0.0 if _paced else super.heading(dx)

## W zapowiedzi szarży stoi i patrzy na źródło; po cichym dźwięku staje na HARK s, po zgubieniu śladu na LOST s.
func holds_still() -> bool:
	return lunge_wind > 0.0 or e._target == null and (hark_t > 0.0 or lost_t > 0.0)

func derive_mid() -> int:
	if lunge_wind > 0.0:
		return e.Ai.ALERT
	if lunge_t > 0.0:
		return e.Ai.LUNGE
	return -1

## Szarża: pędzi w stronę źródła (z błędem lokalizacji), nie sprawdzając drogi; kończy po czasie albo za źródłem; na styku z graczem bije.
func drive(delta: float, target: Node2D, speed: float) -> bool:
	if lunge_t > 0.0:
		var full := speed * float((e._def.get("lunge", {}) as Dictionary).get("mult", 2.0))
		var v := full
		if target == null:
			v = _brake(speed, full)
		elif skids or _regain:
			# do końca szarży zdąży zejść do prędkości pościgu; pełny pęd na kilku ostatnich pikselach kończył się skokiem 168 → 70 px/s w kroku
			var left := maxf((lunge_pos.x - e.global_position.x) * lunge_dir, 0.0)
			var top := minf(sqrt(speed * speed + 2.0 * STOP_A * left), speed + STOP_A * maxf(lunge_t, 0.0))
			v = minf(minf(full, top), maxf(absf(e.velocity.x), STOP_V) + REGAIN_A * delta)
		_regain = target != null and v < full
		skids = target == null and v < full * 0.95
		e.velocity.x = lunge_dir * v
		if target != null:
			e._try_begin_attack(target)
			if e._windup > 0.0:
				lunge_t = 0.0                      # dopadł gracza: szarża przechodzi w zamach z biegu, przed nim, nie przez niego (`before_slide`)
				_press_v = e.velocity.x
				_press_still = 0.0
		return true
	return false

## Prędkość szarży, która nikogo jeszcze nie wyczuła: hamuje tak, żeby stanąć na źródle dźwięku, a pod koniec czasu schodzi do marszu. Mur tuż
## przed nim (także za źródłem, do `overrun`) — nie wyhamuje.
func _brake(speed: float, full: float) -> float:
	var left := maxf((lunge_pos.x - e.global_position.x) * lunge_dir, 0.0)
	var v := minf(sqrt(2.0 * STOP_A * left), speed * 0.85 + STOP_A * lunge_t)
	var wall := maxf(minf(left, 16.0) + float((e._def.get("lunge", {}) as Dictionary).get("overrun", 0.0)), 16.0)
	if v >= full or _wall_within(minf(wall, full * lunge_t + 1.0)):      # do muru, do którego nie zdąży dobiec, hamuje jak zwykle
		return full
	return maxf(v, STOP_V)

## Bije na zmianę prawą i lewą. Licznik ciosów rośnie dopiero w chwili ciosu, więc zamach i cios to zawsze ta sama ręka. Klient dostaje go z ciosem,
## a kto dołączył w trakcie walki, ma do pierwszego ciosu samą parzystość z migawki.
func attack_action() -> String:
	return "claw_l" if (_odd if e.visual_attack_seq == 0 else e.visual_attack_seq % 2 == 1) else "claw"

## Cios jak w rdzeniu, a gdy zabrał zdrowie, dłoń zostaje we krwi. Rozstrzyga serwer: zgadywanie z odległości w obrazie gubiło cios powalający
## i trafienia z 14–20 px, a brudziło pazury po ciosie w nietykalnego. Zdrowie gracza z innego komputera zna jego właściciel, więc tam liczy się trafienie.
func strike(pp: Node2D) -> bool:
	if pp == null or not e.hit_lands(pp):
		return false
	var had: int = pp.hp
	pp.deliver_hit(e._scaled_damage(int(e._def["damage"])), e.global_position, e.kind)
	if pp.hp < had or not pp.is_multiplayer_authority():
		var k := 1 if String(e.visual_attack_action).ends_with("_l") else 0
		_claws[k] = mini(_claws[k] + 1, 3)
	return true

## Trafiony w zapowiedzi szarży nie stoi (zapowiedź przerwana).
func on_damaged() -> void:
	lunge_wind = 0.0

## Trafiony, gdy nic nie robi (wraca do domu, stoi bez śladu): rusza tam, skąd przyszedł ból, z błędem jak przy cichym dźwięku. Bez tego kula bez
## hałasu go nie obchodziła i po chwili zasypiał (L4). Broń gracza i tak hałasuje, więc zwykłego strzału to nie zmienia.
func took_hit(info: Dictionary, _dmg: float) -> void:
	if e.hp <= 0.0 or not e.active or e._target != null or e._has_lead or e._sp != 0 or lunge_t > 0.0 or bool(info.get("silent", false)):
		return
	var way := signf((info.get("dir", Vector2.ZERO) as Vector2).x)
	if way != 0.0:
		e._lead_at(e._heard_pos(e.global_position - Vector2(way * HURT_LEAD, 0.0), HURT_LEAD, float(e._def["hear"]), e.MIN_WAKE_NOISE))

## Ogłuszony przy ścianie: odbija się od niej i stoi.
func tick_phase(delta: float, _target: Node2D) -> bool:
	if e._sp != 4:
		return false
	var pinned := crash_t > _crash_dur() - CRASH_HOLD
	crash_t -= delta
	if pinned:
		e.velocity.x = -lunge_dir * CRASH_BOUNCE if crash_t <= _crash_dur() - CRASH_HOLD else 0.0
	else:
		e.velocity.x = move_toward(e.velocity.x, 0.0, CRASH_BRAKE * delta)
	if crash_t <= 0.0:
		crash_t = 0.0
		e._sp = 0
	return true

func after_slide() -> void:
	if lunge_t > 0.0 and e._windup <= 0.0 and _hit_wall():
		_crash()

## Czy szarża właśnie wpadła na ścianę: styk z przodu, po rozbiegu i na wysokości piersi (stopień o kafel to nie ściana).
func _hit_wall() -> bool:
	if _crash_dur() <= 0.0 or absf(e.global_position.x - lunge_from) < CRASH_RUN:
		return false
	for i in e.get_slide_collision_count():
		var c: KinematicCollision2D = e.get_slide_collision(i)
		if c.get_normal().x * lunge_dir > -0.7:
			continue
		var col := c.get_collider() as Node
		if col != null and not col.is_in_group("players") and not col.is_in_group("enemies"):
			return _wall_within(3.0)
	return false

## Ściana (także przegroda i krata) na wysokości piersi, najwyżej `px` przed przodem ciała w kierunku szarży.
func _wall_within(px: float) -> bool:
	var from: Vector2 = e.global_position + Vector2(0.0, -CRASH_H)
	var to := from + Vector2(lunge_dir * ((e._def["size"] as Vector2).x * 0.5 + px), 0.0)
	return not e.get_world_2d().direct_space_state.intersect_ray(PhysicsRayQueryParameters2D.create(from, to, Layers.WALL)).is_empty()

## Uderzenie: bez hałasu w NoiseMgr — nie ściąga reszty hordy ani nie uruchamia jego własnej szarży.
func _crash() -> void:
	lunge_t = 0.0
	crash_t = _crash_dur()
	e._sp = 4
	e._facing = lunge_dir
	e.velocity.x = 0.0
	_slam_fx()

func _crash_dur() -> float:
	return float((e._def.get("lunge", {}) as Dictionary).get("crash", 0.0))

## Stan dla klientów: bit 0 — ogłuszony po uderzeniu, bit 1 — pędzi (poza szarży), bity 2–4 — `Mind`, 5–6 — licznik usłyszanych dźwięków, 7 — źródło
## po prawej, 8–9 — piętro źródła + 1, 10 — patrzy w prawo, 11 — następny cios lewą ręką, 12–13 i 14–15 — krew na prawej i lewej dłoni, 16–17 — licznik restartów.
func net_bits() -> int:
	return (1 if e._sp == 4 else 0) | (2 if _charging() else 0) | (mind() << 2) | (hear_n << 5) | ((1 if hear_way > 0.0 else 0) << 7) | ((hear_up + 1) << 8) \
			| ((1 if e._facing > 0.0 else 0) << 10) | ((e.visual_attack_seq % 2) << 11) | (_claws[0] << 12) | (_claws[1] << 14) | (_life << 16)

func mind() -> int:
	if not e.alive or not e.active or e._sp != 0:
		return Mind.REST
	if lunge_wind > 0.0:
		return Mind.COIL
	if lunge_t > 0.0 and skids and e._target == null and not e.winding:
		return Mind.SKID
	if e._target != null or e.winding or lunge_t > 0.0:
		return Mind.FIGHT
	if not e._has_lead:
		return Mind.REST
	if _pausing:
		return Mind.HARK
	return Mind.SEEK if e._search_t > 0.0 else Mind.GO

func apply_net_bits(bits: int) -> void:
	_odd = bits & 2048 != 0
	if _first < 0:
		_first = bits

## Stan, który pokazuje obraz. Dołączający ma przez pierwsze ok. 0,1 s tylko stan z pierwszej paczki i trzyma go: branie świeżych paczek pokazywało
## ogłuszenie, potem cofnięcie do szarży z bufora i drugie ogłuszenie.
func _view_bits() -> int:
	if _seen >= 0:
		return _seen
	return _first if _first >= 0 else net_bits()      # serwer nie ma ani `_seen`, ani `_first`

## U klienta obraz jest ok. 0,1 s za serwerem, czyli przy szarży 17 px przed ścianą. Uderzenie, pył i pozy czekają więc na obraz pozycji.
func apply_pose_bits(bits: int) -> void:
	var hit := bits & 1 != 0 and _seen >= 0 and _seen & 1 == 0
	_seen = bits
	if hit:
		_slam_fx()

## Serwer liczy z zegara szarży, nie z `_ai`: paczka wychodzi przed przeliczeniem stanu i niosła szarżę razem z ogłuszeniem.
func _charging() -> bool:
	return e.alive and e._sp == 0 and not e.winding and (lunge_t > 0.0 if NoiseMgr.is_server() else e._ai == e.Ai.LUNGE)

## Głosy z tego, co pokazuje obraz (raport Slepiec-AAA S1–S3): start szarży, klik nasłuchu, ból. U każdego lokalnie i bez hałasu w NoiseMgr.
## Jedno gardło: nowy głos urywa poprzedni (`speak`), a przerwany zamach, pobudka, śmierć i restart misji uciszają to, co jeszcze gra. Zapowiedź
## szarży i zamach grają u klienta od razu z paczki, a start szarży i klik czekają na obraz (do 0,25 s później), więc spóźnione nie mogą ich urwać:
## klik czeka na ciszę, ból na koniec zapowiedzi, a start szarży ustępuje trwającemu zamachowi.
const THROAT := ["attack", "alert", "charge", "click", "hurt", "death", "sleep"]
const RUSH_T := 0.45                        ## s: tyle wrzasku na starcie szarży ból nie urywa
const RUSH_OUT := 0.15                       ## s: tyle wrzask gaśnie, gdy szarża się skończyła
const CLICK_WAIT := 0.5                      ## s: tyle klik czeka na ciszę
const CRY_WAIT := 0.2                        ## s: tyle ból czeka, aż klient dowie się, że trafienie przerwało zapowiedź
const CLICKS := [Mind.GO, Mind.SEEK, Mind.HARK]
func present(delta: float) -> void:
	_rush_t = maxf(0.0, _rush_t - delta)
	if _first < 0 and not NoiseMgr.is_server():
		return                                   # przed pierwszą paczką nic nie wiadomo; stan domyślny robił z niej „nowe” zdarzenia
	var bits := _view_bits()
	var on: bool = e.alive and e.active
	var now := (bits >> 2) & 7
	if _said >= 0 and on:
		var was := (_said >> 2) & 7
		if bits & 2 == 0 and _said & 2 != 0:
			_rush_t = 0.0                            # ogłuszony na ścianie: ból już słychać
			_hush(["charge"], RUSH_OUT)              # po krótkiej szarży stał i nasłuchiwał z własnym wrzaskiem, więc klik nie doczekał ciszy
		if bits & 2 != 0 and _said & 2 == 0:
			if not e.winding:
				e._voice("charge")
				_rush_t = RUSH_T
		elif now in CLICKS and ((bits >> 5) & 3 != (_said >> 5) & 3 or now == Mind.HARK and was != Mind.HARK):
			_click_t = CLICK_WAIT
		elif was == Mind.COIL and now != Mind.COIL and bits & 2 == 0 and not _coiling():
			_hush(["alert"])                       # trafiony w zapowiedzi: szarży nie będzie, więc klekot cichnie
	_said = bits
	if _winding and not e.winding and e.visual_attack_seq == _wound_seq:
		_hush(["attack"])
	if e.winding and not _winding:
		_wound_seq = e.visual_attack_seq
	_winding = e.winding
	var hits: int = e.hit_seq if NoiseMgr.is_server() else e._view_hit_seq
	if _cried >= 0 and hits != _cried:
		_cry_t = CRY_WAIT
	_cried = hits
	if _cry_t > 0.0:
		_cry_t -= delta
		if not on or e.winding or _rush_t > 0.0:
			_cry_t = 0.0                           # ból nie zagłusza zamachu ani początku szarży: to one mówią graczowi, kiedy uciekać
		elif not _coiling():
			_cry_t = 0.0
			e._voice("hurt")
	if _click_t > 0.0:
		_click_t -= delta
		if not on or not now in CLICKS or e.winding or _coiling():
			_click_t = 0.0
		elif not _speaking():
			_click_t = 0.0
			e._voice("click")
	var st := "dead" if not e.alive else ("on" if e.active else "off")
	if st != _throat:
		if st == "off":
			_hush(THROAT)
		elif _throat == "off":
			_hush(["sleep"])
		_throat = st

func own_throat() -> bool:
	return true

## Głos, którego i tak nie będzie (odstęp rodziny), niczego nie urywa: seria z M-83 gasiła skrzek po pierwszej kuli. Śmierć ucisza zawsze: z dwóch
## zabitych jednym granatem drugi wrzeszczał dalej ze zwłok.
func speak(event: String) -> bool:
	if not THROAT.has(event):
		return true
	var plays: bool = Audio.gap_ok(_fam(event))
	if plays or event == "death":
		_hush(THROAT)
	return plays

func _fam(event: String) -> String:
	var v: Array = EnemyDefs.voice(String(e.kind), event)
	return String(v[0]) if not v.is_empty() else ""

## Zapowiada szarżę: serwer z zegara, klient ze stanu z paczki (tak samo jak głos `alert`).
func _coiling() -> bool:
	return e.alive and (lunge_wind > 0.0 if NoiseMgr.is_server() else e._ai == e.Ai.ALERT)

## Czy z tego gardła coś słychać.
func _speaking() -> bool:
	return THROAT.any(func(ev: String) -> bool: return Audio.owner_plays(_fam(ev), e.get_instance_id()))

func _hush(events: Array, secs := 0.08) -> void:
	for ev: String in events:
		if ev != "alert" or not _pass_alert():
			Audio.fade_voices(_fam(ev), secs, e.get_instance_id())

## Para zapowiada szarżę jednym klekotem, bo słyszy ten sam strzał, a rodzina ma odstęp 100 ms. Gdy ten, do którego klekot należy, zamilknie,
## przejmuje go drugi: inaczej szykowałby się dalej w ciszy.
func _pass_alert() -> bool:
	var fam := _fam("alert")
	if not Audio.owner_plays(fam, e.get_instance_id()):
		return false
	for o: Node in e.get_tree().get_nodes_in_group("enemies"):
		if o != e and o.get("kind") == e.kind and o._beh._coiling() and not Audio.owner_plays(fam, o.get_instance_id()):
			Audio.hand_over(fam, e.get_instance_id(), o.get_instance_id(), o.global_position)
			return true
	return false

func on_exit() -> void:
	_hush(THROAT)

func contact_voice() -> String:
	return "claw"

## Charkot narasta do chwili ciosu, więc idzie w tempie zamachu, który na każdym poziomie trudności trwa inaczej.
func windup_rate() -> float:
	var real := float(e.view_info().get("windup_duration", 0.0))
	return clampf(float(e._def["windup"]) / real, 0.75, 1.35) if real > 0.0 else 1.0

## Odgłos i pył uderzenia: serwer od razu, klient z `apply_pose_bits`.
func _slam_fx() -> void:
	slams += 1
	EnemyFx.body_slam(e.get_parent(), e.global_position, lunge_side())

## Strona ściany: serwer zna kierunek szarży, klient zwrot z chwili, którą pokazuje obraz (ogłuszony stoi przodem do muru).
func lunge_side() -> float:
	return lunge_dir if NoiseMgr.is_server() else view_facing()

## Ogłuszony nie odwraca się, choć odbicie niesie go w tył; w ostatniej chwili zamachu (AIM_LOCK) też już nie: cios idzie tylko przed siebie (`front_only`).
## W zapowiedzi szarży zwrot daje `before_slide`: hamowanie z marszu obracało go z powrotem tyłem do źródła na całą zapowiedź.
func holds_facing() -> bool:
	return e._sp == 4 or lunge_wind > 0.0 or e.winding and e._windup <= AIM_LOCK

## Zwrot modelu daje zawsze serwer: odstęp (STOP), krok w tył i odbicie od ściany nie mogą go obracać. Klient bierze go z chwili, którą pokazuje obraz
## (`_view_bits`): zwrot z paczki jest ok. 0,1 s wcześniej i obracał go, gdy na obrazie jeszcze szedł albo biegł w drugą stronę.
func view_facing() -> float:
	return 1.0 if _view_bits() & 1024 != 0 else -1.0

## Patrzy na tego, kogo bije: drugi gracz, bliższy w trakcie zamachu, odwracał go od celu i cios (`front_only`) nie trafiał żadnego.
func look_at_point() -> Vector2:
	var t: Variant = e._windup_target if e.winding else e._target      # Variant: gracz mógł właśnie wyjść z sesji
	if lunge_t <= 0.0 and is_instance_valid(t):
		return t.global_position
	return Vector2(INF, INF)

func stop_gap() -> float:
	return STOP + _room

## Czy bliżej tego samego gracza, po tej samej stronie, stoi już inny Ślepiec.
func _mate_ahead(t: Node2D, side: float, gap: float) -> bool:
	for o: Node in e.get_tree().get_nodes_in_group("enemies"):
		if o == e or o.get("kind") != e.kind or not o.alive or o._target != t:
			continue
		var g: float = (t.global_position.x - o.global_position.x) * side
		if g > 0.0 and absf(o.global_position.y - e.global_position.y) < LEVEL_DY and (g < gap - 0.5 or g < gap + 0.5 and o.get_instance_id() < e.get_instance_id()):
			return true
	return false

## Odstęp od gracza na tym samym poziomie: nie wchodzi w niego z rozpędu, a gdy już jest za blisko, robi krok w tył (o ile ma gdzie stanąć).
func before_slide(delta: float) -> void:
	_pace(delta)
	if lunge_wind > 0.0:
		e.velocity.x = move_toward(e.velocity.x, 0.0, COIL_BRAKE * delta)
		if absf(e.velocity.x) < SLOW:
			_aim()
	var t: Variant = e._windup_target if e.winding else e._target      # Variant: gracz mógł właśnie wyjść z sesji
	if not is_instance_valid(t) or not e.is_on_floor():
		return
	var d: Vector2 = t.global_position - e.global_position
	if absf(d.y) > LEVEL_DY:
		return
	var side: float = signf(d.x) if d.x != 0.0 else e._facing
	var gap := absf(d.x)
	_room_t -= delta
	if _room_t <= 0.0:
		_room_t = PAIR_LOOK
		_room = PAIR_ROOM if gap < 40.0 and _mate_ahead(t, side, gap) else 0.0
	var nearest := NEAREST + _room
	# Zamach z szarży: do 1.7.970 przebiegał przez gracza i bił go z drugiej strony. Teraz zostaje za nim, więc uciekającego dogania przez PRESS s
	# (dobrane tak, żeby liczba trafień i chwila pierwszego u odchodzącego gracza zostały jak dawniej na każdym poziomie trudności)
	_press_still = _press_still + delta if gap <= nearest + 0.05 else 0.0
	if not e.winding or e._windup <= BRAKE or e._windup_duration - e._windup >= PRESS or _press_still > PRESS_STILL:
		_press_v = 0.0                             # stanął przed graczem: nie zrywa się drugi raz, gdy ten odejdzie; za odchodzącym idzie bez przerwy
	if _press_v * side > 0.0:
		e.velocity.x = _press_v
	if gap < nearest - 0.05 and lunge_t <= 0.0:
		e.velocity.x = -side * minf(BACK_V, (nearest - gap) / delta) if _floor_behind(-side) else 0.0
	elif e.velocity.x * side > 0.0:
		e.velocity.x = side * minf(absf(e.velocity.x), maxf(gap - nearest, 0.0) / delta)

func _floor_behind(way: float) -> bool:
	var top: Vector2 = e.global_position + Vector2(way * 8.0, -4.0)
	return not e.get_world_2d().direct_space_state.intersect_ray(PhysicsRayQueryParameters2D.create(top, top + Vector2(0.0, 12.0), Layers.FLOOR)).is_empty()

## Szarża ma własną pozę w modelu 3D (enemy3d.gd `lunge_pose`), a arkusz 2D, z którego widok bierze animację, nie ma klatek `run`.
func view_extra(d: Dictionary) -> void:
	var bits := _view_bits()
	d["sp"] = 4 if bits & 1 != 0 else 0
	if bits & 2 != 0:
		d["anim"] = "run"
	d["mind"] = (bits >> 2) & 7
	d["hear"] = (bits >> 5) & 3
	d["way"] = 1.0 if bits & 128 != 0 else -1.0
	d["up"] = ((bits >> 8) & 3) - 1
	d["alert"] = int(d["mind"]) == Mind.COIL
	if not e.winding:
		_hand = ""
	elif _hand == "":
		_hand = attack_action()                    # u klienta koniec zamachu potrafi się spóźnić o zgubione paczki: cios nie zmienia ręki w jego trakcie
	if e.winding:
		d["motion_action"] = _hand
	d["prey"] = _prey_px()
	d["claws"] = [(bits >> 12) & 3, (bits >> 14) & 3]
	d["life"] = (bits >> 16) & 3

## Odległość (px, ze znakiem) do najbliższego gracza przed nim, na tym samym poziomie, albo INF: pazury na obrazie stają na jego ciele (enemy3d.gd
## `claw_stop`). Drugi gracz, bliżej za plecami, nie może go zasłaniać. Każdy liczy ją z pozycji, które sam widzi.
func _prey_px() -> float:
	var best := INF
	for p: Node in e.get_tree().get_nodes_in_group("players"):
		if not p is Node2D or p.dead:
			continue
		var to: Vector2 = p.global_position - e.global_position
		if absf(to.y) < LEVEL_DY and to.x * e._view_facing >= 0.0 and absf(to.x) < minf(absf(best), PREY_NEAR):
			best = to.x
	return best

func on_heard_noise(lead: Vector2, dist: float, amount: float) -> void:
	_note(lead)
	maybe_lunge(lead, dist, amount)

func anim(a: String, _moving: bool) -> String:
	return "run" if (a == "walk" and e._ai == e.Ai.LUNGE) else a

static func lunge_triggers(cfg: Dictionary, amount: float, dist: float) -> bool:
	return not cfg.is_empty() and amount >= float(cfg.get("noise", 2.0)) and dist <= float(cfg.get("range", 140.0))

func maybe_lunge(lead: Vector2, dist: float, amount: float) -> void:
	var cfg := e._def.get("lunge", {}) as Dictionary
	if e._target != null or not lunge_triggers(cfg, amount, dist):
		return
	if lunge_cd > 0.0 or lunge_wind > 0.0 or lunge_t > 0.0 or e._windup > 0.0 or e._sp != 0 or e.summoned or not e.alive:
		return
	lunge_wind = float(cfg.get("wind", 0.45)) * Difficulty.m("enemy_windup")
	lunge_cd = float(cfg.get("cd", 6.0)) * Difficulty.m("enemy_cd")
	lunge_pos = lead
	if absf(e.velocity.x) < SLOW:
		_aim()
	e._set_ai_state(e.Ai.ALERT)                       # od razu, żeby `_sync` i głos zapowiedzi poszły w tym tiku

## Przodem do miejsca, w które zaraz zaszarżuje.
func _aim() -> void:
	if absf(lunge_pos.x - e.global_position.x) > 4.0:
		e._facing = signf(lunge_pos.x - e.global_position.x)

func tick_lunge(delta: float) -> void:
	lunge_cd = maxf(0.0, lunge_cd - delta)
	if lunge_wind > 0.0:
		lunge_wind -= delta
		if lunge_wind <= 0.0:
			lunge_wind = 0.0
			lunge_t = float((e._def.get("lunge", {}) as Dictionary).get("time", 0.7))
			lunge_dir = signf(lunge_pos.x - e.global_position.x) if absf(lunge_pos.x - e.global_position.x) > 1.0 else e._facing
			lunge_from = e.global_position.x
			e._facing = lunge_dir
	elif lunge_t > 0.0:
		lunge_t -= delta
		if _someone_near():
			e._perceive_t = 0.0                    # sprawdza od razu (`_perceive` jest zaraz po tym haku); także gdy ma już cel, bo drugi gracz może kucać bliżej
		if e.is_on_wall():
			lunge_t = 0.0                          # stopień o kafel albo za krótki rozbieg: tylko staje (uderzenie rozstrzyga `after_slide`)
		elif (lunge_pos.x - e.global_position.x) * lunge_dir <= 0.0:
			var over := float((e._def.get("lunge", {}) as Dictionary).get("overrun", 0.0))
			if over <= 0.0 or e._target != null or (e.global_position.x - lunge_pos.x) * lunge_dir > over or not _wall_within(over):
				lunge_t = 0.0                      # za źródłem kończy; tuż przed ścianą już nie wyhamuje

## Szarża robi 17–23 px między sprawdzeniami wzroku (`PERCEIVE_DT`), a kucającego wyczuwa z 12–20 px: przebiegała przez niego i biła z drugiej strony.
func _someone_near() -> bool:
	var sight: float = float(e._def.get("sight", 240.0)) * Difficulty.m("enemy_hear")
	for p: Node in e.get_tree().get_nodes_in_group("players"):
		if p is Node2D and not p.dead and e._can_see(p, sight):
			return true
	return false
