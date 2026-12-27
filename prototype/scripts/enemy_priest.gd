extends "res://scripts/enemy_behavior.gd"
## Kapłan (GDD §7.2, F4b, ELITE_PLACEMENT_PLAN.md K2): elita dowodząca watahą. Idzie ku graczowi do `priest.hold` px i tam stoi, nie ucieka; z gotowym krzykiem
## podchodzi do `priest.close` px, w pole zapowiedzi (gracz poza nim nie mógł dostać fali, a Kapłan tylko stał). Co `heal_every` s leczy rannych
## Trzosków w `heal_r` px (`heal_pct` maks. HP, tylko z czystą linią), a gdy gracz podejdzie bliżej niż `trigger` px — krzyczy: zapowiedź `tele` s z pierścieniem fali, potem wszyscy
## gracze w `radius` px (bez ściany na linii) dostają ogłuszenie `stun` s (`Player.deliver_stun`; strzał, skok i bicie zablokowane, chodzić można). Gdy krzyk jest w przerwie, bije
## w zwarciu. Trafienia go nie chwieją, więc seria nie zagłusza krzyku. Dopóki żyje i zna cel, co `summon.every` s wzywa kolejne Trzoski: gest `summon.channel` s (`summon.break` obrażeń
## go przerywa), po czym idą z ciemności poza kadrem. Wezwani są jak Trzoski bossa: wiedzą, gdzie są gracze, bez XP i łupu. Kontra: cofnąć się z pierścienia i zabić go pierwszego —
## zabity przestaje leczyć, wezwani padają razem z nim, a Trzoski z mapy w pobliżu tracą morale. Dane w `enemy_defs.gd`: `priest`.

const Layers := preload("res://scripts/layers.gd")
const EnemyMotion := preload("res://scripts/enemy_motion.gd")
const EnemyDefs := preload("res://scripts/enemy_defs.gd")
const SP_SCREAM := 1
const SP_SUMMON := 2

var scream_cd := 3.0         ## s do następnego krzyku (pierwszy zaraz po wejściu w walkę, ale nie od razu)
var heal_t := 0.0            ## s do następnego tiku leczenia
var tele_t := 0.0            ## s do końca zapowiedzi krzyku albo gestu wezwania (`_sp` = SP_SCREAM / SP_SUMMON)
var summon_t := 6.0          ## s do następnego wezwania (serwer)
var waves := 0               ## wezwania w tej próbie
var channel_hp := 0.0        ## HP na początku gestu wezwania (`summon.break`)
var serial := 0              ## numer w nazwach wezwanych
var bless_t := 0.0           ## s do następnego gestu leczenia
var minions: Array = []      ## wezwani (serwer)
var channel_hurt := 0        ## 0–7: ile z progu przerwania zabrały już trafienia w tym wezwaniu (w migawce; światło w dłoniach przygasa)
var broken_t := 0.0          ## s odrzutu po przerwanym wezwaniu: leczenie dalej leczy, ale nie zmienia pozy (samo zdarzenie, bez wpływu na ruch i ciosy)
var swing_t := 0.0           ## s do końca powrotu po pazurze: leczenie w tym czasie nie zmienia pozy
## Który restart misji (`fx("reset")`, u każdego gracza osobno): żywy model nie przechodzi przez `revive`, więc po tym porzuca gest i rany z poprzedniej próby (enemy3d.gd).
var resets := 0

var tele_duration := 0.0
var holding := false         ## stoi na progu dystansu (`chase_hold`); rusza dopiero, gdy cel odejdzie o `slack` px dalej
## s do końca powrotu po geście (krzyk, wezwanie, leczenie — czas klipu z `enemy_motion.gd`). Przegląd ruchu 2026-12-18 (E2): pazur dopiero po
## powrocie, a gest leczenia nie przerywa trwającego. Do 1.7.890 zapowiedź pazura (0,5 s) chowała się w powrocie krzyku (0,82 s) — ogłuszony
## gracz dostawał cios bez widocznego zamachu.
var gesture_t := 0.0
var _vx := 0.0               ## px/s po ostatnim ruchu (przyspieszenie `accel`)
var _throat := ""            ## „off” (śpi), „on”, „dead”; pusty = jeszcze nic nie wiadomo, więc dołączający nie słyszy starych zdarzeń
var _wind := 0               ## zapowiedź z ostatniej klatki (1 + `windup_key`, 0 = żadna) i licznik gestów z jej początku
var _wound_seq := 0
var _ending := ""            ## ostatnie zakończenie gestu (`ENDINGS`), które jeszcze nie cichnie pod następną zapowiedzią
var _claw_t := 0.0           ## s czekania na zdarzenie ciosu po końcu zamachu (`CLAW_WAIT`)
var _cried := 0              ## licznik trafień, dla którego zagrał ból
var _healed := 0.0           ## `_heal_fx_t` z ostatniej klatki: wzrost = nowe leczenie
var _heal_gap := 0.0         ## s do następnego szeptu leczenia
var _mute := 0.0             ## s bez głosu bólu po końcu zapowiedzi: u klienta gest dochodzi chwilę po paczce stanu

