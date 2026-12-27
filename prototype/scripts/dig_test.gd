extends "res://scripts/stalker_test.gd"
## Strefy wydobycia (DESTRUCTION_PLAN.md D5) na mapie testowej t_dig: ruch i kopanie (pomiary ze spike'u S2), materiały i narzędzia, hałas,
## nawigacja i siatka dźwięku po wykopie, wybuch, stan strefy (migawka, wipe), czas przebudowy.
##
##   godot --headless --path . -- --host --nobot --mission=t_dig --digtest --autoquit=120
##   w oknie: + --digshots=KATALOG (zrzuty PNG w kluczowych chwilach; najpierw override.cfg z osobnym katalogiem zapisu)
##
## DigZone1: ziemia bez wtrąceń, kafle 2–11 × 10–17 (wierzch równo z podłogą hali); DigZone2: skała z żyłą, kafle 30–37 × 10–15.
## 1. wierzch strefy równo z sąsiednimi kaflami, przejście przez szew strefa / mapa bez zatrzymania i podskoku;
## 2. dół: ciosy kilofem w dół do głębokości 2 kafli, ile ciosów i czy da się wyskoczyć; zakopanie i wyjście stopniami po skosie;
## 3. tunel w bok z dna dołu: ciosy + marsz, czy postać się mieści, czy tunel schodzi w dół, postęp na cios (kęs 1/3 przejścia); schody po skosie;
## 4. nawigacja i siatka dźwięku: wykopany kafel przestaje być bryłą;
## 5. materiały i narzędzia (w dół, 2 kęsy): skała 4 ciosy, żyła 6, maczeta nie bierze skały (kilof wybiera się sam), ziemię maczetą 4 ciosy i ciszej;
## 6. wybuch (combat.gd `explode`) wycina koło w skale;
## 7. stan: migawka z punktu kontrolnego i wipe przywracają strefę (gęstość, kafle, nawigacja), gracz w zasypanym wykopie wychodzi na wierzch;
## 8. czasy przebudowy fragmentu (kontur + kolizja) i siatki 3D;
## 9. znajdźki (część 2): liczba i miejsca z ziarna (w głębi skały, odstęp), determinizm, skaner, odkopanie do połowy i błysk w latarce,
##    dźwięk ciosu w metal, przedmiot wypada i spada, wybuch odrzuca przedmiot, Nocny Dyżur, dziennik `dig_find`, wipe zakopuje;
## 10. osypywanie i wyspy (DigZone3 — żwir): dół osypuje się do stożka, masa zachowana, ziemia stoi, zasypany gracz wychodzi na wierzch
##    z ogłuszeniem, odcięty blok skały spada w całości i ląduje, stan dla dołączającego z materiałem, wipe i powrót do stanu.
## 11. pule znajdziek (część 3): cenna znajdźka czeka w łupie puli, wipe ją oddaje, udana misja zabiera ją z puli (potem drobnica),
##    odnowienie po 3 udanych misjach na innych mapach (nowe miejsca), Nocny Dyżur nie rusza puli, zapis w progress.cfg.
## 12. sygnał strefy: wejście (miejsce znaku 3D), podpowiedź „Kop” w pasku akcji (skała z kilofem, ziemia, z dala nic, milknie po
##    3 ciosach przy niej, osobno dla każdej strefy), porada o kopaniu i skanerze tylko na 1.1.
## 5a. ślady pracy (kopanie P2e): ciosy kilofem brudzą strój pyłem materiału i dają zadyszkę.
## 14. zawał stropu (kopanie P2d): szeroki tunel w ziemi bez podparcia — ostrzeżenie (czas z materiału, podpowiedź stempla), potem pas
##    stropu w żwir: zawał, gracz pod nim traci HP i wychodzi na wierzch z ogłuszeniem, tunel zasypany; stempel (trzymanie [E]) kosztuje
##    deskę i odwołuje ostrzeżenie, bez desek i złomu — „nomat”; wybuch przewraca stempel; wipe czyści stemple.
## 13. wykop pod skałą (kopanie P2c): strop nad głową w tunelu, na wierzchu nie; tło jak w podziemiach (level.gd `dig_cover_at`); miejsca
##    kapania na stropie w skale (dig_zone.gd `drip_spot`), w ziemi nie; pogłos wg ścian — w skale jaśniejszy, w ziemi głuchy.
## 15. Łupacz w pościgu (K3c, enemy_mole.gd `drive`): oś tunelu (normalna, przesunięcie osi, ciało mieści się w kapsule pod każdym kątem),
##    pazur (ziemia 1 pociągnięcie, skała 2, efekt bez bijącego), Łupacz zamknięty w komorze na dnie skały przekopuje się na wierzch do gracza
##    i go uderza; w oknie zrzuty `k3c_dig_1`, `k3c_dig_2`, `k3c_claw`; `--digonly=claw` — sam ten punkt.
## 16. zawały na drodze (G5, DIG_G5_PLAN.md) na mapach kampanii: 1.3 — ziemia w chodniku przebita kilofem z marszem i stemplem w połowie,
##    zasypany szyb przekopany w dół z powierzchni; 1.2 — zasypany właz w piwnicy. Bez znajdziek i budzenia, czoła z obu stron, przebity
##    dopiero po przejściu (napis raz, znak ZAWAŁ gaśnie, dziennik `dig_plug`, pole `plug` w `mission_end.dig`), nawigacja skraca drogę,
##    wipe zamyka zawał, migawka niesie „przebity”. Ładuje mapy kampanii, więc idzie na końcu; `--digonly=plug` — sam ten punkt.
## 17. trasy Łupacza (LUPACZ_PLAN.md L6) — tylko z `--digonly=routes` i dodatkową strefą `--digzone=t_dig:12,10,24,19,rock,1101,0.12`:
##    L6 — trzy ślady z nagrań (z `--soak` 30 losowych): przebicie do gracza z p95 ≤ 11 s razem z zapowiedzią przebicia, postój ≤ 1,2 s,
##    spadek ≤ 16 px, drgania przed wyjściem, zapowiedź, gdy grunt pod graczem się otwiera; kąty 0–90° co 15° w skale i co 30° w ziemi,
##    w górę i w dół, w obie strony (w skale ≥ 12 px/s); gotowy tunel bez ponownego kopania; ślad za brzegiem strefy (z `--soak` 8 razy) —
##    pierścień nietknięty, nigdy w skale, w 9 s oddaje pościg nawigacji.
## Wynik: linie [DIG-TEST] (PASS / FAIL / INFO) i kod wyjścia.

const Layers := preload("res://scripts/layers.gd")
const Weapons := preload("res://scripts/weapons.gd")
const SaveFile := preload("res://scripts/save_file.gd")
const Level3D := preload("res://scripts/level3d.gd")

const DigMats := preload("res://scripts/dig_materials.gd")
const Vfx := preload("res://scripts/vfx.gd")
const Combat := preload("res://scripts/combat.gd")
const DigZone := preload("res://scripts/dig_zone.gd")
const Lights := preload("res://scripts/lights.gd")
const Throwables := preload("res://scripts/throwables.gd")
const NightShift := preload("res://scripts/night_shift.gd")
const SessionLog := preload("res://scripts/session_log.gd")
const Hints := preload("res://scripts/hints.gd")
const Actions := preload("res://scripts/actions.gd")
const LOG_DIR := "user://test_dig_sessions"

var zone: Node2D
var rock: Node2D
var pick := -1
var blade := -1
var _noise: Array = []                    ## [ilość, pozycja] hałasu „dig” z NoiseMgr.noise_added

func check(label: String, ok: bool) -> void:
	total += 1
	if not ok:
		failed += 1
	print("[DIG-TEST] %s  %s" % ["PASS" if ok else "FAIL", label])

func info(label: String) -> void:
	print("[DIG-TEST] INFO  %s" % label)

func _finish() -> void:
	print("[DIG-TEST] ==== %s (%d/%d) ====" % ["PASS" if failed == 0 else "FAIL", total - failed, total])
	Audio.quit_game(1 if failed > 0 else 0)

func run(m: Node2D) -> void:
	main = m
	level = m.level
	await get_tree().create_timer(1.0).timeout
	player = m.get_node("Players").get_node_or_null("1")
	zone = level.get_node_or_null("DigZone1")
	rock = level.get_node_or_null("DigZone2")
	check("mapa t_dig ma gracza i dwie strefy wydobycia (%s)" % level.map_id, player != null and zone != null and rock != null and level.map_id == "t_dig")
	if player == null or zone == null or rock == null:
		_finish()
		return
	for e in get_tree().get_nodes_in_group("enemies"):
		if String(e.get_meta("chamber", "")) == "":         # gniazdo komory (K5b) śpi zamknięte w skale — sprawdza je sekcja K5b
			e.queue_free()
	Director.set_process(false)
	zone.cracks_on = false                     # szczeliny (K2) zmieniają kęs — liczby ciosów na materiał liczone bez nich; sekcja K2 je włącza
	rock.cracks_on = false
	zone.wakes_on = false                      # budzenie wrogów (K3) też — sekcja K3 je włącza
	rock.wakes_on = false
	pick = Weapons.index_of("kilof")
	blade = Weapons.index_of("maczeta")
	NoiseMgr.noise_added.connect(_on_noise)
	var dig0: int = (level._dig_cells as Dictionary).size()
	if "--digonly=routes" in OS.get_cmdline_user_args():
		await _mole_routes()
		_finish()
		return
	if "--digonly=slope" in OS.get_cmdline_user_args():      # szybki przebieg samego zejścia po zboczu (strojenie animacji)
		await _slope()
		_finish()
		return
	if "--digonly=claw" in OS.get_cmdline_user_args():      # sam Łupacz przekopujący się do gracza (strojenie kopania i klipu `dig`)
		await _claw_k3c()
		_finish()
		return
	if "--digonly=submerge" in OS.get_cmdline_user_args():  # samo zanurzenie Łupacza
		await _submerge_k3d()
		_finish()
		return
	if "--digonly=resurface" in OS.get_cmdline_user_args():  # powrót zanurzonego do kopiącego obok (LUPACZ_PLAN.md L0)
		await _resurface_l0()
		_finish()
		return
	if "--digonly=tremor" in OS.get_cmdline_user_args():     # zmysł drgań, tempo i zryw Łupacza (LUPACZ_PLAN.md L1)
		await _tremor_l1()
		_finish()
		return
	if "--digonly=grab" in OS.get_cmdline_user_args():       # chwyt spod ziemi (LUPACZ_PLAN.md L2)
		await _grab_l2()
		_finish()
		return
	if "--digonly=undermine" in OS.get_cmdline_user_args():  # podkop stropu (LUPACZ_PLAN.md L3)
		await _undermine_l3()
		_finish()
		return
	if "--digonly=plug" in OS.get_cmdline_user_args():       # zawały na drodze 1.2 i 1.3 (DIG_G5_PLAN.md)
		await _plug_g5()
		_finish()
		return
	check("kafle stref są na starcie bryłą dla nawigacji (%d kafli: 80 + 48 + 48 + 16 — komora DigZone4 to powietrze)" % dig0, dig0 == 192 and level._is_solid(5, 12) and level._is_solid(33, 12))
	await _surface()
	await _pit()
	await _tunnel()
	_nav_check(dig0)
	await _materials()
	await _acoustics()
	await _blast()
	await _state(dig0)
	await _finds()
	await _gravel()
	await _pools()
	await _loot_k1()
	await _signals_k2()
	await _wake_k3()
	await _claw_k3c()
	await _submerge_k3d()
	await _resurface_l0()
	await _tremor_l1()
	await _grab_l2()
	await _undermine_l3()
	await _minimap_k5()
	await _chamber_k5b()
	await _signals()
	await _collapse()
	await _slope()
	_timings()
	await _plug_g5()                         # ładuje mapy kampanii — ostatni
	_finish()

## K3c: Łupacz przekopuje się do gracza (enemy_mole.gd `drive`, pazur dig_materials.gd Tool.CLAW, dig_zone.gd `claw_dig`).
func _claw_k3c() -> void:
	var Mole := preload("res://scripts/enemy_mole.gd")
	check("K3c: oś tunelu — normalna w górę, dno równo ze stopami przy kopaniu poziomym, od 45° oś przez środek, ciało 13 × 10 mieści się pod każdym kątem",
		Mole.tun_normal(Vector2.RIGHT).is_equal_approx(Vector2.UP) and Mole.tun_normal(Vector2.LEFT).is_equal_approx(Vector2.UP)
		and Mole.tun_normal(Vector2(1, 1).normalized()).y < 0.0 and is_equal_approx(Mole.tun_bias(Vector2.RIGHT), Mole.TUN_FLOOR)
		and is_zero_approx(Mole.tun_bias(Vector2(1, -1).normalized())) and is_zero_approx(Mole.tun_bias(Vector2.UP)) and _mole_body_fits(Mole))
	zone.reset_to(PackedByteArray())
	rock.reset_to(PackedByteArray())
	await _frames(0.1)
	var zr: Rect2 = zone.rect_px()
	var rr: Rect2 = rock.rect_px()
	var fx0: int = rock.fx_hits
	var n1 := 0
	var c1 := Vector2(zr.get_center().x, TOP + 40.0)
	while zone.claw_rock(c1, Mole.DIG_HALF, Mole.DIG_ROUND) and n1 < 5:
		zone.claw_dig(c1, Mole.DIG_HALF, Mole.DIG_ROUND, Vector2.LEFT)
		n1 += 1
	var n2 := 0
	var c2 := Vector2(rr.get_center().x, TOP + 40.0)
	while rock.claw_rock(c2, Mole.DIG_HALF, Mole.DIG_ROUND) and n2 < 5:
		rock.claw_dig(c2, Mole.DIG_HALF, Mole.DIG_ROUND, Vector2.LEFT)
		n2 += 1
	await _frames(0.05)
	check("K3c: pazur bierze ziemię jednym pociągnięciem (%d), skałę dwoma (%d), efekt ciosu bez bijącego" % [n1, n2],
		n1 == 1 and n2 == 2 and rock.fx_hits > fx0 and int(rock.fx_last.get("tool", -1)) == DigMats.Tool.CLAW and int(rock.fx_last.get("by", 0)) == -1)
	zone.reset_to(PackedByteArray())
	rock.reset_to(PackedByteArray())
	await _frames(0.1)
	# komora na dnie skały, gracz na wierzchu strefy po drugiej stronie — skała dookoła, żadnej drogi poza kopaniem
	var cell := Vector2(rr.position.x + 24.0, rr.end.y - 14.0)
	rock.apply_dig(cell, Vector2(12.0, 7.0), 2.0, DigMats.Tool.BLAST)
	var goal := Vector2(rr.end.x - 24.0, TOP - 0.5)
	_place_player(goal)
	player.hp = player.MAX_HP
	var hp0: int = player.hp
	var solid0 := _solid_count(rock)
	var names: Array = Director.spawn_at(["lupacz"], Vector2(cell.x, cell.y + 8.0), goal)
	await _frames(0.1)
	var mole = level.get_node_or_null(String(names[0])) if names.size() == 1 else null
	check("K3c: Łupacz w zamkniętej komorze %.0f px pod graczem" % (cell.y - goal.y), mole != null and bool(mole.active))
	if mole == null:
		return
	var t := 0.0
	var dug_seen := false
	var max_up := 0.0
	var shots := ["k3c_dig_1", "k3c_dig_2"]
	while t < 40.0 and player.hp >= hp0 and is_instance_valid(mole) and bool(mole.alive):
		await get_tree().physics_frame
		t += 1.0 / float(Engine.physics_ticks_per_second)
		dug_seen = dug_seen or int(mole._sp) < 0
		if not shots.is_empty() and int(mole._sp) < 0 and t > 1.0 + 1.4 * float(2 - shots.size()):
			await _shot(String(shots.pop_front()), Callable(), 0.05)       # w oknie: pętla `dig` w trakcie kopania
		max_up = maxf(max_up, cell.y + 8.0 - mole.global_position.y)
		if OS.get_environment("MOLE_CASE") == "k3c" and roundi(t * 60.0) % 15 == 0:
			_mole_dbg(mole, roundi(t * 60.0))
	info("K3c: po %.1f s — Łupacz %s, wyrw %d, w górę %.0f px, HP gracza %d → %d, zawałów %d, żyła %d" % [t, str(mole.global_position.round()), int(mole._beh.digs), max_up, hp0, player.hp, rock.collapses, rock.inc_corners])
	check("K3c: przekopał się (wyrw %d, skały mniej o %d narożników, kopanie widać w `_sp`)" % [int(mole._beh.digs), solid0 - _solid_count(rock)],
		int(mole._beh.digs) >= 6 and _solid_count(rock) < solid0 and dug_seen)
	# ≤ 12 s (LUPACZ_PLAN.md L6: 6,7 s z zapowiedzią przebicia); zsunięcie się szybem na dno po puszczeniu chwytu na wylocie dawało 17 s
	check("K3c: dotarł do gracza na wierzchu i uderzył w %.1f s (≤ 12 s: bez porzucenia celu i zsuwania się szybem)" % t, player.hp < hp0 and t < 12.0)
	check("K3c: nie stoi w skale", not rock.solid_at_px(mole.global_position + Vector2(0, -5)))
	await _shot("k3c_claw", Callable(), 0.2)
	mole.queue_free()
	rock.reset_to(PackedByteArray())
	zone.reset_to(PackedByteArray())
	player.hp = player.MAX_HP
	_place_player(Vector2(2.5 * 16.0, TOP - 2.0))
	await _frames(0.2)

## Ciało Łupacza (13 × 10, środek 5 px nad stopami) w kapsule tunelu pod każdym kątem co 5°: żaden róg dalej od osi niż promień.
func _mole_body_fits(Mole: GDScript) -> bool:
	for deg in range(0, 360, 5):
		var v := Vector2.from_angle(deg_to_rad(float(deg)))
		var a: Vector2 = Mole.tun_normal(v) * Mole.tun_bias(v)
		for k in [Vector2(-6.5, -5.0), Vector2(6.5, -5.0), Vector2(-6.5, 5.0), Vector2(6.5, 5.0)]:
			if absf((k - a).cross(v)) > Mole.TUN_R + 0.01:
				return false
	return true

## L6 (LUPACZ_PLAN.md L6, `--digonly=routes --digzone=t_dig:12,10,24,19,rock,1101,0.12`): trzy ślady z prób nagraniowych komory 1.1
## przeniesione na mapę testową — impuls lądowania gracza 192 px od Łupacza, ok. 48° w górę przez skałę z 12% żyły. Mierzy czas od impulsu
## do otwarcia przejścia (gracz wpada albo Łupacz wychodzi przy nim, albo zaczyna cios — skały między nimi już nie ma) razem z zapowiedzią
## przebicia, najdłuższy postój (zapowiedź się nie liczy — to celowe czekanie) i spadek. `--soak`: 30 prób z losowym śladem (±20 px)
## i startem (±8 px). Postój ponad 0,6 s zapisuje stan kopania (kolizja, chwyt, szczebel drabiny). Potem test kątów (`_mole_angles`).
func _mole_routes() -> void:
	var z = level.get_node_or_null("DigZone5")
	check("L6: dodatkowa strefa 13 × 10", z != null and z.tiles == Vector2i(13, 10))
	if z == null:
		return
	z.wakes_on = false
	player._invuln = 9999.0
	var soak := "--soak" in OS.get_cmdline_user_args()
	var rng := RandomNumberGenerator.new()
	rng.seed = 87 if not soak else Time.get_ticks_usec()
	info("L6: ziarno losowania %d" % rng.seed)
	var times: Array[float] = []
	var runs := 30 if soak else 3
	var goal := Vector2(361.33, TOP)
	for trial in runs:
		var origin := Vector2(232, TOP + 142) + (Vector2(rng.randf_range(-8.0, 8.0), 0.0) if soak else Vector2.ZERO)
		z.reset_to(PackedByteArray())
		z.apply_dig(origin + Vector2(0, -14), Vector2(22, 14), 2.0, DigMats.Tool.BLAST)
		_place_player(goal)
		await _frames(0.1)
		level._add_enemy("RouteMole", "lupacz", origin)
		var m = level.get_node("RouteMole")
		await _frames(0.1)
		m.active = false
		m._target = null
		m._has_lead = false
		var dx := rng.randf_range(-20.0, 20.0) if soak else float([3.414, -16.927, 13.59][trial % 3])
		NoiseMgr.tremor(1.5, goal, "land")
		await get_tree().physics_frame
		await get_tree().physics_frame
		m._lead_at(goal + Vector2(dx, 0))
		var lowest_y := origin.y
		var fall := 0.0
		var best := 999.0
		var last := 0
		var pause := 0
		var warned := 0
		var logged := false
		var t := 2
		var opened := false
		var fell := false
		while t < 1080:
			await get_tree().physics_frame
			t += 1
			var at: Vector2 = m.global_position
			var dist := at.distance_to(goal)
			if dist < best - 1.0 or float(m._beh.breach_t) > 0.0:
				last = t
				best = minf(best, dist)
			if float(m._beh.breach_t) > 0.0:
				warned += 1
			pause = maxi(pause, t - last)
			if t - last == 36 and not logged:
				logged = true
				info("L6 próba %d: postój 0,6 s przy %s" % [trial, at.round()])
				_mole_dbg(m, t)
			lowest_y = minf(lowest_y, at.y)
			fall = maxf(fall, at.y - lowest_y)
			if OS.get_environment("MOLE_DBG") != "" and trial == int(OS.get_environment("MOLE_DBG")) and t % 4 == 0 and t >= int(OS.get_environment("MOLE_T0")):
				_mole_dbg(m, t)
			if t % 60 == 0 and trial < 3:
				info("L6 %d %d %s sp=%d digs=%d lead=%s" % [trial, t, at.round(), m._sp, m._beh.digs, m._last_known.round()])
			if player.global_position.y > goal.y + 1.0 or (at.y <= goal.y + 3.0 and dist < 27.0) or (bool(m.winding) and dist < 40.0):
				opened = true
				fell = player.global_position.y > goal.y + 1.0
				break
		times.append(t / 60.0)
		check("L6 próba %d, ślad %+.1f px, otwarcie %.2f s (zapowiedź %.2f s%s), postój %.2f s, spadek %.1f px, ciosów %d" % [trial, dx, t / 60.0, warned / 60.0,
			", gracz wpadł" if fell else "", pause / 60.0, fall, m._beh.digs], opened and pause <= 72 and fall <= 16.0 and m._beh.tremors > 0 and (warned > 0 or not fell))
		m.queue_free()
		await get_tree().physics_frame
	times.sort()
	var p95 := times[ceili(times.size() * 0.95) - 1]
	check("L6 mediana %.2f s, p95 %.2f s (cel ≤ 11 s z zapowiedzią przebicia)" % [times[runs / 2], p95], p95 <= 11.0)
	await _mole_angles(z, rng)

## Kąty (LUPACZ_PLAN.md L6, kryteria odbioru): Łupacz w komorze kopie do śladu 72 px dalej pod kątem 0°, 15°, 30°, 45°, 60°, 75° i 90°, w górę
## i w dół, w prawo i w lewo, start losowany ±8 px — w skale z żyłą (DigZone5) i w ziemi (DigZone1, dwa razy szybciej), a także gotowym
## tunelem (bez ciosów). Każdy dociera do śladu w czasie z tempa tunelu, żaden postój nie trwa dłużej niż 1,2 s, w górę nie spada więcej niż
## 16 px, nigdy nie stoi w skale. Ślad za brzegiem strefy (lita skała mapy): nie kopie poza strefą, nie stoi w skale, oddaje ruch grafowi.
var _floor_steep: Array[float] = []          ## px od środka ciała do ściany pod brzuchem (`dig_floor`) w kopaniu od 45°
var _floor_flat: Array[float] = []           ## to samo w kopaniu poziomym
var _face_before: Array[float] = []          ## px od środka ciała wzdłuż osi do czoła skały tuż przed ciosem (na wysokości pazurów)
var _face_after: Array[float] = []           ## …i zaraz po nim

func _mole_angles(z, rng: RandomNumberGenerator) -> void:
	var Mole := preload("res://scripts/enemy_mole.gd")
	_floor_steep.clear()
	_floor_flat.clear()
	_face_before.clear()
	_face_after.clear()
	_place_player(Vector2(2.5 * 16.0, TOP - 2.0))
	var rates: Array[float] = []
	var fails := 0
	var cases := 0
	for zone_n in [z, zone]:
		var zr: Rect2 = (zone_n as Node2D).call("rect_px")
		var mid := zr.get_center() + Vector2(0.0, 4.0)
		var span := 72.0 if zone_n == z else 56.0
		for deg in [0, 15, 30, 45, 60, 75, 90]:
			for vert in ([-1.0, 1.0] if deg > 0 else [0.0]):
				for side in ([-1.0, 1.0] if deg < 90 else [1.0]):
					if zone_n == zone and deg % 30 != 0:
						continue                          # ziemia: co 30°
					var dir := Vector2(side * cos(deg_to_rad(deg)), vert * sin(deg_to_rad(deg)))
					var start := mid - dir * span * 0.5 + Vector2(rng.randf_range(-8.0, 8.0), rng.randf_range(-8.0, 8.0))
					var r := await _mole_dig_to(zone_n, start, start + dir * span, "%s %d° %s %s" % ["skała" if zone_n == z else "ziemia", deg,
						"w górę" if vert < 0.0 else "w dół" if vert > 0.0 else "poziomo", "w prawo" if side > 0.0 else "w lewo"], false)
					cases += 1
					if not bool(r["ok"]):
						fails += 1
					elif zone_n == z:
						rates.append(span / float(r["t"]))
	rates.sort()
	check("kąty: %d przypadków, nieudanych %d, tempo w skale %.1f–%.1f px/s (mediana %.1f)" % [cases, fails, rates[0] if not rates.is_empty() else 0.0,
		rates[-1] if not rates.is_empty() else 0.0, rates[rates.size() / 2] if not rates.is_empty() else 0.0], fails == 0 and not rates.is_empty() and rates[0] >= 12.0)
	# stopy modelu na ścianie (enemy3d.gd DIG_SINK): sonda `dig_floor` znajduje ścianę pod brzuchem pochylonego ciała — od 45° w promieniu
	# tunelu (oś przez środek ciała, model zsuwa się o resztę ponad 5 px), w poziomie przy stopach (bez zsunięcia)
	var steep := _floor_steep.filter(func(f): return f >= 0.0)
	var flat := _floor_flat.filter(func(f): return f >= 0.0)
	steep.sort()
	flat.sort()
	var steep_med: float = steep[steep.size() / 2] if not steep.is_empty() else -1.0
	var flat_med: float = flat[flat.size() / 2] if not flat.is_empty() else -1.0
	check("pod brzuchem: ściana tunelu od środka ciała — od 45° mediana %.1f px (%d próbek, bez ściany %d), poziomo %.1f px (%d) — stopy modelu na skale" % [
		steep_med, _floor_steep.size(), _floor_steep.size() - steep.size(), flat_med, _floor_flat.size()],
		steep.size() >= 20 and steep.size() * 10 >= _floor_steep.size() * 9 and steep_med >= 7.0 and steep_med <= 11.5 and flat_med >= 3.5 and flat_med <= 6.5)
	# czoło przy pazurach (enemy_mole.gd TUN_FACE): skała znika tuż przed głową, w ziemi i w skale tak samo — do 1.7.851 stała 14–25 px
	# przed środkiem ciała (pysk modelu kończy się 11 px przed nim), więc wykop wyprzedzał łapy
	_face_before.sort()
	_face_after.sort()
	var fn := _face_after.size()
	check("czoło przy pazurach: przed ciosem mediana %.1f px, po ciosie mediana %.1f px, najdalej (p95) %.1f px od środka ciała (%d ciosów)" % [
		_face_before[fn / 2] if fn > 0 else -1.0, _face_after[fn / 2] if fn > 0 else -1.0, _face_after[fn * 95 / 100] if fn > 0 else -1.0, fn],
		fn >= 150 and _face_before[fn / 2] >= 8.5 and _face_before[fn / 2] <= 12.5 and _face_after[fn / 2] <= 17.5 and _face_after[fn * 95 / 100] <= 19.0)
	await _mole_rest(z)
	# gotowy tunel: ten sam przekop drugi raz — bez nowych ciosów, szybciej
	var zr5: Rect2 = z.rect_px()
	var a := zr5.get_center() + Vector2(-36.0, 20.0)
	var b := a + Vector2(72.0, -40.0)
	var first := await _mole_dig_to(z, a, b, "skała 29° w górę (pierwszy przekop)", false)
	var again := await _mole_dig_to(z, a, b, "ten sam tunel drugi raz", true)
	check("gotowy tunel: drugi przejazd %.2f s (pierwszy %.2f s), ciosów %d zamiast %d, otwarte narożniki %d zamiast %d" % [float(again["t"]), float(first["t"]),
		int(again["digs"]), int(first["digs"]), int(again["opened"]), int(first["opened"])], bool(again["ok"]) and float(again["t"]) <= float(first["t"]) + 0.1
		and int(again["digs"]) * 2 <= int(first["digs"]) and int(again["opened"]) * 10 <= int(first["opened"]))
	# ślad za brzegiem strefy: lita skała mapy pod strefą (soak: 8 razy z losowym startem ±12 px w poziomie)
	var edge_runs := 8 if "--soak" in OS.get_cmdline_user_args() else 1
	for k in edge_runs:
		var ex := 0.0 if k == 0 else rng.randf_range(-12.0, 12.0)
		var edge := await _mole_dig_to(z, Vector2(zr5.get_center().x + ex, zr5.end.y - 20.0), Vector2(zr5.get_center().x + ex + 6.0, zr5.end.y + 40.0),
			"ślad za dolnym brzegiem strefy", false, true)
		check("nieosiągalny ślad%s: nie kopie poza strefą (pierścień %s), nie stoi w skale (%s), po drabinie zacięcia oddaje ruch grafowi (%s; %s)" % [
			"" if edge_runs == 1 else " %d (start %+.1f px)" % [k, ex], "nietknięty" if bool(edge["ring_ok"]) else "ZMIENIONY",
			"nie" if not bool(edge["in_rock"]) else "STAŁ", "tak" if bool(edge["gave_up"]) else "NIE", str(edge["note"])],
			bool(edge["ring_ok"]) and not bool(edge["in_rock"]) and bool(edge["gave_up"]))
	z.reset_to(PackedByteArray())
	zone.reset_to(PackedByteArray())
	_place_player(Vector2(2.5 * 16.0, TOP - 2.0))

