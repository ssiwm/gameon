extends SceneTree
## ENet z migawką zapowiedzi i jawnym kontaktem; relay UDP wprowadza opóźnienie i straty. Szarża Ślepca (ENEMY_POLISH_PLAN.md E4):
## stan AI `LUNGE` z `_sync` daje u klienta animację „run”, pozę `charge` i tempo kroku z budowy ciała (`_charge_step`) jak u serwera.
## Serwer nie idzie według zegara: etap (`STAGES`) trwa, aż klient potwierdzi wszystko, co miał w nim zobaczyć. Zgubiona paczka niezawodna wraca
## z ponowienia i zatrzymuje wszystkie późniejsze, więc ataki wysłane 0,4 s po sobie dochodziły czasem w jednej klatce: klient widział tylko ostatni
## i test padał na dobrym kodzie. Relay, serwer i klienta uruchamia razem `test_enemy_motion_network.sh`.
const Enemy3D := preload("res://scripts/enemy3d.gd")
const Mole := preload("res://scripts/enemy_mole.gd")

enum {CRATE_WINDUP, CRATE_THROW, BOULDER_WINDUP, BOULDER_THROW, CHARGE}
## Etap: nazwa, najkrótszy czas [s] (w zapowiedzi rzutu to jej długość) i to, co klient ma w nim zobaczyć: najpierw skutki zdarzeń niezawodnych,
## potem reszta; „wynik” to końcowe sprawdzenie klienta.
const STAGES := [
	["zamach skrzynią, kopanie", 0.9, ["skrzynia"], ["zamach", "licznik trafień", "obie łapy"]],
	["rzut skrzynią", 0.3, ["kontakt throw", "chwyt 1"], []],
	["zamach głazem, wezwanie, szarża Ślepca, zaparcie", 0.7, ["wezwanie", "wezwany Trzosek"], ["głaz", "dwa trafienia", "szarża Ślepca", "zaparcie"]],
	["rzut głazem", 0.4, ["kontakt throw_boulder", "chwyt 2"], []],
	["szarża Wołka", 0.0, ["kontakt charge", "chwyt 3"], ["wynik"]],
]
## Limity zatrzymują tylko test, który stanął. Liczy je zegar ścienny, jak w ENet: suma `dt` rozjeżdża się z nim w długich klatkach i przy `--fixed-fps`.
const JOIN_LIMIT := 60.0                     ## s na start klienta i połączenie
const STAGE_LIMIT := 30.0                    ## s na etap: dłużej ENet nie czeka na potwierdzenie paczki i sam zrywa połączenie (zwykle już po szóstej stracie z rzędu)
const PART_LIMIT := 3.0                      ## s, przez które serwer po wyniku czeka na odejście klienta
const FIRST_STROKE := 14                     ## ciosy łap ruszają tuż przed zawinięciem 4-bitowego licznika
const SETTLE := 0.7                          ## s u klienta (suma `dt`, sieć nie ma na nią wpływu), po których poza szarży i przechył zaparcia muszą się zgadzać

## Co klient już zobaczył (`seen`): u niego i, po potwierdzeniu, na serwerze. `due`: skutki zdarzeń, które do klienta już doszły. Serwer wysyła numer
## etapu (`sent`) tuż za jego zdarzeniami, tą samą kolejką, więc klient musi je wtedy pokazywać. Samo czekanie na potwierdzenie przepuszczało
## zapowiedź, głaz i kontakt spóźnione o sekundę, bo etap trwa, aż klient je zobaczy.
class Steps extends Node:
	var seen := {}
	var due := []
	@rpc("any_peer", "call_remote", "reliable")
	func saw(what: String) -> void:
		seen[what] = true
	@rpc("authority", "call_remote", "reliable")
	func sent(n: int) -> void:
		due += STAGES[n][2]

var steps := Steps.new()
var stage := -1
var stage_at := 0.0                          ## początek etapu albo czekania na drugą stronę [s zegara]
var play_at := 0.0
var done := false
var mole: Node
var mole_model: Node3D
var dug_sides := 0
var cling_t := 0.0
var actor: Node
var stalker: Node
var model: Node3D
var stalker_model: Node3D
var server := false
var previous_seq := 0
var previous_grab := 0
var priest: Node
var priest_model: Node3D
var priest_seq := 0
var hit_model: Node3D
var hit_first := -2
var hit_early := 0
var blind: Node
var blind_model: Node3D
var lunge_t := 0.0
var peer := ENetMultiplayerPeer.new()