func cfg() -> Dictionary:
	return e._def.get("priest", {}) as Dictionary

func summon_cfg() -> Dictionary:
	return cfg().get("summon", {}) as Dictionary

func reset() -> void:
	e._sp = 0
	scream_cd = 3.0
	holding = false
	gesture_t = 0.0
	swing_t = 0.0
	broken_t = 0.0
	channel_hurt = 0
	_vx = 0.0
	heal_t = 0.0
	tele_t = 0.0
	summon_t = float(summon_cfg().get("first", 6.0))
	waves = 0
	minions.clear()
	if e.is_inside_tree() and NoiseMgr.is_server() and not e.is_queued_for_deletion():      # wędrowca Dyrektor już usunął razem z wezwanymi (`Director.reset`)
		if NoiseMgr.has_network():
			e._priest_clear.rpc()
		else:
			e._priest_clear()
		e.behavior_fx("reset:%.6f" % (e._sent_t + 0.000001))

## Restart misji u każdego gracza, pewnym pakietem: `reset` działa tylko na serwerze, a następna paczka stanu może się zgubić. Gest, fala krzyku i wiązki
## leczenia gasną od razu; starsze krzyki, leczenia i ciosy idą tym samym kanałem, więc nie dojdą po restarcie. Stan (`_sync`) idzie innym i potrafi
## dojść później, dlatego zdarzenie niesie czas ostatniego wysłanego: nie nowszy od niego jest sprzed restartu i nie wraca (jak po śmierci).
func fx(event: String) -> void:
	if not event.begins_with("reset"):
		return
	if not NoiseMgr.is_server():
		e._dead_t = maxf(e._dead_t, event.get_slice(":", 1).to_float())
	resets += 1
	_quiet()
	_hush(THROAT)
	_throat = "off"
	_heal_gap = 0.0
	e.winding = false
	e._sp = 0
	e._view_windup_remaining = 0.0
	if e.alive:
		e.active = false
		e._set_ai_state(e.Ai.SLEEP)

## Gasi falę krzyku i wiązki leczenia.
func _quiet() -> void:
	e._ring = 0.0
	e._heal_fx_t = 0.0
	e._heal_who = PackedStringArray()

## Przebudzenie: pierwsze wezwanie po `summon.first` s, także po ponownym zaśnięciu przed pierwszym wezwaniem.
func on_wake() -> void:
	if waves == 0:
		summon_t = float(summon_cfg().get("first", 6.0))

## Bije tylko, gdy krzyk jest w przerwie (z bliska najpierw ogłusza) i po powrocie z gestu — zamach pazura musi być widoczny.
func may_attack() -> bool:
	return e._sp == 0 and scream_cd > 0.0 and gesture_t <= 0.0

## Gest z klipem kontaktu (`enemy_motion.gd`): widok gra go `recovery` s, w tym czasie bez pazura i bez kolejnego leczenia.
func _gesture(action: String) -> void:
	e.visual_attack(action)
	gesture_t = EnemyMotion.recovery(action) + (EnemyMotion.contact(action) if action == "bless" else 0.0)

## Cios łapą: bez tego kontakt grałby klip krzyku (`EnemyMotion.KIND`).
func attack_action() -> String:
	swing_t = EnemyMotion.recovery("claw")
	return "claw"

## Krzyk i wezwanie to osobne zapowiedzi, każda ze swoim głosem (E5: wezwanie do 0,7 s po krzyku było nieme).
func windup_key() -> int:
	return e._sp if e._sp > 0 else CLAW_KEY

