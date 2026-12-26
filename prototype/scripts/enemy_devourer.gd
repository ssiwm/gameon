extends "res://scripts/enemy_behavior.gd"
## Żerca (GDD §7.2, F4d): elita-porywacz, **zamaskowany do chwili porwania**. Dopóki nikt nie leży, jest niewidoczny i nietrafialny (stan `_sp` = 2, wszystkie peery chowają go
## i jego hurtbox), nie atakuje i nie reaguje na żywych graczy. Wyczuwa krew — LEŻĄCYCH w `devour.sense` px po trasie — skrada się do nich, a w chwili porwania **ujawnia się**
## (krzyk, ring, `_sp` = 1) i ciągnie ofiarę do swojego domu ze spowolnieniem (`carry_speed`). Po `devour.time` s od porwania „zjada": gracz wraca na start misji z wyposażeniem
## początkowym (`Player.deliver_devour`, kara dystansem i czasem, nie śmierć na stałe — GDD §4), a Żerca znów się chowa. Zabity w trakcie puszcza ofiarę (min. 3 s do
## wykrwawienia). Trafiony wybuchem w ukryciu — ujawnia się. Stan porwania żyje w graczu (`taken`, `taken_t`); tu są liczniki Żercy. Dane: `devour`.

const EnemyMotion := preload("res://scripts/enemy_motion.gd")
const EnemyDefs := preload("res://scripts/enemy_defs.gd")

var prey: Node2D = null      ## porwany gracz (leżący)
var carrying := false        ## porwanie trwa; osobno od `prey`, bo ofiara, która wyszła z gry, jest zwolnionym węzłem i `prey != null` przestaje być prawdą
var _seen_taken := false     ## serwer zobaczył już `prey.taken` — u klienta wraca ono z opóźnieniem łącza, więc wcześniej jego brak nic nie znaczy
var _way := {}               ## węzeł nawigacji → koszt drogi od miejsca porwania (`_search`) …
var _way_queue: Array = []   ## … kolejka węzłów do rozwinięcia …
var _way_i := 0              ## … i pierwszy nierozwinięty
var _way_nav := ""           ## graf, na którym liczono (`_nav_key`): po zawale albo odbudowie ściany szukamy od nowa
var _still_t := 0.0          ## s bez postępu w drodze do legowiska
var _still_at := Vector2.INF
var _take_id := 0            ## numer porwania: właściciel ofiary odrzuca spóźnione wiadomości o porwaniu, z którego już się uwolnił
var _prey_seq := 0           ## `_down_seq` ofiary w chwili porwania; inny = wstała i padła znowu, więc to już nie to porwanie
var _shown_at := INF         ## s zegara LagComp: kiedy się ujawnił (INF: jeszcze nigdy) …
var _hid_at := -INF          ## … i kiedy ostatnio zniknął (`lag_gone`)
static var _take_next := 0
var carry_t := 0.0           ## s od porwania
var scan_t := 0.0
var sync_t := 0.0
var cand: Node2D = null      ## najbliższy leżący, ostatnio wypatrzony
var lair := Vector2.ZERO     ## dokąd ciągnie ofiarę (wybierane przy porwaniu: daleko od żywych graczy)
var claws := 0               ## krew na łapach w obrazie (0–3, enemy3d.gd `claw_gore`): celny cios i ciągnięcie, po posiłku najwięcej
var maw := 0                 ## krew na pysku (0–2): 1, gdy je, 2 po posiłku
var washes := 0              ## licznik restartów misji (0–3): żywy model nie przechodzi przez `revive`, więc po tym zmywa rany (enemy3d.gd `_wash_info`)
var warn_t := 0.0            ## s do następnego cichego sygnału tropienia (`voice.warn`)
var _empty_t := 0.0          ## s w ukryciu bez leżącego w zasięgu węchu (`wants_out`)

func cfg() -> Dictionary:
	return e._def.get("devour", {}) as Dictionary

func on_ready() -> void:
	_hide()
	for v: Array in (e._def.get("voice", {}) as Dictionary).values():
		Audio.warm_family(String(v[0]), int(v[1]))
	Audio.warm_family("zerca_haul", 4)