func _initialize() -> void:
	_start.call_deferred()

func _start() -> void:
	server = "--motion-server" in OS.get_cmdline_user_args()
	var port := 18974
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--motion-port="): port = arg.substr(14).to_int()
	var result := peer.create_server(port, 1) if server else peer.create_client("127.0.0.1", port)
	if result != OK:
		finish(false, "ENet setup=" + str(result))
		return
	root.multiplayer.multiplayer_peer = peer
	steps.name = "MotionSteps"
	root.add_child(steps)
	actor = (load("res://scenes/enemy.tscn") as PackedScene).instantiate()
	actor.name = "MotionActor"
	actor.kind = "wolek"
	root.add_child(actor)
	actor.set_physics_process(false)
	actor.set_process(false)
	# Wołek już w walce: inaczej przywołany Trzosek Kapłana budzi go „watahą” i ryk (`alert_gesture`) zajmuje numer w `attack_seq`.
	actor.active = true
	stalker = (load("res://scenes/stalker.tscn") as PackedScene).instantiate()
	stalker.name = "MotionStalker"
	root.add_child(stalker)
	stalker.set_physics_process(false)
	stalker.set_process(false)
	priest = (load("res://scenes/enemy.tscn") as PackedScene).instantiate()
	priest.name = "MotionPriest"
	priest.kind = "kaplan"
	root.add_child(priest)
	priest.set_physics_process(false)
	priest.set_process(false)
	blind = (load("res://scenes/enemy.tscn") as PackedScene).instantiate()
	blind.name = "MotionBlind"
	blind.kind = "slepiec"
	root.add_child(blind)
	blind.set_physics_process(false)
	blind.set_process(false)
	mole = (load("res://scenes/enemy.tscn") as PackedScene).instantiate()
	mole.name = "MotionMole"
	mole.kind = "lupacz"
	root.add_child(mole)
	mole.set_physics_process(false)
	mole.set_process(false)
	if not server:
		mole_model = Enemy3D.new()
		root.add_child(mole_model)
		mole_model.setup("lupacz")
		model = Enemy3D.new()
		root.add_child(model)
		model.setup("wolek")
		stalker_model = Enemy3D.new()
		root.add_child(stalker_model)
		stalker_model.setup("stalker")
		priest_model = Enemy3D.new()
		root.add_child(priest_model)
		priest_model.setup("kaplan")
		hit_model = Enemy3D.new()
		root.add_child(hit_model)
		hit_model.setup("slepiec")
		blind_model = Enemy3D.new()
		root.add_child(blind_model)
		blind_model.setup("slepiec")
	stage_at = _now()

func _now() -> float:
	return Time.get_ticks_usec() / 1000000.0

## Czy druga strona jest na łączu.
func _online() -> bool:
	return peer.get_connection_status() == MultiplayerPeer.CONNECTION_CONNECTED and not root.multiplayer.get_peers().is_empty()

## Klient zobaczył `what`. Potwierdzenie idzie raz, przez ten sam relay, więc też bywa zgubione i ponowione.
func _saw(what: String) -> void:
	if steps.seen.has(what): return
	steps.seen[what] = true
	steps.saw.rpc_id(1, what)

## Czego z etapu `n` klient jeszcze nie zobaczył.
func _missing(n: int) -> Array:
	return (STAGES[n][2] + STAGES[n][3] as Array).filter(func(what: String) -> bool: return not steps.seen.has(what))

## Dobry wynik nie kończy jeszcze procesu: ostatnie potwierdzenie też może zginąć, a ENet ponawia je tylko, póki obie strony żyją.
## Klient odchodzi więc po „koniec” od serwera, a serwer po kliencie.
func finish(ok: bool, label: String) -> void:
	print(("PASS" if ok else "FAIL") + " enemy motion network: " + label)
	done = ok
	stage_at = _now()
	if not ok: _leave(1)