## --- głosy (raport Kaplan-AAA etap 4, `voice` w enemy_defs.gd), u każdego gracza z tego, co widać ---------------------------------------
## Jedno gardło: nowy głos urywa poprzedni (`speak`; krzyk, zawołanie i złamany zaśpiew wybrzmiewają pod następną zapowiedzią), a przerwana
## zapowiedź, sen, śmierć i restart misji uciszają to, co jeszcze gra. Cios (`claw`) to rękaw i kości, więc niczego nie urywa. Krzyk gra `_scream_fx`, resztę `enemy.gd: _present_tick` i `present`.
const THROAT := ["attack", "inhale", "scream", "chant", "call", "break", "heal", "hurt", "wake", "death", "sleep"]
const WINDUPS := ["attack", "inhale", "chant"]
const BACKGROUND := ["heal", "sleep"]        ## ból może je urwać; reszty nie, bo mówi graczowi, co się dzieje
const HUSH := 0.10                           ## s wyciszenia urwanego głosu
const ENDINGS := {"scream": "inhale", "call": "chant", "break": "chant"}      ## zakończenie → jego zapowiedź; następna zapowiedź potrafi ruszyć już tik później
const RING := 0.9                            ## s ich wybrzmiewania: zaśpiew i wdech są wtedy jeszcze ciche
const CLAW_KEY := 3                          ## nie 0: `enemy.gd` pomija głos zapowiedzi 0, dopóki leci fala krzyku, a ta u klienta potrafi się spóźnić
const CLAW_WAIT := 0.15                      ## s: u klienta koniec zamachu z paczki stanu potrafi wyprzedzić pewne zdarzenie ciosu
const SPOKEN := {"attack": 0.55, "break": 0.7, "wake": 1.1}      ## s, po których w próbce został sam ogon pogłosu: gardło jest wolne
const HEAL_GAP := 2.5                        ## s między szeptami, gdy leczy co sekundę
const MUTE := 0.25                           ## s: `_mute`
const WINDUP_LEN := {"attack": 0.5, "inhale": 0.7, "chant": 1.2}      ## s, po których głos zapowiedzi ma szczyt

func windup_voice() -> String:
	return _voice_of(e._sp)

func _voice_of(key: int) -> String:
	match key:
		SP_SCREAM:
			return "inhale"
		SP_SUMMON:
			return "chant"
	return "attack"

## Głos zapowiedzi narasta do jej końca, więc idzie w jej tempie (`enemy_windup` 0,8–1,3). Liczy się czas, który został: klient, do którego
## pierwsza paczka doszła spóźniona, słyszy go szybciej, a nie za długo.
func windup_rate() -> float:
	var left := _windup_left()
	return clampf(float(WINDUP_LEN[windup_voice()]) / left, 0.75, 1.35) if left > 0.0 else 1.0

## Reszty, której nie dogoni tempo (dołączający w połowie, kilka zgubionych paczek), nie słychać: głos rusza od środka i kończy się z gestem.
func windup_from() -> float:
	var left := _windup_left()
	return maxf(0.0, float(WINDUP_LEN[windup_voice()]) - left * windup_rate()) if left > 0.0 else 0.0

func _windup_left() -> float:
	return float(e.view_info().get("windup_remaining", 0.0))

## Głosy ze zdarzenia gestu (`_visual_attack`, z potwierdzeniem odbioru); do 1.7.1075 klient mógł zgubić koniec wezwania razem z paczką.
func contact_voice() -> String:
	return {"claw": "claw", "summon": "call", "summon_break": "break"}.get(e.visual_attack_action, "")

func own_throat() -> bool:
	return true

func speak(event: String) -> bool:
	if not THROAT.has(event):
		return true
	if event != "death" and not Audio.gap_ok(_fam(event)):
		return false                             # tego głosu i tak nie będzie, więc niczego nie urywa
	var keep: Array = []
	if WINDUPS.has(event):
		keep = ENDINGS.keys()                    # wybrzmiewają (`_ring_out`)
	elif ENDINGS.has(event) and e.winding and windup_voice() != ENDINGS[event]:
		keep = [windup_voice()]                  # spóźnione zdarzenie poprzedniego gestu nie urywa zapowiedzi, która już trwa
	if ENDINGS.has(event):
		_ending = event
	_hush(THROAT.filter(func(ev: String) -> bool: return not keep.has(ev)))
	return true

## Zakończenie poprzedniego gestu cichnie pod zapowiedzią następnego.
func _ring_out() -> void:
	if ENDINGS[_ending] != windup_voice():
		Audio.fade_voices(_fam(_ending), RING, e.get_instance_id())
		_ending = ""