func reset() -> void:
	_release()
	washes = (washes + 1) & 3
	claws = 0
	maw = 0
	warn_t = 0.0
	cand = null
	scan_t = 0.0
	_hide()

## Ukryty, który przez `devour.leave` s nie czuje krwi, odchodzi: inaczej do końca misji zajmował miejsce elity i grupy wędrowców, choć nikt go nie widział.
func wants_out() -> bool:
	return e._sp == 2 and _empty_t >= float(cfg().get("leave", INF))

## Zamaskowany: niewidoczny i nietrafialny (replikowane przez `_sp`).
func is_hidden() -> bool:
	return e._sp == 2

func hides_body() -> bool:
	return true

## Strzał klienta liczony w przeszłość (lag_comp.gd): czy w chwili `at` Żercy nie było widać. Klient widzi go od paczki z ujawnieniem, a jego strzał
## liczymy wtedy na `_shown_at` minus opóźnienie obrazu (co najmniej VIEW_DELAY.x) — tyle przed ujawnieniem trafienie jest uczciwe, wcześniejsze poszło
## w puste miejsce. Ukryty: liczy się tylko ostatni czas na widoku.
func lag_gone(at: float) -> bool:
	return at < _shown_at - LagComp.VIEW_DELAY.x or (e._sp == 2 and at > _hid_at)

## Boty nie strzelają do tego, czego nie widać.
func threat_ok() -> bool:
	return e._sp != 2

## Ukryty nie bije; ujawniony (np. po wybuchu) bije jak Skoczek.
func may_attack() -> bool:
	return e._sp != 2

## Ujawniony staje na długość łap przed stojącym graczem, nie w jego nogach (raport Zerca-AAA O7; jak Skoczek): cios kończy się na nim, a nie za jego
## plecami. Przy graczu w ruchu wszystko jak dawniej: ten sam odstęp zmieniałby liczbę trafień (za uciekającym mniej, przy krążącym więcej).
func stop_gap() -> float:
	return super() if _moves(e._target) else STOP_GAP

func _moves(target) -> bool:
	return is_instance_valid(target) and absf(float(target.velocity.x)) > MOVE_V

## …także z rozpędu: hamowanie w zapowiedzi (800 px/s², enemy.gd) kończy się przed celem, nie w nim.
func begin_attack(target: Node2D) -> void:
	if target != null and not _moves(target):
		var room := maxf(absf(target.global_position.x - e.global_position.x) - STOP_GAP, 0.0)
		var most := sqrt(1600.0 * room)
		e.velocity.x = clampf(e.velocity.x, -most, most)

## Ukryty Żerca: cały tik jest tutaj — węszy leżących, skrada się do nich i porywa; żywych ludzi ignoruje (bez percepcji, głosów i reakcji „zauważył").
func asleep_lod() -> bool:
	return false

func tick_special(delta: float) -> bool:
	if e._sp != 2:
		return false
	var c := cfg()
	e.active = true
	scan_t -= delta
	if scan_t <= 0.0:
		scan_t = 0.25
		cand = _find_prey(float(c.get("sense", 520.0)))
	if cand != null and is_instance_valid(cand) and _free_prey(cand):
		_empty_t = 0.0
		var d: Vector2 = cand.global_position - e.global_position
		if absf(d.x) <= float(c.get("grab_r", 14.0)) and absf(d.y) <= 26.0:
			_take(cand, c)
		else:
			var speed: float = float(e._def["speed"]) * Difficulty.m("enemy_speed") * e._surface_speed()
			e._lead_at(cand.global_position)
			e._steer_to(cand.global_position, speed, delta)
			_warn(delta)
	else:
		cand = null
		_empty_t += delta
		e.velocity.x = move_toward(e.velocity.x, 0.0, 400.0 * delta)
	e._apply_gravity(delta)
	e._slide()
	e._send_state(delta)
	return true