## Spoczynek w wyrobisku (1.7.853): po dojściu do śladu w stromym tunelu Łupacz trzyma się ściany (`_sp` = −Dig.CLING) — nie spada i nie
## przerywa pozy, a widok dostaje oś tunelu i odległość ściany pod brzuchem. Puszczony staje na dnie tunelu, a model leży wzdłuż tego dna.
func _mole_rest(z) -> void:
	var Mole := preload("res://scripts/enemy_mole.gd")
	var mid: Vector2 = (z.rect_px() as Rect2).get_center() + Vector2(0.0, 4.0)
	for cs in [["30° w górę", 30.0, 1.0], ["45° w dół", -45.0, 1.0], ["60° w górę w lewo", 60.0, -1.0], ["90° w górę", 90.0, 1.0]]:
		var rad := deg_to_rad(float(cs[1]))
		var dir := Vector2(cos(rad) * float(cs[2]), -sin(rad))
		z.reset_to(PackedByteArray())
		var start := mid - dir * 32.0
		z.apply_dig(start + Vector2(0, -7), Vector2(10, 7), 2.0, DigMats.Tool.BLAST)
		level._add_enemy("RestMole", "lupacz", start)
		var m = level.get_node("RestMole")
		m._seen_serial = NoiseMgr.noise_serial
		m._beh._tremor_seen = NoiseMgr.tremor_serial
		await _frames(0.05)
		m.global_position = start
		m.wake("test")
		m._lead_at(start + dir * 64.0)
		var t := 0
		while t < 360 and int(m._sp) != -Mole.Dig.CLING:
			await get_tree().physics_frame
			t += 1
		var at: Vector2 = m.global_position
		var clung := int(m._sp) == -Mole.Dig.CLING
		var drift := 0.0
		var breaks := 0
		var tilt_bad := 0
		for i in 120:
			await get_tree().physics_frame
			drift = maxf(drift, m.global_position.distance_to(at))
			if int(m._sp) != -Mole.Dig.CLING:
				breaks += 1
			var info: Dictionary = m.view_info()
			var ax: Vector2 = info.get("dig_dir", Vector2.ZERO)
			if not bool(info.get("cling", false)) or ax.dot(dir) < 0.9 or float(info.get("dig_floor", -1.0)) < 6.0 or float(info.get("dig_floor", -1.0)) > 12.0:
				tilt_bad += 1
		check("spoczynek %s: trzyma się ściany po %.2f s, w 2 s przesunął się o %.2f px, puścił %d razy, klatek bez pozy przy ścianie %d" % [cs[0], t / 60.0, drift, breaks, tilt_bad],
			clung and drift <= 1.0 and breaks == 0 and tilt_bad == 0)
		m._beh.apply_net_bits(m._beh.net_bits())                          # u kolegi: oś ściany w migawce także bez kopania
		check("spoczynek %s: oś ściany w migawce (błąd %.1f°)" % [cs[0], rad_to_deg(absf((m._beh.view_dir as Vector2).angle_to(m._beh.tun_dir)))],
			absf((m._beh.view_dir as Vector2).angle_to(m._beh.tun_dir)) < deg_to_rad(1.5))
		# bez śladu przestaje kopać po CLING_MAX, a potem zasypia: dalej trzyma się zbocza pazurami (do 1.7.852 zjeżdżał na dno wykopu), model
		# wzdłuż powierzchni, nie poziomo w powietrzu
		m._has_lead = false
		m._beh.cling_t = Mole.CLING_MAX
		m._beh.sub_cd = 99.0
		m._beh.lost_t = 0.0
		m._home = m.global_position                                       # dom tutaj: stoi w miejscu, nie schodzi do komory
		at = m.global_position
		var slid := [0.0, 0.0]
		var lean_bad := 0
		for phase in 2:
			if phase == 1:
				m.active = false
				m._beh._was_active = false
			for i in 120:
				await get_tree().physics_frame
				slid[phase] = maxf(slid[phase], m.global_position.distance_to(at))
				var s: Dictionary = m.view_info()
				if i > 5 and (absf((s.get("surf", Vector2.ZERO) as Vector2).dot(dir)) < 0.93 or float(s.get("dig_floor", -1.0)) < 5.0):
					lean_bad += 1
		check("spoczynek %s: nie zjeżdża ze zbocza — 2 s bez celu %.2f px, 2 s snu %.2f px (`_sp` %d), klatek z modelem odklejonym od powierzchni %d" % [cs[0],
			slid[0], slid[1], int(m._sp), lean_bad], slid[0] <= 1.5 and slid[1] <= 1.5 and int(m._sp) == 0 and lean_bad == 0)
		m.queue_free()
		await get_tree().physics_frame
	# płaskie dno: poziom i bez zsunięcia
	z.reset_to(PackedByteArray())
	var fl := mid + Vector2(0.0, 8.0)
	z.apply_dig(fl + Vector2(0, -8), Vector2(40, 8), 2.0, DigMats.Tool.BLAST)
	level._add_enemy("RestMole", "lupacz", fl)
	var flat = level.get_node("RestMole")
	await _frames(0.4)
	var fi: Dictionary = flat.view_info()
	var fd: Vector2 = fi.get("surf", Vector2.ZERO)
	check("spoczynek na płaskim dnie wykopu: model poziomo (%.1f°), ściana %.2f px od środka ciała (stopy 5 px — bez zsunięcia)" % [rad_to_deg(fd.angle()), float(fi.get("dig_floor", -1.0))],
		absf(fd.y) < 0.06 and fd != Vector2.ZERO and absf(float(fi.get("dig_floor", -1.0)) - 5.0) < 0.4)
	flat.queue_free()
	await get_tree().physics_frame
	z.reset_to(PackedByteArray())

## Odległość od środka ciała wzdłuż osi `v` do pierwszej skały na wysokości pazurów (3 px ku brzuchowi), najdalej 40 px.
func _face_gap(z, m: Node2D, v: Vector2) -> float:
	var c: Vector2 = m.global_position + Vector2(0.0, -5.0) + (m.get("_beh").call("_belly", v) as Vector2) * 3.0
	var s := 0.0
	while s < 40.0 and not bool(z.solid_at_px(c + v * s)):
		s += 0.25
	return s

## Jeden przekop: komora przy `start` (stopy), ślad w `goal`, Łupacz kopie do niego. `keep` — bez resetu strefy (gotowy tunel).
## `unreachable` — ślad poza strefą: mierzy tylko zachowanie (pierścień, skała, oddanie ruchu) przez 9 s — tyle rdzeń trzyma ślad bez postępu
## (`GIVE_UP_TIME`); GOAL_GIVEUP liczy się od ostatniego zbliżenia o 4 px, więc obejścia wzdłuż dna strefy odsuwają oddanie (soak: ponad 6 s).
func _mole_dig_to(z, start: Vector2, goal: Vector2, label: String, keep: bool, unreachable := false) -> Dictionary:
	if not keep:
		z.reset_to(PackedByteArray())
		z.apply_dig(start + Vector2(0, -7), Vector2(10, 7), 2.0, DigMats.Tool.BLAST)
	await _frames(0.05)
	var ring0: PackedByteArray = _zone_ring(z)
	var solid0 := _solid_count(z)
	level._add_enemy("AngleMole", "lupacz", start)
	var m = level.get_node("AngleMole")
	m._seen_serial = NoiseMgr.noise_serial                 # świeży Łupacz nie słyszy ostatniego hałasu ani nie czuje drgań poprzedniej próby
	m._beh._tremor_seen = NoiseMgr.tremor_serial           # (L6: impuls w górę i w prawo — budził go przed śladem próby)
	await _frames(0.05)
	m.global_position = start
	m.wake("test")
	m._lead_at(goal)
	var best := 999.0
	var last := 0
	var pause := 0
	var top := start.y
	var fall := 0.0
	var in_rock := false
	var gave_up := false
	var gave_t := -1
	var t := 0
	var reached := false
	var limit := 540 if unreachable else roundi((start.distance_to(goal) / 12.0 + 1.5) * 60.0)
	var d0: int = int(m._beh.digs)
	var n0: int = int(m._beh.strokes)
	var gap := 40.0
	while t < limit:
		await get_tree().physics_frame
		t += 1
		var at: Vector2 = m.global_position
		var dist := at.distance_to(goal)
		if dist < best - 1.0:
			best = dist
			last = t
		pause = maxi(pause, t - last)
		top = minf(top, at.y)
		fall = maxf(fall, at.y - top)
		in_rock = in_rock or bool(z.solid_at_px(at + Vector2(0.0, -5.0)))
		var dv: Vector2 = m._beh.dig_view()
		if dv != Vector2.ZERO and t % 6 == 0 and not unreachable:
			if absf(dv.y) >= 0.7:
				_floor_steep.append(float(m._beh.dig_floor(dv)))
			elif absf(dv.y) < 0.15:
				_floor_flat.append(float(m._beh.dig_floor(dv)))
		if dv != Vector2.ZERO and not unreachable and not keep:
			var now := _face_gap(z, m, dv)
			if int(m._beh.strokes) != n0:
				n0 = int(m._beh.strokes)
				if n0 >= 4 and now < 40.0:                    # pierwsze ciosy otwierają ścianę komory
					_face_before.append(gap)
					_face_after.append(now)
			gap = now
		if not gave_up and float(m._beh.nav_t) > 0.0:
			gave_up = true
			gave_t = t
		if OS.get_environment("MOLE_CASE") != "" and label.contains(OS.get_environment("MOLE_CASE")) and t % 3 == 0:
			_mole_dbg(m, t)
		if not unreachable and absf(goal.x - at.x) < 10.0 and absf(goal.y - at.y) < 10.0:
			reached = true
			break
	var up := goal.y < start.y - 4.0
	var ok := reached and pause <= 72 and not in_rock and (fall <= 16.0 or not up)
	var res := {"ok": ok, "t": t / 60.0, "digs": int(m._beh.digs) - d0, "opened": solid0 - _solid_count(z), "in_rock": in_rock, "gave_up": gave_up, "ring_ok": _zone_ring(z) == ring0,
		"note": "%s, %s, ciosów %d" % ["oddał po %.1f s" % (gave_t / 60.0) if gave_t >= 0 else "%.1f s bez oddania" % (t / 60.0),
			str(m.global_position.round()), int(m._beh.digs) - d0]}
	if not unreachable:
		if not ok:
			_mole_dbg(m, t)
		check("kąty: %s — %s w %.2f s, postój %.2f s, spadek %.1f px, ciosów %d" % [label, "u celu" if reached else "NIE dotarł (%s)" % str(m.global_position.round()),
			t / 60.0, pause / 60.0, fall, int(m._beh.digs) - d0], ok)
	m.queue_free()
	await get_tree().physics_frame
	return res

## Gęstość narożników pierścienia strefy (brzeg siatki — przejście do mapy): Łupacz nie może jej zmienić.
func _zone_ring(z) -> PackedByteArray:
	var out := PackedByteArray()
	var w: int = z._w
	var h: int = z._h
	for j in h:
		for i in w:
			if i == 0 or j == 0 or i == w - 1 or j == h - 1:
				out.append(int(z._d[j * w + i]))
	return out

## Stan kopania Łupacza w jednym wierszu (diagnostyka postoju).
func _mole_dbg(m, t: int) -> void:
	var b = m._beh
	info("stan %d: %s v=%s postój=%.2f chwyt=%s oś=%s szczebel=%d obejście=%.2f cofanie=%.2f podłoga=%s ściana=%s kolizja %.2f s temu %s zapowiedź=%.2f nav=%.2f ślad=%s cel=%s sp=%d" % [t,
		m.global_position.snapped(Vector2(0.1, 0.1)), m.velocity.round(), b.stall, b.gripping, b.tun_dir.snapped(Vector2(0.01, 0.01)), b.rung, b.alt_t, b.back_t,
		m.is_on_floor(), m.is_on_wall(), b._hit_age, b._hit_at.round() if b._hit_at != Vector2.INF else Vector2.ZERO, b.breach_t, b.nav_t,
		m._last_known.round() if m._has_lead else "—", m._target.name if m._target != null else "—", m._sp])

## Zanurzenie Łupacza (1.7.683, enemy_mole.gd `_go_under` / `_tick_under`): ranny z rozbitą płytą wraca w skałę — ukryty i nietrafialny,
## po SUB_TIME s drapie za czołem wykopu gracza (wciąż ukryty), ściana pęka, wychodzi z odrośniętą płytą; bez celu też się zanurza i czeka
## w skale, dopóki nikt nie wejdzie do strefy.
func _submerge_k3d() -> void:
	var Mole := preload("res://scripts/enemy_mole.gd")
	rock.reset_to(PackedByteArray())
	await _frames(0.1)
	var rr: Rect2 = rock.rect_px()
	var cell_a := Vector2(rr.position.x + 22.0, rr.end.y - 14.0)          # komora Łupacza
	var cell_b := Vector2(rr.end.x - 26.0, rr.end.y - 14.0)               # wykop gracza
	rock.apply_dig(cell_a, Vector2(12.0, 7.0), 2.0, DigMats.Tool.BLAST)
	rock.apply_dig(cell_b, Vector2(14.0, 8.0), 2.0, DigMats.Tool.BLAST)
	await _frames(0.1)
	_place_player(Vector2(cell_b.x, cell_b.y + 6.0))
	player.hp = player.MAX_HP
	var names: Array = Director.spawn_at(["lupacz"], Vector2(cell_a.x, cell_a.y + 6.0), player.global_position)
	await _frames(0.3)
	var mole = level.get_node_or_null(String(names[0])) if names.size() == 1 else null
	check("K3d: Łupacz w komorze w skale", mole != null and bool(mole.active))
	if mole == null:
		return
	var beh = mole._beh
	beh.grab_on = false                                                  # tu zwykłe wynurzenie; chwyt spod ziemi sprawdza L2
	beh.plates[0] = 0.0
	mole.hp = mole._max_hp * 0.3                                         # ranny, z rozbitym karkiem
	var t := 0.0
	while t < 1.0 and int(mole._sp) > Mole.SP_UNDER:
		await get_tree().physics_frame
		t += 1.0 / float(Engine.physics_ticks_per_second)
	await _frames(0.05)
	var hs: CollisionShape2D = mole.get_meta("hurt_shape")
	check("K3d: ranny z rozbitą płytą zanurza się (%.2f s) — ukryty, bez strefy trafień, nie bije, boty go nie widzą" % t,
		int(mole._sp) == Mole.SP_UNDER and beh.is_hidden() and not mole.visible and hs.disabled and not beh.may_attack() and not beh.threat_ok())
	t = 0.0
	while t < Mole.SUB_TIME + 0.5 and int(mole._sp) != Mole.SP_RISE:
		await get_tree().physics_frame
		t += 1.0 / float(Engine.physics_ticks_per_second)
		_tremor_every(t, 0.5, "dig")                                     # gracz kopie — od L1 zanurzony wychodzi tylko do poczutego
	check("K3d: po %.1f s drapie za czołem wykopu gracza (%.0f px od niego), wciąż ukryty" % [t, mole.global_position.distance_to(player.global_position)],
		int(mole._sp) == Mole.SP_RISE and beh.is_hidden() and mole.global_position.distance_to(player.global_position) < 70.0)
	var src: Vector2 = beh.rise_src
	t = 0.0
	while t < Mole.RISE_TIME + 0.5 and int(mole._sp) <= Mole.SP_UNDER:
		await get_tree().physics_frame
		t += 1.0 / float(Engine.physics_ticks_per_second)
	await _frames(0.05)
	check("K3d: ściana pęka, wychodzi z kieszeni (wyjście jak K3), widoczny", int(mole._sp) >= 0 and mole.visible and not hs.disabled
		and not rock.solid_at_px(src))
	check("K3d: wraca z odrośniętą płytą karku (%.0f HP — łupek 60, piryt z żyły 90)" % float(beh.plates[0]),
		beh.intact() == 3 and (is_equal_approx(float(beh.plates[0]), Mole.PLATE_HP) or is_equal_approx(float(beh.plates[0]), Mole.PYRITE_HP)) and int(beh.submerges) == 1)
	# bez celu: gracz daleko poza strefą, ślad wygasł
	await _frames(Mole.ENTRY_SECONDS + 0.2)
	_place_player(Vector2(2.5 * 16.0, TOP - 2.0))
	beh.sub_cd = 0.0
	mole._target = null
	mole._has_lead = false
	mole.global_position = Vector2(cell_a.x, cell_a.y + 6.0)
	t = 0.0
	while t < Mole.SUB_LOST + 2.0 and int(mole._sp) > Mole.SP_UNDER:
		await get_tree().physics_frame
		t += 1.0 / float(Engine.physics_ticks_per_second)
		mole._target = null
		mole._has_lead = false
	check("K3d: bez celu i śladu zanurza się po %.1f s (zamiast zasnąć w wykopie, najpóźniej po %.0f s)" % [t, Mole.SUB_LOST], int(mole._sp) == Mole.SP_UNDER and t <= Mole.SUB_LOST + 0.1)
	await _frames(Mole.SUB_TIME + 1.0)
	check("K3d: nikogo w strefie — czeka w skale", int(mole._sp) == Mole.SP_UNDER)
	_place_player(Vector2(cell_b.x, cell_b.y + 6.0))
	t = 0.0
	while t < 2.0 and int(mole._sp) != Mole.SP_RISE:
		await get_tree().physics_frame
		t += 1.0 / float(Engine.physics_ticks_per_second)
		_tremor_every(t, 0.5, "run")                                     # wchodzi biegiem
	check("K3d: gracz wchodzi do strefy — Łupacz od razu drapie przy nim (%.2f s)" % t, int(mole._sp) == Mole.SP_RISE)
	mole.queue_free()
	rock.reset_to(PackedByteArray())
	player.hp = player.MAX_HP
	_place_player(Vector2(2.5 * 16.0, TOP - 2.0))
	await _frames(0.2)

## LUPACZ_PLAN.md L0 — przypadek z playtestu 1.7.685 (z1_m1): Łupacz w chodniku strefy 20 px od kopiącego gracza dostaje kulę w kark
## przy HP 25% i zanurza się (`hurt`); gracz dalej kopie obok. Zanurzony ma wrócić w ≤ 4 s (SUB_TIME + RISE_TIME) i dojść do gracza.
## Dziennik sesji: `mole_under`, `mole_rise`, `mole_emerge`, `mole_hit` i licznik `mission_end.mole`.
func _resurface_l0() -> void:
	var Mole := preload("res://scripts/enemy_mole.gd")
	rock.reset_to(PackedByteArray())
	level.clear_pickups()
	await _frames(0.1)
	SessionLog.enabled = true
	SessionLog.dir = LOG_DIR
	SessionLog.mission_start({"map": level.map_id, "test": "lupacz_l0"})
	var rr: Rect2 = rock.rect_px()
	var floor_y := rr.end.y - 6.0
	var gallery := Vector2(rr.position.x + 56.0, floor_y - 9.0)            # chodnik 80 × 18 px przy dnie skały
	rock.apply_dig(gallery, Vector2(40.0, 9.0), 2.0, DigMats.Tool.BLAST)
	await _frames(0.1)
	_place_player(Vector2(gallery.x + 18.0, floor_y))
	player.hp = player.MAX_HP
	await _frames(0.3)
	var names: Array = Director.spawn_at(["lupacz"], Vector2(gallery.x - 2.0, floor_y), player.global_position)
	await get_tree().physics_frame                                       # od razu ranny — od L1 (30 px/s) zdążyłby uderzyć, zanim się zanurzy
	var mole = level.get_node_or_null(String(names[0])) if names.size() == 1 else null
	check("L0: Łupacz w chodniku obok gracza (%.0f px)" % (mole.global_position.distance_to(player.global_position) if mole != null else -1.0),
		mole != null and bool(mole.active) and mole.global_position.distance_to(player.global_position) < 30.0)
	if mole == null:
		return
	var beh = mole._beh
	beh.grab_on = false                                                  # tu zwykłe wynurzenie; chwyt spod ziemi sprawdza L2
	mole.hp = mole._max_hp * 0.3
	mole.take_hit({"type": "bullet", "amount": 200.0, "pos": mole.global_position + Vector2(mole._facing * 6.0, -6.0), "dir": Vector2(-mole._facing, 0.0), "shooter": 1})
	mole.hp = mole._max_hp * 0.25                                            # kark rozbity kulą, HP 25%
	mole._ignite(3.0)                                                        # płonie (np. lampa z płyty zadu)
	var t := 0.0
	while t < 1.5 and int(mole._sp) > Mole.SP_UNDER:
		await get_tree().physics_frame
		t += 1.0 / float(Engine.physics_ticks_per_second)
	check("L0: po rozbitym karku przy HP 25%% zanurza się (%.2f s, płyt %d)" % [t, beh.intact()], int(mole._sp) == Mole.SP_UNDER and beh.intact() == 2)
	# przyczyna z playtestu: granat 40 mm (i pył ćm) w otwarty dołek zabijał ukrytego Łupacza pod ziemią, ogień palił go dalej w skale
	var hp_under: float = mole.hp
	await _frames(0.3)
	var stand: Vector2 = player.global_position
	_place_player(Vector2(2.5 * 16.0, TOP - 2.0))                           # gracz poza promieniem wybuchu
	var gl := Weapons.index_of("gniew4")
	Combat.explode(get_tree(), mole.global_position + Vector2(0.0, -6.0), Weapons.def(gl).blast_radius, Weapons.def(gl).blast_damage, 1, gl)
	mole.take_bullet(mole.global_position + Vector2(8.0, -4.0), 40.0)           # wybuch beczki i obrażenia otoczenia
	await _frames(0.3)
	_place_player(stand)
	check("L0: w skale nietykalny — ogień gaśnie, wybuch granatu i beczki nie rani (HP %.0f → %.0f, płonie %.1f s, żyje %s)" % [hp_under, mole.hp, float(mole._burn), str(mole.alive)],
		bool(mole.alive) and is_equal_approx(float(mole.hp), hp_under) and float(mole._burn) <= 0.0 and int(mole._sp) <= Mole.SP_UNDER)
	# gracz kopie dalej obok (cios kilofem w czoło chodnika co 0,45 s) — Łupacz ma wrócić i dojść do niego
	var hp0: int = player.hp
	t = 0.0
	var swing_t := 0.0
	var rise_t := -1.0
	var emerge_t := -1.0
	var max_d := 0.0
	while t < 12.0 and player.hp >= hp0 and is_instance_valid(mole) and bool(mole.alive):
		await get_tree().physics_frame
		var dt := 1.0 / float(Engine.physics_ticks_per_second)
		t += dt
		swing_t += dt
		if swing_t >= 0.45 and emerge_t < 0.0:
			swing_t = 0.0
			player.weapons._server_melee(player.global_position + Vector2(0, -9), Vector2.RIGHT, pick, player.player_id)
		_tremor_every(t, 0.45, "dig")                                    # kopie (cios w czoło chodnika; gdy czoło za daleko — drganie jak od ciosu)
		if rise_t < 0.0 and int(mole._sp) == Mole.SP_RISE:
			rise_t = t
		if emerge_t < 0.0 and int(mole._sp) > Mole.SP_UNDER and not beh.is_hidden():
			emerge_t = t
		if emerge_t >= 0.0:
			max_d = maxf(max_d, mole.global_position.distance_to(player.global_position))
	info("L0: drapanie po %.2f s, wyjście po %.2f s, HP gracza %d → %d po %.1f s, Łupacz %s, gracz %s, _sp %d, AI %s" % [rise_t, emerge_t, hp0, player.hp, t,
		str(mole.global_position.round()), str(player.global_position.round()), int(mole._sp), mole.ai_name()])
	check("L0: zanurzony wraca do kopiącego obok — drapie po %.2f s i wychodzi po %.2f s (≤ 4 s)" % [rise_t, emerge_t],
		rise_t >= 0.0 and emerge_t >= 0.0 and emerge_t <= 4.0 and not bool(player.dead))
	check("L0: po wyjściu dochodzi do gracza i uderza (HP %d → %d w %.1f s)" % [hp0, player.hp, t], player.hp < hp0)
	mole.take_hit({"type": "blast", "amount": 999.0, "pos": mole.global_position + Vector2(0.0, -6.0), "dir": Vector2.UP, "shooter": 1})
	await _frames(0.1)
	SessionLog.mission_end({"result": "test"})
	var rises := _log_events("mole_rise")
	var emerges := _log_events("mole_emerge")
	var hits := _log_events("mole_hit")
	var ends := _log_events("mission_end")
	var sum: Dictionary = (ends[-1] as Dictionary).get("mole", {}) if not ends.is_empty() else {}
	check("L0: dziennik — mole_under, mole_rise, mole_emerge, mole_hit (komu, ile, czym) i mission_end.mole (%s)" % str(sum),
		_log_events("mole_under").size() == 1 and rises.size() == 1 and emerges.size() == 1 and hits.size() >= 1
		and String((hits[0] as Dictionary).get("to", "")) == "P1" and String((hits[0] as Dictionary).get("by", "")) == "swipe" and int((hits[0] as Dictionary).get("dmg", 0)) >= 1
		and int(sum.get("rises", 0)) == 1 and int(sum.get("emerges", 0)) == 1 and int(sum.get("hits", 0)) >= 1 and int(sum.get("deaths", 0)) == 1)
	var deaths := _log_events("mole_death")
	check("L0: dziennik — mole_death czym i z iloma płytami (%s)" % str(deaths),
		not bool(mole.alive) and deaths.size() == 1 and String((deaths[0] as Dictionary).get("by", "")) == "blast" and (deaths[0] as Dictionary).has("plates"))
	SessionLog.enabled = false
	mole.queue_free()
	rock.reset_to(PackedByteArray())
	player.hp = player.MAX_HP
	_place_player(Vector2(2.5 * 16.0, TOP - 2.0))
	await _frames(0.2)

var _tremors: Array = []                  ## [siła, pozycja, tag] z NoiseMgr.tremor_added (L1)

func _on_tremor(strength: float, pos: Vector2, tag: String) -> void:
	_tremors.append([strength, pos, tag])

const MOLE_ENTRY := 2.0

## Śpiący Łupacz w `at` (bez celu i śladu, bez zanurzania).
func _sleeping_mole(at: Vector2) -> Node2D:
	var names: Array = Director.spawn_at(["lupacz"], at, at)
	await _frames(MOLE_ENTRY + 0.3)
	var mole = level.get_node_or_null(String(names[0])) if names.size() == 1 else null
	if mole != null:
		mole.active = false
		mole._target = null
		mole._has_lead = false
		mole._seen_serial = NoiseMgr.noise_serial
		mole._beh.sub_cd = 99.0
	return mole

## LUPACZ_PLAN.md L1: drgania gruntu (`NoiseMgr.tremor`) bez Uwagi, Łupacz czuje je przez skałę do 260 px, powietrze słyszy do 40 px,
## kucającego bez ruchu nie widzi poza 20 px, zanurzony wychodzi tylko do poczutego, 30 px/s i zryw 70 px/s po wyjściu z kieszeni.
func _tremor_l1() -> void:
	var Mole := preload("res://scripts/enemy_mole.gd")
	var Defs := preload("res://scripts/enemy_defs.gd")
	rock.reset_to(PackedByteArray())
	level.clear_pickups()
	await _frames(0.1)
	if not NoiseMgr.tremor_added.is_connected(_on_tremor):
		NoiseMgr.tremor_added.connect(_on_tremor)
	player._invuln = 999.0                                                  # tu liczą się zmysły Łupacza, nie ciosy — powalony gracz psułby dalsze sekcje
	# kanał drgań: bez Uwagi; hałas gruntu daje drganie tej samej siły, strzał nie
	_tremors.clear()
	var lv0: float = NoiseMgr.level
	var far := Vector2(-4000.0, 0.0)
	NoiseMgr.tremor(1.5, far, "land")
	var lv1: float = NoiseMgr.level
	await get_tree().physics_frame
	NoiseMgr.add_noise(0.8, far, "dig")
	await get_tree().physics_frame
	NoiseMgr.add_noise(3.0, far, "shot:m83")
	await get_tree().physics_frame
	NoiseMgr.add_noise(0.25, far, "run")
	var tags: Array = _tremors.map(func(r: Array) -> String: return String(r[2]))
	check("L1: drganie bez Uwagi (%.2f → %.2f); kopanie i bieg dają drganie tej samej siły, strzał nie (%s)" % [lv0, lv1, str(tags)],
		is_equal_approx(lv0, lv1) and tags == ["land", "dig", "run"] and is_equal_approx(float(_tremors[1][0]), 0.8))
	var ld: Dictionary = Defs.DEFS["lupacz"]
	check("L1: zasięg drgań — 260 px przy sile ≥ 1, bieg (0,25) 130 px, kopanie (0,95) ~250 px; powietrze 40 px, 30 px/s",
		is_equal_approx(Mole.tremor_reach(1.0), 260.0) and is_equal_approx(Mole.tremor_reach(0.25), 130.0) and Mole.tremor_reach(0.95) > 240.0
		and is_equal_approx(float(ld["hear"]), 40.0) and is_equal_approx(float(ld["speed"]), 30.0))
	# śpiący w komorze na dnie skały; gracz daleko poza strefą
	var rr: Rect2 = rock.rect_px()
	var cell := Vector2(rr.position.x + 22.0, rr.end.y - 14.0)
	rock.apply_dig(cell, Vector2(12.0, 7.0), 2.0, DigMats.Tool.BLAST)
	_place_player(Vector2(2.5 * 16.0, TOP - 2.0))
	await _frames(0.3)
	var mole = await _sleeping_mole(Vector2(cell.x, cell.y + 6.0))
	check("L1: Łupacz śpi w komorze", mole != null and not bool(mole.active))
	if mole == null:
		return
	var feet: Vector2 = mole.global_position
	NoiseMgr.add_noise(3.0, feet + Vector2(100.0, -20.0), "shot:m83")
	await _frames(0.3)
	var shot_slept: bool = not bool(mole.active)
	NoiseMgr.add_noise(3.0, feet + Vector2(18.0, -6.0), "shot:m83")
	await _frames(0.3)
	check("L1: strzał ze 100 px go nie budzi, z 19 px tak (powietrze tylko z bliska)", shot_slept and bool(mole.active))
	mole.queue_free()
	await _frames(0.1)
	mole = await _sleeping_mole(Vector2(cell.x, cell.y + 6.0))
	var src := feet + Vector2(120.0, -40.0)
	NoiseMgr.add_noise(0.25, src, "run")
	await _frames(0.2)
	check("L1: bieg 126 px dalej, przez skałę, budzi i prowadzi do źródła (ślad %s, źródło %s)" % [str(mole._last_known.round()), str(src.round())],
		bool(mole.active) and bool(mole._has_lead) and absf(float(mole._last_known.x) - src.x) <= 48.0)
	mole.queue_free()
	await _frames(0.1)
	mole = await _sleeping_mole(Vector2(cell.x, cell.y + 6.0))
	NoiseMgr.add_noise(0.25, feet + Vector2(200.0, -40.0), "run")
	await _frames(0.2)
	var run_far: bool = not bool(mole.active)
	NoiseMgr.add_noise(0.95, feet + Vector2(200.0, -40.0), "dig")
	await _frames(0.2)
	check("L1: bieg z 204 px nie, kopanie z tej samej odległości budzi", run_far and bool(mole.active))
	mole.queue_free()
	await _frames(0.1)
	# lądowanie z wysoka: drganie „land”
	_tremors.clear()
	_place_player(Vector2(2.5 * 16.0, TOP - 44.0))
	await _frames(1.0)
	var lands: Array = _tremors.filter(func(r: Array) -> bool: return String(r[2]) == "land")
	_tremors.clear()
	_place_player(Vector2(2.5 * 16.0, TOP - 12.0))
	await _frames(0.8)
	var low: Array = _tremors.filter(func(r: Array) -> bool: return String(r[2]) == "land")
	check("L1: lądowanie po spadku ~44 px daje drganie „land” (%s), spadek z 12 px nie" % str(lands), lands.size() == 1 and float(lands[0][0]) >= 1.0 and low.is_empty())
	# kucający bez ruchu znika z celu poza 20 px
	var hall := Vector2((zone.rect_px().end.x + rock.rect_px().position.x) * 0.5 + 30.0, TOP - 2.0)      # hala między strefami
	_place_player(hall)
	await _frames(0.5)
	hall = player.global_position
	var names: Array = Director.spawn_at(["lupacz"], hall + Vector2(-30.0, 0.0), hall)
	await _frames(MOLE_ENTRY + 0.3)
	mole = level.get_node_or_null(String(names[0])) if names.size() == 1 else null
	if mole == null:
		check("L1: Łupacz w hali", false)
		return
	mole._beh.sub_cd = 99.0
	var t := 0.0
	while t < 0.5:
		await get_tree().physics_frame
		t += 1.0 / float(Engine.physics_ticks_per_second)
		mole.global_position = hall + Vector2(-30.0, 0.0)               # trzymany 30 px od gracza (kucającego widać z 37 px) — liczy się wzrok, nie dojście
		mole.velocity = Vector2.ZERO
	var saw: bool = mole._target == player
	Input.action_press("crouch")
	t = 0.0
	var lost_at := -1.0
	while t < 1.5 and lost_at < 0.0:
		await get_tree().physics_frame
		t += 1.0 / float(Engine.physics_ticks_per_second)
		mole.global_position = hall + Vector2(-30.0, 0.0)
		mole.velocity = Vector2.ZERO
		if mole._target == null:
			lost_at = t
	check("L1: kucający bez ruchu znika z celu Łupacza z 30 px (ruszający się kucający — nie) (po %.2f s; widział stojącego: %s)" % [lost_at, str(saw)], saw and lost_at > 0.25 and lost_at < 1.0)
	t = 0.0
	while t < 0.4:
		await get_tree().physics_frame
		t += 1.0 / float(Engine.physics_ticks_per_second)
		mole.global_position = hall + Vector2(-16.0, 0.0)
		mole.velocity = Vector2.ZERO
	var close_seen: bool = mole._target == player
	Input.action_release("crouch")
	t = 0.0
	while t < 0.4:
		await get_tree().physics_frame
		t += 1.0 / float(Engine.physics_ticks_per_second)
		mole.global_position = hall + Vector2(-30.0, 0.0)
		mole.velocity = Vector2.ZERO
	check("L1: z 16 px widzi kucającego, wstającego znów z 30 px", close_seen and mole._target == player)
	mole.queue_free()
	await _frames(0.1)
	# zanurzony: cichy gracz w strefie — czeka; kopiący — wychodzi do niego
	var cell_b := Vector2(rr.end.x - 26.0, rr.end.y - 14.0)
	rock.apply_dig(cell_b, Vector2(14.0, 8.0), 2.0, DigMats.Tool.BLAST)
	await _frames(0.1)
	_place_player(Vector2(cell_b.x, cell_b.y + 6.0))
	Input.action_press("crouch")
	await _frames(0.3)
	names = Director.spawn_at(["lupacz"], Vector2(cell.x, cell.y + 6.0), Vector2(cell.x, cell.y + 6.0))
	await _frames(MOLE_ENTRY + 0.3)
	mole = level.get_node_or_null(String(names[0])) if names.size() == 1 else null
	if mole == null:
		Input.action_release("crouch")
		return
	mole._beh.grab_on = false                                              # tu zwykłe wynurzenie; chwyt spod ziemi sprawdza L2
	mole._beh._go_under(rock)
	t = 0.0
	while t < Mole.SUB_TIME + 2.0 and int(mole._sp) == Mole.SP_UNDER:
		await get_tree().physics_frame
		t += 1.0 / float(Engine.physics_ticks_per_second)
	var quiet_wait: bool = int(mole._sp) == Mole.SP_UNDER
	Input.action_release("crouch")
	t = 0.0
	while t < 2.0 and int(mole._sp) != Mole.SP_RISE:
		await get_tree().physics_frame
		t += 1.0 / float(Engine.physics_ticks_per_second)
		if fmod(t, 0.45) < 1.0 / float(Engine.physics_ticks_per_second):
			player.weapons._server_melee(player.global_position + Vector2(0, -9), Vector2.RIGHT, pick, player.player_id)
	check("L1: zanurzony przy cichym graczu w strefie czeka w skale (%.1f s), przy kopiącym drapie po %.2f s (%.0f px od niego)" % [Mole.SUB_TIME + 2.0, t,
		mole.global_position.distance_to(player.global_position)], quiet_wait and int(mole._sp) == Mole.SP_RISE and mole.global_position.distance_to(player.global_position) < 70.0)
	# zryw po wyjściu z kieszeni
	t = 0.0
	while t < Mole.RISE_TIME + Mole.ENTRY_SECONDS + 0.5 and (int(mole._sp) != 0 or float(mole._beh.burst_t) <= 0.0):
		await get_tree().physics_frame
		t += 1.0 / float(Engine.physics_ticks_per_second)
	var burst: float = float(mole._beh.speed_mult()) * float(mole._def["speed"])
	await _frames(Mole.BURST_TIME + 0.1)
	var walk: float = float(mole._beh.speed_mult()) * float(mole._def["speed"])
	check("L1: po wyjściu z kieszeni zryw %.0f px/s przez %.1f s, potem %.0f px/s" % [burst, Mole.BURST_TIME, walk],
		is_equal_approx(burst, Mole.BURST_SPEED) and is_equal_approx(walk, 30.0))
	player._invuln = 0.0
	mole.queue_free()
	rock.reset_to(PackedByteArray())
	player.hp = player.MAX_HP
	_place_player(Vector2(2.5 * 16.0, TOP - 2.0))
	await _frames(0.2)