func present(delta: float) -> void:
	if not e._met and not NoiseMgr.is_server():       # klient przed pierwszą paczką (`_sync`, u wędrowca Dyrektora jego migawka)
		return
	_heal_gap = maxf(0.0, _heal_gap - delta)
	_mute = MUTE if e.winding else maxf(0.0, _mute - delta)
	var hits: int = e.hit_seq if NoiseMgr.is_server() else e._view_hit_seq
	var now := "dead" if not e.alive else ("on" if e.active else "off")
	if _throat == "":
		_throat = now
		_cried = hits
		_healed = e._heal_fx_t
	elif now != _throat:
		if now == "off":
			_hush(THROAT)
		elif now == "on" and _throat == "off":
			e._voice("wake")
		_throat = now
	var wind: int = 1 + windup_key() if e.winding else 0
	if wind != _wind:
		var was := _voice_of(_wind - 1)
		_claw_t = 0.0
		if _wind > 0 and was != "attack":
			_hush([was])                         # zapowiedź się skończyła
		elif _wind > 0 and not _clawed():
			if NoiseMgr.is_server() or wind > 0:
				_hush([was])
			else:
				_claw_t = CLAW_WAIT
		if wind > 0:
			_wound_seq = e.visual_attack_seq
		_wind = wind
	elif _claw_t > 0.0:
		_claw_t -= delta
		if _clawed():
			_claw_t = 0.0                        # był cios: zamach wybrzmiewa
		elif _claw_t <= 0.0:
			_hush(["attack"])
	if e.winding and _ending != "":
		_ring_out()
	if now == "on" and hits > _cried and _cried >= 0 and _mute <= 0.0 and not _speaks_over(BACKGROUND):
		e._voice("hurt")
	_cried = hits
	if now == "on" and e._heal_fx_t > _healed and _heal_gap <= 0.0 and not e.winding and not _speaks_over(["sleep"]):
		_heal_gap = HEAL_GAP
		e._voice("heal")
	_healed = e._heal_fx_t

func on_exit() -> void:
	_hush(THROAT)

## Czy zamach, który zaczął się przy `_wound_seq`, skończył się ciosem.
func _clawed() -> bool:
	return e.visual_attack_action == "claw" and e.visual_attack_seq != _wound_seq

func _fam(event: String) -> String:
	var v: Array = EnemyDefs.voice(String(e.kind), event)
	return String(v[0]) if not v.is_empty() else ""

## Czy słychać z tego gardła coś poza `quiet`.
func _speaks_over(quiet: Array) -> bool:
	return THROAT.any(func(ev: String) -> bool: return not quiet.has(ev) and Audio.owner_plays(_fam(ev), e.get_instance_id(), float(SPOKEN.get(ev, INF))))

func _hush(events: Array) -> void:
	for ev: String in events:
		Audio.fade_voices(_fam(ev), HUSH, e.get_instance_id())

## Zapowiedź krzyku i leczenie w tiku aktywnego Kapłana; true = zapowiedź przejęła ruch (stoi w miejscu).
func tick_phase(delta: float, _target: Node2D) -> bool:
	scream_cd = maxf(0.0, scream_cd - delta)
	summon_t = maxf(0.0, summon_t - delta)
	bless_t = maxf(0.0, bless_t - delta)
	gesture_t = maxf(0.0, gesture_t - delta)
	swing_t = maxf(0.0, swing_t - delta)
	broken_t = maxf(0.0, broken_t - delta)
	if e._sp == SP_SUMMON:
		e.velocity.x = move_toward(e.velocity.x, 0.0, 800.0 * delta)
		channel_hurt = clampi(floori(7.0 * (channel_hp - e.hp) / float(summon_cfg().get("break", 60.0))), 0, 7)
		if channel_hp - e.hp >= float(summon_cfg().get("break", 60.0)):
			_break_summon()
			return true
		tele_t -= delta
		if tele_t <= 0.0:
			_finish_summon()
		return true
	if e._sp == SP_SCREAM:
		e.velocity.x = move_toward(e.velocity.x, 0.0, 800.0 * delta)
		tele_t -= delta
		if tele_t <= 0.0:
			_scream()
		return true
	_tick_heal(delta)
	if e._windup > 0.0:
		return false
	if scream_cd <= 0.0 and _player_in_trigger():
		e._sp = SP_SCREAM
		e.winding = true
		tele_t = float(cfg().get("tele", 0.7)) * Difficulty.m("enemy_windup")
		tele_duration = tele_t
	elif summon_t <= 0.0:
		if _can_summon():
			e._sp = SP_SUMMON
			e.winding = true
			tele_t = float(summon_cfg().get("channel", 1.2)) * Difficulty.m("enemy_windup")
			tele_duration = tele_t
			channel_hp = e.hp
			channel_hurt = 0
		else:
			summon_t = float(summon_cfg().get("retry", 3.0))
	return false