func _leave(code: int) -> void:
	peer.close()
	for node in [mole_model, mole, model, stalker_model, priest_model, hit_model, blind_model, actor, stalker, priest, blind, steps]:
		if is_instance_valid(node): node.free()
	actor = null
	# Stalker uruchamia pętlę szeptu i akcent muzyczny także w kliencie headless.
	root.get_node("Audio").quit_game(code)

func _process(dt: float) -> bool:
	if actor == null: return false
	if done:
		if not _online() or steps.seen.has("koniec") or (server and _now() - stage_at > PART_LIMIT): _leave(0)
	elif server:
		_server_tick()
	elif peer.get_connection_status() == MultiplayerPeer.CONNECTION_DISCONNECTED:
		finish(false, "client: brak połączenia z serwerem; widziane: " + ", ".join(steps.seen.keys()))
	else:
		var info: Dictionary = actor.view_info()
		# Przed połączeniem węzeł jest „offline” (sam sobie serwerem) — w grze klient tworzy wrogów dopiero po połączeniu.
		if peer.get_connection_status() == MultiplayerPeer.CONNECTION_CONNECTED:
			mole._beh.present(dt)
			var digging: Dictionary = mole.view_info()
			mole_model.motion_context(digging)
			mole_model.pose(dt, "idle", false, Color.WHITE, 0.0, 1, true, 0.0, int(digging.sp))
			var ap: AnimationPlayer = mole_model.get("_ap")
			if ap.assigned_animation == &"dig" and digging.get("dig_stroke", -1.0) == 0.0 and int(digging.dig_n) < FIRST_STROKE:      # po zawinięciu licznika
				var side := int(digging.dig_n) & 1
				var phase := ap.current_animation_position / ap.current_animation_length
				if is_equal_approx(phase, 0.42 if side == 0 else 0.92):
					dug_sides |= 1 << side
				if dug_sides == 3: _saw("obie łapy")
			cling_t = cling_t + dt if int(digging.sp) == -Mole.Dig.CLING and ap.assigned_animation == &"cling" else 0.0
			if cling_t > SETTLE:
				var pitch := float(mole_model.get("_dig_pitch"))
				if absf(pitch - PI / 4.0) >= 0.02:
					finish(false, "zaparcie Łupacza: po %.1f s przechył %.2f zamiast %.2f rad" % [cling_t, pitch, PI / 4.0])
					return false
				_saw("zaparcie")
			if hit_first == -2 and int(info["hit_seq"]) >= 0:
				hit_first = int(info["hit_seq"])
			if hit_first == 5: _saw("licznik trafień")
			var reacted: int = hit_model.track_hits(info)
			if int(info["hit_seq"]) <= 5: hit_early += reacted
			if int(hit_model.get("hit_reacts")) == 2: _saw("dwa trafienia")
		hit_model.pose(dt, "idle", false, Color.WHITE)
		# szarża Ślepca: animację wybiera zachowanie z odtworzonego stanu AI (enemy_blind.gd `anim`), krok z budowy ciała
		var b_anim: String = blind._beh.anim("walk", true)
		blind_model.pose(dt, b_anim, false, Color.WHITE, 0.0, 1, true, 0.0, 0, false, 168.0, 168.0 * dt)
		lunge_t = lunge_t + dt if b_anim == "run" else 0.0
		if lunge_t > SETTLE:
			# bieg z fazą lotu (blind_motion.gd): stopa stoi tylko przez `RUN_DUTY` cyklu, więc cykl jest dłuższy niż 4 × pół wykroku
			var charge_px := 2.0 * float(blind_model.get("_charge_m")) / Enemy3D.BlindMotion.RUN_DUTY * float(blind_model.get("_scale")) / Enemy3D.PX
			var charge := float((blind_model.get("_w") as Dictionary).get("charge", 0.0))
			var cycle_px := float(blind_model.call("gait_cycle_px"))
			if charge <= 0.9 or charge_px <= 1.0 or absf(cycle_px - charge_px) >= 0.001:
				finish(false, "szarża Ślepca: po %.1f s biegu udział pozy %.2f, droga na cykl kroku %.1f zamiast %.1f px" % [lunge_t, charge, cycle_px, charge_px])
				return false
			_saw("szarża Ślepca")
		var grab: Dictionary = stalker.view_info()
		stalker_model.motion_context(grab)
		if int(grab["attack_seq"]) > previous_grab:
			previous_grab = int(grab["attack_seq"])
			stalker_model.trigger("attack")
			stalker_model.pose(dt, "idle", false, Color.WHITE)
			if stalker_model.motion_phase() != "contact" or not is_equal_approx(float(grab["target_y"]), -14.3) or stalker._facing != -1.0:
				finish(false, "Stalker target/contact mismatch")
				return false
			_saw("chwyt %d" % previous_grab)
		else:
			stalker_model.pose(dt, "windup" if grab["winding"] else "idle", false, Color.WHITE)
		var pi: Dictionary = priest.view_info()
		if int(pi["attack_seq"]) > priest_seq:
			priest_seq = int(pi["attack_seq"])
			priest_model.trigger("attack", String(pi["attack_action"]))
			priest_model.pose(dt, "idle", false, Color.WHITE)
			if priest_model.motion_phase() == "contact" and priest_model.get("_motion_name") == "summon": _saw("wezwanie")
		if root.has_node("PriestSpawn_MotionPriest_1"): _saw("wezwany Trzosek")
		model.motion_context(info)
		var sequence := int(info["attack_seq"])
		if sequence > previous_seq:
			model.trigger("attack", String(info["attack_action"]))
			previous_seq = sequence
			model.pose(dt, "idle", false, Color.WHITE)
			if model.motion_phase() != "contact" or model.get("_motion_name") != info["attack_action"]:
				finish(false, "contact or action mismatch")
				return false
			_saw("kontakt " + String(info["attack_action"]))
		else:
			model.pose(dt, "windup" if info["winding"] else "idle", false, Color.WHITE)
		if info["winding"] and sequence == 0:
			if model.motion_phase() != "anticipation" or info["windup_duration"] <= 0.0 or info["grounded"]:
				finish(false, "windup/grounded snapshot mismatch")
				return false
			_saw("zamach")
			if String(info.get("throw_crate", "")) == "Crate2" and String(info.get("motion_action", "")) == "throw" and not bool(info.get("throw_boulder", false)):
				_saw("skrzynia")
		if info["winding"] and sequence == 1 and bool(info.get("throw_boulder", false)) and String(info.get("motion_action", "")) == "throw_boulder" and String(info.get("throw_crate", "")) == "":
			_saw("głaz")
		# Co doszło, musi być widać od razu: skutki zdarzeń, a zapowiedź razem z licznikiem trafień z tej samej migawki (5: skrzynia, 7: głaz).
		var due: Array = steps.due + (["zamach"] if hit_first >= 0 else []) + (["głaz"] if int(info["hit_seq"]) == 7 else [])
		for what: String in due:
			if not steps.seen.has(what) and (what != "skrzynia" or info["winding"]):      # nazwa skrzyni bywa przed pierwszą migawką
				finish(false, "client: „%s” doszło, a klient tego nie pokazuje" % what)
				return false
		if sequence == 3 and previous_grab == 3:
			stalker._visual_attack(1, -100.0, 1.0)
			stalker._sync(Vector2.ZERO, true, false, 0.0, 0.0, -100.0)
			var missing := []
			for n in STAGES.size(): missing += _missing(n)
			print("Łupacz ENet: strony %d/3; zostało: %s" % [dug_sides, ", ".join(missing)])
			finish(missing == ["wynik"] and root.has_node("PriestSpawn_MotionPriest_1")
				and String(actor.view_info().get("throw_crate", "")) == "" and stalker._facing == -1.0 and is_equal_approx(float(stalker.view_info()["target_y"]), -14.3)
				and hit_first == 5 and hit_early == 0 and int(hit_model.get("hit_reacts")) == 2 and int(info["hit_from"]) == -1,
				"client: snapshot, contact, crate/boulder sync, 3 attacks, summon, lunge, Stalker target/facing, hit_seq %d→%d reacts %d (early %d)" % [hit_first, int(info["hit_seq"]), int(hit_model.get("hit_reacts")), hit_early])
			if done: _saw("wynik")
	return false