## Drganie gruntu (NoiseMgr.tremor) przy graczu co `every` s pętli testu z czasem `t` — gracz kopie albo biegnie (Łupacz czuje grunt, L1).
## LUPACZ_PLAN.md L2: zanurzony Łupacz pod kopiącym na gruncie strefy — zapowiedź (ukryty, miejsce pod stopami), unik (wychodzi w pustą kieszeń,
## odsłonięty łeb ×1,5), chwyt (przypięty z nogą w gruncie, 2 serca w 3 s, potem wraca pod ziemię), raz na zanurzenie, uwolnienie każdą drogą
## (kilof, 2 ciosy maczetą, obrażenia od innych, ogłuszenie), pomost nad pustką i beton bez chwytu, bot nigdy (D4), GRAB_GAP. Dziennik `mole_grab`.
func _grab_l2() -> void:
	var Mole := preload("res://scripts/enemy_mole.gd")
	SessionLog.enabled = true
	SessionLog.dir = LOG_DIR
	SessionLog.mission_start({"map": level.map_id, "test": "lupacz_l2"})
	var dt := 1.0 / float(Engine.physics_ticks_per_second)
	var rr: Rect2 = rock.rect_px()
	var x0 := rr.position.x + 60.0
	# zapowiedź i unik
	var mole = await _grab_setup(x0)
	check("L2: zanurzony Łupacz pod graczem stojącym na wierzchu skały", mole != null and int(mole._sp) == Mole.SP_UNDER)
	if mole == null:
		SessionLog.enabled = false
		return
	var beh = mole._beh
	var t: float = await _dig_until(mole, [Mole.SP_GWARN, Mole.SP_RISE])
	var feet: Vector2 = player.global_position
	check("L2: kopiącemu na gruncie strefy zapowiada chwyt po %.2f s — ukryty, miejsce pod stopami (%s / %s), zapowiedź %.2f s" % [t, str((beh.grab_spot as Vector2).round()), str(feet.round()), float(beh.grab_t)],
		int(mole._sp) == Mole.SP_GWARN and beh.is_hidden() and (beh.grab_spot as Vector2).distance_to(feet) < 1.0 and absf(float(beh.grab_t) - Mole.GRAB_WARN) < 0.05)
	var spot: Vector2 = beh.grab_spot
	_place_player(feet + Vector2(20.0, 0.0))
	var hp0: int = player.hp
	t = 0.0
	while t < Mole.GRAB_WARN + 0.3 and int(mole._sp) == Mole.SP_GWARN:
		await get_tree().physics_frame
		t += dt
	check("L2: unik (20 px dalej) — wychodzi w pustą kieszeń po %.2f s i chwieje się z odsłoniętym łbem (%.1f s), gracz cały (_sp %d, %.0f px od miejsca)" % [t, float(beh.exposed_t), int(mole._sp), mole.global_position.distance_to(spot)],
		int(mole._sp) == 0 and not beh.is_hidden() and float(beh.exposed_t) > 1.0 and float(mole._stagger) > 1.0 and not bool(player.grabbed) and player.hp == hp0
		and int(beh.dodges) == 1 and mole.global_position.distance_to(spot) < 10.0)
	var mhp: float = mole.hp
	var p0: PackedFloat32Array = (beh.plates as PackedFloat32Array).duplicate()
	mole.take_hit({"type": "bullet", "amount": 10.0, "pos": mole.global_position + Vector2(0.0, -6.0), "dir": Vector2.LEFT, "shooter": 1})
	check("L2: odsłonięty łeb — kula ×1,5 w ciało, płyty bez zmian (HP %.1f → %.1f)" % [mhp, mole.hp], is_equal_approx(mhp - float(mole.hp), 15.0) and beh.plates == p0)
	mole.queue_free()
	await _frames(0.1)
	# chwyt do końca: 2 serca w 3 s, potem wraca pod ziemię; drugi raz w tym zanurzeniu już tylko wynurzenie
	mole = await _grab_setup(x0)
	beh = mole._beh
	await _dig_until(mole, [Mole.SP_GWARN, Mole.SP_RISE])
	feet = player.global_position
	t = 0.0
	while t < Mole.GRAB_WARN + 0.3 and int(mole._sp) != Mole.SP_GRAB:
		await get_tree().physics_frame
		t += dt
	await get_tree().process_frame
	var view: Dictionary = mole.view_info()
	check("L2: stojący chwycony po %.2f s — przypięty z nogą w gruncie, 1 serce (HP %d), Łupacz widoczny %.0f px obok stóp, widok `grab_hold`" % [t, player.hp, absf(mole.global_position.x - feet.x)],
		int(mole._sp) == Mole.SP_GRAB and bool(player.grabbed) and bool(player.grab_ground) and player.hp == player.MAX_HP - 1 and not beh.is_hidden() and mole.visible
		and absf(absf(mole.global_position.x - feet.x) - Mole.GRAB_REACH) < 0.5 and bool(view.get("grab_hold", false)))
	Input.action_press("move_right")
	await _frames(0.4)
	Input.action_release("move_right")
	var pinned: bool = player.global_position.distance_to(feet) < 1.0
	mole._ignite(9.0)
	t = 0.0
	while t < Mole.GRAB_S + 0.5 and bool(player.grabbed):
		await get_tree().physics_frame
		t += dt
	check("L2: nie odejdzie (%s); po %.2f s drugie serce (HP %d) i puszcza, Łupacz wraca pod ziemię (_sp %d)" % [str(pinned), t + 0.4, player.hp, int(mole._sp)],
		pinned and absf(t + 0.4 - Mole.GRAB_S) < 0.15 and player.hp == player.MAX_HP - 2 and not bool(player.grabbed) and not bool(player.grab_ground) and int(mole._sp) == Mole.SP_UNDER)
	check("L2: podpalony w chwycie gaśnie, gdy wraca pod ziemię (płonie %.1f s, HP %.1f)" % [float(mole._burn), mole.hp], float(mole._burn) <= 0.0 and bool(mole.alive))
	player.hp = player.MAX_HP
	_place_player(feet + Vector2(40.0, 0.0))
	await _frames(0.2)
	t = await _dig_until(mole, [Mole.SP_GWARN, Mole.SP_RISE])
	check("L2: raz na zanurzenie — kopiący 40 px dalej dostaje zwykłe wynurzenie (_sp %d po %.2f s)" % [int(mole._sp), t], int(mole._sp) == Mole.SP_RISE)
	mole.queue_free()
	await _frames(0.1)
	# uwolnienie: kilof, maczeta (2 ciosy), obrażenia od innych, ogłuszenie
	var x := x0
	for how in ["pick", "blade", "team", "stun"]:
		x += 4.0
		mole = await _grab_setup(x)
		beh = mole._beh
		await _dig_until(mole, [Mole.SP_GWARN, Mole.SP_RISE])
		t = 0.0
		while t < Mole.GRAB_WARN + 0.3 and int(mole._sp) != Mole.SP_GRAB:
			await get_tree().physics_frame
			t += dt
		var held: bool = bool(player.grabbed)
		var to_mole := Vector2(signf(mole.global_position.x - player.global_position.x), 0.0)
		var first := true
		if how == "pick":
			player.weapons._server_melee(player.global_position + Vector2(0, -6), to_mole, pick, player.player_id)
		elif how == "blade":
			player.weapons._server_melee(player.global_position + Vector2(0, -6), to_mole, blade, player.player_id)
			await _frames(0.2)
			first = bool(player.grabbed)
			player.weapons._server_melee(player.global_position + Vector2(0, -6), to_mole, blade, player.player_id)
		elif how == "team":
			for i in 2:
				mole.take_hit({"type": "bullet", "amount": 12.0, "pos": mole.global_position + Vector2(0.0, -6.0), "dir": -to_mole, "shooter": 77})
		else:
			mole.take_hit({"type": "bullet", "amount": 1.0, "stun": 0.5, "pos": mole.global_position + Vector2(0.0, -6.0), "dir": -to_mole, "shooter": 77})
		await _frames(0.1)
		check("L2: uwolnienie (%s) — chwycony był (%s), puścił%s, Łupacz wychodzi z dołka i chwieje się (_sp %d, chwiej %.1f s, HP %.0f, żyje %s)" % [how, str(held),
			" dopiero po drugim ciosie" if how == "blade" else "", int(mole._sp), float(mole._stagger), mole.hp, str(mole.alive)],
			held and first and not bool(player.grabbed) and int(mole._sp) == 0 and bool(mole.alive) and float(mole._stagger) >= 0.8 and float(beh.exposed_t) > 0.8
			and player.hp == player.MAX_HP - 1)
		mole.queue_free()
		await _frames(0.1)
	# pomost nad pustką wykopu i beton obok strefy — bez chwytu; bot nigdy (D4); GRAB_GAP od ostatniego chwytu
	var top := rr.position.y
	rock.reset_to(PackedByteArray())
	rock.apply_dig(Vector2(x0 + 40.0, top + 12.0), Vector2(10.0, 9.0), 2.0, DigMats.Tool.BLAST)
	check("L2: grunt strefy pod stopami — na wierzchu skały tak, nad pustką wykopu (deski, pomost) i na betonie obok strefy nie",
		Mole.feet_on_zone(rock, Vector2(x0, top)) and not Mole.feet_on_zone(rock, Vector2(x0 + 40.0, top + 4.0)) and not Mole.feet_on_zone(rock, Vector2(rr.position.x - 20.0, top)))
	mole = await _grab_setup(x0)
	beh = mole._beh
	player.is_bot = true
	var bot_ok: bool = beh._grabbable(player)
	player.is_bot = false
	var human_ok: bool = beh._grabbable(player)
	beh.last_grab = player.global_position + Vector2(12.0, 0.0)
	var gap_ok: bool = beh._grabbable(player)
	check("L2: bota nie chwyta (D4), człowieka tak; 12 px od ostatniego chwytu nie (GRAB_GAP %.0f px)" % Mole.GRAB_GAP, not bot_ok and human_ok and not gap_ok)
	t = await _dig_until(mole, [Mole.SP_GWARN, Mole.SP_RISE])
	check("L2: przy miejscu ostatniego chwytu zwykłe wynurzenie (_sp %d po %.2f s)" % [int(mole._sp), t], int(mole._sp) == Mole.SP_RISE)
	mole.queue_free()
	await _frames(0.1)
	SessionLog.mission_end({"result": "test"})
	var hows: Array = _log_events("mole_grab").map(func(r: Dictionary) -> String: return "%s:%d" % [r["how"], int(r["dmg"])])
	var grab_hits: Array = _log_events("mole_hit").filter(func(r: Dictionary) -> bool: return String(r.get("by", "")) == "grab")
	var ends := _log_events("mission_end")
	var sum: Dictionary = (ends[-1] as Dictionary).get("mole", {}) if not ends.is_empty() else {}
	check("L2: dziennik — mole_grab czym i ile (%s), mole_hit by=grab (%d), mission_end.mole grabs/dodges (%s)" % [str(hows), grab_hits.size(), str(sum)],
		hows == ["dodge:0", "time:2", "melee:1", "melee:1", "team:1", "stun:1"] and grab_hits.size() == 6 and int(sum.get("grabs", 0)) == 5 and int(sum.get("dodges", 0)) == 1)
	SessionLog.enabled = false
	rock.reset_to(PackedByteArray())
	player.hp = player.MAX_HP
	_place_player(Vector2(2.5 * 16.0, TOP - 2.0))
	await _frames(0.2)

## Zanurzony Łupacz w komorze na dnie skały, gracz na wierzchu strefy w `x` (L2).
func _grab_setup(x: float) -> Node2D:
	rock.reset_to(PackedByteArray())
	level.clear_pickups()
	var rr: Rect2 = rock.rect_px()
	var cell := Vector2(rr.position.x + 22.0, rr.end.y - 14.0)
	rock.apply_dig(cell, Vector2(12.0, 7.0), 2.0, DigMats.Tool.BLAST)
	_place_player(Vector2(x, rr.position.y - 2.0))
	player.hp = player.MAX_HP
	await _frames(0.3)
	var names: Array = Director.spawn_at(["lupacz"], Vector2(cell.x, cell.y + 6.0), Vector2(cell.x, cell.y + 6.0))
	await _frames(MOLE_ENTRY + 0.3)
	var mole = level.get_node_or_null(String(names[0])) if names.size() == 1 else null
	if mole != null:
		mole._beh._go_under(rock)
	return mole

## Kopie w miejscu (drganie co 0,45 s), aż Łupacz wejdzie w jeden ze stanów `states` (najdłużej `limit` s); zwraca czas.
func _dig_until(mole: Node2D, states: Array, limit := 6.0) -> float:
	var t := 0.0
	while t < limit and not (int(mole._sp) in states):
		await get_tree().physics_frame
		t += 1.0 / float(Engine.physics_ticks_per_second)
		_tremor_every(t, 0.45, "dig")
	return t

## LUPACZ_PLAN.md L3: zanurzony Łupacz pod kopiącym w chodniku pod stabilnym stropem (skała) podkopuje przęsło — nad nim albo za nim
## (odcięcie, gracz poza przęsłem); ostrzeżenie 2 s, podpowiedź stempla, zawał przez zwykły `_collapse` (−1 serce); stempel odwołuje
## podkop i blokuje następny; przerwa 30 s w strefie; zawał na Łupaczu zrywa płytę i ogłusza zamiast zabijać (D6). Dziennik `mole_undermine`.
func _undermine_l3() -> void:
	var Mole := preload("res://scripts/enemy_mole.gd")
	SessionLog.enabled = true
	SessionLog.dir = LOG_DIR
	SessionLog.mission_start({"map": level.map_id, "test": "lupacz_l3"})
	var stock0: int = level.plank_stock
	level.plank_stock = 0
	var rr: Rect2 = rock.rect_px()
	var gx := rr.position.x + 64.0                                         # chodnik 96 px (G1b: poniżej przęsła skały 112 px), wejście z lewej (wall_x 488)
	var floor_y := rr.end.y - 6.0
	# podkop nad celem
	var mole = await _undermine_setup(gx, floor_y)
	check("L3: zanurzony Łupacz, gracz w chodniku w skale pod stabilnym stropem (przęseł do zawału: %d)" % rock.unstable_spans().size(),
		mole != null and int(mole._sp) == Mole.SP_UNDER and rock.unstable_spans().is_empty() and rock.roof_over(player.global_position))
	if mole == null:
		SessionLog.enabled = false
		return
	var beh = mole._beh
	beh.cut_roll = 0.0
	var feet: Vector2 = player.global_position
	var hp0: int = player.hp
	var t: float = await _until_warn(mole)
	var w: Array = (rock.warns[0] as Array).duplicate() if rock.warns.size() == 1 else []
	var a: float = rock._corner_px(int(w[1]), 0).x + rock.global_position.x if not w.is_empty() else 0.0
	var b: float = rock._corner_px(int(w[2]), 0).x + rock.global_position.x if not w.is_empty() else 0.0
	await _frames(0.3)
	check("L3: kopiącego pod stropem podkopuje po %.2f s — ostrzeżenie Łupacza nad nim (%.0f–%.0f px, gracz %.0f), %.1f s, gracz je widzi (%s), Łupacz dalej w skale" % [t, a, b, feet.x, float(w[3]) if not w.is_empty() else -1.0, str(rock.local_warned)],
		w.size() == 6 and String(w[5]) == "lupacz" and feet.x > a and feet.x < b and absf(float(w[3]) - Mole.UNDERMINE_WARN) < 0.1 and rock.local_warned
		and int(mole._sp) == Mole.SP_UNDER and int(beh.undermines) == 1)
	check("L3: drugi podkop w tej strefie dopiero po przerwie (%s)" % rock.force_warn(feet + Vector2(-30.0, 0.0), "test", 2.0), rock.force_warn(feet + Vector2(-30.0, 0.0), "test", 2.0) == "cd")
	var c0: int = rock.collapses
	t = 0.0
	while t < Mole.UNDERMINE_WARN + 0.5 and rock.collapses == c0:
		await get_tree().physics_frame
		t += 1.0 / float(Engine.physics_ticks_per_second)
	var lc: Dictionary = rock.last_collapse
	check("L3: po %.2f s strop siada nad graczem — zawał %d → %d, −1 serce (%d → %d)" % [t + 0.3, c0, rock.collapses, hp0, player.hp],
		rock.collapses == c0 + 1 and int(lc.get("hurt", 0)) == 1 and player.hp == hp0 - 1)
	mole.queue_free()
	await _frames(1.5)
	# stempel odwołuje podkop; podparte przęsło Łupacz omija
	player.hp = player.MAX_HP
	mole = await _undermine_setup(gx, floor_y)
	beh = mole._beh
	beh.cut_roll = 0.0
	feet = player.global_position
	level.plank_stock = 2
	await _until_warn(mole)
	var warned: bool = rock.warns.size() == 1
	var placed := String(rock.place_prop(feet))
	await _frames(0.6)
	c0 = rock.collapses
	await _frames(Mole.UNDERMINE_WARN + 0.3)
	check("L3: stempel pod podkopanym przęsłem (%s) odwołuje ostrzeżenie — strop stoi (ostrzeżeń %d, zawałów %d → %d)" % [placed, rock.warns.size(), c0, rock.collapses],
		warned and placed == "ok" and rock.warns.is_empty() and rock.collapses == c0)
	rock.forced_cd = 0.0
	check("L3: podparte przęsło nie da się podkopać („%s”)" % rock.force_warn(feet + Vector2(6.0, 0.0), "test", 2.0), rock.force_warn(feet + Vector2(6.0, 0.0), "test", 2.0) == "prop")
	mole.queue_free()
	await _frames(0.2)
	# odcięcie: przęsło za graczem, w stronę bliższego brzegu strefy; sam gracz poza nim
	player.hp = player.MAX_HP
	level.plank_stock = 0
	mole = await _undermine_setup(gx, floor_y)
	beh = mole._beh
	beh.cut_roll = 1.0
	feet = player.global_position
	var side: float = beh._exit_side(feet)
	await _until_warn(mole)
	w = rock.warns[0] if rock.warns.size() == 1 else []
	a = rock._corner_px(int(w[1]), 0).x + rock.global_position.x if not w.is_empty() else 0.0
	b = rock._corner_px(int(w[2]), 0).x + rock.global_position.x if not w.is_empty() else 0.0
	var mid := (a + b) * 0.5
	check("L3: odcięcie — przęsło %.0f–%.0f px po stronie wyjścia (%+.0f), gracz %.0f poza nim" % [a, b, side, feet.x],
		not w.is_empty() and (mid - feet.x) * side > 30.0 and (feet.x < a - 4.0 or feet.x > b + 4.0))
	hp0 = player.hp
	c0 = rock.collapses
	await _frames(Mole.UNDERMINE_WARN + 0.6)
	var near_x := feet.x
	while absf(near_x - feet.x) < 90.0 and not rock.solid_at_px(Vector2(near_x, floor_y - 4.0)):
		near_x += side * 2.0
	var gravel_at := Vector2(near_x + side * 3.0, floor_y - 6.0)
	check("L3: odcięcie siada — chodnik za graczem zasypany żwirem %.0f px od niego (%s), gracz cały (HP %d → %d)" % [absf(near_x - feet.x), rock.material_at_px(gravel_at), hp0, player.hp],
		rock.collapses == c0 + 1 and player.hp == hp0 and absf(near_x - feet.x) < 70.0 and rock.solid_at_px(gravel_at) and rock.material_at_px(gravel_at) == "gravel")
	_place_player(Vector2(near_x - side * 9.0, floor_y - 2.0))
	await _frames(0.3)
	var cuts := 0
	for k in 6:
		player.weapons._server_melee(player.global_position + Vector2(0, -6), Vector2(side, 0.0), pick, player.player_id)
		cuts += 1
		await _frames(0.3)
		if not rock.solid_at_px(gravel_at):
			break
	check("L3: odcięcie da się przekopać kilofem (%d ciosów)" % cuts, not rock.solid_at_px(gravel_at))
	mole.queue_free()
	await _frames(0.2)
	# D6: zawał na Łupaczu na powierzchni zrywa płytę i ogłusza, nie zabija
	rock.reset_to(PackedByteArray())
	await _frames(0.1)
	rock.apply_dig(Vector2(gx, floor_y - 9.0), Vector2(40.0, 9.0), 2.0, DigMats.Tool.BLAST)
	_place_player(Vector2(2.5 * 16.0, TOP - 2.0))
	await _frames(0.3)
	var names: Array = Director.spawn_at(["lupacz"], Vector2(gx, floor_y), Vector2(gx, floor_y))
	await _frames(MOLE_ENTRY + 0.3)
	mole = level.get_node_or_null(String(names[0])) if names.size() == 1 else null
	if mole == null:
		check("L3: Łupacz w chodniku", false)
		SessionLog.enabled = false
		return
	beh = mole._beh
	beh.sub_cd = 99.0
	mole.active = false
	rock.forced_cd = 0.0
	var why := String(rock.force_warn(mole.global_position, "test", 0.2))
	var hpm: float = mole.hp
	await _frames(0.6)
	check("L3: zawał na Łupaczu (%s) zrywa płytę i ogłusza (płyt %d, chwiej %.1f s, HP %.0f → %.0f, żyje %s)" % [why, beh.intact(), float(mole._stagger), hpm, mole.hp, str(mole.alive)],
		why == "" and bool(mole.alive) and beh.intact() == Mole.PLATES - 1 and float(mole._stagger) > 1.5 and is_equal_approx(float(mole.hp), hpm))
	mole.queue_free()
	await _frames(0.1)
	SessionLog.mission_end({"result": "test"})
	var ums: Array = _log_events("mole_undermine").map(func(r: Dictionary) -> String: return String(r["where"]))
	var by: Array = _log_events("dig_collapse").map(func(r: Dictionary) -> String: return String(r.get("by", "")))
	var ends := _log_events("mission_end")
	var sum: Dictionary = (ends[-1] as Dictionary).get("mole", {}) if not ends.is_empty() else {}
	check("L3: dziennik — mole_undermine gdzie (%s), dig_collapse ze sprawcą (%s), mission_end.mole undermines (%s)" % [str(ums), str(by), str(sum)],
		ums == ["over", "over", "cut"] and by.slice(0, 2) == ["lupacz", "lupacz"] and int(sum.get("undermines", 0)) == 3)
	SessionLog.enabled = false
	level.plank_stock = stock0
	rock.reset_to(PackedByteArray())
	player.hp = player.MAX_HP
	_place_player(Vector2(2.5 * 16.0, TOP - 2.0))
	await _frames(0.2)

## Chodnik 96 px w skale przy dnie strefy, gracz w nim, zanurzony Łupacz (L3).
func _undermine_setup(gx: float, floor_y: float) -> Node2D:
	rock.reset_to(PackedByteArray())
	level.clear_pickups()
	await _frames(0.1)
	rock.apply_dig(Vector2(gx, floor_y - 9.0), Vector2(48.0, 9.0), 2.0, DigMats.Tool.BLAST)
	_place_player(Vector2(gx + 36.0, floor_y - 2.0))
	player.hp = player.MAX_HP
	await _frames(0.4)
	var rr: Rect2 = rock.rect_px()
	var names: Array = Director.spawn_at(["lupacz"], Vector2(rr.end.x - 20.0, rr.position.y - 2.0), Vector2(rr.end.x - 20.0, rr.position.y - 2.0))
	await get_tree().physics_frame
	var mole = level.get_node_or_null(String(names[0])) if names.size() == 1 else null
	if mole != null:
		mole._beh._go_under(rock)
	return mole

## Kopie w miejscu (drganie co 0,45 s), aż w skale pojawi się ostrzeżenie albo Łupacz zacznie inne wyjście; zwraca czas.
func _until_warn(mole: Node2D, limit := 6.0) -> float:
	var Mole := preload("res://scripts/enemy_mole.gd")
	var t := 0.0
	while t < limit and rock.warns.is_empty() and int(mole._sp) == Mole.SP_UNDER:
		await get_tree().physics_frame
		t += 1.0 / float(Engine.physics_ticks_per_second)
		_tremor_every(t, 0.45, "dig")
	return t

func _tremor_every(t: float, every: float, tag: String, strength := 1.0) -> void:
	if fmod(t, every) < 1.0 / float(Engine.physics_ticks_per_second):
		NoiseMgr.tremor(strength, player.global_position, tag)

func _on_noise(amount: float, pos: Vector2, tag: String) -> void:
	if tag == "dig":
		_noise.append([amount, pos])

## Zrzut okna do `--digshots=KATALOG` (w oknie; headless nic nie robi).
func _shot(name: String, each := Callable(), wait := 0.6) -> void:
	if _shot_dir() == "":
		return
	await _frames(wait, each)
	_grab(name)

func _shot_dir() -> String:
	var dir := ""
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--digshots="):
			dir = a.substr("--digshots=".length())
	return "" if DisplayServer.get_name() == "headless" else dir

## Zapis ostatniej klatki okna od razu (bez czekania); `--digcrop=N`: kadr N × N px wokół postaci (ocena animacji nóg).
func _grab(name: String) -> void:
	var dir := _shot_dir()
	if dir == "":
		return
	var img := get_viewport().get_texture().get_image()
	var crop := 0
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--digcrop="):
			crop = int(a.substr("--digcrop=".length()))
	var v3: Node = Vfx.view3d
	if crop > 0 and v3 != null and is_instance_valid(v3):
		var sp: Vector2 = v3.screen_point(Level3D.px_to_m(player.global_position) + Vector3(0.0, 0.9, 0.0))
		if is_finite(sp.x):
			sp *= Vector2(img.get_size()) / get_viewport().get_visible_rect().size
			var r := Rect2i(Vector2i(sp) - Vector2i(crop, crop) / 2, Vector2i(crop, crop)).intersection(Rect2i(Vector2i.ZERO, img.get_size()))
			img = img.get_region(r)
	img.save_png(dir.path_join(name + ".png"))
	info("zrzut %s" % dir.path_join(name + ".png"))

func _release_all() -> void:
	for a in ["move_left", "move_right", "jump", "crouch"]:
		Input.action_release(a)

## Cios kilofem z miejsca gracza w kierunku `dir` (ta sama droga co cios z wejścia: `_server_melee` → `DigZone.melee_dig`).
func _swing(dir: Vector2, w := -1, z: Node2D = null) -> bool:
	if z == null:
		z = zone
	var before: int = z.digs
	player.weapons._server_melee(player.global_position + Vector2(0, -9), dir.normalized(), pick if w < 0 else w, player.player_id)
	await _frames(0.05)
	if z.digs == before:                    # diagnostyka: w co trafił promień ciosu
		var o: Vector2 = player.global_position + Vector2(0, -9)
		var q := PhysicsRayQueryParameters2D.create(o, o + dir.normalized() * 24.0, 1)
		var hit := player.get_world_2d().direct_space_state.intersect_ray(q)
		info("  pudło: stopy (%.1f, %.1f) kierunek %s → %s" % [player.global_position.x, player.global_position.y, dir,
			"nic w zasięgu" if hit.is_empty() else "%s przy %s" % [(hit["collider"] as Node).get_path(), hit["position"]]])
	return z.digs > before