## Najwięcej żywych wezwanych naraz (mnożnik Trzosków bossa: EASY 3, NORMAL 4, HARD 6).
func summon_cap() -> int:
	return ceili(float(summon_cfg().get("cap", 4)) * Difficulty.m("boss_adds"))

## Żywi wezwani; martwi i usunięci wypadają z listy.
func alive_minions() -> Array:
	minions = minions.filter(func(m) -> bool: return is_instance_valid(m) and m.alive)
	return minions

## Wzywa tylko w walce: ktoś stoi na nogach, zna cel albo ślad, a poniżej limitu ma kogo dołożyć.
func _can_summon() -> bool:
	return not NoiseMgr.safe_zone and not Director._humans().is_empty() and (e._target != null or e._has_lead) and alive_minions().size() < summon_cap()

## Zbyt mocny ostrzał w trakcie gestu: wezwanie przepada, następne po `summon.break_cd` s. Klip `summon_break` to sam obraz (zdarzenie z potwierdzeniem
## odbioru): bez `gesture_t`, więc nie wstrzymuje ani ruchu, ani następnego ciosu.
func _break_summon() -> void:
	e.visual_attack("summon_break")
	broken_t = EnemyMotion.recovery("summon_break")
	e._log_elite("summon_break", {"dmg": roundi(channel_hp - e.hp)})
	e._sp = 0
	e.winding = false
	summon_t = float(summon_cfg().get("break_cd", 6.0))

## Koniec gestu: kontakt klipu, głos, hałas i Trzoski w punkcie poza kadrem i linią wzroku (jak wędrowcy Dyrektora); bez miejsca następna próba po `summon.retry` s.
func _finish_summon() -> void:
	var sc := summon_cfg()
	_gesture("summon")
	e._sp = 0
	e.winding = false
	summon_t = float(sc.get("every", 14.0)) * Difficulty.m("enemy_cd")
	NoiseMgr.add_noise(float(sc.get("noise", 6.0)), e.global_position, "enemy")
	var lvl: Node = e.get_tree().get_first_node_in_group("level")
	var humans: Array = Director._humans()
	if lvl == null or lvl.get("nav") == null or humans.is_empty():            # gracz upadł w trakcie gestu: wezwanie przepada i nie liczy się do `waves`
		summon_t = float(sc.get("retry", 3.0))
		return
	var anchor: Node2D = humans[0]
	for h in humans:
		if (h as Node2D).global_position.distance_to(e.global_position) < anchor.global_position.distance_to(e.global_position):
			anchor = h
	var spot: Vector2 = Director._pick_spot(lvl, anchor.global_position, humans)
	if spot == Vector2.ZERO:
		summon_t = float(sc.get("retry", 3.0))
		return
	spawn_wave(spot)

## Fala wezwanych w `spot` (serwer), przycięta do limitu żywych.
func spawn_wave(spot: Vector2) -> void:
	var sc := summon_cfg()
	waves += 1
	var size := int(sc.get("late", 3)) if waves > int(sc.get("late_from", 2)) else int(sc.get("count", 2))
	var n := mini(size, summon_cap() - alive_minions().size())
	for i in n:
		serial += 1
		var mn := "%s%d" % [_minion_prefix(), serial]
		var at := spot + Vector2(float(i) * 14.0, 0.0)
		if NoiseMgr.has_network():
			e._priest_spawn.rpc(mn, at)
		else:
			e._priest_spawn(mn, at)
	e._log_elite("summon", {"n": n, "alive": alive_minions().size(), "wave": waves})

func _minion_prefix() -> String:
	return "PriestSpawn_%s_" % String(e.name)

## Stan dla klientów: `channel_hurt`.
func net_bits() -> int:
	return channel_hurt

func apply_net_bits(bits: int) -> void:
	channel_hurt = bits & 7