## Ukryty Żerca tropiący co kilka sekund zdradza się ledwo słyszalnym oddechem i szelestem — jedyna zapowiedź, że do leżącego ktoś się skrada.
func _warn(delta: float) -> void:
	warn_t -= delta
	if warn_t > 0.0:
		return
	warn_t = randf_range(3.0, 4.5)
	if NoiseMgr.has_network():
		e._cue_fx.rpc("warn")
	else:
		e._cue_fx("warn")

## Potwierdzenie porwania od właściciela ofiary (`taken`) musi wrócić w tym czasie, inaczej porwanie się nie udało. Podniesienie i nowe powalenie widać
## po `dead` i `_down_seq`, więc to tylko bezpiecznik. Przy 2 s na łączu gubiącym co czwartą paczkę potwierdzenie przychodziło po 2,6 s: porwanie szło
## od nowa, z krzykiem i nowymi 20 s.
const TAKE_ACK := 6.0
## Legowisko: tyle s drogi z prędkością niesienia najwyżej (z `devour.time` 20 s zostaje na posiłek) i tyle px różnicy wysokości na końcu.
const LAIR_WALK := 16.0
const STOP_GAP := 10.5       ## px od środka celu; mniej niż zasięg ciosu (`reach` 13)
const MOVE_V := 20.0         ## px/s: cel jest w ruchu
const LAIR_DY := 20.0
const GRIP_BLOOD := 1.0      ## s po porwaniu: krew na łapach
const EAT_BLOOD := 2.4       ## s przed końcem czasu, gdy już stoi i je (`EnemyMotion.EAT_LAST`): krew na pysku
const SEARCH_STEP := 80      ## węzłów nawigacji na tik: całe szukanie naraz to kilka ms w klatce porwania, a tak mija w kilka klatek pod chwytem
## Bez postępu przez tyle s (zawalone przejście, kratka) legowisko jest tam, gdzie stoi.
const STILL_TIME := 2.0
const STILL_PX := 20.0

## Pościg za leżącym, porwanie i niesienie po ujawnieniu; true = przejął ruch.
func tick_phase(delta: float, _target: Node2D) -> bool:
	var c := cfg()
	if carrying:
		return _carry(delta, c)
	scan_t -= delta
	if scan_t <= 0.0:
		scan_t = 0.25
		cand = _find_prey(float(c.get("sense", 520.0)))
	if cand == null or not is_instance_valid(cand) or not _free_prey(cand):
		cand = null
		return false
	var d: Vector2 = cand.global_position - e.global_position
	if absf(d.x) <= float(c.get("grab_r", 14.0)) and absf(d.y) <= 26.0:
		_take(cand, c)
		return true
	var speed: float = float(e._def["speed"]) * Difficulty.m("enemy_speed") * e._surface_speed()
	e._lead_at(cand.global_position)
	e._steer_to(cand.global_position, speed, delta)
	return true

## Trafiony (wybuch, ogień) w ukryciu — ujawnia się.
func on_hit(_silent: bool) -> void:
	if e._sp == 2:
		_reveal(0)

func view_extra(d: Dictionary) -> void:
	d["carrying"] = carrying
	d["hidden"] = e._sp == 2
	d["claws"] = [claws, claws]
	d["maw"] = maw
	d["washes"] = washes
	d["tread"] = 0.0 if e._sp == 2 else 1.0           # w ukryciu bez kroków (enemy3d.gd SPEC `steps`)

## Śmierć Żercy uwalnia ofiarę.
func on_death() -> void:
	_release()

func _reveal(sp: int) -> void:
	if e._sp == 2:
		_shown_at = LagComp.now()
		e._net_timer = 0.0                            # paczka z ujawnieniem od razu, nie za 0–50 ms
	e._sp = sp
	e.apply_hidden()

func _hide() -> void:
	e._sp = 2
	_empty_t = 0.0
	_hid_at = LagComp.now()
	e.apply_hidden()
	e.winding = false
	e.velocity.x = 0.0