# ---------------------------------------------------------------- 1. wierzch strefy

const TOP := 10.0 * 16.0                  ## wierzch stref i podłoga hali (y stóp)

var _flag := false                        ## wyniki z lambd: lambda GDScript kopiuje zmienne lokalne, pola obiektu nie
var _cnt := 0
var _ys: Array[Vector2] = []

## Marsz w stronę `action` przez `secs` s; zbiera (x, y) stóp co klatkę fizyki do `_ys`.
func _walk(action: String, secs: float) -> void:
	_ys.clear()
	Input.action_press(action)
	await _frames(secs, func(_t: float, _dt: float) -> void: _ys.append(player.global_position))
	_release_all()

func _y_spread() -> Vector3:              ## (min y, max y, x przy min y)
	var lo := Vector2(0, INF)
	var hi := -INF
	for p in _ys:
		if p.y < lo.y:
			lo = p
		hi = maxf(hi, p.y)
	return Vector3(lo.y, hi, lo.x)

func _surface() -> void:
	_place_player(Vector2(3.5 * 16.0, TOP - 2.0))
	await _frames(0.4)
	check("gracz stoi na wierzchu strefy (stopy y=%.2f, oczekiwane %.0f)" % [player.global_position.y, TOP],
		player.is_on_floor() and absf(player.global_position.y - TOP) < 0.6)
	var x0: float = player.global_position.x
	await _walk("move_right", 2.0)          # przez strefę i szew z mapą (kolumna 12, x = 192), przed DigZone2 od kolumny 30
	var dx: float = player.global_position.x - x0
	var sp := _y_spread()
	info("marsz w prawo: %.0f px w 2 s, y od %.2f (przy x %.0f) do %.2f" % [dx, sp.x, sp.z, sp.y])
	check("przejście przez szew strefa → mapa bez zatrzymania (> 150 px w 2 s)", dx > 150.0)
	check("bez podskoku na szwie (rozrzut y < 1 px)", sp.y - sp.x < 1.0)
	x0 = player.global_position.x
	await _walk("move_left", 2.0)
	sp = _y_spread()
	info("marsz w lewo: z x %.0f do %.0f, y od %.2f (przy x %.0f) do %.2f" % [x0, player.global_position.x, sp.x, sp.z, sp.y])
	await _shot("s2_1_surface")
	check("powrót w lewo przez szew (> 150 px w 2 s albo do ściany hali)", x0 - player.global_position.x > 150.0 or player.global_position.x < 1.0 * 16.0 + 8.0)
	check("bez podskoku w lewo (rozrzut y < 1 px)", sp.y - sp.x < 1.0)

# ---------------------------------------------------------------- 2. dół

func _dump_segments(r: Rect2) -> void:
	var pp: Vector2 = player.global_position
	for sh in zone._shapes:
		var sg: PackedVector2Array = sh.segments
		for k in range(0, sg.size(), 2):
			var a: Vector2 = sg[k] + zone.global_position
			var b: Vector2 = sg[k + 1] + zone.global_position
			if r.has_point((a + b) * 0.5):
				info("    odcinek %s → %s (względem stóp %s)" % [a, b, (a + b) * 0.5 - pp])

## Ciosy w kierunku `dir` z miejsca gracza, aż cała wyrwa (`cut_rect`) wolna — jeden zamach bierze kęs (P1a); zwraca liczbę ciosów (≤ 6).
func _swing_full(dir: Vector2) -> int:
	var n := 0
	while n < 6:
		var o: Vector2 = player.global_position + Vector2(0, -9)
		if zone._rock_in(zone.cut_rect(o, dir.normalized()), DigMats.Tool.PICK) < 0:
			break
		if not await _swing(dir):
			break
		n += 1
		await _frames(0.1)
	return n

## Kopie w dół do głębokości `depth` px pod wierzchem; zwraca liczbę ciosów.
func _dig_down(depth: float) -> int:
	var hits := 0
	while hits < 30 and player.global_position.y - TOP < depth - 0.5:
		if not await _swing(Vector2.DOWN):
			info("cios w dół #%d nie trafił w strefę (stopy %.1f)" % [hits + 1, player.global_position.y])
			break
		hits += 1
		await _frames(0.85)
	return hits

## Skok z przytrzymaniem w stronę `action`; czy stopy wróciły na wierzch.
func _jump_out(action: String) -> bool:
	_flag = false
	_ys.clear()
	var y_start: float = player.global_position.y
	var on_floor: bool = player.is_on_floor()
	Input.action_press("jump")
	Input.action_press(action)
	await _frames(1.2, func(_t: float, _dt: float) -> void:
		_ys.append(player.global_position)
		if player.global_position.y <= TOP + 0.6 and player.is_on_floor():
			_flag = true)
	_release_all()
	await _frames(0.3)
	var sp0 := _y_spread()
	info("  skok: start (%.1f, %.1f), szczyt y %.1f przy x %.1f, koniec (%.1f, %.1f), klatek %d" % [_ys[0].x if _ys.size() > 0 else 0.0, y_start, sp0.x, sp0.z, player.global_position.x, player.global_position.y, _ys.size()])
	if not _flag:
		var sp := _y_spread()
		info("  wyskok nieudany: start y %.1f (na ziemi: %s), szczyt y %.1f przy x %.1f, koniec (%.1f, %.1f); dead %s stun %.2f grabbed %s v %s fizyka %s" %
			[y_start, on_floor, sp.x, sp.z, player.global_position.x, player.global_position.y, player.dead, player.stun_t, player.grabbed,
			player.velocity, player.is_physics_processing()])
		var pp: Vector2 = player.global_position
		for sh in zone._shapes:
			var sg: PackedVector2Array = sh.segments
			for k in range(0, sg.size(), 2):
				var a: Vector2 = sg[k] + zone.global_position
				var b: Vector2 = sg[k + 1] + zone.global_position
				if Rect2(pp - Vector2(14, 30), Vector2(28, 40)).has_point((a + b) * 0.5):
					info("    odcinek %s → %s" % [a - pp, b - pp])
	return _flag

func _pit() -> void:
	_place_player(Vector2(6.5 * 16.0, TOP - 2.0))
	await _frames(0.3)
	var x0: float = player.global_position.x
	var hits := await _dig_down(32.0)
	var depth: float = player.global_position.y - TOP
	info("dół na 2 kafle: %d ciosów w dół (%.1f px, %.1f px na cios, ok. %.1f s przy cooldownie 0,9 s), x %.1f → %.1f" %
		[hits, depth, depth / maxf(hits, 1), hits * 0.9, x0, player.global_position.x])
	check("dół na 2 kafle w 4–10 ciosach (kęs = pół szybu)", depth >= 31.5 and hits >= 4 and hits <= 10)
	await _shot("s2_2_pit")
	check("z dołu na 2 kafle da się wyskoczyć (skok + bok)", await _jump_out("move_right"))
	# głębiej niż skok (ok. 44 px) + skos krawędzi (4 px): czy da się zakopać i czy stopnie po skosie w górę wyprowadzają
	_place_player(Vector2(x0, TOP + depth - 2.0))
	await _frames(0.4)
	var hits3 := await _dig_down(52.0)
	var d3: float = player.global_position.y - TOP
	var bottom: Vector2 = player.global_position
	var out3 := await _jump_out("move_right")
	if not out3:
		out3 = await _jump_out("move_left")
	info("dół głębszy niż skok: +%d ciosów, głębokość %.1f px; wyskok bez kopania: %s" % [hits3, d3, "TAK" if out3 else "NIE"])
	check("z dołu na 52+ px nie da się wyskoczyć bez kopania (zakopanie możliwe → reguła D5 potrzebna)", not out3)
	# ratunek: cios po skosie w górę (stopień) + skok w bok, aż stopy na wierzchu
	_place_player(bottom + Vector2(0, -2))
	await _frames(0.4)
	var tries := 0
	var swings := 0
	var out := false
	while tries < 8 and not out:
		swings += await _swing_full(Vector2(1, -1))             # stopień to kilka kęsów (P1a) — kopie, aż cała wyrwa wolna
		tries += 1
		out = await _jump_out("move_right")
	info("wyjście z dołu stopniami po skosie w górę: %s po %d stopniach (%d ciosów), stopy (%.0f, %.1f)" %
		["TAK" if out else "NIE", tries, swings, player.global_position.x, player.global_position.y])
	check("z dołu na 52+ px wychodzi się stopniami po skosie (≤ 6 stopni, ≤ 18 ciosów)", out and tries <= 6 and swings <= 18)
	_place_player(Vector2(bottom.x + 20.0, TOP - 2.0))
	await _shot("s2_3_steps")
	set_meta("pit_bottom", bottom)

# ---------------------------------------------------------------- 3. tunel w bok i schody w dół

## Cios w kierunku `dir` i marsz w stronę `action` na 0,85 s, `n` razy. Zwraca (postęp x, zmiana y, ciosy bez postępu, klatki z sufitem).
func _bore(dir: Vector2, action: String, n: int, x_stop: float) -> Vector4:
	var x0: float = player.global_position.x
	var y0: float = player.global_position.y
	var stuck := 0
	_cnt = 0
	for h in n:
		if player.global_position.x >= x_stop:
			break
		await _swing(dir)
		var xa: float = player.global_position.x
		Input.action_press(action)
		await _frames(0.85, func(_t: float, _dt: float) -> void:
			if player.is_on_ceiling():
				_cnt += 1)
		_release_all()
		if absf(player.global_position.x - xa) < 1.0:
			stuck += 1
	return Vector4(player.global_position.x - x0, player.global_position.y - y0, stuck, _cnt)

func _tunnel() -> void:
	# pod schodami z punktu 2: z dna dołu na 3 kafle jeszcze 2 kafle w dół, potem w bok
	var pit: Vector2 = get_meta("pit_bottom", Vector2(6.5 * 16.0, TOP + 48.0))
	_place_player(pit + Vector2(0, -2))
	await _frames(0.4)
	await _dig_down(pit.y - TOP + 24.0)
	if DisplayServer.get_name() != "headless":   # zrzut chwilę po ciosie w czoło tunelu: okruchy, pył w snopie latarki, urobek ze stropu
		var fl0: bool = player.flashlight
		var ma0: bool = player.mouse_aim
		player.flashlight = true
		player.mouse_aim = false
		var aim := func(_t: float, _dt: float) -> void: player.aim_dir = Vector2.RIGHT
		await _frames(0.4, aim)
		await _swing(Vector2.RIGHT)
		await _shot("d5_11_hit", aim, 0.07)
		await _shot("d5_12_hit_dust", aim, 0.35)
		player.flashlight = fl0
		player.mouse_aim = ma0
	var start: Vector2 = player.global_position
	var d0: int = zone.digs
	var r := await _bore(Vector2.RIGHT, "move_right", 16, 11.0 * 16.0 - 8.0)
	var hits: int = zone.digs - d0
	info("tunel w bok: %d ciosów, postęp %.0f px (%.1f px = %.2f kafla na cios), zmiana dna %+.1f px, ciosy bez postępu %d, klatki z sufitem %d" %
		[hits, r.x, r.x / maxf(hits, 1), r.x / maxf(hits, 1) / 16.0, r.y, r.z, r.w])
	check("tunel w bok: postać się mieści i idzie naprzód (> 3,5 px na cios — kęs to 1/3 przejścia)", r.x / maxf(hits, 1) > 3.5)
	check("dno tunelu nie schodzi (|zmiana| ≤ 1 px)", absf(r.y) <= 1.0)
	var prof := []                            # profil dna: promień w dół co 4 px od wejścia tunelu
	var space := player.get_world_2d().direct_space_state
	var x := start.x
	while x <= player.global_position.x + 0.1:
		var q := PhysicsRayQueryParameters2D.create(Vector2(x, start.y - 14.0), Vector2(x, start.y + 20.0), 1)
		var h := space.intersect_ray(q)
		prof.append("%.0f:%s" % [x, "—" if h.is_empty() else "%.1f" % (h["position"].y - start.y)])
		x += 4.0
	info("  dno tunelu względem wejścia (x:dy): %s" % " ".join(prof))
	var v3: Node = Vfx.view3d
	if v3 != null and is_instance_valid(v3):                  # pył w wykopie (P2a): seria ciosów zostawia gęstą bryłę mgły
		var dust: Array = v3.dig3d._dig_dust
		var dmax := 0.0
		for e in dust:
			dmax = maxf(dmax, float(e["d"]))
		check("pył w wykopie po serii ciosów: %d brył mgły, najgęstsza %.2f" % [dust.size(), dmax], dust.size() >= 1 and dmax > 0.3)
		var fl1: bool = player.flashlight
		var ma1: bool = player.mouse_aim
		player.flashlight = true
		player.mouse_aim = false
		_place_player(player.global_position + Vector2(-20.0, -1.0))   # krok w tył: snop latarki idzie przez chmurę do czoła tunelu
		await _shot("d5_13_dust", func(_t: float, _dt: float) -> void: player.aim_dir = Vector2.RIGHT, 0.4)
		player.flashlight = fl1
		player.mouse_aim = ma1
	check("efekt ciosu z wejścia gracza: materiał strefy, kilof, kamera drga u bijącego (%s)" % str(zone.fx_last),
		DigMats.MATS.has(String(zone.fx_last.get("mat", ""))) and int(zone.fx_last.get("tool", -1)) == DigMats.Tool.PICK
		and int(zone.fx_last.get("by", -1)) == player.player_id)
	await _shot("s2_4_tunnel")
	# schody w dół po skosie: od lewej krawędzi strefy w głąb
	_place_player(Vector2(2.5 * 16.0, TOP - 2.0))
	await _frames(0.4)
	d0 = zone.digs
	r = await _bore(Vector2(1, 1), "move_right", 9, 4.5 * 16.0)
	hits = zone.digs - d0
	info("schody po skosie w dół: %d ciosów, %.0f px w bok, %+.1f px w dół (%.1f px w dół na cios), ciosy bez postępu %d" %
		[hits, r.x, r.y, r.y / maxf(hits, 1), r.z])
	check("schody po skosie schodzą (≥ 2 px w dół na cios — stopień 8 px na 3 kęsy) i idą naprzód", r.y / maxf(hits, 1) >= 2.0 and r.x > 20.0)
	info("skała w strefie: %.0f%% (operacji kopania: %d)" % [zone.solid_fraction() * 100.0, zone.digs])

# ---------------------------------------------------------------- 3a. zejście po wykopanym zboczu (animacja)

## Schody po skosie wykopane z wierzchu, potem marsz w dół i w górę po nich: stan animacji postaci 3D (player.gd `_char_anim`) co klatkę,
## skoki wysokości stóp i profil gruntu pod stopami.
const SLOPE_X0 := 40.0                    ## px: początek schodów w DigZone1
const SLOPE_STEPS := 5
var _sl_trace: Array = []                 ## wyniki z lambdy `_slope` (pola obiektu — lambda kopiuje zmienne lokalne)
var _sl_air := 0
var _sl_raw := 0
var _sl_prev := ""
var _sl_y := 0.0
var _sl_dy := 0.0
var _sl_n := 0

func _slope() -> void:
	zone.reset_to(PackedByteArray())                          # strefa jak na starcie (wcześniejsze punkty rozkopały wierzch)
	_release_all()
	# schody jak po kopaniu po skosie: stopień DIAG_DROP (8 px) co 12 px, pięć stopni od x = 40, dalej równe dno
	for k in SLOPE_STEPS:
		var x0 := SLOPE_X0 + 12.0 * k
		var x1 := SLOPE_X0 + 12.0 * SLOPE_STEPS + 40.0
		var y1 := TOP + 8.0 * (k + 1)
		for _rep in 3:
			zone.apply_dig(Vector2((x0 + x1) * 0.5, (TOP - 4.0 + y1) * 0.5), Vector2((x1 - x0) * 0.5, (y1 - TOP + 4.0) * 0.5), 0.0, DigMats.Tool.PICK)
	await _frames(0.2)
	var x_end := SLOPE_X0 + 12.0 * SLOPE_STEPS + 30.0
	var space := player.get_world_2d().direct_space_state
	var prof := []
	var x := 2.5 * 16.0
	while x <= x_end + 8.0:
		var q := PhysicsRayQueryParameters2D.create(Vector2(x, TOP - 20.0), Vector2(x, TOP + 80.0), 1)
		var h := space.intersect_ray(q)
		prof.append("%.0f:%s" % [x, "—" if h.is_empty() else "%.1f" % (h["position"].y - TOP)])
		x += 2.0
	info("  grunt zbocza (x:dy od wierzchu): %s" % " ".join(prof))
	var seq := "--digseq" in OS.get_cmdline_user_args()      # w oknie: kadr co 2 klatki fizyki w marszu w dół (z --fixed-fps 60)
	_sl_n = 0
	for pass_i in 2:
		var down := pass_i == 0
		_place_player(Vector2(2.0 * 16.0, TOP - 2.0) if down else Vector2(x_end, player.global_position.y))
		await _frames(0.3)
		_sl_trace = []
		_sl_air = 0
		_sl_raw = 0
		_sl_prev = ""
		_sl_y = player.global_position.y
		_sl_dy = 0.0
		Input.action_press("move_right" if down else "move_left")
		await _frames(2.0, func(_t: float, _dt: float) -> void:
			if not down and player.is_on_floor() and player.is_on_wall():
				Input.action_press("jump")
			elif not down:
				Input.action_release("jump")
			var a := String(player._char_anim()[0])
			if a == "fall" or a == "jump":
				_sl_air += 1
			if not player.is_on_floor():
				_sl_raw += 1
			var gap: float = player._ground_below(0.0, 0.0, 30.0)
			var tag := "%s%s" % [a, "" if player.is_on_floor() else "*"]
			if tag != _sl_prev:
				_sl_trace.append("%s@%.0f,%.1f(środek %.1f)" % [tag, player.global_position.x, player.global_position.y - TOP, -gap])
				_sl_prev = tag
			if down and seq:
				_sl_n += 1
				if _sl_n % 2 == 0:
					_grab("seq_%03d" % (_sl_n / 2))
			_sl_dy = maxf(_sl_dy, absf(player.global_position.y - _sl_y))
			_sl_y = player.global_position.y)
		_release_all()
		info("  %s: %d klatek animacji lotu (ciało 2D w powietrzu: %d), największy skok y na klatkę %.1f px; %s" %
			["w dół" if down else "w górę", _sl_air, _sl_raw, _sl_dy, " ".join(_sl_trace)])
		if down:
			check("zejście po schodach wykopu: ciało 2D spada z każdego stopnia (%d klatek), a animacja to krok, nie lot (%d klatek lotu)" % [_sl_raw, _sl_air],
				_sl_raw >= 4 * SLOPE_STEPS and _sl_air == 0 and player.global_position.y - TOP > 8.0 * SLOPE_STEPS - 1.0)
	# w oknie (--digshots): postój w kilku miejscach zbocza i klatki marszu w dół — stopy na gruncie
	var fl0: bool = player.flashlight
	player.flashlight = true
	for k in 4:                                               # na krawędzi stopnia: prostokąt ciała opiera się rogiem, środek nad niższym stopniem
		var aim := Vector2.RIGHT if k < 2 else Vector2.LEFT
		_place_player(Vector2(SLOPE_X0 + 12.0 * (1 + k % 2) + (3.0 if k < 2 else -3.0 + 12.0), TOP - 30.0))
		await _shot("slope_stand_%d" % k, func(_t: float, _dt: float) -> void: player.aim_dir = aim, 0.8)
	_place_player(Vector2(2.0 * 16.0, TOP - 2.0))
	await _frames(0.3)
	Input.action_press("move_right")
	for k in 8:
		await _shot("slope_walk_%d" % k, Callable(), 0.1)
	_release_all()
	player.flashlight = fl0

# ---------------------------------------------------------------- 4. nawigacja i dźwięk

func _nav_check(dig0: int) -> void:
	info("zawały stropu po punktach 1–3 (P2d): %d, ostrzeżeń %d" % [zone.collapses, zone.warns.size()])
	var open: Array = []
	for k in zone.tiles.x * zone.tiles.y:
		var c: int = zone.c0 + k % zone.tiles.x
		var r: int = zone.r0 + k / zone.tiles.x
		if zone.tile_open(c, r):
			open.append(Vector2i(c, r))
	var left: int = (level._dig_cells as Dictionary).size()
	info("po dole, schodach i tunelu: kafli wolnych w strefie %d, kafli skały w `_dig_cells` %d z %d" % [open.size(), left, dig0])
	var ok := not open.is_empty() and left == dig0 - open.size()
	for cell in open:
		ok = ok and not level._is_solid(cell.x, cell.y) and level.nav._free(cell.x, cell.y) and level.sound_grid._open(cell)
	check("wykopane kafle wolne dla nawigacji i siatki dźwięku, reszta strefy nadal bryłą", ok and level._is_solid(10, 17))

# ---------------------------------------------------------------- 5. materiały i narzędzia

## Ile ciosów w dół (bronią `w`) do wyczyszczenia wyrwy pod stopami w `x` na wierzchu strefy `z`; [ciosy, najtwardszy materiał w wyrwie].
func _hits_down(z: Node2D, x: float, w: int) -> Array:
	_place_player(Vector2(x, TOP - 2.0))
	await _frames(0.3)
	var o: Vector2 = player.global_position + Vector2(0, -9)
	var r: Rect2 = z.cut_rect(o, Vector2.DOWN)
	var tool: int = DigMats.Tool.PICK if Weapons.def(w).breaks_walls else DigMats.Tool.BLADE
	var mat: int = z._rock_in(r, DigMats.Tool.PICK)
	var hits := 0
	while hits < 16 and z._rock_in(r, tool) >= 0:
		_place_player(Vector2(x, TOP - 0.5))
		player.weapons._server_melee(o, Vector2.DOWN, w, player.player_id)
		hits += 1
		await _frames(0.05)
	return [hits, DigMats.key_of(mat) if mat >= 0 else "—"]

func _materials() -> void:
	# skała: w DigZone2 szukamy miejsca z samą skałą i miejsca z żyłą (wtrącenia z ziarna strefy)
	var rock_x := INF
	var vein_x := INF
	var vein_best := 0                                   # od G1a żyła to plamy o udziale `mix`: miejsce z największą liczbą narożników żyły w wyrwie
	var rr: Rect2 = rock.rect_px()
	var x := rr.position.x + 12.0
	while x < rr.end.x - 12.0:
		var cr: Rect2 = rock.cut_rect(Vector2(x, TOP - 9.0), Vector2.DOWN)
		var m: int = rock._rock_in(cr, DigMats.Tool.PICK)
		if m == DigMats.code("rock") and rock_x == INF:
			rock_x = x
		elif m == DigMats.code("vein") and (rock_x == INF or absf(x - rock_x) > 24.0) and _vein_in(rock, cr) > vein_best:
			vein_best = _vein_in(rock, cr)
			vein_x = x
		x += 4.0
	info("DigZone2: sama skała pod x %.0f, żyła pod x %.0f" % [rock_x, vein_x])
	check("strefa skały ma i skałę, i żyłę z ziarna", rock_x != INF and vein_x != INF)
	# G1a (DIG_FUN_PLAN.md B1): udział żyły = `mix` z danych mapy (percentyl szumu), nie przypadek progu
	check("G1a: żyła to %.3f narożników skały DigZone2 (mix %.2f, %d narożników), ziemia bez wtrąceń (%d)" % [rock.inc_share, rock.mix, rock.inc_corners, zone.inc_corners],
		absf(float(rock.inc_share) - float(rock.mix)) < 0.01 and int(rock.inc_corners) > 200 and int(zone.inc_corners) == 0)
	# maczeta na skale: nic, a wybór narzędzia daje kilof
	var wc: Node = player.weapons
	var melee0: int = wc.melee_id
	wc.melee_id = blade
	if rock_x != INF:
		_place_player(Vector2(rock_x, TOP - 2.0))
		await _frames(0.3)
		player.aim_dir = Vector2.DOWN
		var auto_rock: int = wc.melee_for_target()
		var d0: int = rock.digs
		wc._server_melee(player.global_position + Vector2(0, -9), Vector2.DOWN, blade, player.player_id)
		await _frames(0.05)
		check("maczeta nie bierze skały, a cios w skałę bierze kilof (%s)" % Weapons.def(auto_rock).key, rock.digs == d0 and auto_rock == Weapons.TOOL)
		# wyrwa mieszana: jedna komórka ziemi w skale (granica warstw, brzeg wykopu) nie przełącza na maczetę (do 1.7.678 przełączała)
		var cr: Rect2 = rock.cut_rect(player.global_position + Vector2(0, -9), Vector2.DOWN)
		var ci := roundi((cr.get_center().x - rock.global_position.x) / DigZone.CELL) + 1
		var cj := roundi((cr.get_center().y - rock.global_position.y) / DigZone.CELL) + 1
		var ck: int = cj * rock._w + ci
		var m0: int = rock._m[ck]
		rock._m[ck] = DigMats.code("dirt")
		var auto_mixed: int = wc.melee_for_target()
		rock._m[ck] = m0
		check("wyrwa mieszana (ziemia przy skale) bierze kilof (%s)" % Weapons.def(auto_mixed).key, auto_mixed == Weapons.TOOL)
		player.soil = 0.0
		player.winded = 0.0
		var hr: Array = await _hits_down(rock, rock_x, pick)
		info("skała: %d ciosów kilofem na wyrwę (%s)" % [hr[0], hr[1]])
		var sc: Color = player.soil_col
		var rd: Color = DigMats.MATS["rock"]["dust"]
		info("po %d ciosach w skałę: urobek na stroju %.2f (kolor %s), zadyszka %.2f" % [hr[0], player.soil, str(sc), player.winded])
		check("kopanie brudzi strój pyłem materiału i daje zadyszkę (P2e)", player.soil > 0.2 and player.winded > 0.2
			and absf(sc.r - rd.r) < 0.08 and absf(sc.b - rd.b) < 0.08)
		if Vfx.view3d != null and is_instance_valid(Vfx.view3d):    # w oknie: ta sama postać czysta i po kopaniu w ziemi (zrzuty do porównania)
			_place_player(Vector2(26.0 * 16.0, TOP - 2.0))
			player.aim_dir = Vector2.RIGHT
			player.soil = 0.0
			await _shot("d5_15_clean", Callable(), 0.6)
			player.soil = 1.0
			player.soil_col = DigMats.MATS["dirt"]["dust"]
			await _shot("d5_15_soil", Callable(), 0.6)
			player.soil = 0.0
		check("skała: 4 ciosy kilofem na wyrwę w dół (2 kęsy × 2)", int(hr[0]) == 4 and String(hr[1]) == "rock")
	if vein_x != INF:
		var hv: Array = await _hits_down(rock, vein_x, pick)
		info("żyła: %d ciosów kilofem na wyrwę (%s)" % [hv[0], hv[1]])
		check("żyła: 5–6 ciosów kilofem na wyrwę w dół (kęs z żyłą 3, ze skałą 2)", int(hv[0]) >= 5 and int(hv[0]) <= 6 and String(hv[1]) == "vein")
	# ziemia: maczetą 2 ciosy, ciszej niż kilof; wybór narzędzia zostaje przy maczecie
	# na nietkniętym wierzchu: stopnie wyjścia z dołu (punkt 2, od P1a po kilka kęsów) przechodzą przez te miejsca — strefa na chwilę
	# wraca do danych mapy, potem do stanu po punktach 2–4
	var dug: PackedByteArray = zone.state()
	zone.reset_to(PackedByteArray())
	await _frames(0.1)
	var bx := 9.5 * 16.0
	_place_player(Vector2(bx, TOP - 2.0))
	await _frames(0.3)
	player.aim_dir = Vector2.DOWN
	var auto_dirt: int = wc.melee_for_target()
	_noise.clear()
	var hb: Array = await _hits_down(zone, bx, blade)
	var n_blade: float = float(_noise[-1][0]) if not _noise.is_empty() else 0.0   # ostatni cios: pierwszy hałas bywa upadkiem wyspy z wcześniejszych wykopów
	_noise.clear()
	var hp: Array = await _hits_down(zone, 8.0 * 16.0 + 2.0, pick)
	var n_pick: float = float(_noise[-1][0]) if not _noise.is_empty() else 0.0
	info("ziemia: maczetą %d ciosów (hałas %.2f), kilofem %d (hałas %.2f), wybór narzędzia w ziemi: %s" % [hb[0], n_blade, hp[0], n_pick, Weapons.def(auto_dirt).key])
	check("ziemia: maczetą 4 ciosy, kilofem 2 (2 kęsy)", int(hb[0]) == 4 and int(hp[0]) == 2)
	check("cios maczetą w ziemię jest o połowę cichszy od kilofa (> 0)", n_blade > 0.0 and absf(n_blade - n_pick * 0.5) < 0.05)
	check("w ziemi wybór narzędzia zostawia maczetę", auto_dirt == blade)
	zone.reset_to(dug)
	await _frames(0.1)
	wc.melee_id = melee0

# ---------------------------------------------------------------- 13. wykop pod skałą: strop, kapanie, pogłos (P2c)

func _acoustics() -> void:
	var res := {}
	for z in [rock, zone]:
		var s0: PackedByteArray = z.state()
		var f0: Array[Dictionary] = z.finds.duplicate(true)       # tunel nie odsłania znajdziek (gracz w oknie podniósłby łup puli)
		var fo: int = z.finds_out
		z.finds.clear()
		z.reset_to(PackedByteArray())
		await _frames(0.1)
		var rc: Rect2 = z.rect_px()
		var c := Vector2(rc.get_center().x, TOP + 54.0)          # tunel 28 px pod 40 px stropu, stopy na 68 px pod wierzchem
		z.apply_dig(c, Vector2(44.0, 14.0), 0.0, DigMats.Tool.BLAST)   # wybuch bierze skałę jednym przebiegiem (kilof: 72 z 255)
		await _frames(0.3)
		var feet := c + Vector2(0.0, 13.0)
		var rng := RandomNumberGenerator.new()
		rng.seed = 87
		var sp: Array = z.drip_spot(rng, feet, 120.0)
		var mat_top := String(z.material_at_px((sp[0] as Vector2) - Vector2(0.0, 3.0))) if not sp.is_empty() else "—"
		Audio._listener_pos = feet - Vector2(0.0, 8.0)
		Audio._probe_environment()
		res[z] = {"roof": z.roof_over(feet), "open": z.roof_over(Vector2(c.x, TOP - 1.0)), "cover": level.dig_cover_at(feet) == z,
			"sp": sp, "mat": mat_top, "rev": [Audio._rev_wet_t, Audio._rev_room_t, Audio._rev_damp_t], "fx": Audio._rev_fx != null}
		info("%s: strop %s, na wierzchu %s, kapanie %s (%s), pogłos wet %.2f room %.2f damp %.2f" % [z.name, res[z]["roof"], res[z]["open"],
			str(sp), mat_top, res[z]["rev"][0], res[z]["rev"][1], res[z]["rev"][2]])
		var v3: Node = Vfx.view3d
		if z == rock and v3 != null and is_instance_valid(v3):    # w oknie: krople ze stropu tunelu spadają i pluskają (view3d_dig.gd `_tick_dig_drips`)
			var fl: bool = player.flashlight
			var ma: bool = player.mouse_aim
			player.flashlight = true
			player.mouse_aim = false
			_place_player(feet - Vector2(30.0, 1.0))
			var n0: int = v3.dig3d.drip_splashes
			var seen := false
			for _i in 500:                                      # do 10 s
				player.aim_dir = Vector2.RIGHT
				await _frames(0.02)
				var grow: Node3D = null                         # zrzut, gdy kropla przelatuje przez snop
				for d in v3.dig3d._drips:
					if is_instance_valid(d["mi"]) and (d["mi"] as Node3D).visible:
						seen = true
						grow = d["mi"] if float(d["y"]) > 0.7 and float(d["y"]) < 1.5 else grow   # w locie przez snop na wysokości głowy
				if grow != null and int(v3.dig3d.drip_splashes) > n0:
					var cam := v3.get("_cam_a") as Camera3D
					if cam != null:
						info("kropla na ekranie: %s" % str(cam.unproject_position(grow.global_position)))
					break
			await _shot("d5_14_drip", func(_t: float, _dt: float) -> void: player.aim_dir = Vector2.RIGHT, 0.0)
			check("w oknie kapie ze stropu tunelu w skale: %d miejsc, kropli na dnie %d" % [(v3.dig3d._drips as Array).size(), int(v3.dig3d.drip_splashes) - n0],
				seen and int(v3.dig3d.drip_splashes) > n0)
			player.flashlight = fl
			player.mouse_aim = ma
		z.reset_to(s0)
		await _frames(0.1)
		z.finds = f0
		z.finds_out = fo
	var r: Dictionary = res[rock]
	var e: Dictionary = res[zone]
	check("tunel pod skałą: strop nad głową i tło podziemi, na wierzchu nie", r["roof"] and e["roof"] and r["cover"] and e["cover"] and not r["open"] and not e["open"])
	var sp: Array = r["sp"]
	check("kapanie ze stropu tunelu w skale: strop ok. 40 px pod wierzchem, dno na stopach (%s)" % str(sp),
		sp.size() == 2 and absf((sp[0] as Vector2).y - (TOP + 40.0)) <= 4.0 and absf((sp[1] as Vector2).y - (TOP + 68.0)) <= 4.0 and String(r["mat"]) in ["rock", "vein"])
	check("w ziemi nie kapie", (e["sp"] as Array).is_empty())
	if r["fx"]:
		check("pogłos w tunelu: skała jaśniejsza i dłuższa od ziemi (damp %.2f < %.2f, room %.2f > %.2f)" % [r["rev"][2], e["rev"][2], r["rev"][1], e["rev"][1]],
			float(r["rev"][2]) < 0.5 and float(e["rev"][2]) > 0.75 and float(r["rev"][1]) > float(e["rev"][1]))
	else:
		info("pogłos: brak efektu Reverb na szynie SFX — pomijam")