## Żywi wezwani dla dołączającego w trakcie walki (main.gd `_on_peer_connected`), jak wędrowcy Dyrektora: bez tego gryzły go niewidzialne Trzoski.
func send_brood_to(peer_id: int) -> void:
	for m in alive_minions():
		if not m.is_queued_for_deletion():
			e._priest_spawn.rpc_id(peer_id, String(m.name), m.global_position, m.hp)

## Wezwany na każdym peerze (`enemy.gd: _priest_spawn`): jak Trzoski bossa (`boss_base.gd: _summon`) — wie, gdzie są gracze, bez XP i łupu.
## `hp` ≥ 0 — zastany stan dla dołączającego: pierwsza paczka nie udaje wtedy trafienia, a Trzosek nie śpi do jej przyjścia.
func spawn_minion(n: String, pos: Vector2, hp := -1.0) -> void:
	var lvl: Node = e.get_parent()
	if lvl.has_node(n):
		return
	var m: Node = (load("res://scenes/enemy.tscn") as PackedScene).instantiate()
	m.name = n
	m.kind = "trzosek"
	m.omniscient = true
	m.summoned = true
	m.position = pos
	lvl.add_child(m)
	if hp >= 0.0:
		m.hp = hp
		m.active = true
	if NoiseMgr.is_server():
		m.wake()
		minions.append(m)

## Restart misji na każdym peerze (`enemy.gd: _priest_clear`): usuwa wezwanych tego Kapłana.
func clear_minions() -> void:
	for n in e.get_parent().get_children():
		if String(n.name).begins_with(_minion_prefix()):
			n.queue_free()

## Próg dystansu (px): `close`, gdy krzyk jest gotowy (podchodzi w pole zapowiedzi), inaczej `hold`.
func hold_distance() -> float:
	if scream_cd <= 0.0:
		return float(cfg().get("close", 80.0))
	return float(cfg().get("hold", 145.0))

## Idzie ku graczowi do progu (`hold_distance`) i tam stoi; nie cofa się. Stojący rusza dopiero, gdy cel odejdzie dalej niż próg + `slack` —
## bez zapasu przy oddalającym się graczu szedł i stawał na zmianę co tik fizyki. Dalej zostawia pościg rdzeniowi.
func chase_hold(_target: Node2D, d: Vector2, _speed: float) -> bool:
	var limit := hold_distance()
	if holding:
		limit += float(cfg().get("slack", 12.0))
	holding = absf(d.x) <= limit
	if holding:
		e.velocity.x = 0.0
	return holding

## Łagodne ruszanie, zawracanie i stawanie na progu (`accel` px/s², przegląd ruchu E7): pościg rdzenia ustawia pełną prędkość w jednym tiku,
## a Kapłan w szacie ruszał i stawał w klatce (0 ↔ 42 px/s). Hamowanie z innych powodów (ściana, niski strop, reakcja „zauważył”) — jak dotąd.
func before_slide(delta: float) -> void:
	var acc := float(cfg().get("accel", 0.0))
	if acc <= 0.0:
		return
	var want: float = e.velocity.x
	var speeding := absf(want) > absf(_vx) + 0.01 or want * _vx < 0.0
	if speeding or (holding and absf(want) < absf(_vx)):
		e.velocity.x = move_toward(_vx, want, acc * delta)

func after_slide() -> void:
	_vx = e.velocity.x

func after_phase_move() -> void:
	_vx = e.velocity.x

## Stoi albo szykuje krzyk: patrzy na cel, ślad lub najbliższego gracza. W marszu patrzy tam, dokąd idzie.
func look_at_point() -> Vector2:
	if not e.active:
		return Vector2(INF, INF)
	if not e.winding and absf(e.velocity.x) > float(e._def["speed"]) * 0.5:
		return Vector2(INF, INF)
	if e._target != null and is_instance_valid(e._target) and not e._target.dead:
		return e._target.global_position
	if e._has_lead:
		return e._last_known
	var p = e._nearest_player()
	return p.global_position if p != null else Vector2(INF, INF)

## Cel wzroku widoku (E5): jak `look_at_point`, ale także w marszu (głowa patrzy na cel, ciało idzie przodem).
func _look_target() -> Vector2:
	if not e.active or not e.alive:
		return Vector2(INF, INF)
	if e._target != null and is_instance_valid(e._target) and not e._target.dead:
		return e._target.global_position
	if e._has_lead:
		return e._last_known
	var p = e._nearest_player()
	return p.global_position if p != null and p.global_position.distance_to(e.global_position) <= float(e._def.get("sight", 260.0)) else Vector2(INF, INF)