## Cios jak w rdzeniu, a gdy zabrał zdrowie, obie łapy zostają we krwi (jak u Ślepca: rozstrzyga serwer, a zdrowie gracza z innego komputera zna jego
## właściciel, więc tam liczy się trafienie).
func strike(pp: Node2D) -> bool:
	if pp == null or not e.hit_lands(pp):
		return false
	var had: int = pp.hp
	pp.deliver_hit(e._scaled_damage(int(e._def["damage"])), e.global_position, e.kind)
	if pp.hp < had or not pp.is_multiplayer_authority():
		claws = mini(claws + 1, 3)
	return true

## Stan dla klientów i dołączających: bity 0–1 — krew na łapach, 2–3 — krew na pysku, 4–5 — `washes`. Restart liczy się od razu z licznikiem trafień
## z tej samej paczki, a krew dopiero w chwili, którą pokazuje obraz, żeby nie wyprzedzała ciosu.
func net_bits() -> int:
	return claws | maw << 2 | washes << 4

func apply_net_bits(bits: int) -> void:
	washes = (bits >> 4) & 3

func apply_pose_bits(bits: int) -> void:
	claws = bits & 3
	maw = (bits >> 2) & 3

## Leżący, którego można porwać: nikt go nie niesie i serwer nie zaliczył mu właśnie podniesienia (u klienta wstanie dopiero, gdy dojdzie wiadomość).
func _free_prey(p) -> bool:
	return p.dead and not p.is_held() and p._claimed_down != p._down_seq

## Najbliższy po trasie leżący i jeszcze nieporwany gracz w `sense` px (null, gdy nikogo).
func _find_prey(sense: float) -> Node2D:
	var best: Node2D = null
	var best_d := sense
	for p in e.get_tree().get_nodes_in_group("players"):
		if p.is_queued_for_deletion() or not _free_prey(p):
			continue
		var d: float = e._sound_distance(p.global_position, sense)
		if d < best_d:
			best_d = d
			best = p
	return best

## Porwanie = ujawnienie: krzyk i pierścień na wszystkich peerach, ofiara przypięta do Żercy z czasem do kary.
func _take(p: Node2D, c: Dictionary) -> void:
	prey = p
	carrying = true
	_seen_taken = false
	_take_next += 1
	_take_id = _take_next
	_prey_seq = p._down_seq
	_still_t = 0.0
	_still_at = e.global_position
	carry_t = 0.0
	sync_t = 0.0
	_reveal(1)
	lair = e.global_position
	_search_begin()
	e.velocity.x = 0.0
	NoiseMgr.add_noise(float(c.get("noise", 6.0)), e.global_position, "enemy")
	if NoiseMgr.has_network():
		e._scream_fx.rpc()
	else:
		e._scream_fx()
	p.deliver_take(true, e.global_position + Vector2(0.0, -4.0), float(c.get("time", 20.0)), _take_id)
	e.visual_attack("snatch")

func _carry(delta: float, c: Dictionary) -> bool:
	if not is_instance_valid(prey) or prey.is_queued_for_deletion():
		_release()                                    # ofiara wyszła z gry
		return false
	_seen_taken = _seen_taken or prey.taken
	if not prey.dead or prey._down_seq != _prey_seq or (not prey.taken and (_seen_taken or carry_t > TAKE_ACK)):
		_release()                                    # wipe / powrót na start / porwanie bez potwierdzenia — wracamy do zwykłego zachowania
		return false
	carry_t += delta
	var remaining := float(c.get("time", 20.0)) - carry_t
	if remaining <= 0.0:
		prey.deliver_devour(_take_id)                         # „zjedzony": kara, gracz wraca na start
		prey = null
		carrying = false
		claws = 3
		maw = 2
		_hide()                                       # po posiłku znów znika
		return false
	if carry_t > GRIP_BLOOD:
		claws = maxi(claws, 1)                        # trzyma krwawiącego za kostki
	if remaining < EAT_BLOOD and absf(e.velocity.x) < 1.0:
		claws = maxi(claws, 2)
		maw = maxi(maw, 1)
	var speed: float = float(e._def["speed"]) * Difficulty.m("enemy_speed") * float(c.get("carry_speed", 0.6))
	if _way_nav != _nav_key():
		lair = e.global_position
		_search_begin()
	if _way_i < _way_queue.size():
		e.velocity.x = 0.0
		_search(SEARCH_STEP)
		if _way_i >= _way_queue.size():
			lair = _best_lair()
	elif absf(lair.x - e.global_position.x) > 10.0 or absf(lair.y - e.global_position.y) > LAIR_DY:
		e._steer_to(lair, speed, delta)
		_still_t += delta
		if e.global_position.distance_to(_still_at) > STILL_PX:
			_still_at = e.global_position
			_still_t = 0.0
		elif _still_t > STILL_TIME and e.is_on_floor():
			lair = e.global_position
	else:
		e.velocity.x = 0.0
	sync_t -= delta
	if sync_t <= 0.0:
		sync_t = 0.05
		prey.deliver_take(true, e.global_position + Vector2(0.0, -4.0), remaining, _take_id)
	return true