# ---------------------------------------------------------------- 6. wybuch

func _blast() -> void:
	var c := Vector2(35.0 * 16.0, 13.0 * 16.0)
	_place_player(Vector2(31.5 * 16.0, TOP - 2.0))         # przy strefie skały (zrzut: wtrącenia żyły, wykopy, wyrwa po wybuchu)
	await _frames(0.4)
	var f0: float = rock.solid_fraction()
	var d0: int = rock.digs
	var z1: int = zone.digs
	Combat.explode(get_tree(), c, 48.0, 50.0, player.player_id, pick)
	await _frames(0.1)
	var f1: float = rock.solid_fraction()
	info("wybuch r 48 px w skale: skała strefy %.1f%% → %.1f%%, środek %s" % [f0 * 100.0, f1 * 100.0, "pusty" if not rock.solid_at_px(c) else "skała"])
	check("wybuch wycina koło w skale (środek pusty, skały mniej, druga strefa nietknięta)", rock.digs == d0 + 1 and not rock.solid_at_px(c) and f1 < f0 - 0.01 and zone.digs == z1)
	await _shot("d5_6_blast")

# ---------------------------------------------------------------- 7. stan: migawka i wipe

func _state(dig0: int) -> void:
	var cp_dig: int = (level._dig_cells as Dictionary).size()
	level.save_breakables_checkpoint()
	var cp: Dictionary = level.breakables_checkpoint()
	var cp1: PackedByteArray = zone.state()
	check("migawka zawiera obie ruszone strefy", (cp.get("dig", {}) as Dictionary).has("DigZone1") and (cp.get("dig", {}) as Dictionary).has("DigZone2"))
	# kopanie po migawce, potem powrót do niej (punkt kontrolny bossa)
	_place_player(Vector2(10.5 * 16.0, TOP - 2.0))
	await _frames(0.3)
	await _dig_down(30.0)
	var moved: bool = zone.state() != cp1
	level.reset_breakables(cp)
	await _frames(0.1)
	check("punkt kontrolny: strefa wraca do migawki (gęstość i kafle)", moved and zone.state() == cp1 and (level._dig_cells as Dictionary).size() == cp_dig)
	# wipe: dane mapy; gracz w wykopie wychodzi na wierzch
	var fp := Vector2(6.5 * 16.0, TOP + 40.0)
	var was_air: bool = not zone.solid_at_px(fp + Vector2(0, -10))
	_place_player(fp)
	level.reset_breakables()
	await _frames(0.3)
	var full: bool = zone.state().is_empty() and rock.state().is_empty() and is_equal_approx(zone.solid_fraction(), 1.0)
	info("wipe: skała strefy %.0f%%, kafli skały %d z %d, gracz (%.0f, %.1f)" % [zone.solid_fraction() * 100.0, (level._dig_cells as Dictionary).size(), dig0, player.global_position.x, player.global_position.y])
	check("wipe: strefy jak w danych mapy, kafle znów bryłą dla nawigacji", full and (level._dig_cells as Dictionary).size() == dig0 and not level.nav._free(6, 12))
	check("wipe: gracz z zasypanego wykopu stoi na wierzchu (nie w skale)", was_air and not zone.solid_at_px(player.global_position + Vector2(0, -10)) and player.global_position.y <= TOP + 0.5)
	# stan dla dołączającego: kompresja i powrót bez strat
	_place_player(Vector2(6.5 * 16.0, TOP - 2.0))
	await _frames(0.3)
	await _swing(Vector2.DOWN)
	var st: PackedByteArray = zone.state()
	var raw: PackedByteArray = st.decompress(zone._w * zone._h * 2 + DigZone.STATE_EXTRA, FileAccess.COMPRESSION_ZSTD)
	info("stan strefy dla dołączającego: %d B (surowo %d B)" % [st.size(), raw.size()])
	check("stan strefy: kompresja bez strat i mały (< 1 kB po jednym ciosie)",
		raw.slice(0, zone._w * zone._h * 2) == zone._d + zone._m and raw[zone._w * zone._h * 2] == 0 and st.size() < 1024)
	level.reset_breakables()
	await _frames(0.1)

# ---------------------------------------------------------------- 9. znajdźki (część 2)

## Przedmioty leżące na mapie (pickup.gd, węzły „Item%d” poziomu).
func _items() -> Array:
	var out: Array = []
	for n in level.get_children():
		if String(n.name).begins_with("Item") and not n.is_queued_for_deletion():
			out.append(n)
	return out

## Miejsca i rodzaje znajdziek strefy jako tekst (determinizm).
func _find_sig(z: Node2D) -> String:
	var s := ""
	for f in z.finds:
		s += "%d,%d,%s;" % [int(f["i"]), int(f["j"]), String(f["kind"])]
	return s

func _finds() -> void:
	SessionLog.enabled = true                      # dziennik w headless: osobny katalog testu, kasowany na końcu sekcji
	SessionLog.dir = LOG_DIR
	SessionLog.mission_start({"map": level.map_id, "test": "dig"})
	var fz: Array = zone.finds
	var fr: Array = rock.finds
	var desc := ""
	for f in fz:
		desc += "%s (%.0f, %.0f)  " % [f["kind"], (f["pos"] as Vector2).x, (f["pos"] as Vector2).y]
	info("znajdźki DigZone1: %d — %s; DigZone2: %d" % [fz.size(), desc, fr.size()])
	var all_buried := (fz + fr).all(func(f: Dictionary) -> bool: return int(f["state"]) == DigZone.Find.BURIED)
	check("znajdźki z danych mapy: ziemia 80 kafli → 5, skała 48 → 3 + geoda w żyle, po wipe wszystkie zakopane", fz.size() == 5 and fr.size() == 4 and all_buried)
	# rozmieszczenie: w głębi skały — nie w wierzchnim rzędzie, bez powietrza w sąsiednich kaflach, odstęp ≥ 3 kafli
	var placed := true
	for z: Node2D in [zone, rock]:
		var tl: Array[Vector2i] = []
		for f in z.finds:
			var t := Vector2i(floori(((f["pos"] as Vector2).x - 0.01) / 16.0), floori(((f["pos"] as Vector2).y - 0.01) / 16.0))
			placed = placed and t.y > z.r0 and z.solid_in_data(t.x, t.y)
			for oy in range(-1, 2):
				for ox in range(-1, 2):
					var q := t + Vector2i(ox, oy)
					placed = placed and (z.solid_in_data(q.x, q.y) or (not z.rect_tiles().has_point(q) and level._is_solid(q.x, q.y)))
			for o in tl:
				placed = placed and maxi(absi(o.x - t.x), absi(o.y - t.y)) >= 3
			tl.append(t)
	check("znajdźki w głębi skały: nie w wierzchu strefy, bez powietrza obok, odstęp ≥ 3 kafli", placed)
	# determinizm: to samo ziarno → te same miejsca i rodzaje, inne ziarno → inne
	var sig0 := _find_sig(zone)
	var solid := func(c: int, r: int) -> bool: return level._is_solid(c, r)
	zone._plan_finds(solid)
	var same := _find_sig(zone) == sig0
	zone.seed_v += 1
	zone._plan_finds(solid)
	var other := _find_sig(zone) != sig0
	zone.seed_v -= 1
	zone._plan_finds(solid)
	check("znajdźki z ziarna strefy: to samo ziarno — te same miejsca, inne — inne", same and other and _find_sig(zone) == sig0)
	# skaner „Sowa”: zakopane w zasięgu, poza zasięgiem nic
	# znajdźka do prób: szyb obok niej (od strony środka strefy) nie przechodzi przez żadną inną
	var cx: float = zone.rect_px().get_center().x
	var f: Dictionary = {}
	for c: Dictionary in zone.finds:
		if String(c["kind"]) in [DigZone.FIND_MAIN, DigZone.FIND_GEODE]:
			continue                                 # główna i geoda dają część albo próbkę bez przedmiotu — K1 sprawdza je osobno (_loot_k1)
		var cp: Vector2 = c["pos"]
		var csx: float = cp.x + (16.0 if cp.x < cx else -16.0)
		var clear := true
		for o: Dictionary in zone.finds:
			var op: Vector2 = o["pos"]
			if o != c and absf(op.x - csx) < 22.0 and op.y < cp.y + 14.0:
				clear = false
		if clear:
			f = c
			break
	check("jest znajdźka, przy której da się wykopać szyb bez ruszania innych", not f.is_empty())
	if f.is_empty():
		return
	var fp: Vector2 = f["pos"]
	var sr: float = float(Throwables.KINDS["scanner"]["range"])
	check("skaner widzi zakopaną znajdźkę w zasięgu, poza zasięgiem nie", zone.buried_finds(fp + Vector2(0, -sr + 8.0), sr).has(f)
		and not zone.buried_finds(fp + Vector2(0, -sr - 8.0), sr).has(f))
	# cios w wierzch strefy daleko od znajdziek nie dzwoni
	var space := zone.get_world_2d().direct_space_state
	var dx := 1.0 if fp.x < cx else -1.0
	var far_x: float = zone.rect_px().end.x - 12.0 if dx > 0.0 else zone.rect_px().position.x + 12.0
	var plain: Dictionary = zone.melee_dig(space, Vector2(far_x, TOP - 9.0), Vector2.DOWN, 24.0, DigMats.Tool.PICK)
	# szyb z wierzchu tuż obok znajdźki (ściana 10 px od niej): odkopana do połowy — skaner nadal ją widzi, nic nie wypada
	var items0 := _items().size()
	var sx := fp.x + dx * 16.0
	var bottom := fp.y + 6.0
	zone._send(Vector2(sx, (TOP - 4.0 + bottom) * 0.5), Vector2(6.0, (bottom - TOP + 4.0) * 0.5), 0.0, DigMats.Tool.PICK)
	await _frames(0.05)
	var face: Vector2 = zone.find_face(f)
	info("szyb obok znajdźki %s: stan %d, ściana przy (%.0f, %.0f)" % [f["kind"], int(f["state"]), face.x, face.y])
	check("szyb obok: znajdźka odkopana do połowy, skaner ją widzi, nic nie wypadło", int(f["state"]) == DigZone.Find.NEAR
		and face != Vector2.INF and zone.buried_finds(fp, 4.0).has(f) and _items().size() == items0 and zone.finds_out == 0)
	# błysk w latarce: latarka z szybu na ścianę przy znajdźce — błyska; odwrócona — nie (ta sama droga co view3d_dig.gd `_sync_dig_glints`);
	# gracz w szybie 40 px nad ścianą (snop sięga 8 m = 128 px), bez klatki fizyki — nie zdąży spaść
	var pp0: Vector2 = player.global_position
	_place_player(Vector2(sx, face.y - 31.0))
	var fl0: bool = player.flashlight
	player.flashlight = true
	var from: Vector2 = player.global_position + Vector2(0, -9)
	player.aim_dir = (face - from).normalized()
	var lit := Lights.flashlight_on(face, get_tree(), space) == player
	player.aim_dir = -player.aim_dir
	var dark := Lights.flashlight_on(face, get_tree(), space) == null
	player.flashlight = fl0
	# zrzut w oknie: gracz na dnie szybu świeci w ścianę przy znajdźce (błysk), skaner pokazuje pozostałe zakopane
	if DisplayServer.get_name() != "headless":
		_place_player(Vector2(sx, bottom))
		player.flashlight = true
		if player._scan_view == null:
			player._scan_view = (load("res://scripts/scanner_view.gd") as GDScript).new()
			player._scan_view.player = player
			player.add_child(player._scan_view)
		player.scan_left = 4.0
		var ma0: bool = player.mouse_aim
		player.mouse_aim = false                 # kursor myszy w oknie nadpisałby kierunek snopu
		var aim := func(_t: float, _dt: float) -> void: player.aim_dir = (face - player.global_position - Vector2(0, -9)).normalized()
		await _frames(0.4, aim)
		await _shot("d5_9_glint", aim)
		player.flashlight = fl0
		player.mouse_aim = ma0
	_place_player(pp0)
	check("błysk: latarka skierowana w ścianę przy znajdźce ją oświetla, odwrócona nie", lit and dark)
	# cios z dna szybu w bok, w znajdźkę: dzwoni w metal, aż znajdźka wypada jako przedmiot (podskakuje — pozycja w poziomie)
	var origin := Vector2(sx, bottom - 9.0)
	var clinks := 0
	var swings := 0
	var fx0: int = zone.fx_hits
	var fx_metal := 0
	while swings < 6 and zone.finds_out == 0:
		var dug: Dictionary = zone.melee_dig(space, origin, Vector2(-dx, 0.0), 24.0, DigMats.Tool.PICK)
		swings += 1
		if bool(dug.get("metal", false)):
			clinks += 1
			fx_metal += 1 if bool(zone.fx_last.get("metal", false)) else 0
		await _frames(0.05)
	check("efekt ciosu (dźwięk, okruchy, pył) na każdy cios, z metalem przy znajdźce (%d/%d, metal %d/%d)" % [zone.fx_hits - fx0, swings, fx_metal, clinks],
		zone.fx_hits - fx0 == swings and fx_metal == clinks)
	var items: Array = _items()
	var item: Node2D = items.back() if items.size() > items0 else null
	var ik := String(item.kind) if item != null else "—"
	info("cios w bok: %d ciosów, %d w metal, cios w wierzch daleko: metal %s; wypadło %s (znajdźka %s) przy (%.0f, %.0f)" % [swings, clinks,
		str(plain.get("metal", "—")), ik, f["kind"], item.global_position.x if item else 0.0, item.global_position.y if item else 0.0])
	check("cios przy zakopanej znajdźce dzwoni w metal, w wierzch daleko od znajdziek nie", clinks >= 1 and not plain.is_empty() and not bool(plain["metal"]))
	var kind_ok := ik == String(f["kind"]) or (ik == "scrap" and ["ammo", "part"].has(String(f["kind"])))
	check("odkopana znajdźka wypada jako przedmiot jej rodzaju (amunicja i część — albo złom, gdy nie ma czego)", item != null and zone.finds_out == 1
		and int(f["state"]) == DigZone.Find.OUT and kind_ok and absf(item.global_position.x - fp.x) < 8.0 and not zone.buried_finds(fp, 4.0).has(f))
	await _frames(1.0)
	if item != null and is_instance_valid(item):
		var ip: Vector2 = item.global_position
		check("przedmiot ze znajdźki spada na dno wykopu (nie w skale, nie w powietrzu)", not zone.solid_at_px(ip + Vector2(0, -2)) and zone.solid_at_px(ip + Vector2(0, 3)))
	# wybuch w skale: odkopuje znajdźkę i odrzuca przedmiot od środka
	var g: Dictionary = rock.finds[1]                  # [0] to główna znajdźka (część albo próbka bez przedmiotu), ostatnia — geoda
	var gp: Vector2 = g["pos"]
	var bc := gp + Vector2(12.0, -6.0)
	var items1 := _items().size()
	Combat.explode(get_tree(), bc, 48.0, 50.0, player.player_id, pick)
	var items2: Array = _items()
	var bi: Node2D = items2.back() if items2.size() > items1 else null
	var push := (bi.global_position - gp).dot((gp - bc).normalized()) if bi != null else 0.0
	info("wybuch obok znajdźki %s w skale: wypadło %s, odrzut od środka %.1f px" % [g["kind"], String(bi.kind) if bi else "nic", push])
	check("wybuch odkopuje znajdźkę i odrzuca przedmiot od środka", int(g["state"]) == DigZone.Find.OUT and bi != null and push > 5.0)
	# Nocny Dyżur: tylko amunicja (albo nic); poza nim złom nigdy nie jest pusty
	var ns0: bool = NightShift.active
	NightShift.active = true
	var night: Array = [zone._resolve_find("scrap"), zone._resolve_find("battery"), zone._resolve_find("part"),
		zone._resolve_find(DigZone.FIND_MAIN), zone._resolve_find(DigZone.FIND_GEODE)]
	NightShift.active = ns0
	check("Nocny Dyżur: znajdźka daje tylko amunicję albo nic", night.all(func(r: Array) -> bool: return r.is_empty() or String(r[0]) == "ammo"))
	var pack: Array = zone._resolve_find("scrap")
	check("znajdźki poza Nocnym Dyżurem: pakunek złomu %d–%d (jest %d), bateria, zaopatrzenie" % [DigZone.FIND_SCRAP.x, DigZone.FIND_SCRAP.y, int(pack[2])],
		pack[0] == "scrap" and zone._resolve_find("battery")[0] == "battery" and zone._resolve_find("supply")[0] == "supply"
		and int(pack[2]) >= DigZone.FIND_SCRAP.x and int(pack[2]) <= DigZone.FIND_SCRAP.y and DigZone.FIND_SCRAP.x >= 12)
	# dziennik sesji
	var rows: Array = []
	if SessionLog.path != "" and FileAccess.file_exists(SessionLog.path):
		for line in FileAccess.get_file_as_string(SessionLog.path).split("\n", false):
			var v: Variant = JSON.parse_string(line)
			if v is Dictionary and (v as Dictionary).get("ev") == "mission_start":
				rows.clear()                       # w oknie dziennik jest włączony od startu — liczą się wiersze od startu tej sekcji
			elif v is Dictionary and (v as Dictionary).get("ev") == "dig_find":
				rows.append(v)
	check("dziennik: `dig_find` ze strefą, rodzajem, przedmiotem i narzędziem (%d)" % rows.size(), rows.size() == 2
		and rows.all(func(r: Dictionary) -> bool: return r.has("zone") and r.has("kind") and r.has("item") and r.has("pos"))
		and rows[0]["by"] == "pick" and rows[1]["by"] == "blast")
	SessionLog.reset_for_test()
	SessionLog.enabled = false
	var d := DirAccess.open(LOG_DIR)
	if d != null:
		for fn in d.get_files():
			d.remove(fn)
	DirAccess.remove_absolute(ProjectSettings.globalize_path(LOG_DIR))
	# wipe: znajdźki znów zakopane, licznik od zera; przedmioty sprząta poziom
	level.reset_breakables()
	level.clear_pickups()
	await _frames(0.1)
	check("wipe: znajdźki znów zakopane w tych samych miejscach, licznik od zera", _find_sig(zone) == sig0 and zone.finds_out == 0
		and (zone.finds + rock.finds).all(func(q: Dictionary) -> bool: return int(q["state"]) == DigZone.Find.BURIED))

# ---------------------------------------------------------------- 10. osypywanie żwiru i spadające wyspy

## Narożników skały strefy (bez pierścienia) — masa materiału.
func _solid_count(z: Node2D) -> int:
	var n := 0
	for k in (z._d as PackedByteArray).size():
		if z._fixed[k] == 0 and z._d[k] >= DigZone.ISO:
			n += 1
	return n

## Czy luźny materiał strefy leży stabilnie: żaden narożnik nie ma wolnego miejsca pod sobą ani skosu do zsunięcia.
func _stable(z: Node2D) -> bool:
	var w: int = z._w
	for k in (z._d as PackedByteArray).size():
		if z._fixed[k] == 1 or z._d[k] < DigZone.ISO or not DigMats.loose(z._m[k]):
			continue
		if z._free(k + w) or (z._free(k - 1) and z._free(k + w - 1)) or (z._free(k + 1) and z._free(k + w + 1)):
			return false
	return true

## Pierwszy y skały pod `x` od wierzchu strefy w dół (px świata), INF — nic.
func _surface_y(z: Node2D, x: float) -> float:
	var y: float = z.rect_px().position.y - 4.0
	while y < z.rect_px().end.y:
		if z.solid_at_px(Vector2(x, y)):
			return y
		y += 1.0
	return INF

## Czeka, aż strefa się uspokoi (najdłużej `secs`); zwraca czas w s.
func _settle_wait(z: Node2D, secs: float, each := Callable()) -> float:
	var t := 0.0
	while t < secs and not z.is_settled():
		await _frames(0.05, each)
		t += 0.05
	return t

func _gravel() -> void:
	var gz: Node2D = level.get_node_or_null("DigZone3")
	check("mapa t_dig ma strefę żwiru (DigZone3, %s)" % (gz.mat_key if gz else "—"), gz != null and gz.mat_key == "gravel")
	if gz == null:
		return
	# 1. dół w żwirze osypuje się do kąta usypiska; masa zachowana; skała i ziemia się nie osypują
	var cx := 688.0
	var n0 := _solid_count(gz)
	gz._send(Vector2(cx, TOP + 16.0), Vector2(10.0, 16.0), 0.0, DigMats.Tool.PICK)
	var n1 := _solid_count(gz)
	var depth0 := _surface_y(gz, cx)
	var s0: int = gz.sim_steps
	var secs: float = await _settle_wait(gz, 4.0)
	var n2 := _solid_count(gz)
	var depth1 := _surface_y(gz, cx)
	info("dół 20 × 32 px w żwirze: zabrano %d narożników, osypało się w %.2f s (%d kroków, ostatni %.2f ms); dno pod środkiem y %.0f → %.0f, obok (±20 px) %.0f / %.0f" % [
		n0 - n1, secs, gz.sim_steps - s0, gz.sim_usec / 1000.0, depth0, depth1, _surface_y(gz, cx - 20.0), _surface_y(gz, cx + 20.0)])
	check("dół w żwirze osypuje się i staje (w < 3 s), stok stabilny", gz.is_settled() and secs < 3.0 and _stable(gz))
	check("osypywanie nie gubi ani nie dodaje materiału (%d → %d narożników)" % [n1, n2], n2 == n1 and n1 < n0)
	check("dno dołu podsypane, brzegi obniżone (stożek zamiast pionowych ścian)", depth1 < depth0 - 3.0 and _surface_y(gz, cx - 20.0) > TOP + 1.0 and _surface_y(gz, cx + 20.0) > TOP + 1.0)
	_place_player(Vector2(cx + 40.0, TOP - 2.0))               # kamera przy usypisku
	await _shot("d5_10_gravel")
	level.reset_breakables()
	await _frames(0.1)
	var pz: int = zone.sim_steps
	_place_player(Vector2(6.5 * 16.0, TOP - 2.0))
	await _frames(0.3)
	await _swing(Vector2.DOWN)
	await _frames(0.5)
	check("ziemia się nie osypuje (krok symulacji bez ruchu)", zone.sim_steps == pz and zone.is_settled())
	level.reset_breakables()
	await _frames(0.1)
	# 2. gracz w wąskim dole w żwirze: osypisko sypie się pod stopy i podnosi go na wierzch usypiska (bez ogłuszenia — nie został zasypany)
	gz._send(Vector2(cx, TOP + 22.0), Vector2(8.0, 22.0), 0.0, DigMats.Tool.PICK)
	_place_player(Vector2(cx, TOP + 44.0))
	player.stun_t = 0.0
	var max_stun := [0.0]
	var buried := [false]
	await _settle_wait(gz, 4.0, func(_t: float, _dt: float) -> void:
		max_stun[0] = maxf(max_stun[0], float(player.stun_t))
		buried[0] = buried[0] or gz.solid_at_px(player.global_position + Vector2(0, -10)))
	await _frames(0.3)
	var pp: Vector2 = player.global_position
	info("gracz w dole 16 × 44 px: po osypaniu stopy y %.1f (dno %.0f), ogłuszenie do %.2f s, głowa w skale w trakcie: %s" % [pp.y, TOP + 44.0, max_stun[0], buried[0]])
	check("osypisko podnosi gracza z dna dołu na wierzch usypiska (nie w skale, żywy, bez ogłuszenia)", pp.y < TOP + 36.0 and not gz.solid_at_px(pp + Vector2(0, -10))
		and not gz.solid_at_px(pp + Vector2(0, -2)) and max_stun[0] == 0.0 and not player.dead)
	# gracz zasypany głęboko (np. przez spadającą wyspę): wychodzi na wierzch strefy z krótkim ogłuszeniem
	_place_player(Vector2(730.0, TOP + 30.0))
	player.stun_t = 0.0
	gz._unstick_players(DigZone.CRUSH_STUN)
	var bp: Vector2 = player.global_position
	check("zasypany 30 px w żwirze wychodzi na wierzch (y %.1f) z ogłuszeniem %.2f s" % [bp.y, float(player.stun_t)], bp.y <= TOP + 0.5
		and is_equal_approx(float(player.stun_t), DigZone.CRUSH_STUN) and not gz.solid_at_px(bp + Vector2(0, -10)))
	player.stun_t = 0.0
	_place_player(Vector2(20.0 * 16.0, TOP - 2.0))
	level.reset_breakables()
	await _frames(0.1)
	# 3. wyspa w skale: blok odcięty z czterech stron spada w całości i staje na dnie szczeliny
	var r0: int = rock.islands_fallen
	var rn0 := _solid_count(rock)
	var cuts := [[Vector2(544.0, 196.0), Vector2(14.0, 4.0)], [Vector2(544.0, 228.0), Vector2(14.0, 6.0)], [Vector2(532.0, 212.0), Vector2(4.0, 18.0)],
		[Vector2(556.0, 212.0), Vector2(4.0, 18.0)]]
	var top_solid := false
	for c in cuts.size():
		if c == 3:
			await _frames(0.3)
			top_solid = rock.solid_at_px(Vector2(544.0, 203.0)) and rock.islands_fallen == r0 and rock.is_settled()
			_noise.clear()
		rock._send(cuts[c][0], cuts[c][1], 0.0, DigMats.Tool.BLAST)
	var rn1 := _solid_count(rock)
	await _settle_wait(rock, 3.0)
	var loud := _noise.filter(func(e: Array) -> bool: return float(e[0]) > 0.3)           # mnożnik trudności zmienia głośność (EASY w oknie)
	info("wyspa w skale: przed ostatnim cięciem stoi (%s), spadło wysp %d, wierzch bloku y 203 %s, dno szczeliny y 231 %s, hałas upadku %s" % [
		top_solid, rock.islands_fallen - r0, "skała" if rock.solid_at_px(Vector2(544.0, 203.0)) else "pusto",
		"skała" if rock.solid_at_px(Vector2(544.0, 231.0)) else "pusto", str(loud.map(func(e: Array) -> String: return "%.1f" % e[0]))])
	check("blok połączony z resztą stoi; odcięty z czterech stron spada w całości", top_solid and rock.islands_fallen == r0 + 1 and rock.is_settled())
	check("wyspa ląduje na dnie szczeliny (wierzch bloku zszedł, dno zajęte), masa zachowana, upadek słychać",
		not rock.solid_at_px(Vector2(544.0, 203.0)) and rock.solid_at_px(Vector2(544.0, 231.0)) and _solid_count(rock) == rn1 and rn1 < rn0 and not loud.is_empty())
	# 4. stan dla dołączającego niesie materiał (wyspa przesunęła żyłę i skałę); migawka wraca do tego samego
	var st: PackedByteArray = rock.state()
	var raw: PackedByteArray = st.decompress(rock._w * rock._h * 2 + DigZone.STATE_EXTRA, FileAccess.COMPRESSION_ZSTD)
	var dm: PackedByteArray = rock._d + rock._m
	check("stan strefy: gęstość i materiał, bez strat (%d B)" % st.size(), raw.slice(0, rock._w * rock._h * 2) == dm and raw.size() == rock._w * rock._h * 2 + DigZone.STATE_EXTRA)
	level.reset_breakables()
	await _frames(0.1)
	var wiped: bool = rock.state().is_empty() and rock.is_settled()
	rock.reset_to(st)
	await _frames(0.1)
	check("wipe czyści strefę, powrót do stanu przywraca gęstość i materiał", wiped and rock._d + rock._m == dm and rock.is_settled())
	level.reset_breakables()
	await _frames(0.1)

# ---------------------------------------------------------------- 11. pule znajdziek (część 3)

## Miejsca znajdziek strefy (bez rodzajów) — czy odnowienie puli przestawiło znajdźki.
func _pos_sig(z: Node2D) -> String:
	var s := ""
	for f in z.finds:
		s += "%d,%d;" % [int(f["i"]), int(f["j"])]
	return s

## Nowe przedmioty na ziemi od `before` (lista z _items()).
func _new_items(before: Array) -> Array:
	return _items().filter(func(n: Node) -> bool: return not before.has(n))