## Kierunek modelu liczy serwer (`_update_facing`): w ruchu z przesunięcia, a stojąc z `look_at_point`.
func server_facing() -> bool:
	return true

func view_extra(d: Dictionary) -> void:
	d["resets"] = resets
	if e._sp != 0:
		d["windup_remaining"] = maxf(tele_t, 0.0)
		d["windup_duration"] = tele_duration
	if e.winding:
		d["motion_action"] = {SP_SCREAM: "ritual", SP_SUMMON: "summon"}.get(e._sp, "claw")      # `_sp` zna też klient, `_windup` nie
	d["alert"] = bool(d["alert"]) or e._sp != 0                                      # w zapowiedzi oczy żarzą się
	d["tele"] = float(cfg().get("radius", 96.0)) if (e._sp == SP_SCREAM and e.winding) else 0.0   # promień (px) pierścienia zapowiedzi fali
	d["channel_hurt"] = channel_hurt / 7.0 if e._sp == SP_SUMMON else 0.0
	# leczeni (priest_fx.gd): kto (`heal_ids`) i gdzie jest teraz (`beams`, środek ciała)
	var pts := PackedVector2Array()
	var ids := PackedInt64Array()
	if e.alive and e._heal_fx_t > 0.0 and e.is_inside_tree():
		for n: String in e._heal_who:
			var o: Node2D = e.get_parent().get_node_or_null(n)
			if o != null and o.alive:
				pts.append(o.global_position + Vector2(0.0, -(o._def["size"] as Vector2).y * 0.5))
				ids.append(o.get_instance_id())
	d["beams"] = pts
	d["heal_ids"] = ids
	d["heal_left"] = e._heal_fx_t if not ids.is_empty() else 0.0
	# głowa śledzi cel (przegląd ruchu E5, enemy3d.gd SPEC `track`): także w marszu, bo `look_at_point` ślepnie tylko na kierunek ciała
	var lp := _look_target()
	d["look"] = Vector3(lp.x - e.global_position.x, lp.y - e.global_position.y, 1.0) if is_finite(lp.x) else Vector3.ZERO

## Śmierć: wezwani padają razem z nim (jak potomstwo bossa), a Trzoski z mapy w pobliżu tracą morale jak po śmierci kolegi z watahy.
## Wezwani padają po kolei (przegląd ruchu E7): najbliższy po `minion_death` [0] s, najdalszy po [1] s, pozostali równo pomiędzy, z rozrzutem
## ±0,03 s — do 1.7.890 padali w tej samej klatce co on.
func on_death() -> void:
	_quiet()
	var at: Vector2 = e.global_position
	var spread: Array = cfg().get("minion_death", [0.1, 0.5])
	var left: Array = alive_minions().duplicate()
	left.sort_custom(func(a: Node2D, b: Node2D) -> bool: return a.global_position.distance_squared_to(at) < b.global_position.distance_squared_to(at))
	for i in left.size():
		var m: Node2D = left[i]
		var delay := lerpf(float(spread[0]), float(spread[1]), float(i) / maxf(1.0, float(left.size() - 1))) + randf_range(-0.03, 0.03)
		e.get_tree().create_timer(maxf(delay, 0.02), false, true).timeout.connect(func() -> void:
			if is_instance_valid(m) and m.alive:
				m.take_bullet(at, 9999.0))
	minions.clear()
	var pack_r := 220.0
	for o in e._near(e.global_position, pack_r):
		if not is_instance_valid(o) or o == e or o.get_script() != e.get_script() or not o.alive or not o.active:
			continue
		if o.global_position.distance_to(e.global_position) <= pack_r and o._beh.has_method("on_packmate_died"):
			o._beh.on_packmate_died(false, e.global_position)

func _player_in_trigger() -> bool:
	var trig := float(cfg().get("trigger", 110.0))
	var c: Vector2 = e.body_center()
	for p in e.get_tree().get_nodes_in_group("players"):
		if p.dead or p.is_queued_for_deletion():
			continue
		if p.hurt_point(c).distance_to(c) <= trig and _in_wail(p, c):
			return true
	return false