## Puszcza ofiarę. Zawsze wysyła zwolnienie: `taken` klienta może tu jeszcze nie być widać, a niewysłane zostawiało go porwanym do końca próby
## (właściciel, który nie jest porwany, nic z nim nie robi).
func _release() -> void:
	if carrying and is_instance_valid(prey):
		prey.deliver_take(false, e.global_position, 0.0, _take_id)
	prey = null
	carrying = false
	_reveal(0)

## Głosy ze stanu, który zna każdy peer (raport Zerca-AAA etap 5): ból, wdech nad ofiarą w chwili nachylenia, posiłek, puszczenie ofiary. Same
## dźwięki, bez hałasu w NoiseMgr. Ukryty nie wydaje żadnego poza `warn`, który wysyła serwer. Jedno gardło: nowy głos urywa poprzedni,
## tylko wdech nad ofiarą gra niezależnie, bo mówi, ile czasu zostało, a pod ciągłym ogniem ból urywałby każdy.
const THROAT := ["attack", "scream", "warn", "hurt", "skull", "death"]
const FREE_LATE := 0.5       ## s: u klienta wiadomość o zwolnieniu może wyprzedzić śmierć o tyle
const STAND_T := 0.25        ## s bez ruchu: stoi (prędkości Żercy klient nie zna)
var _snd_hits := -1          ## ostatni licznik trafień; -1: przed pierwszą paczką
var _snd_alive := true
var _snd_shown := false
var _snd_wind := false
var _snd_wound := 0          ## `visual_attack_seq` z początku zapowiedzi: bez zmiany = przerwana
var _snd_prey_ago := INF     ## s, odkąd ostatnio miał ofiarę
var _snd_left := -1.0
var _snd_turns := -1
var _snd_feast := false
var _snd_at := Vector2.INF
var _snd_still := 0.0

func present(delta: float) -> void:
	var srv: bool = NoiseMgr.is_server()
	var hits: int = e.hit_seq if srv else e._view_hit_seq
	var hit: bool = _snd_hits >= 0 and hits > _snd_hits
	_snd_hits = hits
	_snd_prey_ago += delta
	if e.alive != _snd_alive:
		_snd_alive = e.alive
		if not _snd_alive and _snd_prey_ago < FREE_LATE:
			e._voice("free")
	var shown: bool = e.alive and e._sp != 2
	if not shown:
		if _snd_shown:
			_hush(["sniff"] + (THROAT if e.alive else []))      # resztę u zabitego ucisza `speak("death")`
		_snd_shown = false
		_snd_wind = false
		_snd_prey_ago = INF
		_feast_sound(-1.0, delta)
		return
	_snd_shown = true
	if _snd_wind and not e.winding and e.visual_attack_seq == _snd_wound:
		_hush(["attack"])
	if e.winding and not _snd_wind:
		_snd_wound = e.visual_attack_seq
	_snd_wind = e.winding
	if hit and not e.winding and e._ring <= 0.0:      # ból nie zagłusza porwania ani zapowiedzi ciosu
		e._voice("skull" if (e.hit_zone if srv else e._view_hit_zone) & e.HIT_HEAD else "hurt")
	var left := _prey_left()
	if left >= 0.0:
		_snd_prey_ago = 0.0
	_feast_sound(left, delta)