func _pools() -> void:
	var key: String = zone.pool_key
	Scrap.dig_pools.clear()
	Scrap.dig_since.clear()
	Scrap.dig_loot.clear()
	Scrap._push()
	level.reset_breakables()
	await _frames(0.1)
	var plain := true
	for f in zone.finds:
		plain = plain and String(f["kind"]) == String(f["kind0"])
	check("strefa zna klucz puli (%s); pula pusta — odnowienie 0, rodzaje z ziarna" % key, key == "t_dig/DigZone1" and zone.find_round == 0 and plain)
	var k := -1
	for i in zone.finds.size():
		if String(zone.finds[i]["kind0"]) != "ammo":
			k = i
			break
	check("strefa ma cenną znajdźkę do prób (indeks %d)" % k, k >= 0)
	if k < 0:
		return
	var f: Dictionary = zone.finds[k]
	var fp: Vector2 = f["pos"]
	# 1. wykopana cenna znajdźka czeka w łupie puli (jak znaleziona część); wipe ją oddaje
	zone._send(fp, Vector2(8.0, 8.0), 0.0, DigMats.Tool.PICK)
	await _frames(0.05)
	var pend := (Scrap.dig_loot.get(key, []) as Array).has(k) and int(f["state"]) == DigZone.Find.OUT
	Scrap.reset_loot()
	level.reset_breakables()
	await _frames(0.1)
	f = zone.finds[k]
	check("cenna znajdźka (%s) po wykopaniu czeka w łupie puli; wipe oddaje ją do puli — znów zakopana i cenna" % f["kind0"],
		pend and Scrap.dig_loot.is_empty() and int(f["state"]) == DigZone.Find.BURIED and String(f["kind"]) == String(f["kind0"]))
	# 2. udana misja: do puli na stałe; w następnej próbie to miejsce daje drobnicę i nic nie zabiera z puli
	zone._send(fp, Vector2(8.0, 8.0), 0.0, DigMats.Tool.PICK)
	await _frames(0.05)
	Scrap.bank_loot(0)
	await _frames(0.05)
	f = zone.finds[k]
	check("po udanej misji znajdźka trafia do puli (wykopane %s), miejsce daje drobnicę" % str(Scrap.dig_taken(key)),
		Scrap.dig_taken(key) == [k] and String(f["kind"]) == "small" and Scrap.dig_loot.is_empty() and int(Scrap.dig_since.get("t_dig", -1)) == 0)
	level.reset_breakables()
	await _frames(0.1)
	var before := _items()
	zone._send(fp, Vector2(8.0, 8.0), 0.0, DigMats.Tool.PICK)
	await _frames(0.1)
	var got := _new_items(before)
	var it: Node = got[0] if got.size() == 1 else null
	var small_ok: bool = it != null and ((String(it.kind) == "scrap" and int(it.rounds) == 1) or (String(it.kind) == "ammo" and int(it.rounds) >= 1))
	info("drobnica z wykopanego miejsca: %s" % ("%s × %d" % [it.kind, it.rounds] if it != null else "%d przedmiotów" % got.size()))
	check("następna misja: z wykopanego miejsca wypada drobnica (amunicja albo 1 złom), pula bez zmian", small_ok and Scrap.dig_loot.is_empty()
		and Scrap.dig_taken(key) == [k])
	# 3. odnowienie: 3 udane misje na innych mapach (ta sama mapa się nie liczy) → nowe ziarno, nowe miejsca, nic nie wykopane
	level.reset_breakables()
	await _frames(0.1)
	var pos0 := _pos_sig(zone)
	Scrap.dig_commit("t_dig")
	var same_map := int(Scrap.dig_since.get("t_dig", -1))
	Scrap.dig_commit("z1_m1")
	Scrap.dig_commit("z1_m2")
	var r_before := Scrap.dig_round(key)
	var renewed: Array = Scrap.dig_commit("z1_m3")
	Scrap._push()
	await _frames(0.05)
	var fresh := true
	for g in zone.finds:
		fresh = fresh and String(g["kind"]) == String(g["kind0"]) and int(g["state"]) == DigZone.Find.BURIED
	info("odnowienie: licznik po misji na tej samej mapie %d, przed trzecią odnowienie %d, odnowione %s, znajdziek %d" % [same_map, r_before, str(renewed), zone.finds.size()])
	check("pula odnawia się po 3 udanych misjach na innych mapach: nowe ziarno i miejsca, nic nie wykopane, wszystko zakopane",
		same_map == 0 and r_before == 0 and renewed == ["t_dig"] and zone.find_round == 1 and Scrap.dig_taken(key).is_empty()
		and _pos_sig(zone) != pos0 and fresh and not zone.finds.is_empty() and not Scrap.dig_since.has("t_dig"))
	# 4. Nocny Dyżur: kopanie nie rusza puli
	var ns0: bool = NightShift.active
	NightShift.active = true
	var nf: Dictionary = {}
	for g in zone.finds:
		if String(g["kind0"]) != "ammo":
			nf = g
			break
	if not nf.is_empty():
		zone._send(nf["pos"], Vector2(8.0, 8.0), 0.0, DigMats.Tool.PICK)
		await _frames(0.05)
	NightShift.active = ns0
	check("Nocny Dyżur: wykopana znajdźka nie trafia do łupu puli", not nf.is_empty() and int(nf["state"]) == DigZone.Find.OUT and Scrap.dig_loot.is_empty())
	level.reset_breakables()
	await _frames(0.1)
	# 5. zapis: pule i licznik w progress.cfg u hosta wracają przy wczytaniu (z nimi miejsca i drobnica)
	Scrap.dig_pools[key] = {"round": 2, "taken": [0, 1]}
	Scrap.dig_since["t_dig"] = 1
	var saved: Dictionary = Scrap.dig_pools.duplicate(true)
	var path := "user://dig_pool_test.cfg"
	var persist0: bool = Scrap.persist
	Scrap.persist = true
	Scrap.save_progress(path)
	Scrap.dig_pools.clear()
	Scrap.dig_since.clear()
	Scrap.load_progress(path)
	Scrap.persist = persist0
	SaveFile.erase(path)                              # z kopią `.bak` (save_file.gd)
	await _frames(0.05)
	var kinds_ok := true
	for i in zone.finds.size():
		var want := "small" if (i == 0 or i == 1) and String(zone.finds[i]["kind0"]) != "ammo" else String(zone.finds[i]["kind0"])
		kinds_ok = kinds_ok and String(zone.finds[i]["kind"]) == want
	check("pule i licznik odnowienia zapisują się w progress.cfg i wracają (odnowienie 2, wykopane 0 i 1 — drobnica)", Scrap.dig_pools == saved
		and int(Scrap.dig_since.get("t_dig", -1)) == 1 and zone.find_round == 2 and kinds_ok)
	Scrap.dig_pools.clear()
	Scrap.dig_since.clear()
	Scrap.dig_loot.clear()
	Scrap._push()
	level.reset_breakables()
	await _frames(0.1)


# ---------------------------------------------------------------- 11b. wartość nagrody i pomiar (DIG_LOOT_PLAN.md K0 + K1)

## Narożniki żyły, które są jeszcze skałą (gęstość ≥ ISO) — ruda do wykopania.
## Narożniki żyły w skale we wnętrzu prostokąta `r` (jak `_rock_in`).
func _vein_in(z: Node2D, r: Rect2) -> int:
	var vein := DigMats.code("vein")
	var a: Vector2 = (r.position - z.global_position) / DigZone.CELL + Vector2(1, 1)
	var b: Vector2 = (r.end - z.global_position) / DigZone.CELL + Vector2(1, 1)
	var n := 0
	for j in range(roundi(a.y) + 1, roundi(b.y)):
		for i in range(roundi(a.x) + 1, roundi(b.x)):
			var k: int = j * z._w + i
			if z._fixed[k] == 0 and z._m[k] == vein and z._d[k] >= DigZone.ISO:
				n += 1
	return n

func _vein_solid(z: Node2D) -> int:
	var vein := DigMats.code("vein")
	var n := 0
	for k in (z._d as PackedByteArray).size():
		if z._fixed[k] == 0 and z._m[k] == vein and z._d[k] >= DigZone.ISO:
			n += 1
	return n

func _loot_k1() -> void:
	Scrap.dig_pools.clear()
	Scrap.dig_since.clear()
	Scrap.reset_loot()
	level.reset_breakables()
	level.clear_pickups()
	await _frames(0.1)
	SessionLog.enabled = true
	SessionLog.dir = LOG_DIR
	SessionLog.mission_start({"map": level.map_id, "test": "dig_k1"})
	# główna znajdźka: pierwsze miejsce z ziarna w każdej strefie; geoda tylko w strefie z żyłą, na narożniku żyły z danych mapy
	var mains := true
	for z: Node2D in [zone, rock]:
		var n_main := 0
		for f in z.finds:
			n_main += 1 if String(f["kind0"]) == DigZone.FIND_MAIN else 0
		mains = mains and n_main == 1 and String(z.finds[0]["kind0"]) == DigZone.FIND_MAIN
	var geo := -1
	for i in rock.finds.size():
		if String(rock.finds[i]["kind0"]) == DigZone.FIND_GEODE:
			geo = i
	var dirt_geo: bool = zone.finds.any(func(f: Dictionary) -> bool: return String(f["kind0"]) == DigZone.FIND_GEODE)
	var on_vein: bool = geo >= 0 and rock._m0[int(rock.finds[geo]["j"]) * rock._w + int(rock.finds[geo]["i"])] == DigMats.code("vein")
	check("K1: jedna główna znajdźka na strefę (pierwsza z ziarna); geoda tylko w strefie z żyłą (DigZone2: %d), na narożniku żyły" % geo,
		mains and geo >= 0 and on_vein and not dirt_geo)
	var rm: Array = zone._resolve_find(DigZone.FIND_MAIN)
	var rg: Array = zone._resolve_find(DigZone.FIND_GEODE)
	info("główna znajdźka daje %s, geoda %s" % [str(rm), str(rg)])
	check("K1: główna znajdźka daje część broni albo zapas (gdy części nie ma), geoda — geodę do pracowni (K4)",
		(rm[0] == "part" or rm[0] == "sample" or rm[0] == "scrap") and rg == ["geode", 0, 1])
	# G1c: wszystkie części już są — bez broni specjalnej duży pakunek złomu zamiast próbki, z bronią specjalną próbka do pracowni
	var found0: Dictionary = Scrap.found.duplicate()
	for id in Scrap.find_candidates():
		Scrap.found[id] = true
	var lab: bool = Scrap.has_lab_weapon()
	var rf: Array = zone._resolve_find(DigZone.FIND_MAIN)
	Scrap.found = found0
	check("G1c: komplet części — główna znajdźka daje %s (broń specjalna: %s; pakunek %d–%d złomu albo próbka)" % [str(rf), lab, DigZone.FIND_MAIN_SCRAP.x, DigZone.FIND_MAIN_SCRAP.y],
		(not lab and rf[0] == "scrap" and int(rf[2]) >= DigZone.FIND_MAIN_SCRAP.x and int(rf[2]) <= DigZone.FIND_MAIN_SCRAP.y) or (lab and rf == ["sample", 0, 1]))
	# geoda odkopana: geoda w łupie misji (otwierana w pracowni, K4), bez przedmiotu na ziemi; w łupie puli jak każda cenna znajdźka
	var smp0: int = Scrap.geodes_loot
	var items0 := _items().size()
	var gp: Vector2 = rock.finds[geo]["pos"]
	rock.blast_dig(gp, 40.0)                          # koło 20 px wokół geody (jak wybuch granatu tuż przy niej)
	await _frames(0.05)
	check("K1: odkopana geoda → +1 geoda do łupu misji, nic na ziemi, czeka w łupie puli (geody %d → %d)" % [smp0, Scrap.geodes_loot],
		Scrap.geodes_loot == smp0 + 1 and _items().size() == items0 and (Scrap.dig_loot.get(rock.pool_key, []) as Array).has(geo))
	# ruda: narożniki żyły zamienione w powietrze → co ORE_CORNERS 1 złom do łupu misji, toast z sumą
	var vein0 := _vein_solid(rock)
	var acc0: int = rock._ore_acc
	var ore0: int = rock.ore_total
	var loot0: int = Scrap.loot
	var rr: Rect2 = rock.rect_px()
	rock._send(rr.get_center(), rr.size * 0.5 - Vector2(4.0, 4.0), 0.0, DigMats.Tool.BLAST)    # cała strefa naraz (wybuch bierze każdy materiał)
	await _frames(0.05)
	var mined := vein0 - _vein_solid(rock)
	var want := (acc0 + mined) / DigZone.ORE_CORNERS
	info("ruda: wykopano %d narożników żyły (w strefie było %d) → %d złomu (ORE_CORNERS %d)" % [mined, vein0, rock.ore_total - ore0, DigZone.ORE_CORNERS])
	check("K1: żyła płaci — złom z rudy = wykopane narożniki żyły / ORE_CORNERS, w łupie misji, toast z sumą (%d)" % (rock.ore_total - ore0),
		mined > 0 and rock.ore_total - ore0 == want and want > 0 and Scrap.loot - loot0 == want and Msg._live.has("dig.ore.%s" % rock.name))
	# Nocny Dyżur: bez rudy
	level.reset_breakables()
	await _frames(0.1)
	var ns0: bool = NightShift.active
	NightShift.active = true
	var night0: int = rock.ore_total
	rock._send(rr.get_center(), rr.size * 0.5 - Vector2(4.0, 4.0), 0.0, DigMats.Tool.BLAST)
	await _frames(0.05)
	NightShift.active = ns0
	check("K1: Nocny Dyżur — żyła bez rudy", rock.ore_total == night0)
	# K0: gracz w strefie → `dig_enter` i sekundy; ciosy, metal, znajdźki i ruda w `mission_end.dig`
	level.reset_breakables()
	await _frames(0.1)
	var pp0: Vector2 = player.global_position
	_place_player(Vector2(zone.rect_px().get_center().x, TOP - 2.0))
	await _frames(0.5)
	var space := zone.get_world_2d().direct_space_state
	var bites := 0
	for _i in 3:
		if not zone.melee_dig(space, Vector2(zone.rect_px().get_center().x, TOP - 9.0), Vector2.DOWN, 24.0, DigMats.Tool.PICK).is_empty():
			bites += 1
		await _frames(0.05)
	_place_player(pp0)
	SessionLog.mission_end({"result": "test"})
	var enter := 0
	var end: Dictionary = {}
	if SessionLog.path != "" and FileAccess.file_exists(SessionLog.path):
		for line in FileAccess.get_file_as_string(SessionLog.path).split("\n", false):
			var v: Variant = JSON.parse_string(line)
			if not v is Dictionary:
				continue
			if (v as Dictionary).get("ev") == "mission_start":
				enter = 0
			elif (v as Dictionary).get("ev") == "dig_enter" and String((v as Dictionary).get("zone", "")) == String(zone.name):   # start gracza stoi przy DigZone4
				enter += 1
			elif (v as Dictionary).get("ev") == "mission_end":
				end = v
	var dig: Dictionary = end.get("dig", {})
	var z1: Dictionary = dig.get(String(zone.name), {})
	var z2: Dictionary = dig.get(String(rock.name), {})
	info("mission_end.dig: %s; dig_enter: %d" % [JSON.stringify(dig), enter])
	check("K0: dziennik — `dig_enter` raz na gracza i strefę, w `mission_end.dig` sekundy w strefie, ciosy, pierwszy cios, osoby",
		enter == 1 and float(z1.get("s", 0.0)) >= 0.3 and bites >= 1 and int(z1.get("hits", 0)) == bites and z1.has("first_hit") and int(z1.get("people", 0)) == 1 and z1.has("enter"))
	check("K0: dziennik — strefa z żyłą: znajdźki, ruda i wybuchy", int(z2.get("finds", 0)) >= 1 and int(z2.get("ore", 0)) >= 1 and int(z2.get("blasts", 0)) >= 1
		and z2.has("first_find"))
	SessionLog.reset_for_test()
	SessionLog.enabled = false
	var d := DirAccess.open(LOG_DIR)
	if d != null:
		for fn in d.get_files():
			d.remove(fn)
	DirAccess.remove_absolute(ProjectSettings.globalize_path(LOG_DIR))
	Scrap.reset_loot()
	Scrap.dig_pools.clear()
	Scrap.dig_since.clear()
	Scrap._push()
	level.reset_breakables()
	level.clear_pickups()
	await _frames(0.1)

# ---------------------------------------------------------------- K2. sygnały „tu coś jest” (DIG_LOOT_PLAN.md K2)

func _signals_k2() -> void:
	level.reset_breakables()
	level.clear_pickups()
	await _frames(0.1)
	var space := zone.get_world_2d().direct_space_state
	# dzwonienie z odległości: siatka punktów w strefie — 1 tuż przy znajdźce, potem coraz ciszej do RING_FAR, dalej cisza
	var buried: Array[Vector2] = []
	for ff in zone.finds:
		if int(ff["state"]) != DigZone.Find.OUT:
			buried.append(ff["pos"])
	var samples: Array = []
	var zr: Rect2 = zone.rect_px()
	var y := zr.position.y
	while y <= zr.end.y:
		var x := zr.position.x
		while x <= zr.end.x:
			var p := Vector2(x, y)
			var dmin := INF
			for b in buried:
				dmin = minf(dmin, p.distance_to(b))
			samples.append([dmin, float(zone.ring_at(Rect2(p, Vector2.ZERO)))])
			x += 4.0
		y += 4.0
	samples.sort_custom(func(a: Array, b: Array) -> bool: return float(a[0]) < float(b[0]))
	var ring_ok := not buried.is_empty()
	var mids := 0
	var prev := 2.0
	for sm in samples:
		var dd: float = sm[0]
		var rg: float = sm[1]
		if dd <= DigZone.FIND_CLINK:
			ring_ok = ring_ok and is_equal_approx(rg, 1.0)
		elif dd > DigZone.RING_FAR:
			ring_ok = ring_ok and rg == 0.0
		else:
			ring_ok = ring_ok and rg >= DigZone.RING_MIN - 0.001 and rg < 1.0
			mids += 1
		ring_ok = ring_ok and rg <= prev + 0.001                  # dalej — nigdy głośniej
		prev = rg
	check("K2: dzwonienie — 1 przy znajdźce, ciszej z odległością, RING_MIN na brzegu, cisza dalej niż %d px (%d punktów w zasięgu)" % [int(DigZone.RING_FAR), mids],
		ring_ok and mids > 0)
	# szczelina: po ciosie w wierzch na czole wykopu, blisko ciosu
	zone.cracks_on = true
	var col: float = zr.get_center().x
	var o := Vector2(col, TOP - 9.0)
	var n0 := _noise.size()
	var d1: Dictionary = zone.melee_dig(space, o, Vector2.DOWN, 24.0, DigMats.Tool.PICK)
	await _frames(0.05)
	var cp0: Vector2 = zone.crack_px()
	var amount1: float = float(_noise[-1][0]) if _noise.size() > n0 else -1.0
	check("K2: dzwonienie w efekcie ciosu u każdego peera (ring %.2f, metal tylko przy znajdźce)" % float(d1.get("ring", -1.0)),
		not d1.is_empty() and is_equal_approx(float(zone.fx_last.get("ring", -1.0)), float(d1["ring"])) and bool(d1["metal"]) == (float(d1["ring"]) >= 1.0))
	check("K2: po ciosie na czole wykopu jest szczelina, najwyżej CRACK_NEAR od ciosu (%s)" % str(cp0),
		not d1.is_empty() and not bool(d1["crack"]) and cp0 != Vector2.INF and cp0.distance_to(d1["at"]) <= DigZone.CRACK_NEAR + 0.1 and zone.crack_out() != Vector2.ZERO)
	# cios w szczelinę: szczelina w kęsie przy celowniku (ta sama droga co melee_dig), podwójny kęs, cichszy o połowę, następna obok
	var pv: Array = zone.bite_preview(space, o, Vector2.DOWN, 24.0, DigMats.Tool.PICK)
	var target := Vector2i(-1, -1)
	if not pv.is_empty():
		var aim: Vector2 = pv[1]
		var rb: Rect2 = pv[2]
		var bd := INF
		for j in zone._h:
			for i in zone._w:
				var cpx: Vector2 = zone.global_position + zone._corner_px(i, j)
				if zone._crack_ok(i, j) and rb.grow(DigZone.CELL).has_point(cpx) and cpx.distance_to(aim) < bd:
					bd = cpx.distance_to(aim)
					target = Vector2i(i, j)
		if target.x >= 0:
			zone._set_crack(target)
	var hit0: int = zone.cracks_hit
	n0 = _noise.size()
	var d2: Dictionary = zone.melee_dig(space, o, Vector2.DOWN, 24.0, DigMats.Tool.PICK)
	await _frames(0.05)
	var amount2: float = float(_noise[-1][0]) if _noise.size() > n0 else -1.0
	var bite_n: Rect2 = pv[2] if not pv.is_empty() else Rect2()
	var bite_c: Rect2 = d2.get("bite", Rect2())
	# hałas względem zwykłego ciosu (mnożniki gracza i poziomu trudności te same): materiał × CRACK_NOISE
	var want_noise := amount1 / float(DigMats.MATS[String(d1.get("mat", "dirt"))]["noise"]) * float(DigMats.MATS[String(d2.get("mat", "dirt"))]["noise"]) * DigZone.CRACK_NOISE
	info("szczelina: kęs zwykły %s, w szczelinę %s; hałas %.2f (zwykły cios %.2f, oczekiwany %.2f)" % [str(bite_n.size), str(bite_c.size), amount2, amount1, want_noise])
	check("K2: cios w szczelinę — podwójny kęs, hałas o połowę, efekt i licznik",
		target.x >= 0 and bool(d2.get("crack", false)) and bite_c.get_area() >= bite_n.get_area() * 1.9 and is_equal_approx(amount2, want_noise)
		and bool(zone.fx_last.get("crack", false)) and zone.cracks_hit == hit0 + 1)
	var cp1: Vector2 = zone.crack_px()
	check("K2: po ciosie w szczelinę następna pojawia się obok", cp1 != Vector2.INF and cp1 != zone.global_position + zone._corner_px(target.x, target.y)
		and cp1.distance_to(d2.get("at", Vector2.INF)) <= DigZone.CRACK_NEAR + 0.1)
	# dołączający dostaje szczelinę ze stanem strefy; wipe ją zabiera
	var keep: Vector2i = zone.crack
	zone._state_rpc(zone.map_key, zone.state())
	zone._crack_rpc(zone.map_key, keep)
	check("K2: szczelina w stanie dla dołączającego (stan strefy + szczelina)", zone.crack == keep and zone.crack_px() != Vector2.INF)
	level.reset_breakables()
	await _frames(0.1)
	check("K2: wipe zasypuje szczelinę", zone.crack == Vector2i(-1, -1) and zone.crack_px() == Vector2.INF)
	await _crack_chain_g3(space)
	zone.cracks_on = false
	# ślad na ścianie i głębokość na skanerze: wykop 2 kafle od zakopanej znajdźki — znajdźka zostaje w ziemi, ale w ścianie widać jej róg
	var f: Dictionary = {}
	var hole := Vector2.INF
	for ff in zone.finds:
		if int(ff["state"]) != DigZone.Find.BURIED or not f.is_empty():
			continue
		for v: Vector2 in [Vector2.LEFT, Vector2.RIGHT, Vector2.UP, Vector2.DOWN]:
			var c: Vector2 = (ff["pos"] as Vector2) + v * 24.0
			var clear := zr.grow(-8.0).has_point(c)
			for b in buried:
				clear = clear and (b == ff["pos"] or b.distance_to(c) > 40.0)
			if clear:
				f = ff
				hole = c
				break
	var trace0: Vector2 = Vector2.INF if f.is_empty() else zone.find_trace(f)
	if not f.is_empty():
		zone._send(hole, Vector2.ZERO, 5.0, DigMats.Tool.BLAST)
		await _frames(0.05)
	var trc: Vector2 = Vector2.INF if f.is_empty() else zone.find_trace(f)
	var depth: float = -1.0 if f.is_empty() else float(zone.find_depth_m(f))
	var fpos: Vector2 = f.get("pos", Vector2.ZERO)
	info("ślad: znajdźka %s przy %s, wykop %s, ślad %s (%.0f px), głębokość %.1f m" % [String(f.get("kind", "—")), str(fpos), str(hole), str(trc),
		fpos.distance_to(trc) if trc != Vector2.INF else -1.0, depth])
	check("K2: ślad na ścianie — zakopana znajdźka do 2 kafli od wykopu ma ślad, dalej nie; nadal w ziemi",
		not f.is_empty() and trace0 == Vector2.INF and trc != Vector2.INF and fpos.distance_to(trc) <= DigZone.TRACE_CORNERS * DigZone.CELL + 0.1
		and int(f["state"]) == DigZone.Find.BURIED)
	check("K2: skaner — głębokość cennej znajdźki w metrach do wykopu (0,5 m kroku)", depth > 0.0
		and absf(depth - fpos.distance_to(trc) * DigZone.M_PER_PX) <= 0.26)
	var sv: Node = player._scan_view
	if sv == null:
		sv = (load("res://scripts/scanner_view.gd") as GDScript).new()
		sv.player = player
		player.add_child(sv)
		player._scan_view = sv
	var scan0: float = player.scan_left
	var pp0: Vector2 = player.global_position
	_place_player(Vector2(fpos.x, TOP - 2.0))
	player.scan_left = 4.0
	var seen: Dictionary = {}
	for e in sv.finds():
		if (e["pos"] as Vector2) == fpos:
			seen = e
	check("K2: skaner pokazuje znajdźkę z klasą i głębokością (%s)" % str(seen), not seen.is_empty() and seen.has("small") and is_equal_approx(float(seen.get("depth", -9.0)), depth))
	if DisplayServer.get_name() != "headless":                   # zrzuty: skaner z rombem i głębokością; z dna szybu obok znajdźki latarka w ścianę
		player.flashlight = true                                 # ze śladem i szczeliną
		var ma0: bool = player.mouse_aim
		player.mouse_aim = false
		var aim_tr := func(_t: float, _dt: float) -> void: player.aim_dir = (trc - player.global_position - Vector2(0, -9)).normalized()
		await _shot("k2_scanner", aim_tr)
		var side := 1.0 if zr.get_center().x >= fpos.x else -1.0     # szyb po stronie, gdzie strefa ma więcej miejsca
		var sx := clampf(fpos.x + 28.0 * side, zr.position.x + 12.0, zr.end.x - 12.0)
		var bottom := fpos.y + 10.0
		zone._send(Vector2(sx, (TOP - 4.0 + bottom) * 0.5), Vector2(12.0, (bottom - TOP + 4.0) * 0.5), 0.0, DigMats.Tool.BLAST)
		await _frames(0.05)
		zone.cracks_on = true
		var wall := Vector2(sx - 12.0 * side, bottom - 26.0)           # szczelina na ścianie szybu od strony znajdźki, nad śladem
		var wc := Vector2i(-1, -1)
		var wd := INF
		for j in zone._h:
			for i in zone._w:
				var cpx: Vector2 = zone.global_position + zone._corner_px(i, j)
				if zone._crack_ok(i, j) and cpx.distance_to(wall) < wd:
					wd = cpx.distance_to(wall)
					wc = Vector2i(i, j)
		zone._set_crack(wc)
		player.scan_left = 0.0                                    # bez rombów skanera na ścianie
		_place_player(Vector2(sx, bottom))
		var face: Vector2 = zone.find_trace(f)
		var aim_f := func(_t: float, _dt: float) -> void: player.aim_dir = (face - player.global_position - Vector2(0, -9)).normalized()
		info("zrzut k2_face: szyb x %.0f, ślad %s, szczelina %s" % [sx, str(face), str(zone.crack_px())])
		await _shot("k2_face", aim_f, 1.0)
		zone.cracks_on = false
		player.mouse_aim = ma0
	player.scan_left = scan0
	_place_player(pp0)
	level.reset_breakables()
	await _frames(0.1)

# ---------------------------------------------------------------- 11b. K3: kopanie budzi wrogów