func _server_tick() -> void:
	var age := _now() - stage_at
	if stage < 0:
		if _online(): _enter(CRATE_WINDUP)
		elif age > JOIN_LIMIT: finish(false, "server: przez %.0f s nie dołączył klient" % JOIN_LIMIT)
		return
	var missing := _missing(stage)
	if not _online() or age > STAGE_LIMIT:
		finish(false, "server: etap „%s”: %s po %.1f s, bez potwierdzenia: %s" % [STAGES[stage][0], "koniec czasu" if _online() else "klient odszedł", age, ", ".join(missing)])
		return
	if missing.is_empty() and age >= float(STAGES[stage][1]):
		print("etap „%s”: %.1f s" % [STAGES[stage][0], age])
		if stage == CHARGE:
			finish(true, "server: windup + 3 resolved attacks + summon")
			steps.saw.rpc("koniec")
			return
		_enter(stage + 1)
	_send(_now() - stage_at)

## Zdarzenia etapu: każde idzie raz, kanałem niezawodnym.
func _enter(next: int) -> void:
	stage = next
	stage_at = _now()
	match stage:
		CRATE_WINDUP:
			play_at = stage_at
			actor.set_throw_crate("Crate2")
		CRATE_THROW:
			actor.set_throw_crate("")
			_attack("throw", 1)
		BOULDER_WINDUP:
			priest.visual_attack("summon")
			priest._priest_spawn.rpc("PriestSpawn_MotionPriest_1", Vector2(40.0, 0.0))
			# Wezwany rusza dopiero, gdy klient go ma. Migawka dla węzła, którego tam jeszcze nie ma, to trzy błędy silnika i 20 ms,
			# a z `--fixed-fps` (klatki bez hamulca) idą ich tysiące na sekundę: klient stawał, aż ENet zrywał połączenie.
			root.get_node("PriestSpawn_MotionPriest_1").set_physics_process(false)
		BOULDER_THROW:
			root.get_node("PriestSpawn_MotionPriest_1").set_physics_process(true)
			_attack("throw_boulder", 2)
		CHARGE: _attack("charge", 3)
	steps.sent.rpc(stage)