## s do końca porwania; -1 bez ofiary. Serwer zna je od chwili porwania, klient z ofiary (`taken_t`).
func _prey_left() -> float:
	if NoiseMgr.is_server():
		return maxf(float(cfg().get("time", 20.0)) - carry_t, 0.0) if carrying else -1.0
	for p in e.get_tree().get_nodes_in_group("players"):
		if p.taken and p.drag_carrier() == e:
			return maxf(p.taken_t, 0.0)
	return -1.0

## Wdech z każdym nachyleniem nad ofiarą, coraz częściej, a w ostatnich EAT_LAST s, gdy już stoi, posiłek — jak w obrazie (enemy3d.gd `_feast_pose`).
func _feast_sound(left: float, delta: float) -> void:
	if e.global_position.distance_to(_snd_at) > 2.0:
		_snd_at = e.global_position
		_snd_still = 0.0
	_snd_still += delta
	var eats: bool = left >= 0.0 and left <= EnemyMotion.EAT_LAST + (0.5 if _snd_feast else 0.0) and _snd_still > STAND_T
	if eats != _snd_feast:                            # raz zaczętego nie przerywa czas cofnięty o paczkę
		_snd_feast = eats
		if not eats:
			_hush(["feast"])
		elif left > 0.5:                              # spóźniony (dopiero stanął, dołączył) wchodzi w środek, żeby skończyć z czasem
			var v: Array = EnemyDefs.voice(e.kind, "feast")
			Audio.play_at(Audio.pick(String(v[0]), int(v[1])), e.global_position, Audio.BUS_WORLD, float(v[2]), float(v[3]), true, EnemyMotion.EAT_LAST - left, e.get_instance_id())
	if left < 0.0 or left > _snd_left + 1.0:
		_snd_turns = -1                               # nowe porwanie liczy od nowa
	_snd_left = left
	if left < 0.0:
		return
	var whole := float(cfg().get("time", 20.0))
	var turns := int(EnemyMotion.feast_turns(whole - left, whole))
	if _snd_turns >= 0 and turns > _snd_turns and not eats:
		e._voice("sniff")
	_snd_turns = maxi(_snd_turns, turns)              # czas z sieci bywa cofnięty o paczkę

func _hush(events: Array) -> void:
	for ev: String in events:
		var v: Array = EnemyDefs.voice(e.kind, ev)
		if not v.is_empty():
			Audio.fade_voices(String(v[0]), 0.08, e.get_instance_id())

func own_throat() -> bool:
	return true

## Głos, którego i tak nie będzie (odstęp rodziny), niczego nie urywa; śmierć ucisza zawsze (posiłek kończy `present`).
func speak(event: String) -> bool:
	if not THROAT.has(event):
		return true
	if event == "warn" and (e._sp != 2 or e._ring > 0.0):
		return false                                  # spóźniona paczka: już porywa, krzyk jest ważniejszy
	var plays: bool = Audio.gap_ok(String(EnemyDefs.voice(e.kind, event)[0]))
	if plays or event == "death":
		_hush(THROAT)
	return plays

func on_exit() -> void:
	_hush(THROAT + ["sniff", "feast"])

## Porwanie (`_scream_fx`) też jest zdarzeniem ciosu, ale ma swój krzyk.
func contact_voice() -> String:
	return "" if e._sp == 1 or e._ring > 0.0 else "swing"

## Wdech narasta do chwili ciosu, a zamach na każdym poziomie trudności trwa inaczej.
func windup_rate() -> float:
	var real := float(e.view_info().get("windup_duration", 0.0))
	return clampf(float(e._def["windup"]) / real, 0.75, 1.35) if real > 0.0 else 1.0