## DIG_LOOT_PLAN.md K3 „coś drapie”: licznik ciosów (prawdziwy cios liczy), zapowiedzi na progach, spadek w ciszy i ponowna zapowiedź,
## bot pilnuje strony czoła, wyjście z kieszeni za czołem (wrogowie w powietrzu, na łowach), raz na strefę, dziennik, rodzaje wg mapy, wipe.
func _wake_k3() -> void:
	level.reset_breakables()
	level.clear_pickups()
	await _frames(0.1)
	SessionLog.enabled = true
	SessionLog.dir = LOG_DIR
	SessionLog.mission_start({"map": level.map_id, "test": "dig_k3"})
	var space := zone.get_world_2d().direct_space_state
	var zr: Rect2 = zone.rect_px()
	var pp0: Vector2 = player.global_position
	zone.wakes_on = true
	var wt: Vector3i = zone.wake_t
	check("K3: progi strefy %d / %d / %d, na 1.3 Ślepiec, gdzie indziej Łupacz" % [wt.x, wt.y, wt.z],
		DigZone.wake_stage_for(wt.x - 1, wt) == 0 and DigZone.wake_stage_for(wt.x, wt) == 1
		and DigZone.wake_stage_for(wt.y, wt) == 2 and DigZone.wake_stage_for(wt.z, wt) == 3
		and DigZone.wake_kinds("z1_m3") == ["slepiec"] and DigZone.wake_kinds("z1_m1") == ["lupacz"])
	# G2: progi i kieszeń z ziarna strefy i numeru odnowienia — w przedziale, różne w różnych odnowieniach, wszystkie rodzaje kieszeni
	var r0: int = zone.find_round
	var seen_t := {}
	var seen_p := {}
	var t_ok := true
	for r in 40:
		zone.find_round = r
		zone._plan_wake()
		var t: Vector3i = zone.wake_t
		seen_t[t.x] = true
		seen_p[zone.pocket] = int(seen_p.get(zone.pocket, 0)) + 1
		t_ok = t_ok and t.x >= DigZone.WAKE_SCRATCH_RANGE.x and t.x <= DigZone.WAKE_SCRATCH_RANGE.y and t.y == t.x + DigZone.WAKE_NEAR_GAP \
			and t.z == t.y + DigZone.WAKE_EMERGE_GAP
	zone.find_round = r0
	zone._plan_wake()
	check("G2: progi z ziarna w przedziale %s (%d różnych w 40 odnowieniach), kieszenie %s" % [str(DigZone.WAKE_SCRATCH_RANGE), seen_t.size(), str(seen_p)],
		t_ok and seen_t.size() >= 4 and seen_p.has("mole") and seen_p.has("trzoski") and seen_p.has("empty"))
	# od 1.7.880: kieszeń zmienia się z podejściem (sól `wake_salt`) bez odnowienia puli; wipe losuje nową sól, progi zostają
	var salt0: int = zone.wake_salt
	var t0: Vector3i = zone.wake_t
	var seen_s := {}
	for s in 40:
		zone.wake_salt = s
		zone._roll_pocket()
		seen_s[zone.pocket] = int(seen_s.get(zone.pocket, 0)) + 1
	zone.wake_salt = salt0
	zone._roll_pocket()
	var salts := {}
	for _i in 4:
		zone.reset_to(PackedByteArray())
		salts[zone.wake_salt] = true
	await _frames(0.1)
	check("G2: kieszeń z podejścia przy tym samym odnowieniu — 40 podejść %s, wipe losuje sól (%d różnych w 4), progi bez zmian" % [str(seen_s), salts.size()],
		seen_s.has("mole") and seen_s.has("trzoski") and seen_s.has("empty") and int(seen_s["mole"]) >= 12 and salts.size() >= 3 and zone.wake_t == t0)
	# od 1.7.881: komora — pierwsza pula (odnowienie 0) to gniazdo ćm, dalsze odnowienia z ziarna (oba rodzaje), opcja mapy wygrywa
	var fixed0: String = zone._chamber_fixed
	var kind0: String = zone.chamber_kind
	zone._chamber_fixed = ""
	var seen_c := {}
	for r in range(1, 41):
		zone.find_round = r
		var ck: String = zone._roll_chamber()
		seen_c[ck] = int(seen_c.get(ck, 0)) + 1
	zone.find_round = 0
	var c_first: String = zone._roll_chamber()
	zone._chamber_fixed = "crate"
	var c_fixed: String = zone._roll_chamber()
	zone._chamber_fixed = fixed0
	zone.find_round = r0
	check("G2: komora — odnowienie 0: %s, odnowienia 1–40: %s, opcja mapy {\"chamber_kind\": \"crate\"}: %s" % [c_first, str(seen_c), c_fixed],
		c_first == "nest" and seen_c.has("nest") and seen_c.has("crate") and c_fixed == "crate" and zone.chamber_kind == kind0)
	zone.pocket = "mole"                                    # główny przebieg: Łupacz; para Trzosków i pusta wnęka niżej
	wt = zone.wake_t
	# prawdziwy cios liczy się do budzenia; wyłączone (testy liczby ciosów) — nie
	var d0: Dictionary = zone.melee_dig(space, Vector2(zr.position.x + 24.0, TOP - 9.0), Vector2.DOWN, 24.0, DigMats.Tool.PICK)
	var h1: float = zone.wake_hits
	zone.wakes_on = false
	zone.melee_dig(space, Vector2(zr.position.x + 24.0, TOP + 3.0), Vector2.DOWN, 24.0, DigMats.Tool.PICK)
	var h2: float = zone.wake_hits
	zone.wakes_on = true
	check("K3: cios w strefę liczy się do budzenia (%.0f), przy wakes_on = false nie (%.0f)" % [h1, h2], not d0.is_empty() and h1 == 1.0 and h2 == 1.0)
	# komora z czołem po prawej: kieszeń tuż za nim, na wysokości stóp
	var cx: float = zr.get_center().x - 16.0
	zone.apply_dig(Vector2(cx, TOP + 22.0), Vector2(18.0, 14.0), 0.0, DigMats.Tool.BLAST)
	var feet := Vector2(cx, TOP + 36.0)
	var spot: Array = zone.wake_spot(feet, Vector2.RIGHT)
	var sp: Vector2 = spot[0]
	check("K3: kieszeń za czołem po stronie ciosu, w skale, dno na wysokości stóp (%s, za czołem %s, strona %.0f)" % [str(sp.round()), str(spot[1]), float(spot[2])],
		bool(spot[1]) and float(spot[2]) == 1.0 and sp.x > cx + 18.0 and zone.solid_at_px(sp) and absf(sp.y + DigZone.WAKE_POCKET.y - feet.y) < 0.5)
	var spot_l: Array = zone.wake_spot(feet, Vector2.LEFT)
	check("K3: cios w lewo — kieszeń po lewej (%s)" % str((spot_l[0] as Vector2).round()), float(spot_l[2]) == -1.0 and (spot_l[0] as Vector2).x < cx - 18.0)
	# zapowiedzi: drapanie na progu strefy, cisza wcześniej
	var fx0: int = zone.wake_fx
	while zone.wake_hits < float(wt.x - 1):
		zone._wake_hit(feet, Vector2.RIGHT)
	var quiet_ok: bool = zone.wake_stage == 0 and zone.wake_fx == fx0
	zone._wake_hit(feet, Vector2.RIGHT)
	await _frames(0.05)
	check("K3: przed progiem cisza, na %d. ciosie drapanie u każdego peera (etap %d, efektów %d)" % [wt.x, zone.wake_stage, zone.wake_fx - fx0],
		quiet_ok and zone.wake_stage == 1 and zone.wake_fx == fx0 + 1 and zone.wake_fx_last == 1)
	player.global_position = feet
	check("K3: kopiący blisko strefy dostaje napis „coś drapie”", Msg.has("dig.wake.%s" % zone.name))
	var guard1: float = player.brain.dig_guard_side(player)
	# cisza: licznik spada, zapowiedź gaśnie WAKE_DROP ciosów pod progiem, następna seria zapowiada od nowa. G2: przerwa ok. 14 s wystarcza
	var calm_s := 0.0
	while zone.wake_stage > 0 and calm_s < 30.0:
		zone._tick_wake(0.1)
		calm_s += 0.1
	var calm_stage: int = zone.wake_stage
	var calm_hits: float = zone.wake_hits
	var ab: Dictionary = SessionLog.dig_summary().get(String(zone.name), {})
	check("G2: drapanie gaśnie po %.1f s ciszy (do 16 s; do 1.7.827 — 36 s), dziennik `aborted` %s" % [calm_s, str(ab.get("aborted", "-"))],
		calm_stage == 0 and calm_s <= 16.0 and calm_s >= DigZone.WAKE_CALM and int(ab.get("aborted", 0)) == 1)
	var guard0: float = player.brain.dig_guard_side(player)
	fx0 = zone.wake_fx
	while zone.wake_stage == 0:
		zone._wake_hit(feet, Vector2.RIGHT)
	check("K3: w ciszy licznik spada (%.1f), zapowiedź gaśnie, kolejna seria drapie znów (efektów %d)" % [calm_hits, zone.wake_fx - fx0],
		calm_stage == 0 and calm_hits < float(wt.x - DigZone.WAKE_DROP) and zone.wake_stage == 1 and zone.wake_fx == fx0 + 1)
	check("K3: bot pilnuje strony czoła, gdy dowódca kopie przy drapaniu (%.0f), bez drapania nie (%.0f)" % [guard1, guard0], guard1 == 1.0 and guard0 == 0.0)
	while zone.wake_stage < 2:
		zone._wake_hit(feet, Vector2.RIGHT)
	await _frames(0.05)
	check("K3: na %d. ciosie bliżej (etap 2, efekt %d)" % [wt.y, zone.wake_fx_last], zone.wake_stage == 2 and zone.wake_fx_last == 2 and int(zone.wake_hits) == wt.y)
	# wyjście: kopiący poza strefą (wrogowie idą na miejsce ostatniego ciosu, nie na gracza)
	_place_player(Vector2(2.5 * 16.0, TOP - 2.0))
	var solid0: int = _solid_count(zone)
	while zone.wake_stage < 3:
		zone._wake_hit(feet, Vector2.RIGHT)
	await _frames(0.1)
	var names: Array = zone.wake_spawned.duplicate()
	var ok_out := names.size() == 1
	var where := []
	for n in names:
		var e := level.get_node_or_null(String(n)) as Node2D
		ok_out = ok_out and e != null and String(e.kind) == "lupacz" and bool(e.alive) and bool(e.active) and e.is_in_group("roamers")
		if e != null:
			where.append(e.global_position.round())
			ok_out = ok_out and e.view_info().has("burrow_time") and e._facing == -1.0 and not e.winding
			ok_out = ok_out and zr.grow(2.0).has_point(e.global_position) and not zone.solid_at_px(e.global_position + Vector2(0, -7))
	check("K3: na %d. ciosie z kieszeni wychodzi jeden Łupacz przodem do kopiącego (%s)" % [wt.z, str(where)],
		ok_out and _solid_count(zone) < solid0 and not zone.solid_at_px(sp) and zone.wake_fx_last == 3)
	await _shot("k3_emerge", Callable(), 0.4)
	await _frames(0.4)
	var stuck := false
	for n in names:
		var e := level.get_node_or_null(String(n)) as Node2D
		stuck = stuck or (e != null and zone.solid_at_px(e.global_position + Vector2(0, -7)))
	check("K3: po 0,5 s nikt nie utknął w skale", not stuck)
	if names.size() == 1:
		var mole = level.get_node_or_null(String(names[0]))
		await _frames(1.65)
		check("K3: Łupacz opuścił kieszeń w stronę chodnika i może polować", is_instance_valid(mole)
			and not mole.view_info().has("burrow_time") and mole.global_position.x < (where[0] as Vector2).x - 8.0
			and not zone.solid_at_px(mole.global_position + Vector2.UP * 5.0))
	var fx3: int = zone.wake_fx
	for _i in 5:
		zone._wake_hit(feet, Vector2.RIGHT)
	zone.wake_quiet = 999.0
	zone._tick_wake(10.0)
	check("K3: raz na strefę — dalsze ciosy i cisza nic nie zmieniają", zone.wake_stage == 3 and zone.wake_spawned == names and zone.wake_fx == fx3)
	var row: Dictionary = SessionLog.dig_summary().get(String(zone.name), {})
	check("K3: dziennik — `woke` w mission_end.dig (%s)" % str(row.get("woke", "-")), int(row.get("woke", 0)) == 1)
	for n in names:
		var e := level.get_node_or_null(String(n))
		if e != null:
			e.queue_free()
	SessionLog.mission_end({"result": "test"})
	zone.reset_to(PackedByteArray())
	await _frames(0.1)
	check("K3: wipe — strefa znów może obudzić", zone.wake_stage == 0 and zone.wake_hits == 0.0 and zone.wake_spawned.is_empty())
	# od 1.7.880: postać, która nie zna wroga strefy (bestiariusz), przy pierwszym wybudzeniu spotyka jego, nie Trzoski z losowania
	var best0: Dictionary = Profile.bestiary.duplicate()
	Profile.bestiary.erase("lupacz")
	zone.apply_dig(Vector2(cx, TOP + 22.0), Vector2(18.0, 14.0), 0.0, DigMats.Tool.BLAST)
	zone.pocket = "trzoski"
	SessionLog.mission_start({"map": level.map_id, "test": "dig_first"})
	while zone.wake_stage < 3:
		zone._wake_hit(feet, Vector2.RIGHT)
	await _frames(0.1)
	var first: Array = zone.wake_spawned.duplicate()
	var first_ok := first.size() == 1
	for n in first:
		var e := level.get_node_or_null(String(n)) as Node2D
		first_ok = first_ok and e != null and String(e.kind) == "lupacz" and bool(e.active)
	check("G2: nowa postać (bez Łupacza w bestiariuszu) — z kieszeni „trzoski” wychodzi Łupacz (%s, kieszeń %s)" % [str(first), zone.pocket],
		first_ok and zone.pocket == "mole" and zone.wake_fx_last == 3)
	for n in first:
		var e := level.get_node_or_null(String(n))
		if e != null:
			e.queue_free()
	SessionLog.mission_end({"result": "test"})
	Profile.bestiary["lupacz"] = int(best0.get("lupacz", 0))   # zna go: dalej kieszeń z losowania (Trzoski i pusta wnęka poniżej)
	zone.reset_to(PackedByteArray())
	await _frames(0.1)
	# G2: para Trzosków z kieszeni
	zone.apply_dig(Vector2(cx, TOP + 22.0), Vector2(18.0, 14.0), 0.0, DigMats.Tool.BLAST)
	zone.pocket = "trzoski"
	while zone.wake_stage < 3:
		zone._wake_hit(feet, Vector2.RIGHT)
	await _frames(0.1)
	var pair: Array = zone.wake_spawned.duplicate()
	var pair_ok := pair.size() == 2
	for n in pair:
		var e := level.get_node_or_null(String(n)) as Node2D
		pair_ok = pair_ok and e != null and String(e.kind) == "trzosek" and bool(e.active)
	check("G2: kieszeń z parą Trzosków — wychodzą dwa (%s), efekt wyjścia %d" % [str(pair), zone.wake_fx_last], pair_ok and zone.wake_fx_last == 3)
	for n in pair:
		var e := level.get_node_or_null(String(n))
		if e != null:
			e.queue_free()
	zone.reset_to(PackedByteArray())
	await _frames(0.1)
	# G2: pusta wnęka — nikt nie wychodzi, wypada pakunek i bateria, napis o szczurach
	zone.apply_dig(Vector2(cx, TOP + 22.0), Vector2(18.0, 14.0), 0.0, DigMats.Tool.BLAST)
	zone.pocket = "empty"
	var items0 := _items().size()
	_place_player(feet)
	SessionLog.mission_start({"map": level.map_id, "test": "dig_g2"})
	while zone.wake_stage < 3:
		zone._wake_hit(feet, Vector2.RIGHT)
	await _frames(0.2)
	var kinds_out: Array = _items().slice(items0).map(func(it: Node) -> String: return String(it.get("kind")))
	var er: Dictionary = SessionLog.dig_summary().get(String(zone.name), {})
	check("G2: pusta wnęka — nikt nie wychodzi (%d), wypada %s, napis, dziennik empty %s / woke %s" % [zone.wake_spawned.size(), str(kinds_out),
		str(er.get("empty", "-")), str(er.get("woke", "-"))],
		zone.wake_spawned.is_empty() and kinds_out.has("battery") and (kinds_out.has("scrap") or not Scrap.enabled()) and Msg.has("dig.wake.%s" % zone.name)
		and int(er.get("empty", 0)) == 1 and not er.has("woke"))
	SessionLog.mission_end({"result": "test"})
	level.clear_pickups()
	zone.reset_to(PackedByteArray())
	await _frames(0.1)
	zone._plan_wake()
	zone.wakes_on = false
	Profile.bestiary = best0
	player.hp = player.MAX_HP
	_place_player(pp0)
	level.reset_breakables()
	await _frames(0.1)

# ---------------------------------------------------------------- 11c. K5: wejście strefy na rzucie mapy

## DIG_LOOT_PLAN.md K5: znacznik strefy na rzucie mapy pojawia się dopiero, gdy gracz zobaczy znak przy wejściu (blisko, bez ściany na linii
## wzroku), i zostaje, póki w strefie leży zakopana znajdźka.
func _minimap_k5() -> void:
	level.reset_breakables()
	zone.reset_to(PackedByteArray())
	await _frames(0.1)
	var hud := _hud()
	check("K5: HUD z rzutem mapy", hud != null and hud._minimap != null)
	if hud == null or hud._minimap == null:
		return
	var pp0: Vector2 = player.global_position
	var at: Vector2 = zone.sign_point()
	var space := zone.get_world_2d().direct_space_state
	var pq := PhysicsPointQueryParameters2D.new()
	pq.position = at
	pq.collision_mask = 1
	check("K5: punkt znaku strefy przed wejściem, w powietrzu (%s)" % str(at), at != Vector2.INF and space.intersect_point(pq).is_empty())
	(hud._dig_seen as Dictionary).clear()
	var marked := func() -> bool:
		return (hud._minimap.markers as Array).any(func(k: Dictionary) -> bool:
			return String(k["kind"]) == "dig" and (k["pos"] as Vector2).is_equal_approx(at))
	_place_player(Vector2(at.x + 300.0, TOP - 2.0))
	await _frames(0.3)
	var far_seen: bool = hud.dig_seen(zone)
	var far_mark: bool = marked.call()
	_place_player(Vector2(at.x + 30.0, TOP - 2.0))
	await _frames(0.3)
	var near_seen: bool = hud.dig_seen(zone)
	var near_mark: bool = marked.call()
	_place_player(Vector2(at.x + 300.0, TOP - 2.0))
	await _frames(0.3)
	var kept: bool = marked.call()
	info("K5: daleko widziany %s / znacznik %s, blisko %s / %s, po odejściu znacznik %s" % [far_seen, far_mark, near_seen, near_mark, kept])
	check("K5: znacznik dopiero po zobaczeniu znaku z bliska i zostaje po odejściu", not far_seen and not far_mark and near_seen and near_mark and kept)
	check("K5: cennych znajdziek w strefie %d (zakopanych razem %d)" % [zone.valuable_left(), zone.buried_left()], zone.valuable_left() > 0)
	# G3: domknięcie — ostatnia cenna wychodzi jak odkopana (`_spawn_find`): napis u wszystkich raz, dziennik, wiersz raportu; znak gaśnie z akcentem
	SessionLog.enabled = true
	SessionLog.dir = LOG_DIR
	SessionLog.mission_start({"map": level.map_id, "test": "dig_done"})
	var last := -1
	for k in zone.finds.size():
		if DigZone.valuable(zone.finds[k]):
			last = k
	for k in zone.finds.size():
		if k != last and DigZone.valuable(zone.finds[k]):
			zone.finds[k]["state"] = DigZone.Find.OUT
	await _frames(0.1)
	var lit: bool = marked.call()
	var fx0: int = zone.done_fx
	zone.hits = maxi(zone.hits, 1)
	zone.finds[last]["state"] = DigZone.Find.OUT
	zone._spawn_find(last, zone.finds[last]["pos"], DigMats.Tool.PICK)
	await _frames(0.15)
	var fading: Array = (hud._minimap.markers as Array).filter(func(k: Dictionary) -> bool: return String(k["kind"]) == "dig" and bool(k.get("done", false)))
	var row: Dictionary = zone.result_row()
	var txt := String(preload("res://scripts/result_screen.gd").dig_row_text(row))
	check("G3: ostatnia cenna znajdźka — napis „strefa wybrana” (%d → %d), znak KOP gaśnie z akcentem (%d, alfa %.2f), raport „%s”" % [fx0, zone.done_fx,
		fading.size(), (fading[0]["col"] as Color).a if not fading.is_empty() else -1.0, txt],
		lit and zone.done_fx == fx0 + 1 and zone.valuable_left() == 0 and fading.size() == 1 and int(row.get("total", 0)) > 0
		and int(row["out"]) == int(row["total"]) and txt.begins_with(tr("Dig zone — %d/%d") % [int(row["out"]), int(row["total"])]))
	zone._check_done()
	check("G3: napis „strefa wybrana” raz na strefę (%d)" % zone.done_fx, zone.done_fx == fx0 + 1)
	await _frames(hud.DIG_DONE_S + 0.2)
	check("K5: wybrana strefa znika z rzutu mapy po zgaśnięciu znaku", not marked.call())
	SessionLog.mission_end({"result": "test"})
	var ends := _log_events("mission_end")
	var dsum: Dictionary = ((ends[-1] as Dictionary).get("dig", {}) as Dictionary).get(String(zone.name), {}) if not ends.is_empty() else {}
	check("G3: dziennik mission_end.dig — done %s" % str(dsum.get("done", "-")), int(dsum.get("done", 0)) == 1)
	SessionLog.enabled = false
	level.clear_pickups()
	var rs := preload("res://scripts/result_screen.gd")
	check("G3: wiersz raportu — taśma, geoda, ruda (%s | %s)" % [rs.dig_row_text({"out": 4, "total": 6, "tape": 2, "geode": 2, "ore": 9}),
		rs.dig_row_text({"out": 1, "total": 3, "tape": 3, "geode": 1, "ore": 0})],
		rs.dig_row_text({"out": 4, "total": 6, "tape": 2, "geode": 2, "ore": 9}).split(" · ").size() == 4
		and rs.dig_row_text({"out": 1, "total": 3, "tape": 3, "geode": 1, "ore": 0}).split(" · ").size() == 2)
	zone.reset_to(PackedByteArray())
	(hud._dig_seen as Dictionary).clear()
	_place_player(pp0)
	level.reset_breakables()
	await _frames(0.1)

## G3: seria szczelin w chodniku — cztery doły w ziemi, cios w bok w świeżą ścianę każdego: szczelina w kęsie przy celowniku, kęs ×2 → ×2,5 →
## ×3 (strop), cios obok zeruje serię, przerwa dłuższa niż CRACK_GAP też; efekt u każdego peera dostaje stopień serii (dźwięk o pół tonu wyżej).
func _crack_chain_g3(space: PhysicsDirectSpaceState2D) -> void:
	var zr: Rect2 = zone.rect_px()
	var pits: Array[float] = []
	for i in 4:
		pits.append(zr.position.x + 24.0 + 36.0 * float(i))
		zone.apply_dig(Vector2(pits[i], TOP + 16.0), Vector2(6.0, 16.0), 2.0, DigMats.Tool.BLAST)
	await _frames(0.15)
	SessionLog.enabled = true
	SessionLog.dir = LOG_DIR
	SessionLog.mission_start({"map": level.map_id, "test": "crack_chain"})
	var chains: Array = []
	var fx_chains: Array = []
	var sizes_ok := true
	var sizes := []
	for i in 4:
		var o := Vector2(pits[i], TOP + 23.0)
		var pv: Array = _aim_crack(space, o, Vector2.RIGHT)
		var d: Dictionary = zone.melee_dig(space, o, Vector2.RIGHT, 24.0, DigMats.Tool.PICK)
		chains.append(int(d.get("chain", -1)))
		fx_chains.append(int(zone.fx_last.get("chain", -1)))
		if pv.is_empty() or d.is_empty():
			sizes_ok = false
			continue
		var want := minf((pv[2] as Rect2).size.y * DigZone.chain_mult(i + 1), (pv[0] as Rect2).size.y)
		sizes.append("%.0f→%.0f" % [(pv[2] as Rect2).size.y, (d["bite"] as Rect2).size.y])
		sizes_ok = sizes_ok and (d["bite"] as Rect2).size.y >= want - 0.5
		await _frames(0.05)
	check("G3: seria szczelin %s (efekt %s), kęs ×2 → ×2,5 → ×3 w granicach wyrwy (%s)" % [str(chains), str(fx_chains), ", ".join(sizes)],
		chains == [1, 2, 3, 4] and fx_chains == chains and sizes_ok and DigZone.chain_mult(4) == 3.0)
	# cios obok szczeliny zeruje serię
	zone._set_crack(Vector2i(-1, -1))
	var d0: Dictionary = zone.melee_dig(space, Vector2(pits[0], TOP + 23.0), Vector2.LEFT, 24.0, DigMats.Tool.PICK)
	var after_miss: int = zone.crack_streak
	await _frames(0.05)
	_aim_crack(space, Vector2(pits[1], TOP + 23.0), Vector2.LEFT)
	var d1: Dictionary = zone.melee_dig(space, Vector2(pits[1], TOP + 23.0), Vector2.LEFT, 24.0, DigMats.Tool.PICK)
	zone._streak_t -= DigZone.CRACK_GAP + 1.0                 # przerwa w serii
	await _frames(0.05)
	_aim_crack(space, Vector2(pits[2], TOP + 23.0), Vector2.LEFT)
	var d2: Dictionary = zone.melee_dig(space, Vector2(pits[2], TOP + 23.0), Vector2.LEFT, 24.0, DigMats.Tool.PICK)
	check("G3: cios obok szczeliny zeruje serię (%d, efekt %d), po nim seria od 1 (%d), po przerwie %.0f s znów od 1 (%d)" % [after_miss,
		int(d0.get("chain", -1)), int(d1.get("chain", -1)), DigZone.CRACK_GAP + 1.0, int(d2.get("chain", -1))],
		not d0.is_empty() and after_miss == 0 and int(d0.get("chain", -1)) == 0 and int(d1.get("chain", -1)) == 1 and int(d2.get("chain", -1)) == 1)
	SessionLog.mission_end({"result": "test"})
	var ends := _log_events("mission_end")
	var dz: Dictionary = ((ends[-1] as Dictionary).get("dig", {}) as Dictionary).get(String(zone.name), {}) if not ends.is_empty() else {}
	check("G3: dziennik — najdłuższa seria cracks_chain %s, szczelin %s" % [str(dz.get("cracks_chain", "-")), str(dz.get("cracks", "-"))],
		int(dz.get("cracks_chain", 0)) == 4 and int(dz.get("cracks", 0)) == 6)
	SessionLog.enabled = false
	level.reset_breakables()
	await _frames(0.1)

## Stawia szczelinę na czole w kęsie ciosu z `o` w kierunku `dir`, najbliżej celownika (ta sama droga co melee_dig); zwraca bite_preview.
func _aim_crack(space: PhysicsDirectSpaceState2D, o: Vector2, dir: Vector2) -> Array:
	var pv: Array = zone.bite_preview(space, o, dir, 24.0, DigMats.Tool.PICK)
	if pv.is_empty():
		return pv
	var aim: Vector2 = pv[1]
	var rb: Rect2 = pv[2]
	var target := Vector2i(-1, -1)
	var bd := INF
	for j in zone._h:
		for i in zone._w:
			var cpx: Vector2 = zone.global_position + zone._corner_px(i, j)
			if zone._crack_ok(i, j) and rb.grow(DigZone.CELL).has_point(cpx) and cpx.distance_to(aim) < bd:
				bd = cpx.distance_to(aim)
				target = Vector2i(i, j)
	if target.x >= 0:
		zone._set_crack(target)
	return pv

## Wiersze `ev` dziennika sesji od ostatniego `mission_start` (bieżąca sekcja testu).
func _log_events(ev: String) -> Array:
	var rows: Array = []
	if SessionLog.path == "" or not FileAccess.file_exists(SessionLog.path):
		return rows
	for line in FileAccess.get_file_as_string(SessionLog.path).split("\n", false):
		var v: Variant = JSON.parse_string(line)
		if v is Dictionary and (v as Dictionary).get("ev") == "mission_start":
			rows.clear()
		elif v is Dictionary and (v as Dictionary).get("ev") == ev:
			rows.append(v)
	return rows

# ---------------------------------------------------------------- 11d. K5b: komora z gniazdem ćm

## DIG_LOOT_PLAN.md K5b: komora DigZone4 (powietrze `.` w głębi strefy) — ćmy gniazda śpią pod jej stropem, póki jest zamknięta (latarka
## i hałas kopania ich nie budzą), główna znajdźka w dnie odkopana do połowy; cios kilofem z góry otwiera komorę i budzi cały rój raz,
## dziennik `dig_chamber`, wipe zamyka komorę i znów może obudzić.
func _chamber_k5b() -> void:
	var z: Node2D = null
	for q in level.dig_zones():
		if (q.chamber_px() as Rect2).size != Vector2.ZERO:
			z = q
	check("K5b: strefa z komorą na t_dig", z != null)
	if z == null:
		return
	level.reset_breakables()
	z.reset_to(PackedByteArray())
	await _frames(0.1)
	SessionLog.enabled = true
	SessionLog.dir = LOG_DIR
	SessionLog.mission_start({"map": level.map_id, "test": "dig_k5b"})
	var cr: Rect2 = z.chamber_px()
	var pp0: Vector2 = player.global_position
	var moths := get_tree().get_nodes_in_group("moths").filter(func(m: Node) -> bool: return String(m.get_meta("chamber", "")) == String(z.name))
	var f0: Dictionary = (z.finds as Array)[0]
	var hang := moths.all(func(m: Node) -> bool: return cr.has_point((m as Node2D).global_position) and not bool(m.active))
	var nest_ok := moths.all(func(m: Node) -> bool: return int(m.get_meta("nest", 0)) == DigZone.CHAMBER_NEST + int(String(z.name).trim_prefix("DigZone")))
	info("K5b: komora %s, ćm %d, główna znajdźka %s (%s, stan %d)" % [str(cr), moths.size(), str(f0["pos"]), f0["kind0"], int(f0["state"])])
	check("K5b: %d ćm jednego gniazda śpi pod stropem komory" % moths.size(), moths.size() == DigZone.CHAMBER_MOTHS and hang and nest_ok)
	check("K5b: główna znajdźka w dnie komory, odkopana do połowy", String(f0["kind0"]) == DigZone.FIND_MAIN and int(f0["state"]) == DigZone.Find.NEAR
		and absf((f0["pos"] as Vector2).x - cr.get_center().x) < 4.0 and (f0["pos"] as Vector2).y > cr.end.y)
	check("K5b: komora zamknięta na starcie", not z.chamber_breached() and not z.chamber_woke)
	# kopanie w dół nad komorą z zapaloną latarką: póki strop komory stoi, rój śpi
	player.flashlight = true
	_place_player(Vector2(cr.get_center().x, TOP - 2.0))
	var fx0: int = z.chamber_fx
	await _shot("k5b_sealed", Callable(), 0.4)                # w oknie: zamknięta komora z gniazdem pod gruntem
	var asleep_before := true
	var swings := 0
	while swings < 10 and not z.chamber_breached():
		if not bool(z.chamber_breached()) and moths.any(func(m: Node) -> bool: return bool(m.active)):
			asleep_before = false
		await _swing(Vector2.DOWN, -1, z)
		swings += 1
		await _frames(0.15)
	await _frames(0.2)
	var woke := moths.filter(func(m: Node) -> bool: return bool(m.active)).size()
	await _shot("k5b_open", Callable(), 0.5)                  # w oknie: rój zrywa się z otwartej komory do latarki
	info("K5b: ciosów do komory %d, obudzonych ćm %d, napisów %d" % [swings, woke, z.chamber_fx - fx0])
	check("K5b: przed otwarciem komory rój śpi mimo latarki i kopania tuż nad nią", asleep_before)
	check("K5b: cios kilofem z góry otwiera komorę (%d ciosów) i budzi cały rój (%d / %d)" % [swings, woke, moths.size()],
		z.chamber_breached() and z.chamber_woke and woke == moths.size() and z.chamber_fx - fx0 == 1)
	await _swing(Vector2.DOWN, -1, z)
	await _frames(0.1)
	check("K5b: dalsze kopanie nie budzi komory drugi raz", z.chamber_fx - fx0 == 1)
	var ch_row: Dictionary = SessionLog.dig_summary().get(String(z.name), {})
	SessionLog.mission_end({"result": "test"})
	var ev := _log_events("dig_chamber")
	check("K5b: dziennik `dig_chamber` (%d) ze strefą i liczbą ćm" % ev.size(), ev.size() == 1 and String(ev[0].get("zone", "")) == String(z.name)
		and int(ev[0].get("moths", 0)) == moths.size())
	check("K5b: `chamber` w mission_end.dig (%s)" % str(ch_row.get("chamber", "-")), int(ch_row.get("chamber", 0)) == 1)
	player.flashlight = false
	_place_player(pp0)
	z.reset_to(PackedByteArray())
	for m in moths:
		m.reset_enemy()
	await _frames(0.2)
	check("K5b: wipe — komora znów zamknięta, rój śpi, znów może się obudzić", not z.chamber_breached() and not z.chamber_woke
		and moths.all(func(m: Node) -> bool: return cr.has_point((m as Node2D).global_position) and not bool(m.active)))
	level.reset_breakables()
	await _frames(0.1)

# ---------------------------------------------------------------- 12. sygnał strefy (pytanie z 2026-11-06)

func _hud() -> Node:
	for n in get_tree().root.find_children("*", "", true, false):
		if n.has_method("_dig_prompt"):
			return n
	return null

## Gracz na wierzchu strefy w kafelku `col` (podłoga hali), celuje w `aim`.
func _stand(col: float, aim: Vector2) -> void:
	player.global_position = Vector2(col * 16.0, TOP)
	player.velocity = Vector2.ZERO
	await _frames(0.15)
	player.aim_dir = aim

func _signals() -> void:
	level.reset_breakables()
	await _frames(0.1)
	var e1: Dictionary = zone.entrance()
	var e2: Dictionary = rock.entrance()
	check("wejście stref pod podłogą hali: skała pod stopami, grunt na wierzchu, x nad strefą (%s; %s)" % [str(e1), str(e2)],
		not e1.is_empty() and int(e1["dir"]) == 0 and is_equal_approx(float(e1["floor_y"]), TOP)
		and (zone.rect_px() as Rect2).has_point(Vector2(float(e1["wall_x"]), TOP + 1.0))
		and not e2.is_empty() and int(e2["dir"]) == 0 and (rock.rect_px() as Rect2).has_point(Vector2(float(e2["wall_x"]), TOP + 1.0)))
	var hud := _hud()
	check("HUD ma podpowiedź strefy wydobycia", hud != null)
	if hud == null:
		return
	(hud._dig_learned as Dictionary).clear()
	var want_pick := Actions.fmt(tr("[{melee}]  Dig  (pickaxe · loud)"))
	var want_soft := Actions.fmt(tr("[{melee}]  Dig"))
	await _stand(33.5, Vector2.DOWN)
	var on_rock: String = hud._dig_prompt()
	var in_bar: bool = (hud._prompt_candidates() as Array).any(func(c: Dictionary) -> bool: return String(c["text"]) == want_pick)
	await _stand(33.5, Vector2.RIGHT)
	var side_rock: String = hud._dig_prompt()                 # celuje w bok, ale stoi na skale: w bok nic, w dół skała — podpowiedź nie
	await _stand(6.5, Vector2.DOWN)
	var on_dirt: String = hud._dig_prompt()
	await _stand(21.5, Vector2.DOWN)                     # hala między DigZone1 a DigZone4
	var away: String = hud._dig_prompt()
	info("podpowiedź: na skale „%s”, na ziemi „%s”, celując w bok na skale „%s”, w hali „%s”" % [on_rock, on_dirt, side_rock, away])
	check("pasek akcji: nad skałą „Kop (kilof · głośno)”, nad ziemią samo „Kop”, w hali bez strefy nic", on_rock == want_pick and in_bar
		and on_dirt == want_soft and away == "")
	# po 3 ciosach przy widocznej podpowiedzi gracz zna mechanikę — podpowiedź tej strefy milknie, innej nie
	await _stand(33.5, Vector2.DOWN)
	hud._dig_prompt()
	player.weapons.melee_swung.emit(pick)                     # ta sama droga co prawdziwy cios (sygnał broni → licznik HUD)
	var after_one := int((hud._dig_learned as Dictionary).get(String(rock.pool_key), 0))
	hud._on_dig_swing(pick)
	hud._on_dig_swing(pick)
	var learned: String = hud._dig_prompt()
	await _stand(6.5, Vector2.DOWN)
	var other: String = hud._dig_prompt()
	check("podpowiedź milknie po 3 ciosach przy niej (po pierwszym %d), w drugiej strefie zostaje" % after_one, after_one == 1 and learned == ""
		and other == want_soft)
	(hud._dig_learned as Dictionary).clear()
	# porada o kopaniu i skanerze („Sowa” widzi metal w skale) — tylko na 1.1, przy strefie
	var tips := Hints.new()
	Settings.seen_tips.erase("dig_scanner")
	await _stand(33.5, Vector2.DOWN)
	tips._collect(player)
	var on_test := tips._queued.has("dig_scanner")
	var mid: String = level.map_id
	level.map_id = "z1_m1"
	tips._collect(player)
	var on_11 := tips._queued.has("dig_scanner")
	player.global_position = Vector2(18.5 * 16.0, TOP - 3.0 * 16.0)         # w hali poza zasięgiem porady (96 px) od DigZone1 i DigZone4
	tips._collect(player)
	var far := tips._queued.has("dig_scanner")
	level.map_id = mid
	var tip_text := ""
	for t in Hints.TIPS:
		if t[0] == "dig_scanner":
			tip_text = Actions.fmt(tr(String(t[1])))
	info("porada: %s" % tip_text)
	check("porada o kopaniu i skanerze tylko na 1.1 i przy strefie (t_dig %s, „1.1” %s, z dala %s), klawisze podstawione" % [on_test, on_11, far],
		not on_test and on_11 and not far and tip_text != "" and not "{" in tip_text)
	await _stand(24.5, Vector2.RIGHT)