## Czy krzyk dojdzie do gracza: na tym samym poziomie jak cios (ściana po drodze zatrzymuje), a wyżej albo niżej potrzebna jest wolna linia
## od piersi albo z ust do tułowia albo głowy gracza. Podłoga i strop go zatrzymują (decyzja autora 2026-12-26), stopień, zbocze i brzeg półki
## nie; kładka z desek też nie, tak jak przy wybuchu.
func _in_wail(p: Node2D, from: Vector2) -> bool:
	if absf(p.global_position.y - e.global_position.y) <= 6.0:
		return not e._wall_between(p)
	var space: PhysicsDirectSpaceState2D = e.get_world_2d().direct_space_state
	var mouth := Vector2(from.x, e.global_position.y - (e._def["size"] as Vector2).y + 3.0)
	for a: Vector2 in [from, mouth]:
		for b: Vector2 in [p.hurt_point(from), p.hurt_point(from - Vector2(0.0, 1000.0))]:
			if space.intersect_ray(PhysicsRayQueryParameters2D.create(a, b, Layers.WALL)).is_empty():
				return true
	return false

## Koniec zapowiedzi: fala krzyku — hałas, ogłuszenie graczy w zasięgu, dźwięk i pierścień na wszystkich peerach.
func _scream() -> void:
	_gesture("ritual")
	var c := cfg()
	e._sp = 0
	e.winding = false
	scream_cd = float(c.get("scream_cd", 8.0)) * Difficulty.m("enemy_cd")
	NoiseMgr.add_noise(float(c.get("noise", 8.0)), e.global_position, "enemy")
	var origin: Vector2 = e.body_center()
	var r := float(c.get("radius", 96.0))
	var stunned := 0
	for p in e.get_tree().get_nodes_in_group("players"):
		if p.dead or p.is_queued_for_deletion():
			continue
		if p.hurt_point(origin).distance_to(origin) <= r and _in_wail(p, origin):
			p.deliver_stun(float(c.get("stun", 0.8)), "kaplan")
			stunned += 1
	e._log_elite("scream", {"stunned": stunned})
	if NoiseMgr.has_network():
		e._scream_fx.rpc()
	else:
		e._scream_fx()

## Leczenie rannych Trzosków w zasięgu z czystą linią; światło od dłoni do nich widzą wszyscy peerzy (`_heal_fx`).
func _tick_heal(delta: float) -> void:
	heal_t -= delta
	if heal_t > 0.0:
		return
	var c := cfg()
	heal_t = float(c.get("heal_every", 1.0))
	var r := float(c.get("heal_r", 112.0))
	var who := PackedStringArray()
	for o in e._near(e.global_position, r):
		if not is_instance_valid(o) or o == e or o.get_script() != e.get_script() or not o.alive:
			continue
		if String(o._def.get("behavior", "")) != "pack" or o.hp >= o._max_hp:
			continue
		if o.global_position.distance_to(e.global_position) > r or not _line_clear(o):
			continue
		o.hp = minf(o._max_hp, o.hp + o._max_hp * float(c.get("heal_pct", 0.10)))
		who.append(String(o.name))
	if not who.is_empty():
		if NoiseMgr.has_network():
			e._heal_fx.rpc(who)
		else:
			e._heal_fx(who)
		# Gest raz na `bless_every` s, tylko gdy nie zasłoni zapowiedzi (klip kontaktu wstrzymuje klip zapowiedzi, `enemy3d.gd: _advance_motion`)
		# i nie przerwie powrotu po innym geście (E2: dłonie skakały o 1 m).
		if broken_t > 0.0:
			pass                                                  # leczenie w następnym tiku kasowało odrzut i odłamki: u klienta oba zdarzenia mieściły się w jednej klatce
		elif bless_t <= 0.0 and gesture_t <= 0.0 and not e.winding and scream_cd > 1.0 and summon_t > 1.0 and not _player_in_trigger():
			bless_t = float(c.get("bless_every", 3.0))
			_gesture("bless")
		elif gesture_t <= 0.0 and swing_t <= 0.0 and not e.winding:
			e.visual_attack("mend")                              # między pełnymi gestami sama dłoń; bez `gesture_t`, więc pazur i krzyk nie czekają

func _line_clear(o: Node2D) -> bool:
	var from: Vector2 = e.global_position + Vector2(0.0, -20.0)
	var q := PhysicsRayQueryParameters2D.create(from, o.global_position + Vector2(0.0, -6.0), Layers.WORLD)
	return e.get_world_2d().direct_space_state.intersect_ray(q).is_empty()