## Legowisko, do którego ciągnie ofiarę: punkt siatki nawigacji 250–700 px w poziomie od miejsca porwania (±160 px w pionie), możliwie najdalszy od żywych graczy — porwanie
## ma ZABRAĆ ofiarę z kadru, a nie zostawić ją przy dawnym domu Żercy. Tylko punkty, do których dojdzie w LAIR_WALK s: do 1.7.1033 brał najdalszy
## w linii prostej i w co trzecim miejscu 1.2 i 1.3 stawał z ofiarą przy ścianie. Bez siatki (testy) i bez żywych: 400 px w stronę, w którą patrzy;
## gdy w paśmie nie ma nic osiągalnego — najdalszy od ludzi osiągalny punkt.
func _pick_lair() -> Vector2:
	_search_begin()
	_search(1 << 30)
	return _best_lair()

func _nav() -> AStar2D:
	var lvl = e.get_tree().get_first_node_in_group("level")
	return lvl.get("nav") if lvl != null else null

func _nav_key() -> String:
	var nav = _nav()
	return "" if nav == null else "%d/%d" % [nav.get_instance_id(), nav.version]

func _search_begin() -> void:
	_way = {}
	_way_nav = _nav_key()
	_way_i = 0
	var nav = _nav()
	if nav != null and nav.get_point_count() > 0:
		var id: int = nav.nearest_id(e.global_position)
		if nav.get_point_position(id).distance_to(e.global_position) <= 64.0:
			_way[id] = 0.0
	_way_queue = _way.keys()
	if _way.is_empty():
		lair = _best_lair()

## px drogi, na które starczy czasu: LAIR_WALK s, a gdy szuka od nowa w drodze (zawał) — tylko tyle, ile zostało do końca porwania.
func _way_limit() -> float:
	return float(e._def["speed"]) * Difficulty.m("enemy_speed") * float(cfg().get("carry_speed", 0.6)) \
		* clampf(float(cfg().get("time", 20.0)) - carry_t, 0.0, LAIR_WALK)

## Rozwija najwyżej `count` węzłów: `_way` zbiera te, do których trasa z miejsca porwania mieści się w LAIR_WALK s (koszt jak w nav.gd: skoki droższe).
func _search(count: int) -> void:
	var nav = _nav()
	var limit := _way_limit()
	var end := _way_i + count
	while _way_i < _way_queue.size() and _way_i < end:
		var a: int = _way_queue[_way_i]
		_way_i += 1
		for b in nav.get_point_connections(a):
			var c: float = float(_way[a]) + nav._compute_cost(a, b)
			if c <= limit and c < float(_way.get(b, INF)) - 0.01:
				_way[b] = c
				_way_queue.append(b)

func _best_lair() -> Vector2:
	var humans: Array = []
	for p in e.get_tree().get_nodes_in_group("players"):
		if not p.dead and not p.is_queued_for_deletion():
			humans.append(p)
	var here: Vector2 = e.global_position
	var limit := _way_limit()
	if (_way.is_empty() or humans.is_empty()) and limit < 400.0:
		return here                                       # na 400 px na ślepo nie starczy czasu
	if _way.is_empty() or humans.is_empty():
		var away: float = e._facing
		var near := INF
		for p in humans:
			var dx: float = p.global_position.x - here.x
			if p.global_position.distance_to(here) < near:
				near = p.global_position.distance_to(here)
				away = -signf(dx) if absf(dx) > 1.0 else e._facing
		return here + Vector2(away * 400.0, 0.0)
	var nav = _nav()
	var best: Vector2 = here
	var best_score := -1.0
	for id in _way:
		if float(_way[id]) > limit:
			continue                                      # doliczony, gdy zostało więcej czasu
		var pt: Vector2 = nav.get_point_position(id)
		var dx: float = absf(pt.x - here.x)
		var dmin: float = INF
		for p in humans:
			dmin = minf(dmin, pt.distance_to(p.global_position))
		if dx >= 250.0 and dx <= 700.0 and absf(pt.y - here.y) <= 160.0:
			dmin += 10000.0                               # w paśmie: zawsze przed punktami spoza niego
		if dmin > best_score:
			best_score = dmin
			best = pt
	return best