# ---------------------------------------------------------------- 8. czasy

# ---------------------------------------------------------------- 14. zawał stropu i stemple (kopanie P2d)

const SPAN_Y := TOP + 66.0                ## y stóp w tunelu do prób (strop ok. 2,6 m ziemi nad nim)

## Strefa ziemi wraca do danych mapy i dostaje tunel w bok o szerokości `w` px (środek x `cx`) — od razu, bez ciosów.
func _span_tunnel(cx: float, w: float) -> void:
	zone.reset_to(PackedByteArray())
	await _frames(0.1)
	zone._send(Vector2(cx, SPAN_Y - 14.0), Vector2(w * 0.5, 14.0), 0.0, DigMats.Tool.BLAST)
	await _frames(0.4)

func _collapse() -> void:
	var cx := 7.0 * 16.0
	var stock0: int = level.plank_stock
	# G1b: oferta stempla tylko pod stropem blisko limitu, który da się jeszcze poszerzyć ponad limit (DIG_FUN_PLAN.md B2)
	var lim := float(DigMats.MATS["dirt"]["span"])
	check("G1b: limit stropu ziemia %.0f px, skała %.0f px; oferta stempla od %.0f px tylko, gdy przęsło da się poszerzyć ponad limit" % [lim,
		float(DigMats.MATS["rock"]["span"]), DigZone.PROP_HINT * lim],
		lim == 56.0 and float(DigMats.MATS["rock"]["span"]) == 112.0 and DigZone.prop_hint([46.0, lim, 164.0]) and not DigZone.prop_hint([44.0, lim, 164.0])
		and not DigZone.prop_hint([50.0, lim, lim]) and not DigZone.prop_hint([0.0, 0.0, 0.0]))
	# krótki tunel (40 px; ziemia trzyma 56, podpowiedź stempla od 0,8 tego): bez ostrzeżenia
	await _span_tunnel(cx, 40.0)
	_place_player(Vector2(cx, SPAN_Y - 1.0))
	await _frames(0.5)
	check("krótki tunel w ziemi (40 px): strop trzyma, bez ostrzeżenia i podpowiedzi stempla (%d, „%s”)" % [zone.warns.size(), zone.local_prop],
		zone.warns.is_empty() and zone.unstable_spans().is_empty() and zone.local_prop == "")
	# tunel 48 px (ponad 0,8 limitu, w strefie 164 px): podpowiedź stempla bez ostrzeżenia; dół bez stropu — nic
	await _span_tunnel(cx, 48.0)
	_place_player(Vector2(cx, SPAN_Y - 1.0))
	level.plank_stock = 1
	await _frames(0.5)
	var sp48: Array = zone.span_over(player.global_position)
	check("G1b: tunel 48 px — strop %s, podpowiedź stempla „%s” bez ostrzeżenia (%d)" % [str(sp48), zone.local_prop, zone.warns.size()],
		zone.local_prop == "ok" and zone.warns.is_empty() and float(sp48[2]) >= 160.0)
	# szeroki tunel (96 px): ostrzeżenie, potem zawał
	await _span_tunnel(cx, 96.0)
	_place_player(Vector2(cx, SPAN_Y - 1.0))
	level.plank_stock = 0
	player.hp = player.MAX_HP
	player._invuln = 0.0
	var hp0: int = player.hp
	var c0: int = zone.collapses
	await _frames(0.5)
	var w: Array = zone.warns[0] if zone.warns.size() > 0 else []
	check("szeroki tunel w ziemi (96 px): ostrzeżenie o zawale z czasem ziemi (%s)" % str(w),
		zone.warns.size() == 1 and String(w[4]) == "dirt" and float(w[3]) > 4.5 and float(w[3]) <= 6.0)
	check("pod przęsłem: gracz widzi ostrzeżenie, bez desek i złomu podpowiedź „brak materiału” (%s, „%s”)" % [zone.local_warned, zone.local_prop],
		zone.local_warned and (zone.local_prop == "nomat" or (Scrap.enabled() and Scrap.loot >= DigZone.PROP_SCRAP and zone.local_prop == "ok")))
	await _shot("d5_16_warn")
	await _frames(6.0)
	var lc: Dictionary = zone.last_collapse
	check("po czasie ostrzeżenia strop siada: zawał %d → %d, bez ostrzeżeń, szerokość %s" % [c0, zone.collapses, str(lc.get("width", 0))],
		zone.collapses == c0 + 1 and zone.warns.is_empty() and float(lc.get("width", 0.0)) >= 80.0)
	check("gracz pod zawałem: −%d serce (%d → %d), trafiony %d" % [DigZone.COLLAPSE_PLAYER, hp0, player.hp, int(lc.get("hurt", 0))],
		int(lc.get("hurt", 0)) == 1 and player.hp == hp0 - DigZone.COLLAPSE_PLAYER)
	var stunned := false
	await _frames(3.0, func(_t: float, _dt: float) -> void: _flag = _flag or player.stun_t > 0.0)
	stunned = _flag
	_flag = false
	var settled: bool = zone.is_settled()
	var filled := 0
	for dx in [-32.0, -16.0, 0.0, 16.0, 32.0]:
		if zone.solid_at_px(Vector2(cx + dx, SPAN_Y - 4.0)):
			filled += 1
	check("gruz (żwir) zasypał tunel: %d z 5 punktów dna w gruzie, strefa w spoczynku %s, materiał %s" % [filled, settled, zone.material_at_px(Vector2(cx, SPAN_Y - 4.0))],
		filled >= 3 and settled and zone.material_at_px(Vector2(cx, SPAN_Y - 4.0)) == "gravel")
	check("gracz wyszedł spod gruzu w górę z ogłuszeniem (y %.0f, było %.0f, ogłuszony %s)" % [player.global_position.y, SPAN_Y - 1.0, stunned],
		player.global_position.y < SPAN_Y - 8.0 and stunned and not zone.solid_at_px(player.global_position + Vector2(0, -10)))
	await _shot("d5_16_collapse")
	# stempel: deska z zapasu drużyny, ostrzeżenie znika, nic nie siada
	player.hp = hp0
	await _span_tunnel(cx, 96.0)
	_place_player(Vector2(cx, SPAN_Y - 1.0))
	level.plank_stock = 2
	await _frames(0.5)
	check("z deskami podpowiedź stempla „ok” (%s)" % zone.local_prop, zone.local_prop == "ok" and zone.warns.size() == 1)
	var hud := get_tree().current_scene.get_node("UI/HUD")
	var prompts: Array = hud._prompt_candidates()
	var price := tr("boards: %d") % 2
	check("alarm o zawale i koszt stempla jednocześnie na HUD",
		Msg.current(Msg.Ch.ALERT).get("id") == "hud.ceiling" and not prompts.is_empty() and String(prompts[0].text).contains(price))
	var feet: Vector2 = player.global_position
	zone.force_prop_worker(1, true, feet)
	await _frames(1.0)
	var mid: float = zone.prop_progress
	var far: String = zone.prop_work.state()
	var crew := [_mate_seen(feet + Vector2(9.0, 0.0), 2), _mate_seen(feet + Vector2(9.0, 0.0), 0), _mate_seen(feet + Vector2(40.0, 0.0), 2)]
	check("cudzy stempel dalej w strefie to zwykła zachęta („%s”), a „kolega pracuje” tylko przy moim miejscu i gdy pracuje %s" % [far, crew],
		far == "idle" and crew == [true, false, false])
	await _frames(2.0)
	var c1: int = zone.collapses
	check("stempel po %.1f s trzymania (postęp w połowie %.2f): stoi 1, deska z zapasu (%d → %d)" % [DigZone.PROP_TIME, mid, 2, level.plank_stock],
		zone.props.size() == 1 and mid > 0.2 and mid < 0.9 and level.plank_stock == 1)
	var pr: Vector3 = zone.props[0] if zone.props.size() > 0 else Vector3.ZERO
	check("stempel od stropu do stóp (strop %.0f, stopy %.0f, długość %.0f px)" % [pr.y, pr.z, pr.z - pr.y],
		absf(pr.x - feet.x) < 1.0 and absf(pr.z - feet.y) < 1.0 and pr.z - pr.y >= DigZone.PROP_MIN and pr.z - pr.y <= DigZone.PROP_REACH)
	await _frames(0.5)
	check("podparte przęsła (2 × ok. 42 px) trzymają: ostrzeżenie odwołane (%d)" % zone.warns.size(), zone.warns.is_empty() and zone.unstable_spans().is_empty())
	_place_player(feet + Vector2(-30.0, -1.0))                  # zrzut: postać obok stempla, nie przed nim
	await _shot("d5_16_prop")
	await _frames(6.5)
	check("ze stemplem strop stoi po czasie ostrzeżenia (zawałów %d → %d)" % [c1, zone.collapses], zone.collapses == c1 and zone.props.size() == 1)
	check("drugi stempel tuż obok — za blisko („%s”)" % zone.prop_reason(feet + Vector2(4.0, 0.0)), zone.prop_reason(feet + Vector2(4.0, 0.0)) == "near")
	# punkt kontrolny: stempel jest w stanie strefy — po wipe'ie i powrocie stoi dalej, podparty tunel nie siada
	var snap: PackedByteArray = zone.state()
	zone.reset_to(PackedByteArray())
	await _frames(0.2)
	var wiped: int = zone.props.size()
	zone.reset_to(snap)
	await _frames(0.6)
	check("stempel w stanie strefy: wipe go zabiera (%d), powrót do migawki przywraca (%d), bez ostrzeżeń (%d)" % [wiped, zone.props.size(), zone.warns.size()],
		wiped == 0 and zone.props.size() == 1 and zone.props[0] == pr and zone.warns.is_empty())
	# wybuch przy stemplu: przewraca go, przęsło znów bez podparcia
	_place_player(Vector2(cx - 60.0, SPAN_Y - 1.0))
	var kn0: int = zone.props_knocked
	zone.blast_dig(Vector2(pr.x, pr.z - 10.0), 24.0)
	await _frames(0.3)
	var kw: float = float(zone.warns[0][3]) if zone.warns.size() == 1 else -1.0
	check("wybuch przy stemplu przewraca go: stempli %d, ostrzeżenie wraca (%d) — G4: krótkie, %.2f s ≤ %.1f s, wybitych %d" % [zone.props.size(),
		zone.warns.size(), kw, DigZone.KNOCK_WARN, zone.props_knocked - kn0],
		zone.props.is_empty() and zone.warns.size() == 1 and kw > 0.0 and kw <= DigZone.KNOCK_WARN and zone.props_knocked == kn0 + 1)
	var ck: int = zone.collapses
	await _frames(DigZone.KNOCK_WARN + 0.3)
	check("G4: po wybiciu stempla strop siada po %.1f s, nie po pełnym ostrzeżeniu ziemi (zawałów %d → %d)" % [DigZone.KNOCK_WARN, ck, zone.collapses],
		zone.collapses == ck + 1)
	await _prop_knock_g4(cx)
	# wipe: stemple i ostrzeżenia znikają
	await _span_tunnel(cx, 96.0)
	level.plank_stock = 1
	await _frames(0.5)
	zone.place_prop(Vector2(cx, SPAN_Y))
	var before: int = zone.props.size()
	zone.reset_to(PackedByteArray())
	await _frames(0.2)
	check("wipe czyści stemple i ostrzeżenia (%d → %d, ostrzeżeń %d, zawałów %d)" % [before, zone.props.size(), zone.warns.size(), zone.collapses],
		before == 1 and zone.props.is_empty() and zone.warns.is_empty() and zone.collapses == 0)
	level.plank_stock = stock0
	player.hp = hp0
	player.stun_t = 0.0
	_place_player(Vector2(3.5 * 16.0, TOP - 2.0))
	await _frames(0.3)

## G4: stempel gracza jako cel — ciało na warstwie stempli; stojący przy własnym stemplu i maczeta go nie wybiją, kilof z boku tak; przęsło
## siada po KNOCK_WARN, kto stał pod nim, obrywa; wrogowie pod gruzem dają napis „Zasypani: N”. Dwie osoby klinują ×PROP_DUO.
func _prop_knock_g4(cx: float) -> void:
	check("G4: tempo klinowania — sam ×%.1f, we dwóch ×%.1f, we trzech ×%.1f" % [DigZone.prop_rate(1), DigZone.prop_rate(2), DigZone.prop_rate(3)],
		DigZone.prop_rate(1) == 1.0 and DigZone.prop_rate(2) == DigZone.PROP_DUO and DigZone.prop_rate(3) == DigZone.PROP_DUO)
	await _span_tunnel(cx, 96.0)
	level.plank_stock = 2
	_place_player(Vector2(cx, SPAN_Y - 1.0))
	await _frames(0.5)
	var placed := String(zone.place_prop(Vector2(cx, SPAN_Y)))
	await _frames(0.5)
	var bodies: Array = get_tree().get_nodes_in_group("dig_props")
	check("G4: stempel (%s) ma ciało celu na warstwie stempli (%d), strop podparty (%d ostrzeżeń)" % [placed, bodies.size(), zone.warns.size()],
		placed == "ok" and bodies.size() == 1 and (int(bodies[0].collision_layer) & Layers.SUPPORT) != 0 and zone.warns.is_empty())
	var kn0: int = zone.props_knocked
	player.weapons._server_melee(player.global_position + Vector2(0, -9), Vector2.RIGHT, pick, player.player_id)
	await _frames(0.2)
	var at_prop: int = zone.props.size()
	_place_player(Vector2(cx - 12.0, SPAN_Y - 1.0))
	await _frames(0.2)
	player.weapons._server_melee(player.global_position + Vector2(0, -9), Vector2.RIGHT, blade, player.player_id)
	await _frames(0.2)
	check("G4: cios przy własnym stemplu (stempli %d) i maczeta z boku (%d) go nie wybijają" % [at_prop, zone.props.size()],
		at_prop == 1 and zone.props.size() == 1 and zone.props_knocked == kn0)
	var swings := 0
	while zone.props.size() == 1 and swings < 6:
		player.weapons._server_melee(player.global_position + Vector2(0, -9), Vector2.RIGHT, pick, player.player_id)
		swings += 1
		await _frames(0.1)
	_place_player(Vector2(cx - 80.0, SPAN_Y - 1.0))                # z dala od przęsła — sprawdzamy wrogów pod gruzem, nie gracza
	var names: Array = Director.spawn_at(["trzosek"], Vector2(cx + 20.0, SPAN_Y), Vector2(cx + 20.0, SPAN_Y))
	await _frames(0.15)
	var kw: float = float(zone.warns[0][3]) if zone.warns.size() == 1 else -1.0
	check("G4: kilof z boku wybija stempel (%d ciosów, wybitych %d), przęsło dostaje krótkie ostrzeżenie %.2f s" % [swings, zone.props_knocked - kn0, kw],
		zone.props.is_empty() and zone.props_knocked == kn0 + 1 and kw > 0.0 and kw <= DigZone.KNOCK_WARN
		and get_tree().get_nodes_in_group("dig_props").filter(func(b: Node) -> bool: return not b.is_queued_for_deletion()).is_empty())
	var en: Node = level.get_node_or_null(String(names[0])) if names.size() == 1 else null
	if en != null:
		en.set("active", false)
		(en as Node2D).global_position = Vector2(cx + 20.0, SPAN_Y)
	var b0: int = level.buried_fx
	var c0: int = zone.collapses
	await _frames(DigZone.KNOCK_WARN + 0.4)
	check("G4: strop siada na wrogu pod przęsłem (zawałów %d → %d, zmiażdżonych %d), napis „Zasypani: N” (%d → %d)" % [c0, zone.collapses,
		int(zone.last_collapse.get("crushed", 0)), b0, level.buried_fx],
		zone.collapses == c0 + 1 and int(zone.last_collapse.get("crushed", 0)) == 1 and level.buried_fx == b0 + 1)
	if en != null and is_instance_valid(en):
		en.queue_free()
	await _frames(0.2)

func _timings() -> void:
	info("ostatnia przebudowa fragmentów po ciosie (kontur + kolizja): %.3f ms" % (zone.rebuild_usec / 1000.0))
	var all_ms := INF                                          # najlepszy z trzech przebiegów: koszt siatki, nie obciążenie maszyny
	var runs := PackedFloat32Array()                           # (pojedynczy pomiar skakał 1,3–4,2 ms także na main, DIG_ENTRANCE_PLAN.md E5)
	for _k in 3:
		var t0 := Time.get_ticks_usec()
		for ci in zone.chunk_count():
			zone.chunk_mesh(ci, Level3D.PX, Level3D.DEPTH_FRONT, -Level3D.DEPTH_BACK)
		var ms := (Time.get_ticks_usec() - t0) / 1000.0
		runs.append(ms)
		all_ms = minf(all_ms, ms)
	info("siatka 3D wszystkich %d fragmentów: %.2f ms (%.2f ms na fragment; przebiegi %s)" % [zone.chunk_count(), all_ms, all_ms / zone.chunk_count(), runs])
	check("siatka 3D fragmentu < 4 ms", all_ms / zone.chunk_count() < 4.0)

# ---------------------------------------------------------------- 16. G5: zawały na drodze (DIG_G5_PLAN.md)

## Długość trasy nawigacji (px) z `a` do `b` po węzłach; −1 — brak drogi.
func _nav_len(a: Vector2, b: Vector2) -> float:
	var path: Array = level.nav.find_path(a, b)
	if path.is_empty():
		return -1.0
	var n := 0.0
	for i in range(1, path.size()):
		n += (path[i].pos as Vector2).distance_to(path[i - 1].pos)
	return n

func _clear_enemies() -> void:
	for e in get_tree().get_nodes_in_group("enemies"):
		e.queue_free()
	var st: Node = level.get_node_or_null("Stalker")
	if st != null:
		st.queue_free()
	await _frames(0.1)

## Przebija zawał w bok kilofem: w każdym kroku cała wyrwa (`cut_rect`) do czysta — dno zostaje na dnie chodnika (zamach z marszem zostawia
## dolny pas i dno wspina się stopniami — test chce stałej drogi; stempel w poszarpanym stropie trzyma `PROP_REFIT`),
## potem krok; gdy strop trzeszczy, staje i stawia stempel tam, gdzie stoi (deska z zapasu). Zwraca (ciosy, próby stempla).
func _bore_plug(z: Node2D, dir: float, x_stop: float, limit := 90) -> Vector2i:
	var n := 0
	var tries := 0
	var d := Vector2(dir, 0.0)
	while n < limit and (player.global_position.x - x_stop) * dir < 0.0:
		if not (z.warns as Array).is_empty() and tries < 3:
			var feet: Vector2 = player.global_position
			info("G5: strop trzeszczy po %d ciosach (stopy x %.0f, przęsło %s) — stempel: „%s”" % [n, feet.x, str(z.warns[0]), z.prop_reason(feet)])
			z.force_prop_worker(1, true, feet)
			await _frames(DigZone.PROP_TIME + 0.4)
			z.force_prop_worker(1, false, feet)
			tries += 1
			continue
		var k := 0
		while k < 4 and z._rock_in(z.cut_rect(player.global_position + Vector2(0, -9), d), DigMats.Tool.PICK) >= 0:
			var hit := false
			for aim_y in [0.0, 0.3, -0.3]:                     # poziomy promień przechodzi przez zdjęty środkowy pas — gracz celuje myszą niżej / wyżej
				if await _swing(Vector2(dir, aim_y), -1, z):
					hit = true
					break
			if not hit:
				break
			k += 1
			n += 1
			await _frames(0.1)
		Input.action_press("move_right" if dir > 0.0 else "move_left")
		await _frames(0.3)
		_release_all()
		if k == 0 and z.rect_px().has_point(player.global_position + Vector2(0, -9)) == false and (player.global_position.x - x_stop) * dir < 0.0:
			Input.action_press("move_right" if dir > 0.0 else "move_left")
			await _frames(0.5)
			_release_all()
	return Vector2i(n, tries)

## Marsz w stronę `dir` przez `secs` s jak bot (`bot_brain.gd` `_bot_check_stuck`): stoi w miejscu na ziemi ponad 0,5 s — podskok.
func _walk_like_bot(dir: float, secs: float) -> void:
	var act := "move_right" if dir > 0.0 else "move_left"
	var t := 0.0
	var still := 0.0
	var px: float = player.global_position.x
	Input.action_press(act)
	while t < secs:
		await get_tree().physics_frame
		var dt := get_physics_process_delta_time()
		t += dt
		if absf(player.global_position.x - px) > 0.5 or not player.is_on_floor():
			still = 0.0
		else:
			still += dt
		px = player.global_position.x
		if still > 0.5:
			still = 0.0
			Input.action_press("jump")
			await _frames(0.15)
			Input.action_release("jump")
	_release_all()

## Kopie w dół z miejsca gracza, aż stopy zejdą pod `y_below` (gracz spada przez przebity szyb / właz); zwraca liczbę ciosów.
func _dig_through_down(z: Node2D, y_below: float, limit := 40) -> int:
	var n := 0
	while n < limit and player.global_position.y < y_below:
		await _swing(Vector2.DOWN, -1, z)
		n += 1
		await _frames(0.5)
	await _frames(1.5)
	return n

## G5 (DIG_G5_PLAN.md): zawały na mapach kampanii — opcja {"plug": true}. 1.3: ziemia w chodniku (kilof w bok z marszem, w połowie stempel,
## bo przęsło 96 px > 56) i zasypany szyb (w dół z powierzchni do sali 1); 1.2: zasypany właz w piwnicy (w dół, do tunelu drezyny).
func _plug_g5() -> void:
	SessionLog.enabled = true
	SessionLog.dir = LOG_DIR
	level.load_map("z1_m3")
	await _frames(0.3)
	await _clear_enemies()
	level.plank_stock = 4
	player.hp = player.MAX_HP
	var plugs: Array = level.dig_zones().filter(func(z: Node) -> bool: return bool(z.plug))
	check("G5: 1.3 — dwa zawały (%d) obok dwóch stref z łupem (%d stref)" % [plugs.size(), level.dig_zones().size()], plugs.size() == 2 and level.dig_zones().size() == 4)
	if plugs.size() != 2:
		SessionLog.enabled = false
		return
	SessionLog.mission_start({"map": level.map_id, "test": "dig_plug"})
	var cor: Node2D = plugs[0]
	var shaft: Node2D = plugs[1]
	var cr: Rect2 = cor.rect_px()
	var west := Vector2(cr.position.x - 8.0, cr.end.y - 1.0)
	var east := Vector2(cr.end.x + 8.0, cr.end.y - 1.0)
	var ents: Array = cor.entrances()
	check("G5: zawał w chodniku — czoła z obu stron (%d), bez znajdziek (%d) i budzenia (%s), znak ZAWAŁ świeci (%s)" % [ents.size(),
		(cor.finds as Array).size(), cor.wakes_on, cor.mark_active()],
		ents.size() == 2 and int(ents[0]["dir"]) == 1 and int(ents[1]["dir"]) == -1 and (cor.finds as Array).is_empty() and not cor.wakes_on
		and cor.mark_active() and not cor.plug_open and cor.mark_point() == cr.get_center())
	var len0 := _nav_len(west, east)
	_place_player(west)
	await _frames(0.4)
	var fx0: int = cor.plug_fx
	var bp := await _bore_plug(cor, 1.0, east.x + 6.0)
	await _frames(0.6)
	check("G5: kilofem przez zawał w chodniku — %d ciosów, stempli %d (prób %d), zawałów stropu %d, gracz za zawałem (x %.0f > %.0f)" % [bp.x,
		(cor.props as Array).size(), bp.y, cor.collapses, player.global_position.x, cr.end.x],
		player.global_position.x > cr.end.x and cor.collapses == 0 and (cor.props as Array).size() >= 1)
	check("G5: przejście przebija zawał — napis raz (%d → %d), pierwszy „%s”, znak ZAWAŁ gaśnie (%s)" % [fx0, cor.plug_fx, cor.plug_by, cor.mark_active()],
		cor.plug_open and cor.plug_fx == fx0 + 1 and cor.plug_by == "P1" and not cor.mark_active())
	var len1 := _nav_len(west, east)
	check("G5: nawigacja przez przebity zawał (pas dwóch kafli nad dnem chodnika) — %.0f px → %.0f px" % [len0, len1],
		len1 > 0.0 and (len0 < 0.0 or len1 < len0 * 0.5))
	_place_player(west)                                          # marsz bez kilofa przez przekop, którym poprowadzi bota nawigacja
	await _frames(0.3)
	await _walk_like_bot(1.0, 3.0)
	check("G5: marsz przez przebity zawał bez kilofa (x %.0f ≥ %.0f), drugiego napisu nie ma (%d)" % [player.global_position.x, east.x - 4.0, cor.plug_fx],
		player.global_position.x >= east.x - 4.0 and cor.plug_fx == fx0 + 1)
	var evs := _log_events("dig_plug")
	var ev0: Dictionary = evs[0] if not evs.is_empty() else {}
	check("G5: dziennik dig_plug (%d): %s" % [evs.size(), str(ev0)], evs.size() == 1 and String(ev0.get("zone", "")) == String(cor.name)
		and String(ev0.get("from", "")) == "L" and String(ev0.get("to", "")) == "R" and int(ev0.get("hits", 0)) > 0 and int(ev0.get("props", 0)) >= 1)
	var snap: PackedByteArray = cor.state()
	cor.reset_to(PackedByteArray())
	await _frames(0.2)
	var wiped_open: bool = cor.plug_open
	var wiped_solid: bool = level._is_solid(int(cr.get_center().x / 16.0), int(cr.end.y / 16.0) - 1)
	var wiped_mark: bool = cor.mark_active()
	cor.reset_to(snap)
	await _frames(0.3)
	check("G5: wipe zamyka zawał (przebity %s, kafel bryłą %s, znak %s), migawka przywraca „przebity” (%s) i stemple (%d)" % [wiped_open, wiped_solid,
		wiped_mark, cor.plug_open, (cor.props as Array).size()],
		not wiped_open and wiped_solid and wiped_mark and cor.plug_open and not (cor.props as Array).is_empty() and (cor.warns as Array).is_empty())
	# zasypany szyb: z powierzchni w dół do sali 1
	var sr: Rect2 = shaft.rect_px()
	var se: Array = shaft.entrances()
	check("G5: zasypany szyb — jedno wejście, z góry (%s), bez stropu (%s)" % [str(se), shaft.roof_ok], se.size() == 1 and int(se[0]["dir"]) == 0 and not shaft.roof_ok)
	_place_player(Vector2((floorf(sr.get_center().x / 16.0) + 0.5) * 16.0, sr.position.y - 1.0))
	await _frames(0.4)
	var dn := await _dig_through_down(shaft, sr.end.y + 8.0)
	check("G5: szyb przekopany w dół (%d ciosów), gracz w sali 1 (y %.0f > %.0f), zawał przebity „%s”" % [dn, player.global_position.y, sr.end.y, shaft.plug_by],
		player.global_position.y > sr.end.y and shaft.plug_open)
	SessionLog.mission_end({"result": "test"})
	var ends := _log_events("mission_end")
	var dsum: Dictionary = ((ends[-1] as Dictionary).get("dig", {}) as Dictionary) if not ends.is_empty() else {}
	var rc: Dictionary = dsum.get(String(cor.name), {})
	var rs: Dictionary = dsum.get(String(shaft.name), {})
	check("G5: mission_end.dig — zawały z polem plug i czasem przebicia (%s | %s)" % [str(rc), str(rs)],
		int(rc.get("plug", 0)) == 1 and int(rs.get("plug", 0)) == 1 and rc.has("plug_open") and int(rc.get("hits", 0)) > 0)
	check("G5: zawał bez wiersza w raporcie po akcji (%s)" % str(cor.result_row()), (cor.result_row() as Dictionary).is_empty())
	# 1.2: zasypany właz w piwnicy — w dół, do tunelu drezyny
	level.load_map("z1_m2")
	await _frames(0.3)
	await _clear_enemies()
	var hatches: Array = level.dig_zones().filter(func(z: Node) -> bool: return bool(z.plug))
	check("G5: 1.2 — jeden zawał (%d)" % hatches.size(), hatches.size() == 1)
	if hatches.size() == 1:
		var hatch: Node2D = hatches[0]
		var hr: Rect2 = hatch.rect_px()
		var cellar := Vector2((floorf(hr.get_center().x / 16.0) + 0.5) * 16.0, hr.position.y - 1.0)
		var tunnel := Vector2.INF
		for lp in main.get_node("Dev").part("dev_maps")._plug_landings(hatch):
			if String(lp[0]).ends_with("dół"):
				tunnel = lp[1]
		var l0 := _nav_len(cellar, tunnel)
		_place_player(cellar)
		await _frames(0.4)
		var hn := await _dig_through_down(hatch, hr.end.y + 8.0)
		await _frames(1.0)
		var l1 := _nav_len(cellar, tunnel)
		check("G5: właz przekopany (%d ciosów), gracz pod piwnicą (y %.0f, tunel %.0f), przebity %s; droga piwnica → tunel %.0f → %.0f px" % [hn,
			player.global_position.y, tunnel.y, hatch.plug_open, l0, l1],
			hatch.plug_open and player.global_position.y > hr.end.y + 16.0 and l1 > 0.0 and (l0 < 0.0 or l1 < l0))
	SessionLog.enabled = false

## Czy strefa widzi kolegę w `at` z pozą pracy `pose` (dig_zone.gd `_prop_mate_near`). Atrapa jest w grupie graczy tylko na czas tego wywołania.
func _mate_seen(at: Vector2, pose: int) -> bool:
	var gs := GDScript.new()
	gs.source_code = "extends Node2D\nvar dead := false\nvar is_bot := false\nvar work_pose := %d\n" % pose
	gs.reload()
	var mate := Node2D.new()
	mate.set_script(gs)
	add_child(mate)
	mate.global_position = at
	mate.add_to_group("players")
	mate.set_multiplayer_authority(2)
	var seen: bool = zone._prop_mate_near()
	mate.remove_from_group("players")
	mate.free()
	return seen