func _attack(action: String, grab: int) -> void:
	actor.visual_attack(action)
	stalker._visual_attack.rpc(grab, -14.3, -1.0)

## Migawki stanu, co klatkę; `age` s od początku etapu.
func _send(age: float) -> void:
	# Łapy przez zawinięcie 4-bitowego licznika, potem zaparcie w tunelu.
	mole._sp = -Mole.Dig.FLAT if stage < BOULDER_WINDUP else -Mole.Dig.CLING
	mole._beh.tun_dir = Vector2(1, -1).normalized()
	if stage == CRATE_WINDUP: mole._beh.strokes = FIRST_STROKE + floori(age / Mole.DIG_EVERY)
	mole._sync.rpc(Vector2.ZERO, 72.0, true, true, false, mole._sp, -1, 1.0, 0.0, 0.0, false, mole._beh.net_bits())
	# najpierw rzut skrzynią (`Crate2`), potem głazem (`beh_bits = 1`); trafienia: 5 sprzed wejścia klienta (bez reakcji), potem dwa w jednej paczce — od lewej
	var crate_wind := stage == CRATE_WINDUP
	var boulder_wind := stage == BOULDER_WINDUP
	var winding := crate_wind or boulder_wind
	var duration := float(STAGES[stage][1]) if winding else 0.0
	var remaining := maxf(duration - age, 0.0)
	actor._sync.rpc(Vector2.ZERO, 10.0, true, true, winding, 3 if winding else 0, -1, 1.0, remaining, duration, false, 1 if boulder_wind else 0, 5 if stage < BOULDER_WINDUP else 7, -1)
	stalker._sync.rpc(Vector2.ZERO, true, crate_wind, remaining if crate_wind else 0.0, 0.9, -14.3)
	var ai: Dictionary = (blind.get_script() as Script).get_script_constant_map()["Ai"]
	blind._sync.rpc(Vector2((_now() - play_at) * 168.0, 0.0), 100.0, true, true, false, 0, int(ai["LUNGE"]) if boulder_wind else int(ai["CHASE"]), 1.0)
