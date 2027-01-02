extends "res://scripts/stalker_test.gd"
## Test headless zniszczalnych elementów (DESTRUCTION_PLAN.md D0):
##
##   godot --headless --path . -- --host --mission=z1_m2 --destructiontest --autoquit=40
##
## 1. Maska uszkodzeń (`damage_mask.gd`): wysokość odcisku wg stopnia, brzeg, łączenie przez max, kolejność plam bez znaczenia.
## 2. Plamy trafień (`breakable.gd`): serwer liczy plamę (punkt w obrębie elementu, promień wg rodzaju trafienia, stopień wg siły),
##    trafienia z jednej klatki idą jedną paczką, kolejne w oknie SPLAT_GAP czekają; trafienie, które nie rani, nie zostawia plamy.
## 3. Dołączający: stan z `_splat_sync` daje te same plamy i tę samą maskę co u serwera; limit MAX_SPLATS.
## 4. Rozbicie: element znika, zapis w `_opened_walls`, odroczona paczka nie sypie błędów.
## 5. Stan zniszczeń (level.gd): reset po rozbiciu (ściana, kafle, nawigacja, plamy), migawka z przebudzenia bossa (plamy i rozbite),
##    ta sama klatka co rozbicie, restart misji (main._restart_mission) odbudowuje ścianę.
## 6. Rozpad na bryły: zestaw pre-fraktury cegły (`tools/fracture_gen.py`) — bryły wypełniają kostkę, mają przekrój; plan brył z ziarna
##    taki sam u każdego peera; rozbicie wypuszcza bryły i drobne odłamki.
## 7. Rzut mapy w HUD (`hud_minimap.gd`): rozbita i odbudowana ściana przemalowuje tylko swoje kafle — obraz taki sam jak pełna budowa.
## 8. Skrzynia `k` (prop.gd, D1): pęka od piątego pocisku pistoletu, płomień jej nie rani, drzazgi z pre-fraktury desek (wydłużone,
##    ze świeżym przełomem; plan z ziarna),
##    hałas, łup (złom 1–2 w ok. 60% skrzyń, bateria rzadko, nic w Nocnym Dyżurze), wybuch beczki rozbija bliską skrzynię, dalszą nie,
##    reset po wipe'ie; beczka zostawia wrak (osiada na podłożu, dołączający dostaje punkt od serwera, reset).
## 9. Lampy misji `I` (lamp.gd, D1): na mapie zapalone, gracz w ich świetle widoczny dla Stalkera (`Lights.lamp_lit_player`), ćma krąży
##    przy zapalonej; promień kuli trafia klosz i leci dalej, trafienie tłucze lampę (światło, hałas, szkło), stłuczona chowa gracza i nie
##    wabi ćmy, wybuch też tłucze, reset zapala, dołączający dostaje stłuczoną bez efektów.
## 10. Okna `|` (window_glass.gd, D1): na mapie całe; rama zatrzymuje ruch, nie wzrok; dla nawigacji bryła; cała szyba tłumi dźwięk
##    (okluzja i siatka dźwięku); promień kuli tłucze szybę i leci dalej, stłuczona przepuszcza dźwięk, rama dalej trzyma; wybuch i cios
##    też tłuką; reset wstawia szybę; dołączający dostaje stłuczoną bez efektów.
## 11. Przegrody D2 (breakable.gd): kratka `+` na 1.2 — rama zatrzymuje ruch i nawigację, wzrok, kule i dźwięk przechodzą; kula i maczeta jej nie
##    ranią, kilof rozbija; deski `%` — kula nie, maczeta, śrut i pazury tak, wzrok zasłaniają; Trzosek, którego ślad jest za deskami, dobija się
##    do nich z swojej strony; szarża Wołka łamie deski, Rzeźnika — nie kratkę (rozbieg przez deski tak, przez kratkę nie); bot rąbie deski
##    razem z dowódcą, a kratki (maczeta) nie rusza.
## 12. Dziury w deskach (D2). 13. Barykadowanie pustego otworu `:` (D2b) na mapie testowej t_mine (kampania ma go tylko tam, gdzie akurat pasuje).
## 14. Zawał (D3, support_beam.gd, level.gd `cave_in`) na mapie testowej t_mine: cały stempel `!` przepuszcza gracza i ma podpowiedź w pasku akcji.
##    Stempel trzyma strefę gruzu `^` obok; kula, śrut, wybuch i kilof go ranią,
##    maczeta nie; po złamaniu strefa zapada się po CAVE_DELAY s (nawigacja zamknięta, hałas), zwykły wróg ginie, Stalker i gracz lądują
##    obok; gruz odkopuje kilof, kula nie; wipe w czasie trzeszczenia odwołuje zawał; wipe, punkt kontrolny bossa i wstrząs finału.
## 15. Dziennik sesji (DESTRUCTION_PLAN.md „Pomiar po wdrożeniu”): po sekcjach 1–14 w pliku są wiersze `break` (materiał, czym, kto,
##    rodzaj wroga, czas barykady), `crate`, `lamp` i `window` (czym), `barricade`, `support`, `cave`.
## 17. Kilof u każdego (BARRIER_FIX_PLAN.md B1): gracz z maczetą przy kratce, murze, gruzie i stemplu bije kilofem (sam), przy deskach
##     maczetą, z wrogiem w zasięgu maczetą; klawisz narzędzia — kilof zawsze; serwer przyjmuje cios kilofem bez kilofa w zestawie; masa zestawu
##     liczy kilof (zestaw startowy = odniesienie); 1.2 bez kilofa na ziemi; kilof z ziemi niczego nie podmienia.
## 16. Poprawki po playteście 1.1 (BARRIER_FIX_PLAN.md B0): kratkę rozbija jeden granat na brzegu promienia, gruz dwa (jeden nie);
##    granat dalej niż SUPPORT_BLAST_R od stempla go nie rusza, bliski tak, ładunek burzący (`demolition`) pełnym promieniem;
##    cios, który się odbił, daje strzelcowi komunikat raz na przegrodę (bot i wróg — nic); na 1.1 nie ma kratki, a jedyny otwór `:` stoi w sztolni (kol. 189, MAPS_PLAN.md §1.6 L2 — zabity zatrzymuje pościg).
## 18. Ostrzał (SHOOT_DESTRUCTION_PLAN.md S0, S1): rodzaj trafienia wg naboju (kartacz 40 mm to śrut, Brenneke — `slug`), prawdziwe pociski
##     każdej broni i naboju w deski (trafień do rozbicia jak w tabeli S1 ±1), cegła od kul tylko wyszczerbiona, hałas uderzeń raz na paczkę
##     (snop śrutu to jedno uderzenie, nie pięć), przebicie desek (skrzynia za nimi), szyna, środek i krawędź dziury (decyzja 8), dziury
##     pamiętane osobno od plam (migawka, reset, dołączający).
## 19. Pasy desek (S2): pas na kafel wysokości, cios i kula w pas na swojej wysokości, wybuch po równo; szczelina po odpadłym pasie tylko
##     na jego wysokości (wzrok, promień, kula, dźwięk), ruch i nawigacja zamknięte do ostatniego pasu; barykada — przybicie wraca najniższy
##     pas, dołączający, migawka i wipe dostają pasy.
## 20. Wrogowie i bot przy ostrzale desek (S3): ostrzał ściąga Trzoska, który drapie barykadę i nie utyka (też przy szczelinie u dołu); bot
##     nie strzela przez deski, bez nich tak; Stalker przez barykadę z jednym pasem po jednym ciosie.
## 21. Drzwi budynków (DESTRUCTION_CONTENT_PLAN.md W1–W2): DOORS 1.2 i 1.3 w każdym wejściu budynku 3D (hala Żyły w otworze bramy z korzeni);
##     bramy 1.2 na całą wysokość otworu, Rzeźnik mieści się tylko w wyważonej; metalowa wschodnia brama pompowni (maczeta, kula, śrut i pazury nic,
##     komunikat; kilof i jeden granat wyważają, szarża rani), drewniana brama hali stacji (pasy: cios w dolny pas, szczelina dla dźwięku,
##     maczeta wyważa), zbrojone wstawione na próbę (tylko wybuch: dwa granaty albo jeden ładunek burzący), drewniane próbne (kule, śrut,
##     pazury), wyważone na starcie (wolne, bez desek), reset i punkt kontrolny bossa; szarże Wołka i Rzeźnika, Stalker na jedynej drodze.
## Mapa 1.2 (ma zamurowane przejście), reszta świata wyciszona jak w stalker_test.gd. Wynik: linie [DESTRUCTION-TEST] i kod wyjścia.

const Layers := preload("res://scripts/layers.gd")
const Breakable := preload("res://scripts/breakable.gd")
const DamageMask := preload("res://scripts/damage_mask.gd")
const Level3D := preload("res://scripts/level3d.gd")
const Combat := preload("res://scripts/combat.gd")
const Weapons := preload("res://scripts/weapons.gd")
const Vfx := preload("res://scripts/vfx.gd")
const MiniMap := preload("res://scripts/hud_minimap.gd")
const Prop := preload("res://scripts/prop.gd")
const NightShift := preload("res://scripts/night_shift.gd")
const Lights := preload("res://scripts/lights.gd")
const WindowGlass := preload("res://scripts/window_glass.gd")
const WeaponController := preload("res://scripts/weapon_controller.gd")
const Sight := preload("res://scripts/sight.gd")
const Projectile := preload("res://scripts/projectile.gd")
const SessionLog := preload("res://scripts/session_log.gd")
const Throwables := preload("res://scripts/throwables.gd")
const Actions := preload("res://scripts/actions.gd")
const LOG_DIR := "user://test_destruction_sessions"

func check(label: String, ok: bool) -> void:
	total += 1
	if not ok:
		failed += 1
	print("[DESTRUCTION-TEST] %s  %s" % ["PASS" if ok else "FAIL", label])

func info(label: String) -> void:
	print("[DESTRUCTION-TEST] INFO  %s" % label)

func _finish() -> void:
	print("[DESTRUCTION-TEST] ==== %s (%d/%d) ====" % ["PASS" if failed == 0 else "FAIL", total - failed, total])
	Audio.quit_game(1 if failed > 0 else 0)

func run(m: Node2D) -> void:
	main = m
	level = m.level
	await get_tree().create_timer(1.0).timeout
	player = m.get_node("Players").get_node_or_null("1")
	stalker = level.get_node_or_null("Stalker")
	check("mapa ma gracza", player != null)
	if player == null:
		_finish()
		return
	_isolate()
	if stalker != null:
		stalker.queue_free()
	SessionLog.enabled = true                      # dziennik w headless: osobny katalog testu, kasowany na końcu (sekcja 15)
	SessionLog.dir = LOG_DIR
	SessionLog.mission_start({"map": level.map_id, "test": "destruction"})
	var real := level.get_node_or_null("BrickWall1")
	check("zamurowane przejście na mapie 1.2: materiał %s, %.0f HP" % [str(real.get("mat_id")) if real else "-", float(real.get("hp")) if real else 0.0],
		real != null and String(real.mat_id) == "brick" and float(real.hp) == 120.0)
	_mask()
	await _splats()
	await _break()
	await _state()
	await _fracture()
	await _minimap()
	await _crates()
	await _lamps()
	await _windows()
	await _barriers()
	await _holes()
	await _mine()
	await _barrier_fixes()
	await _tool_for_all()
	await _shooting()
	await _bands()
	await _s3_enemies()
	await _doors()
	_session_log()
	_finish()

# ---------------------------------------------------------------- 1. maska

func _mask() -> void:
	var w_m := Level3D.T
	var h_m := Level3D.T * 3.0
	var img := DamageMask.create(w_m, h_m)
	check("maska: %d × %d tekseli dla %.2f × %.2f m (2,5 cm na teksel), pusta" % [img.get_width(), img.get_height(), w_m, h_m],
		img.get_width() == ceili(w_m / DamageMask.TEXEL_M) and img.get_height() == ceili(h_m / DamageMask.TEXEL_M) and img.get_pixel(5, 5).r == 0.0)
	var peaks: Array = []
	for deg in 3:
		var one := DamageMask.create(w_m, h_m)
		DamageMask.stamp(one, 0.5, 0.5, 0.15, deg, w_m, h_m)
		peaks.append(snappedf(_max_r(one), 0.01))
	check("maska: szczyt odcisku wg stopnia 0 / 1 / 2 = %s (odprysk, wyszczerbienie, wyrwa)" % str(peaks),
		absf(peaks[0] - 0.55) < 0.03 and absf(peaks[1] - 0.8) < 0.03 and absf(peaks[2] - 1.0) < 0.03)
	DamageMask.stamp(img, 0.5, 0.5, 0.1, 2, w_m, h_m)
	var cx := img.get_width() / 2
	var cy := img.get_height() / 2
	var edge_r := 0.1 / DamageMask.TEXEL_M
	check("maska: środek plamy 1,0 (%.2f), za promieniem 0 (%.2f)" % [img.get_pixel(cx, cy).r, img.get_pixel(cx, mini(img.get_height() - 1, cy + ceili(edge_r) + 2)).r],
		img.get_pixel(cx, cy).r > 0.95 and img.get_pixel(cx, mini(img.get_height() - 1, cy + ceili(edge_r) + 2)).r == 0.0)
	DamageMask.stamp(img, 0.5, 0.5, 0.1, 0, w_m, h_m)
	check("maska: słabsza plama na wyrwie jej nie spłyca (max)", img.get_pixel(cx, cy).r > 0.95)
	var a := DamageMask.create(w_m, h_m)
	var b := DamageMask.create(w_m, h_m)
	var seq := [[0.3, 0.2, 0.08, 1], [0.6, 0.25, 0.12, 2], [0.45, 0.7, 0.05, 0]]
	for s in seq:
		DamageMask.stamp(a, s[0], s[1], s[2], s[3], w_m, h_m)
	seq.reverse()
	for s in seq:
		DamageMask.stamp(b, s[0], s[1], s[2], s[3], w_m, h_m)
	check("maska: kolejność plam nie zmienia wyniku", a.get_data() == b.get_data())

func _max_r(img: Image) -> float:
	var best := 0.0
	for j in img.get_height():
		for i in img.get_width():
			best = maxf(best, img.get_pixel(i, j).r)
	return best

# ---------------------------------------------------------------- 2–3. plamy i dołączający

func _wall(wname: String, dx: float, mat := "brick") -> Node2D:
	var w: Node2D = Breakable.new()
	w.name = wname
	w.mat_id = mat
	w.rows = 3
	w.global_position = player.global_position + Vector2(dx, 0.0)
	level.add_child(w)
	return w

func _hit(w: Node2D, wid: int, amount: float, type: String, pos: Vector2) -> Dictionary:
	return Combat.apply(w, Combat.make_info(wid, amount, pos, Vector2.RIGHT, 1, type))

func _splats() -> void:
	var w := _wall("DWall1", 40.0)
	await _frames(0.1)
	var pick: RefCounted = Weapons.def(Weapons.KILOF)
	var c: Vector2 = w.call("body_center")
	_hit(w, Weapons.KILOF, pick.damage, "melee", c)
	_hit(w, Weapons.KILOF, pick.damage, "melee", c)
	check("paczka: przed końcem klatki nic nie wyszło (paczek %d, plam %d)" % [w.batches_sent, w.splat_total], w.batches_sent == 0 and w.splat_total == 0)
	await get_tree().process_frame
	await get_tree().process_frame
	check("paczka: dwa ciosy kilofem z jednej klatki = 1 paczka, 2 plamy (paczek %d, plam %d)" % [w.batches_sent, w.splat_total],
		w.batches_sent == 1 and w.splat_total == 2 and w.splats.size() == 8)
	var in_rect := true
	for k in w.splats.size() / 4:
		in_rect = in_rect and w.splats[k * 4] >= 0.0 and w.splats[k * 4] <= 1.0 and w.splats[k * 4 + 1] >= 0.0 and w.splats[k * 4 + 1] <= 1.0
	check("plamy kilofa: w obrębie ściany, promień %.0f px, stopień %d (cios %.0f z %.0f HP — wyrwa), rozrzut (%s)" % [w.splats[2], int(w.splats[3]), pick.damage, w.max_hp(), str(w.splats)],
		in_rect and is_equal_approx(w.splats[2], Breakable.SPLAT_R["pick"]) and int(w.splats[3]) == 2 and int(w.splats[7]) == 2
		and Vector2(w.splats[0], w.splats[1]) != Vector2(w.splats[4], w.splats[5]))
	var hp_after: float = w.hp
	check("wytrzymałość: %.0f HP po dwóch ciosach" % hp_after, absf(hp_after - (w.max_hp() - 2.0 * pick.damage)) < 0.01)
	# wybuch tuż obok ściany: punkt przycięty do jej brzegu, słabe trafienie = odprysk; w oknie SPLAT_GAP czeka
	var rc: Rect2 = w.call("hit_rect")
	w.set("_last_flush_ms", Time.get_ticks_msec())       # jak tuż po paczce (czas klatek headless bywa różny)
	_hit(w, Weapons.GNIEW4, 5.0, "blast", Vector2(rc.end.x + 30.0, rc.position.y + 10.0))
	await get_tree().process_frame
	var waited: bool = w.batches_sent == 1
	await _frames(Breakable.SPLAT_GAP + 0.05)
	check("paczka: trafienie w oknie %.1f s czeka (po klatce paczek 1: %s), potem druga paczka (%d)" % [Breakable.SPLAT_GAP, str(waited), w.batches_sent],
		waited and w.batches_sent == 2 and w.splat_total == 3)
	check("plama wybuchu: przy prawym brzegu (u %.2f), odprysk (stopień %d), promień %.0f px" % [w.splats[8], int(w.splats[11]), w.splats[10]],
		is_equal_approx(w.splats[8], 1.0) and int(w.splats[11]) == 0 and is_equal_approx(w.splats[10], Breakable.SPLAT_R["blast"]))
	var hp_b := float(w.hp)
	var r_bullet := _hit(w, Weapons.M83, 8.0, "bullet", c)
	_hit(w, Weapons.MACZETA, 30.0, "melee", c)
	await _frames(Breakable.SPLAT_GAP + 0.05)
	check("kula w cegłę: wyszczerbienie bez obrażeń (plama stopnia %d), maczeta odbija się bez plamy (plam %d, paczek %d, HP %.0f)" % [int(w.splats[15]) if w.splats.size() >= 16 else -1, w.splat_total, w.batches_sent, w.hp],
		not bool(r_bullet.get("hit", true)) and w.splat_total == 4 and w.batches_sent == 3 and w.splats[15] == 0.0 and absf(w.hp - hp_b) < 0.01)
	var dl := _wall("DWall2", 80.0, "planks")
	await _frames(0.1)
	_hit(dl, Weapons.SPREAD12, 4.0, "bullet", dl.call("body_center"))
	await _frames(0.1)
	check("deski: śrut zostawia plamę śrutu (promień %.1f px, stopień %d)" % [dl.splats[2] if dl.splats.size() > 2 else -1.0, int(dl.splats[3]) if dl.splats.size() > 3 else -1],
		dl.splats.size() == 4 and is_equal_approx(dl.splats[2], Breakable.SPLAT_R["pellet"]) and int(dl.splats[3]) == 0)
	dl.queue_free()
	# dołączający: ten sam stan, ta sama maska
	var j := _wall("DWall3", 120.0)
	await _frames(0.1)
	j._splat_sync(w.splats, w.hp / w.max_hp(), w.holes, w.bands)
	check("dołączający: te same plamy (%d) i ta sama wytrzymałość (%.0f / %.0f HP)" % [j.splat_total, j.hp, w.hp],
		j.splats == w.splats and j.splat_total == 4 and absf(j.hp - w.hp) < 0.01)
	var ma := _mask_of(w)
	var mb := _mask_of(j)
	check("dołączający: maska identyczna z maską serwera", ma.get_data() == mb.get_data() and _max_r(ma) > 0.9)
	var many := PackedFloat32Array()
	for k in Breakable.MAX_SPLATS + 6:
		many.append_array([0.5, float(k) / 100.0, 2.0, 0.0])
	j._add_splats(many, 0.5)
	check("limit: pamiętane %d ostatnich plam z %d (najstarsze wypadają z listy)" % [j.splats.size() / 4, j.splat_total],
		j.splats.size() == Breakable.MAX_SPLATS * 4 and j.splat_total == 4 + Breakable.MAX_SPLATS + 6 and is_equal_approx(j.splats[j.splats.size() - 3], float(Breakable.MAX_SPLATS + 5) / 100.0))
	j.queue_free()
	w.queue_free()
	await _frames(0.1)

## Maska z plam elementu tak, jak odciska ją widok 3D.
func _mask_of(w: Node2D) -> Image:
	var w_m := Level3D.T
	var h_m := Level3D.T * float(w.rows)
	var img := DamageMask.create(w_m, h_m)
	for k in w.splats.size() / 4:
		DamageMask.stamp(img, w.splats[k * 4], w.splats[k * 4 + 1], w.splats[k * 4 + 2] * Level3D.PX, int(w.splats[k * 4 + 3]), w_m, h_m)
	return img

# ---------------------------------------------------------------- 4. rozbicie

func _break() -> void:
	var w := _wall("DWall4", 40.0)
	await _frames(0.1)
	var pick: RefCounted = Weapons.def(Weapons.KILOF)
	var c: Vector2 = w.call("body_center")
	var swings := 0
	while is_instance_valid(w) and not w.is_queued_for_deletion() and swings < 6:
		_hit(w, Weapons.KILOF, pick.damage, "melee", c)
		swings += 1
	await _frames(Breakable.SPLAT_GAP + 0.1)
	check("rozbicie: %d ciosy, ściana znika, zapis w `_opened_walls`, odroczona paczka bez błędów" % swings,
		swings == 3 and not is_instance_valid(w) and level._opened_walls.has("DWall4"))
	level._opened_walls.erase("DWall4")

# ---------------------------------------------------------------- 5. stan zniszczeń

func _real() -> Node2D:
	var w := level.get_node_or_null("BrickWall1") as Node2D
	return w if w != null and not w.is_queued_for_deletion() else null

func _cells_solid() -> bool:
	var ok := true
	for cell in level._wall_cells.keys():
		ok = ok and level._is_solid(cell.x, cell.y)
	return ok and _brick_cells() > 0

## Kafle zamurowania BrickWall1 w `_wall_cells` (na 1.2 jest tam też kratka Grate1).
func _brick_cells() -> int:
	return level._wall_cells.values().count("BrickWall1")

func _state() -> void:
	var pick: RefCounted = Weapons.def(Weapons.KILOF)
	var w := _real()
	check("stan: ściana 1.2 stoi na starcie (%d kafli bryły)" % _brick_cells(), w != null and _cells_solid())
	if w == null:
		return
	level.break_wall("BrickWall1")
	await _frames(0.1)
	check("stan: po rozbiciu kafle wolne, ściana w `_opened_walls`", _real() == null and _brick_cells() == 0 and level._opened_walls.has("BrickWall1"))
	level.reset_breakables()
	await _frames(0.1)
	w = _real()
	check("reset: ściana znów stoi (%.0f HP), kafle bryłą, lista rozbitych tylko z pustym otworem, nawigacja = pełna budowa (%s)" % [float(w.hp) if w else 0.0, level.nav_diff_vs_full()],
		w != null and float(w.hp) == 120.0 and _cells_solid() and _only_start_open(level._opened_walls) and level.nav_diff_vs_full() == "")
	# punkt kontrolny z ranną ścianą
	_hit(w, Weapons.KILOF, pick.damage, "melee", w.call("body_center"))
	await _frames(0.15)
	level.save_breakables_checkpoint()
	var cp: Dictionary = level.breakables_checkpoint()
	_hit(w, Weapons.KILOF, pick.damage, "melee", w.call("body_center"))
	_hit(w, Weapons.KILOF, pick.damage, "melee", w.call("body_center"))
	await _frames(0.15)
	check("migawka: ranna ściana zapisana (plam %d), potem rozbita" % (cp["damage"].get("BrickWall1", [PackedFloat32Array()])[0] as PackedFloat32Array).size(),
		(cp["damage"].get("BrickWall1", [PackedFloat32Array()])[0] as PackedFloat32Array).size() == 4 and _real() == null and _only_start_open(cp["opened"]))
	level.reset_breakables(cp)
	await _frames(0.1)
	w = _real()
	check("punkt kontrolny: ściana wraca ranna jak przy przebudzeniu (%.0f HP, plam %d)" % [float(w.hp) if w else 0.0, int(w.splat_total) if w else -1],
		w != null and absf(float(w.hp) - (120.0 - pick.damage)) < 0.01 and int(w.splat_total) == 1 and (w.splats as PackedFloat32Array) == (cp["damage"]["BrickWall1"][0] as PackedFloat32Array)
		and _cells_solid() and level.nav_diff_vs_full() == "")
	level.reset_breakables()
	await _frames(0.05)
	w = _real()
	check("reset czysty: bez plam (%d) i pełne HP (%.0f), epoka rośnie (maska widoku 3D od zera)" % [int(w.splat_total), float(w.hp)],
		int(w.splat_total) == 0 and (w.splats as PackedFloat32Array).is_empty() and float(w.hp) == 120.0 and int(w.damage_epoch) > 0)
	# punkt kontrolny z rozbitą ścianą
	level.break_wall("BrickWall1")
	await _frames(0.1)
	level.save_breakables_checkpoint()
	level.reset_breakables()
	await _frames(0.1)
	var back := _real() != null
	level.reset_breakables(level.breakables_checkpoint())
	await _frames(0.1)
	check("punkt kontrolny: rozbita przy przebudzeniu zostaje rozbita (po czystym resecie stała: %s), nawigacja = pełna budowa" % str(back),
		back and _real() == null and level._opened_walls.has("BrickWall1") and _brick_cells() == 0 and level.nav_diff_vs_full() == "")
	# rozbicie i odbudowa w jednej klatce: nowa ściana dostaje własną nazwę
	level.reset_breakables()
	await _frames(0.1)
	level.break_wall("BrickWall1")
	level.reset_breakables()
	await _frames(0.1)
	check("ta sama klatka: rozbita i odbudowana ściana ma nazwę BrickWall1 (dzieci: %s)" % str(level.get_children().filter(func(c: Node) -> bool: return String(c.name).contains("BrickWall")).map(func(c: Node) -> String: return String(c.name))),
		_real() != null and _cells_solid())
	# restart misji (wipe): rozbita ściana wraca
	level.break_wall("BrickWall1")
	await _frames(0.1)
	main._restart_mission(false)
	await _frames(0.5)
	check("wipe (main._restart_mission): rozbita ściana znów stoi, kafle bryłą, pusty otwór wolny", _real() != null and _cells_solid() and _only_start_open(level._opened_walls))

# ---------------------------------------------------------------- 6. rozpad na bryły

func _fracture() -> void:
	var path := Level3D.MODEL_DIR + "fracture_brick.glb"
	var meshes: Array = []
	var inner := 0
	var inside := true
	if ResourceLoader.exists(path):
		var inst := (load(path) as PackedScene).instantiate()
		for n in inst.find_children("chunk_*", "MeshInstance3D", true, false):
			var msh := (n as MeshInstance3D).mesh
			meshes.append(msh)
			var box: AABB = (n as Node3D).transform * msh.get_aabb()
			inside = inside and AABB(Vector3(-0.501, -0.501, -0.501), Vector3(1.002, 1.002, 1.002)).encloses(box)
			for si in msh.get_surface_count():
				var m := msh.surface_get_material(si)
				if m != null and String(m.resource_name) == "inner":
					inner += 1
					break
		inst.free()
	check("pre-fraktura cegły: %d brył (plan 6–14), każda z przekrojem (%d), wszystkie w kostce 1 m (%s)" % [meshes.size(), inner, str(inside)],
		meshes.size() >= 6 and meshes.size() <= 14 and inner == meshes.size() and inside)
	var w := _wall("DWall5", 40.0)
	await _frames(0.1)
	var a: Array = w.chunk_plan(123)
	var rc: Rect2 = w.hit_rect()
	var in_rect := true
	for ch in a:
		in_rect = in_rect and rc.grow(1.0).has_point(ch[0])
	check("plan brył: %d brył cegły w obrysie ściany, to samo ziarno = ten sam plan (każdy peer), inne ziarno = inny" % a.size(),
		a.size() == int(Breakable.MATERIALS["brick"]["chunks"]) and in_rect and str(a) == str(w.chunk_plan(123)) and str(a) != str(w.chunk_plan(124)))
	var before := Vfx._debris.filter(func(x: Variant) -> bool: return is_instance_valid(x)).size()
	var pick: RefCounted = Weapons.def(Weapons.KILOF)
	for i in 3:
		_hit(w, Weapons.KILOF, pick.damage, "melee", w.call("body_center"))
	await _frames(0.15)
	var after := Vfx._debris.filter(func(x: Variant) -> bool: return is_instance_valid(x)).size()
	var want := int(Breakable.MATERIALS["brick"]["chunks"]) + int(Breakable.MATERIALS["brick"]["chips"])
	check("rozbicie: %d nowych odłamków (bryły + drobne, %d oczekiwanych, limit %d)" % [after - before, want, Vfx.MAX_DEBRIS],
		after - before == mini(want, Vfx.MAX_DEBRIS - before))
	level._opened_walls.erase("DWall5")

# ---------------------------------------------------------------- 7. rzut mapy w HUD

func _minimap() -> void:
	var mm: Node = MiniMap.new()
	add_child(mm)
	mm._lvl = level
	mm._build(true)
	var ok := true
	var steps := 0
	for st in ["break", "reset"]:
		if st == "break":
			level.break_wall("BrickWall1")
		else:
			level.reset_breakables()
		await _frames(0.1)
		mm._repaint_walls(level._wall_cells)
		var part: Image = (mm._base as Image).duplicate()
		mm._build(false)
		ok = ok and part.get_data() == (mm._base as Image).get_data()
		steps += 1
	check("rzut mapy: po rozbiciu i odbudowie przemalowane kafle ściany = pełna budowa obrazu (%d kroki)" % steps, ok and steps == 2)
	mm.queue_free()

# ---------------------------------------------------------------- 8. skrzynia (D1)

var _crate_n := 0

func _crate(at: Vector2, kind := "crate") -> RigidBody2D:
	_crate_n += 1
	var pr: RigidBody2D = Prop.new()
	pr.kind = kind
	pr.name = "TCrate%d" % _crate_n
	level.add_child(pr)
	pr.global_position = at
	pr.freeze = true                                       # bez fizyki: liczą się obrażenia, łup i efekty
	return pr

func _bullet(c: Node2D, amount: float, type := "bullet") -> void:
	Combat.apply(c, Combat.make_info(Weapons.KILOF, amount, c.global_position + Vector2(-6, -7), Vector2.RIGHT, 1, type))

func _items_since(serial: int) -> Array:
	var out: Array = []
	for i in range(serial + 1, int(level._pickup_serial) + 1):
		var it := level.get_node_or_null("Item%d" % i)
		if it != null and not it.is_queued_for_deletion():
			out.append(it)
	return out

func _crates() -> void:
	var pieces := 0
	var cut := 0
	var path := Level3D.MODEL_DIR + "fracture_planks.glb"
	if ResourceLoader.exists(path):
		var inst := (load(path) as PackedScene).instantiate()
		for nd in inst.find_children("chunk_*", "MeshInstance3D", true, false):
			var msh := (nd as MeshInstance3D).mesh
			var aabb := msh.get_aabb()
			pieces += 1
			for si in msh.get_surface_count():
				var m := msh.surface_get_material(si)
				if m != null and String(m.resource_name) == "inner" and aabb.size.x > 2.0 * maxf(aabb.size.y, aabb.size.z):
					cut += 1
					break
		inst.free()
	check("pre-fraktura desek: %d drzazg, wydłużone (dłuższe niż 2× szerokość) i z przełomem: %d" % [pieces, cut], pieces >= 3 and cut == pieces)
	var base := player.global_position + Vector2(0, -3000)        # z dala od gracza i ścian (wybuch beczki rani w promieniu)
	var c := _crate(base)
	await _frames(0.05)
	check("skrzynia: %.0f HP (pistolet 8 → pięć trafień)" % float(c.hp), float(c.hp) == Prop.CRATE_HP)
	for i in 4:
		_bullet(c, 8.0)
	_bullet(c, 20.0, "fire")
	check("skrzynia: cztery pociski i płomień — stoi (%.0f HP)" % float(c.hp), not c.exploded and float(c.hp) == Prop.CRATE_HP - 32.0)
	var a: Array = c.chunk_plan(77, 1.0)
	check("drzazgi: plan %d brył z ziarna (ten sam u każdego peera), lecą od uderzenia" % a.size(),
		a.size() == Prop.CRATE_CHUNKS and str(a) == str(c.chunk_plan(77, 1.0)) and str(a) != str(c.chunk_plan(78, 1.0))
		and float(a.reduce(func(acc: float, ch: Array) -> float: return acc + (ch[1] as Vector2).x, 0.0)) > 0.0)
	var noise0 := float(NoiseMgr.level)
	var old := {}
	for d in Vfx._debris:
		if is_instance_valid(d):
			old[(d as Object).get_instance_id()] = true
	var serial := int(level._pickup_serial)
	_bullet(c, 8.0)
	await _frames(0.1)
	var fresh := Vfx._debris.filter(func(x: Variant) -> bool: return is_instance_valid(x) and not old.has((x as Object).get_instance_id())).size()
	check("skrzynia: piąty pocisk — pęka (znika, bez kolizji), %d nowych odłamków (drzazgi + wióry), hałas %.1f → %.1f" % [fresh, noise0, float(NoiseMgr.level)],
		c.exploded and not c.visible and c.collision_layer == 0 and fresh == Prop.CRATE_CHUNKS + Prop.CRATE_CHIPS and float(NoiseMgr.level) > noise0)
	for it in _items_since(serial):
		it.queue_free()
	c.reset_enemy()
	await _frames(0.1)
	check("skrzynia po wipe'ie: wraca cała (%.0f HP, widoczna, kolizja)" % float(c.hp),
		not c.exploded and c.visible and c.collision_layer == Layers.OBJECT and float(c.hp) == Prop.CRATE_HP)
	c.queue_free()
	# łup: 40 skrzyń z ustalonym ziarnem losowania
	seed(87)
	var n := 40
	var scrap := 0
	var scrap_bad := 0
	var batteries := 0
	serial = int(level._pickup_serial)
	for i in n:
		var ci := _crate(base + Vector2(200.0 + 120.0 * i, 0.0))
		ci.shatter()
	await _frames(0.1)
	for it in _items_since(serial):
		if String(it.kind) == "scrap":
			scrap += 1
			scrap_bad += 0 if int(it.rounds) >= 1 and int(it.rounds) <= 2 else 1
		elif String(it.kind) == "battery":
			batteries += 1
		it.queue_free()
	var p_scrap := minf(1.0, Prop.CRATE_SCRAP * Difficulty.m("drops"))
	if Scrap.enabled():
		check("łup: złom z %d / %d skrzyń (szansa %.2f), po 1–2 sztuki; bateria z %d" % [scrap, n, p_scrap, batteries],
			absf(float(scrap) / n - p_scrap) < 0.2 and scrap_bad == 0 and batteries <= n / 5)
	else:
		info("łup: złom wyłączony w tym trybie (Scrap.enabled = false) — baterii %d / %d" % [batteries, n])
	NightShift.active = true
	serial = int(level._pickup_serial)
	for i in 10:
		_crate(base + Vector2(200.0 + 120.0 * i, 200.0)).shatter()
	await _frames(0.1)
	NightShift.active = false
	check("łup: Nocny Dyżur — nic ze skrzyń (%d przedmiotów)" % _items_since(serial).size(), _items_since(serial).is_empty())
	# wybuch beczki
	var bp := base + Vector2(-600.0, 0.0)
	var barrel := _crate(bp, "barrel")
	var near := _crate(bp + Vector2(20.0, 0.0))
	var far := _crate(bp + Vector2(-52.0, 0.0))
	await _frames(0.05)
	var at0 := barrel.global_position
	barrel.explode()
	await _frames(0.1)
	check("wybuch beczki: skrzynia 20 px obok pęka, 52 px dalej tylko odlatuje", near.exploded and not far.exploded)
	await _frames(0.05)
	check("wrak beczki: zostaje (wreck), bez kolizji, w powietrzu bez podłoża na miejscu wybuchu (%s → %s)" % [at0, barrel.global_position],
		barrel.exploded and barrel.wreck and barrel.collision_layer == 0 and barrel.global_position.distance_to(at0) < 1.0)
	barrel.reset_enemy()
	await _frames(0.1)
	check("wrak beczki po wipe'ie: cała beczka wraca (bez wraku, widoczna, kolizja)",
		not barrel.exploded and not barrel.wreck and barrel.visible and barrel.collision_layer == Layers.OBJECT)
	for x in [barrel, near, far]:
		x.queue_free()
	# wrak na podłożu: beczka 40 px nad graczem (bez wybuchu — `_gone` jak u dołączającego bez punktu); gracz nie jest w masce podłoża
	var top := player.global_position + Vector2(0.0, -40.0)
	var floor_hit := level.get_world_2d().direct_space_state.intersect_ray(
		PhysicsRayQueryParameters2D.create(top, top + Vector2(0.0, 320.0), 1 | 16))
	var wb := _crate(top, "barrel")
	await _frames(0.05)
	wb._gone()
	await _frames(0.1)
	var want: Vector2 = floor_hit.get("position", top)
	check("wrak beczki: osiada na podłożu pod sobą (%.0f → %.0f, podłoże %.0f)" % [top.y, wb.global_position.y, want.y],
		wb.wreck and not floor_hit.is_empty() and wb.global_position.distance_to(want) < 1.0 and is_zero_approx(wb.rotation))
	wb._gone_rpc(top + Vector2(0.0, 7.0))
	await _frames(0.1)
	check("wrak beczki u dołączającego: w punkcie od serwera (send_state_to → _gone_rpc)",
		wb.wreck and wb.global_position.distance_to(top + Vector2(0.0, 7.0)) < 1.0)
	wb.queue_free()

# ---------------------------------------------------------------- 9. lampy misji (D1)

func _debris_ids() -> Dictionary:
	var ids := {}
	for d in Vfx._debris:
		if is_instance_valid(d):
			ids[(d as Object).get_instance_id()] = true
	return ids

func _lamps() -> void:
	var lamps := get_tree().get_nodes_in_group("mission_lamps")
	var lamp: Node2D = level.mission_lamp_at(182, 31)           # legowisko Stalkera (numery lamp idą wg x)
	check("lampy misji na 1.2: %d (znacznik I), zapalone, klosz jest celem kul, a ruchu nie zatrzymuje (warstwa SUPPORT)" % lamps.size(),
		lamps.size() == 6 and lamp != null and lamps.all(func(l: Node) -> bool: return l.lit and l._light.enabled)
		and lamp.get_node_or_null("Bulb") != null and int(lamp.get_node("Bulb").collision_layer) == Layers.SUPPORT and Layers.SUPPORT & (Layers.BODY | Layers.WALL) == 0)
	if lamp == null:
		return
	# wysoka hala pompowni: lampy na długich kablach wiszą tam, gdzie ich znacznik, nad głową Rzeźnika z tasakiem (58 px); lampa przy niskim
	# stropie (legowisko) dalej tuż pod nim
	var hang: Array = []
	for cell: Vector2i in [Vector2i(227, 21), Vector2i(236, 21)]:
		var hl: Node2D = level.mission_lamp_at(cell.x, cell.y)
		hang.append(26.0 * 16.0 - hl.bulb_pos().y - lamp.HIT_R if hl != null else -1.0)
	check("lampy pompowni na długich kablach: klosz %s px nad podłogą (pod dachem byłby 148 px), lampa legowiska pod swoim stropem" % str(hang),
		hang.all(func(h: float) -> bool: return h > 58.0 and h < 80.0) and level._is_solid(182, int(lamp.position.y / 16.0) - 1))
	var space := level.get_world_2d().direct_space_state
	var bulb: Vector2 = lamp.bulb_pos()
	var fl := space.intersect_ray(PhysicsRayQueryParameters2D.create(bulb, bulb + Vector2(0.0, 400.0), 1 | 16))
	var feet: Vector2 = fl.get("position", bulb + Vector2(0.0, 48.0))
	player.flashlight = false
	player.global_position = feet + Vector2(0.0, -1.0)
	player.velocity = Vector2.ZERO
	await _frames(0.05)
	var c := player.global_position + Vector2(0.0, -9.0)
	var eye := c + Vector2(-112.0, -11.0)
	if not Combat.clear_line(space, eye, c):
		eye = c + Vector2(112.0, -11.0)
	var seen := Lights.lamp_lit_player(eye, get_tree(), space)
	check("Stalker widzi gracza pod zapaloną lampą (%.1f m od żarówki, oko 7 m obok)" % (c.distance_to(bulb) / Lights.PX_PER_M), seen == player)
	var far := Lights.lamp_lit_player(c + Vector2(0.0, -9.0) + Vector2(Lights.LAMP_STALKER_M * Lights.PX_PER_M + 40.0, 0.0), get_tree(), space)
	check("…ale nie spoza zasięgu Stalkera", far == null)
	level._add_enemy("TMoth", "cma", bulb + Vector2(-60.0, 4.0))
	var moth: Node2D = level.get_node_or_null("TMoth")
	await _frames(0.05)
	check("ćma: śpiącej zapalona lampa nie budzi", moth != null and not moth.active and moth._beh.nearest_light(400.0).get("node") != lamp)
	moth.wake("test")
	var lt: Dictionary = moth._beh.nearest_light(400.0) if moth != null else {}
	check("ćma: zapalona lampa to światło do krążenia (jak płomień)", lt.get("node") == lamp and String(lt.get("kind", "")) == "flare")
	var tr := Combat.trace(space, bulb + Vector2(0.0, 30.0), Vector2.UP, 200.0, 0)
	var hit_bulb := (tr["hits"] as Array).any(func(h: Dictionary) -> bool: return h["collider"] == lamp.get_node("Bulb"))
	check("promień: trafia klosz i leci dalej aż do sufitu (przebicie 0, ściana: %s)" % tr["wall"], hit_bulb and bool(tr["wall"]) and float((tr["end"] as Vector2).y) < bulb.y)
	var old := _debris_ids()
	var res := Combat.apply(lamp.get_node("Bulb"), Combat.make_info(Weapons.KILOF, 8.0, bulb, Vector2.UP, 1, "bullet"))
	await _frames(0.1)
	var shards := Vfx._debris.filter(func(x: Variant) -> bool: return is_instance_valid(x) and not _debris_ids_has(old, x)).size()
	check("kula tłucze lampę: gaśnie (%s), hałas przy żarówce (ostatni hałas %s), %d odłamków szkła, pocisk leci dalej (pass)" % [lamp._light.enabled, NoiseMgr.last_noise_pos, shards],
		not lamp.lit and not lamp._light.enabled and NoiseMgr.last_noise_pos.distance_to(bulb) < 1.0 and shards == lamp.SHARDS and bool(res.get("hit")) and bool(res.get("pass")))
	check("stłuczona: kolejna kula przelatuje bez trafienia", not bool(Combat.apply(lamp.get_node("Bulb"), Combat.make_info(Weapons.KILOF, 8.0, bulb, Vector2.UP, 1, "bullet")).get("hit", false)))
	check("stłuczona: Stalker nie widzi gracza pod nią", Lights.lamp_lit_player(eye, get_tree(), space) == null)
	lt = moth._beh.nearest_light(400.0) if moth != null else {}
	check("stłuczona: ćma jej nie widzi", lt.get("node") != lamp)
	level.reset_breakables()
	await _frames(0.05)
	check("reset (wipe / punkt kontrolny): wszystkie lampy znów świecą", lamps.all(func(l: Node) -> bool: return l.lit and l._light.enabled))
	Combat.explode(get_tree(), bulb + Vector2(20.0, 10.0), 48.0, 30.0, 1, Weapons.KILOF, true)
	await _frames(0.05)
	check("wybuch obok tłucze lampę", not lamp.lit)
	level.reset_breakables()
	await _frames(0.05)
	old = _debris_ids()
	lamp._break_rpc(false)
	await _frames(0.05)
	check("dołączający (send_state_to → _break_rpc bez efektów): stłuczona, bez odłamków",
		not lamp.lit and not lamp._light.enabled and Vfx._debris.filter(func(x: Variant) -> bool: return is_instance_valid(x) and not _debris_ids_has(old, x)).is_empty())
	level.reset_breakables()
	if moth != null:
		moth.queue_free()

func _debris_ids_has(ids: Dictionary, x: Variant) -> bool:
	return ids.has((x as Object).get_instance_id())

# ---------------------------------------------------------------- 10. okna (D1)

func _fresh_debris(old: Dictionary) -> int:
	return Vfx._debris.filter(func(x: Variant) -> bool: return is_instance_valid(x) and not _debris_ids_has(old, x)).size()

func _windows() -> void:
	var wins := get_tree().get_nodes_in_group("windows")
	var win: Node2D = level.get_node_or_null("Window1")
	check("okna na 1.2: %d (znacznik |, chata radiowa), całe, 2 kafle" % wins.size(),
		wins.size() == 2 and win != null and wins.all(func(w: Node) -> bool: return w.intact) and int(win.rows) == 2)
	if win == null:
		return
	var space := level.get_world_2d().direct_space_state
	var cell := Vector2i(int(win.global_position.x / 16.0), int(win.global_position.y / 16.0) - 1)
	var mid: Vector2 = win.body_center()
	var pq := PhysicsPointQueryParameters2D.new()
	pq.position = mid
	pq.collision_mask = 177                                    # maska graczy, bota i wrogów
	var blocks := func() -> bool: return space.intersect_point(pq).any(func(h: Dictionary) -> bool: return (h["collider"] as Node).name == "Frame")
	check("rama zatrzymuje ruch (maska postaci), dla nawigacji to bryła", blocks.call() and level._is_solid(cell.x, cell.y))
	var a := mid + Vector2(-40.0, 0.0)
	var b := mid + Vector2(40.0, 0.0)
	check("wzrok i światło przez okno przechodzą (linia bez ściany)", Combat.clear_line(space, a, b))
	var occl := func() -> bool: return not space.intersect_ray(PhysicsRayQueryParameters2D.create(a, b, 1 | 256)).is_empty()
	check("cała szyba tłumi dźwięk: okluzja i siatka dźwięku", occl.call() and level._is_sound_solid(cell.x, cell.y) and not level.sound_grid._open(cell))
	var tr := Combat.trace(space, a, Vector2.RIGHT, 80.0, 0)
	var hit_pane := (tr["hits"] as Array).any(func(h: Dictionary) -> bool: return h["collider"] == win.get_node("Pane"))
	check("promień: trafia szybę i leci dalej (koniec za oknem)", hit_pane and float((tr["end"] as Vector2).x) > mid.x + 20.0)
	var old := _debris_ids()
	var res := Combat.apply(win.get_node("Pane"), Combat.make_info(Weapons.KILOF, 8.0, mid, Vector2.RIGHT, 1, "bullet"))
	await _frames(0.1)
	var shards := _fresh_debris(old)
	check("kula tłucze szybę: %d odłamków, hałas w oknie (ostatni hałas %s), pocisk leci dalej" % [shards, NoiseMgr.last_noise_pos],
		not win.intact and shards == WindowGlass.SHARDS and NoiseMgr.last_noise_pos.distance_to(mid) < 1.0 and bool(res.get("hit")) and bool(res.get("pass")))
	check("stłuczona: dźwięk przechodzi (okluzja, siatka), rama dalej trzyma, nawigacja bez zmian",
		not occl.call() and not level._is_sound_solid(cell.x, cell.y) and level.sound_grid._open(cell) and blocks.call() and level._is_solid(cell.x, cell.y))
	check("stłuczona: kolejna kula bez trafienia", not bool(Combat.apply(win.get_node("Pane"), Combat.make_info(Weapons.KILOF, 8.0, mid, Vector2.RIGHT, 1, "bullet")).get("hit", false)))
	level.reset_breakables()
	await _frames(0.05)
	check("reset (wipe / punkt kontrolny): szyby znów całe, dźwięk znów tłumiony",
		wins.all(func(w: Node) -> bool: return w.intact) and occl.call() and not level.sound_grid._open(cell))
	Combat.explode(get_tree(), mid + Vector2(-30.0, 6.0), 48.0, 30.0, 1, Weapons.KILOF, true)
	await _frames(0.05)
	check("wybuch obok tłucze szybę", not win.intact)
	level.reset_breakables()
	await _frames(0.05)
	var cone := Combat.in_cone(get_tree(), space, mid + Vector2(-14.0, 0.0), Vector2.RIGHT, 24.0, 40.0)
	check("cios: szyba w zasięgu ciosu (in_cone)", cone.has(win))
	level.reset_breakables()
	old = _debris_ids()
	win._break_rpc(0.0)
	await _frames(0.05)
	check("dołączający (send_state_to → _break_rpc bez efektów): stłuczona, bez odłamków", not win.intact and _fresh_debris(old) == 0)
	level.reset_breakables()

# ---------------------------------------------------------------- 11. przegrody D2: kratka i deski

const BASE_C := 94                  ## kolumna środka próbnych desek w tunelu ucieczki 1.2 (płaska podłoga w rzędzie 50, sufit nad rzędem 45)
const BASE_FEET := 51 * 16.0

func _barriers() -> void:
	var space := level.get_world_2d().direct_space_state
	var gr: Node2D = level.get_node_or_null("Grate1")
	check("kratka na 1.2: Grate1 (znacznik +, wnęka przy legowisku Stalkera) w niskim otworze pod nadprożem (B2), %s, %d kafle" % [str(gr.get("mat_id")) if gr else "-", int(gr.get("rows")) if gr else 0],
		gr != null and String(gr.mat_id) == "grate" and int(gr.rows) == 2)
	if gr == null:
		return
	var cell := Vector2i(int(gr.global_position.x / 16.0), int(gr.global_position.y / 16.0) - 1)
	var mid: Vector2 = gr.call("body_center")
	var pq := PhysicsPointQueryParameters2D.new()
	pq.position = mid
	pq.collision_mask = 177
	var blocks := func() -> bool: return space.intersect_point(pq).any(func(h: Dictionary) -> bool: return (h["collider"] as Node).get_parent() == gr)
	check("kratka: zatrzymuje ruch (maska postaci), dla nawigacji bryła", blocks.call() and level._is_solid(cell.x, cell.y))
	var a := mid + Vector2(-40.0, 0.0)
	var b := mid + Vector2(40.0, 0.0)
	var tr := Combat.trace(space, a, Vector2.RIGHT, 80.0, 0)
	check("kratka: wzrok, kule i dźwięk przechodzą (linia, promień, okluzja, siatka dźwięku)",
		Combat.clear_line(space, a, b) and float((tr["end"] as Vector2).x) > mid.x + 20.0
		and space.intersect_ray(PhysicsRayQueryParameters2D.create(a, b, 1 | 256)).is_empty() and not level._is_sound_solid(cell.x, cell.y) and level.sound_grid._open(cell))
	var h0 := float(gr.hp)
	var rb := _hit(gr, Weapons.P64, 20.0, "bullet", mid)
	var rm := _hit(gr, Weapons.MACZETA, Weapons.def(Weapons.MACZETA).world_damage(), "melee", mid)
	check("kratka: kula i maczeta odbijają się bez obrażeń", not bool(rb.get("hit")) and not bool(rm.get("hit")) and float(gr.hp) == h0)
	var swings := 0
	while is_instance_valid(gr) and not gr.is_queued_for_deletion() and swings < 5:
		_hit(gr, Weapons.KILOF, Weapons.def(Weapons.KILOF).damage, "melee", mid)
		swings += 1
	await _frames(0.15)
	check("kratka: kilof rozbija (%d ciosy), przejście otwarte dla nawigacji" % swings,
		swings == 2 and level._opened_walls.has("Grate1") and not level._is_solid(cell.x, cell.y))
	level.reset_breakables()
	await _frames(0.1)
	gr = level.get_node_or_null("Grate1")
	check("kratka: reset wstawia ją z powrotem", gr != null and level._is_solid(cell.x, cell.y))

	# deski: próbne w tunelu (od podłogi do sufitu, 6 kafli); wrogowie mapy z tunelu (para Trzosków) i skrzynie z wcześniejszych prób
	# (fizyczne, spychały Trzoska) nie mieszają się do prób
	for e in get_tree().get_nodes_in_group("enemies"):
		if e != stalker:
			e.queue_free()
	for n in level.get_children():
		if n is RigidBody2D:
			n.queue_free()
	var base := Vector2(BASE_C * 16.0 + 8.0, BASE_FEET)
	_place_player(base + Vector2(-70.0, 0.0))
	var pl := _barrier("DPlanks1", base)
	await _frames(0.1)
	var pm: Vector2 = pl.call("body_center")
	check("deski: zasłaniają wzrok i zatrzymują kule (bryła świata)", not Combat.clear_line(space, pm + Vector2(-30.0, 0.0), pm + Vector2(30.0, 0.0)))
	var rp := _hit(pl, Weapons.P64, 20.0, "bullet", pm)
	check("deski: kula pistoletu rani słabo (20 × 0,5 × przebicie 0,5 → HP %.1f)" % float(pl.hp), bool(rp.get("hit")) and absf(float(pl.hp) - 55.0) < 0.01)
	check("deski: śrut rani", bool(_hit(pl, Weapons.SRUT8, 10.0, "bullet", pm).get("hit")) and float(pl.hp) < 60.0)
	check("deski: pazury (claw) ranią", bool(Combat.apply(pl, {"type": "claw", "amount": 4.0, "pos": pm, "dir": Vector2.RIGHT}).get("hit")))
	pl.queue_free()
	pl = _barrier("DPlanks2", base)
	swings = 0
	while is_instance_valid(pl) and not pl.is_queued_for_deletion() and swings < 5:
		_hit(pl, Weapons.MACZETA, Weapons.def(Weapons.MACZETA).world_damage(), "melee", pm)
		swings += 1
	check("deski: maczeta rozbija (%d ciosy, cicho jak cios)" % swings, swings == 2)
	await _frames(0.15)

	# Trzosek za deskami dobija się do gracza
	pl = _barrier("DPlanks3", base)
	await _frames(0.1)
	var tz := _enemy("trzosek", base + Vector2(44.0, 0.0))
	await _frames(0.2)
	tz.wake()
	tz._lead_at(player.global_position)
	var hp0 := float(pl.hp)
	var bites: Array = []                                            # odstęp od kafla desek w każdym kontakcie (raport Trzosek-AAA L1: zęby na deskach, nie w powietrzu)
	var tz_seq: int = tz.visual_attack_seq
	for i in int(4.0 / get_physics_process_delta_time()):
		await get_tree().physics_frame
		if tz.visual_attack_seq != tz_seq:
			tz_seq = tz.visual_attack_seq
			bites.append(snappedf(tz.global_position.x - base.x - 8.0, 0.1))
	check("Trzosek: ślad za deskami → podchodzi i drapie (HP %.0f → %.0f), zostaje po swojej stronie (x %+.0f)" % [hp0, float(pl.hp) if is_instance_valid(pl) else 0.0, tz.global_position.x - base.x],
		is_instance_valid(pl) and float(pl.hp) <= hp0 - 8.0 and tz.global_position.x > base.x + 8.0 and tz.global_position.x < base.x + 30.0)
	check("Trzosek: gryzie deski z wypadu do nich, potem z tego samego miejsca (odstępy %s px, cel %.1f)" % [str(bites), float(tz._beh.WALL_GAP)],
		bites.size() >= 2 and bites.all(func(g: float) -> bool: return absf(g - float(tz._beh.WALL_GAP)) <= 1.0) and not tz._beh.hopping)
	check("Trzosek: pierwszy drapie wysoko, cios to pazury, nie zęby (`%s`)" % tz.visual_attack_action, tz._beh.boards == 1 and tz.visual_attack_action == "rake" and EnemyDefs.voice("trzosek", tz._beh.contact_voice()).is_empty())
	# raport Trzosek-AAA L10: drugi przy tych samych deskach kopie pod nimi, a tempo jest to samo co dotąd — każdy bije w swoim rytmie
	var tz2 := _enemy("trzosek", base + Vector2(60.0, 0.0))
	await _frames(0.2)
	tz2.wake()
	tz2._lead_at(player.global_position)
	await _frames(1.6)
	var seq0: Array = [tz.visual_attack_seq, tz2.visual_attack_seq]
	var hp1 := float(pl.hp)
	await _frames(3.0)
	var blows: int = tz.visual_attack_seq - seq0[0] + tz2.visual_attack_seq - seq0[1]
	check("Trzosek: dwa przy deskach — role %d i %d, %d ciosy po %.0f (HP %.0f → %.0f)" % [tz._beh.boards, tz2._beh.boards, blows, float(EnemyDefs.DEFS["trzosek"]["claw_barricade"]), hp1, float(pl.hp)],
		tz._beh.boards == 1 and tz2._beh.boards == 2 and tz.visual_attack_seq > seq0[0] and tz2.visual_attack_seq > seq0[1] and absf(hp1 - float(pl.hp) - blows * float(EnemyDefs.DEFS["trzosek"]["claw_barricade"])) < 0.5)
	var info: Dictionary = tz2.view_info()
	var bits: int = tz2._beh.net_bits()
	tz._beh.apply_pose_bits(bits)
	check("Trzosek: rola przy deskach w paczce sieci (%d) i w kontrakcie widoku, lico %.1f px przed nim, poza pasem ofiary" % [tz._beh.boards, float(info.get("wall", 0.0))],
		tz._beh.boards == 2 and int(info.get("boards", 0)) == 2 and absf(float(info.get("wall", 0.0)) - 12.5) <= 1.5 and not bool(info["at_prey"]) and tz2.claw_wall_near(40.0) == pl)
	tz.queue_free()
	await _frames(0.2)
	check("Trzosek: gdy drapiący odejdzie, kopiący zajmuje jego miejsce", tz2._beh.boards == 1)
	tz2.queue_free()
	pl.queue_free()
	await _frames(0.1)
	check("Trzosek: bez desek nie ma roli", not is_instance_valid(tz2) or tz2._beh.boards == 0)

	# szarże: Wołek łamie deski, Rzeźnik odbija się od kratki
	pl = _barrier("DPlanks4", base)
	await _frames(0.1)
	var wk := _enemy("wolek", base + Vector2(150.0, 0.0))
	await _frames(0.3)
	var rz := _enemy("rzeznik", base + Vector2(150.0, -200000.0))
	gr = level.get_node_or_null("Grate1")
	check("szarża: Wołek łamie deski, kratki nie; Rzeźnik zamurowanie i deski, kratki nie",
		wk._beh.charge_through(pl) and not wk._beh.charge_through(gr) and not wk._beh.charge_through(level.get_node_or_null("BrickWall1"))
		and rz._beh.charge_through(pl) and rz._beh.charge_through(level.get_node_or_null("BrickWall1")) and not rz._beh.charge_through(gr))
	rz.queue_free()
	check("szarża: rozbieg Wołka przez deski wolny", wk._beh._run_clear(-1.0, 140.0))
	wk.wake()
	wk._sp = 2
	wk._beh.sp_dir = -1.0
	wk._beh.sp_t = 3.0
	wk.winding = false
	await _frames(1.5)
	check("szarża Wołka łamie deski (Wołek x %+.0f)" % (wk.global_position.x - base.x), not is_instance_valid(pl) or pl.is_queued_for_deletion() or level._opened_walls.has("DPlanks4"))
	wk.queue_free()
	if is_instance_valid(pl):
		pl.queue_free()
	await _frames(0.1)

	# bot rąbie deski razem z dowódcą
	var bot: CharacterBody2D = null
	for p in get_tree().get_nodes_in_group("players"):
		if p.is_bot:
			bot = p
	check("bot w drużynie do testu rąbania", bot != null)
	if bot == null:
		return
	pl = _barrier("DPlanks5", base)
	await _frames(0.1)
	_place_player(base + Vector2(-14.0, 0.0))
	bot.global_position = base + Vector2(-40.0, 0.0)
	bot.velocity = Vector2.ZERO
	player.w_state = WeaponController.State.MELEE
	var chop: Variant = bot.brain._bot_chop_wall(player)
	player.w_state = WeaponController.State.READY
	var idle: Variant = bot.brain._bot_chop_wall(player)
	check("bot: przegroda do rąbania, gdy dowódca rąbie (%s), bez ciosu dowódcy — nic" % str(chop.name if chop else null), chop == pl and idle == null)
	pl.queue_free()
	var g2 := _barrier("DGrate1", base, "grate")
	await _frames(0.1)
	player.w_state = WeaponController.State.MELEE
	var chop_g: Variant = bot.brain._bot_chop_wall(player)
	player.w_state = WeaponController.State.READY
	check("bot: kratkę rąbie kilofem, który ma każdy (B1; broń biała %s)" % Weapons.def(bot.weapons.melee_id).name, chop_g == g2)
	g2.queue_free()
	pl = _barrier("DPlanks6", base)
	await _frames(0.1)
	bot.set_physics_process(true)
	bot.set_process(true)
	var bot_swung := [false]
	var hp_b := float(pl.hp)
	await _frames(3.0, func(_t: float, _dt: float) -> void:
		_place_player(base + Vector2(-14.0, 0.0))
		player.aim_dir = Vector2.RIGHT
		if player.weapons.state != WeaponController.State.MELEE:
			player.weapons.try_melee()
		if bot.weapons.state == WeaponController.State.MELEE:
			bot_swung[0] = true)
	check("bot: dowódca rąbie deski → bot podchodzi i rąbie razem z nim", bot_swung[0])
	bot.set_physics_process(false)
	bot.set_process(false)
	bot.global_position = Vector2(-4000, -4000)
	if is_instance_valid(pl):
		pl.queue_free()
	info("deski po rąbaniu dowódcy z botem: HP %.0f → %.0f" % [hp_b, float(pl.hp) if is_instance_valid(pl) else 0.0])

# ---------------------------------------------------------------- 12. dziury w deskach (D2, PR 2)

## D2, PR 2 — dziury na wylot w deskach: śrut, maczeta i kilof przebijają, kula zostawia przestrzelinę (S1), drapanie nic; przez dziurę widać, świeci latarka,
## leci kula i promień (cios nie sięga), słychać (siatka dźwięku i okluzja); prawdziwy śrut z broni łupie deski; reset zabiera dziury.
func _holes() -> void:
	var space := level.get_world_2d().direct_space_state
	for n in level.get_children():
		if n is RigidBody2D:
			n.queue_free()
	var base := Vector2(BASE_C * 16.0 + 8.0, BASE_FEET)
	_place_player(base + Vector2(-40.0, 0.0))
	player.aim_dir = Vector2.RIGHT
	var pl := _barrier("DHoles1", base, "planks", 2)   # dwa pasy po 30 HP: dziury na jednej wysokości, pas jeszcze stoi (S2)
	await _frames(0.1)
	var hy := base.y - 9.0                           # wysokość latarki gracza (Lights: stopy − 9 px)
	var at := Vector2(base.x, hy)
	_hit(pl, Weapons.P64, 10.0, "bullet", at)
	_hit(pl, Weapons.SRUT8, 2.0, "bullet", at)      # śrut z daleka (słaby — stopień 0): odprysk bez dziury
	_hit(pl, 0, 4.0, "claw", at)
	await _frames(Breakable.SPLAT_GAP + 0.05)
	check("dziury: kula zostawia przestrzelinę (%d, promień %.2f px), słaby śrut i drapanie nie przebijają" % [int(pl.hole_total), float(pl.holes[2]) if pl.holes.size() >= 3 else 0.0],
		int(pl.hole_total) == 1 and pl.hole_at(hy) and is_equal_approx(float(pl.holes[2]), 0.45) and not pl.hole_at(hy + 1.0))
	_hit(pl, Weapons.SRUT8, 10.0, "bullet", at)
	await _frames(Breakable.SPLAT_GAP + 0.05)
	check("dziury: śrut przebija deskę (%d dziury, promień %.1f px), tylko na swojej wysokości" % [int(pl.hole_total), float(pl.holes[5]) if pl.holes.size() >= 6 else 0.0],
		int(pl.hole_total) == 2 and pl.hole_at(hy) and not pl.hole_at(hy - 20.0) and not pl.hole_at(hy + 6.0))
	var a := Vector2(base.x - 40.0, hy)
	var b := Vector2(base.x + 40.0, hy)
	check("dziury: wzrok przez dziurę, obok niej nie", Sight.clear(space, a, b) and not Sight.clear(space, a - Vector2(0.0, 20.0), b - Vector2(0.0, 20.0)))
	check("dziury: cios i płomień przez dziurę nie sięgają (Combat.clear_line)", not Combat.clear_line(space, a, b))
	var tr := Combat.trace(space, a, Vector2.RIGHT, 80.0, 0)
	check("dziury: promień (wiązka, szyna) leci dalej (koniec x %+.0f)" % (float((tr["end"] as Vector2).x) - base.x), float((tr["end"] as Vector2).x) > base.x + 20.0)
	var oq := PhysicsRayQueryParameters2D.create(a, b, 1 | 256)
	check("dziury: okluzja dźwięku przez dziurę słabsza (promień przechodzi)", Sight.first_hit(space, oq).is_empty())
	player.flashlight = true
	var lit: Variant = Lights.flashlight_on(b, get_tree(), space)
	var dark: Variant = Lights.flashlight_on(b - Vector2(0.0, 20.0), get_tree(), space)
	player.flashlight = false
	check("dziury: latarka świeci przez szparę (wróg za deskami ją widzi), obok niej nie", lit == player and dark == null)
	# kula przez dziurę trafia skrzynię za deskami; ta sama kula obok dziury zostaje w desce
	var cr := _crate(Vector2(base.x + 30.0, base.y))
	await _frames(0.1)
	var c0 := float(cr.hp)
	var hp0 := float(pl.hp)
	var miss := Projectile.new()
	miss.launch(Weapons.P64, Vector2(base.x - 30.0, hy - 20.0), Vector2.RIGHT, 1, true)
	get_tree().current_scene.add_child(miss)
	await _frames(0.3)
	var stopped := float(cr.hp) == c0 and float(pl.hp) < hp0               # kula pistoletu rani deskę i w niej zostaje (przebicie 0,5 < 0,8)
	var shot := Projectile.new()
	shot.launch(Weapons.P64, Vector2(base.x - 30.0, hy), Vector2.RIGHT, 1, true)
	get_tree().current_scene.add_child(shot)
	await _frames(0.3)
	check("dziury: kula obok dziury zostaje w desce (%s), przez dziurę trafia skrzynię za deskami (HP %.0f → %.0f)" % [str(stopped), c0, float(cr.hp) if is_instance_valid(cr) else 0.0],
		stopped and is_instance_valid(cr) and float(cr.hp) < c0)
	if is_instance_valid(cr):
		cr.queue_free()
	pl.queue_free()
	await _frames(0.1)

	# prawdziwy śrut z broni (pociski SPREAD-12: 5 × 7, deski zostają): deski tracą HP i dostają dziury; dotąd pociski w ogóle nie raniły przegród
	var p2 := _barrier("DHoles2", base)
	await _frames(0.1)
	var d := Weapons.def(Weapons.SPREAD12)
	var muzzle := Vector2(base.x - 40.0, base.y - 30.0)
	for dd in Weapons.pellet_dirs(d, Vector2.RIGHT, 7, 0.0):
		var pr := Projectile.new()
		pr.launch(Weapons.SPREAD12, muzzle, dd, 1, true)
		get_tree().current_scene.add_child(pr)
	await _frames(0.3)
	check("dziury: strzał z SPREAD-12 z bliska łupie deski (HP %.0f) i je przebija (%d dziur)" % [float(p2.hp) if is_instance_valid(p2) else 0.0, int(p2.hole_total) if is_instance_valid(p2) else 0],
		is_instance_valid(p2) and float(p2.hp) < 60.0 and int(p2.hole_total) >= 1)
	if is_instance_valid(p2):
		p2.queue_free()
	var p3 := _barrier("DHoles3", base)
	_hit(p3, Weapons.MACZETA, Weapons.def(Weapons.MACZETA).world_damage(), "melee", Vector2(base.x, base.y - 40.0))
	await _frames(Breakable.SPLAT_GAP + 0.05)
	check("dziury: maczeta wyrąbuje dziurę (%d)" % int(p3.hole_total), int(p3.hole_total) == 1)
	p3.queue_free()
	var g := _barrier("DHoles4", base, "grate")
	_hit(g, Weapons.KILOF, 30.0, "melee", Vector2(base.x, base.y - 40.0))
	await _frames(Breakable.SPLAT_GAP + 0.05)
	check("dziury: kratka ich nie ma (i tak przepuszcza wzrok)", int(g.hole_total) == 0)
	g.queue_free()
	await _frames(0.1)

	# deski na mapie 1.2 (schowek w zachodnim szybie, kol. 158): dziura otwiera kafel siatki dźwięku, reset go zamyka. Nazwy przegród idą od lewej,
	# a od D1 „Drabiny” (MAPS_PLAN.md §4) pierwsze deski stoją w studni stacji (kol. 66) — szukamy po kolumnie, nie po numerze.
	var stash_name := _planks_at_col(158)
	var mp: Node2D = level.get_node_or_null(stash_name)
	check("deski na 1.2: %s (schowek w ścianie zachodniego szybu), %d kafle" % [stash_name, int(mp.get("rows")) if mp else 0], mp != null and int(mp.rows) == 3)
	if mp == null:
		return
	var col := int(mp.global_position.x / 16.0)
	var row := int(mp.global_position.y / 16.0) - 2                   # środkowy kafel przegrody
	var cell := Vector2i(col, row)
	var before: bool = level._is_sound_solid(col, row) and not level.sound_grid._open(cell)
	_hit(mp, Weapons.SRUT8, 10.0, "bullet", Vector2(mp.global_position.x, row * 16.0 + 8.0))
	await _frames(Breakable.SPLAT_GAP + 0.05)
	check("deski na 1.2: dziura otwiera tylko swój kafel siatki dźwięku (przed %s, po %s, wyżej %s)" % [str(before), str(not level._is_sound_solid(col, row)), str(level._is_sound_solid(col, row - 1))],
		before and not level._is_sound_solid(col, row) and level.sound_grid._open(cell) and level._is_sound_solid(col, row - 1))
	level.reset_breakables()
	await _frames(0.1)
	mp = level.get_node_or_null(stash_name)
	check("deski na 1.2: reset zabiera dziury i zamyka kafel dźwięku", mp != null and int(mp.hole_total) == 0 and level._is_sound_solid(col, row) and not level.sound_grid._open(cell))

## Dolny kafel przegrody mapy (`wall_def`): tu patrzymy, czy przejście jest zamknięte.
func _foot_cell(wd: Dictionary) -> Vector2i:
	return Vector2i((wd.get("cells", [Vector2i(-1, -1)]) as Array)[0]) if not wd.is_empty() else Vector2i(-1, -1)

## Gracz z dala od próby: nad skałą, poza wzrokiem i słuchem wrogów.
func _away() -> void:
	_place_player(Vector2(24.0, -2000.0))

## Nazwa przegrody z deskami (`PlanksN`) stojącej w kolumnie `col` bieżącej mapy ("" gdy brak).
func _planks_at_col(col: int) -> String:
	for c in level.get_children():
		if String(c.name).begins_with("Planks") and c is Node2D and int((c as Node2D).global_position.x / 16.0) == col:
			return String(c.name)
	return ""

## D2b — barykadowanie: pusty otwór `:` na t_mine (niskie przejście, 3 kafle), deski ze skrzyń, złom z łupu bez desek, trzymanie [E]
## ~2 s na deskę (serwer: zasięg, koszt, hałas), komplet 3 desek, nadłamana deska się liczy, wróg w otworze blokuje, gracz w otworze
## wypchnięty na bliższą stronę, reset (wipe) i punkt kontrolny bossa, Stalker rozbija barykadę na jedynej drodze do hałasu.
func _barricade() -> void:
	var on := "Opening1"
	var wd: Dictionary = level.wall_def(on)
	var cell := _foot_cell(wd)
	var spot: Node2D = level.get_node_or_null("Nail_" + on)
	check("pusty otwór na t_mine: %s (znacznik :), %d kafle, na starcie wolny (bez węzła, nawigacja przechodzi), miejsce przybijania %s" % [on, int(wd.get("rows", 0)), str(spot != null)],
		not wd.is_empty() and int(wd["rows"]) == 3 and level._opened_walls.has(on) and level.get_node_or_null(on) == null
		and not level._wall_cells.has(cell) and spot != null and level.boards_of(on) == 0)
	if wd.is_empty() or spot == null:
		return
	var feet: Vector2 = wd["pos"]
	var pid := int(String(player.name))
	level.plank_stock = 0
	Scrap.loot = 0
	check("bez desek i złomu nie da się (%s)" % level.nail_reason(on), level.nail_reason(on) == "nomat")
	var cr := _crate(feet + Vector2(60, 0))
	await _frames(0.1)
	cr.shatter()
	await _frames(0.1)
	var got := int(level.plank_stock)
	check("rozbita skrzynia: %d deski do zapasu drużyny" % got, got >= 1 and got <= 2)

	# trzymanie [E]: deska co ~2 s; pierwsza z zapasu, kolejne za złom z łupu
	level.plank_stock = 1
	Scrap.loot = 4
	_place_player(feet + Vector2(-20, 0))
	await _frames(0.2)
	var ns0 := int(NoiseMgr.noise_serial)
	spot.force_worker(pid, true)
	await _frames(1.0)
	var mid := float(spot.progress)
	var knocks := int(NoiseMgr.noise_serial) - ns0
	await _frames(1.15)
	var at: Vector2 = NoiseMgr.last_noise_pos
	check("trzymanie [E]: po 1 s połowa deski (%.2f), po ~2 s jedna deska (%d), otwór znów przegrodą dla nawigacji, deska z zapasu (zostało %d), stukanie to hałas (%d zgłoszeń w 1 s, źródło %.0f px od otworu)" % [mid, level.boards_of(on), int(level.plank_stock), knocks, at.distance_to(feet)],
		mid > 0.4 and mid < 0.6 and level.boards_of(on) == 1 and level._wall_cells.has(cell) and int(level.plank_stock) == 0 and knocks >= 3 and at.distance_to(feet) < 32.0)
	await _frames(0.3)
	check("zmiana materiału zatrzymuje serię bez wydania złomu", spot._workers.is_empty() and float(spot.progress) == 0.0 and int(Scrap.loot) == 2 * level.NAIL_SCRAP)
	check("drugi gracz nie może zużyć złomu po utracie ostatniej deski", level.nail_board(on, 0) == "cost_changed" and level.boards_of(on) == 1)
	spot.force_worker(pid, false)
	spot.force_worker(pid, true)
	await _frames(4.3)
	var w: Node2D = level.get_node_or_null(on)
	check("po potwierdzeniu złomu: komplet %d desek (%.0f HP), druga i trzecia za %d złomu każda (łup %d), więcej się nie da (%s), postęp stoi (%.2f)" % [level.boards_of(on), float(w.hp) if w else 0.0, int(level.NAIL_SCRAP), int(Scrap.loot), level.nail_reason(on), float(spot.progress)],
		level.boards_of(on) == 3 and w != null and is_equal_approx(float(w.hp), 60.0) and int(Scrap.loot) == 0 and level.nail_reason(on) == "full" and float(spot.progress) == 0.0)
	spot.force_worker(pid, false)
	await _frames(0.1)
	_place_player(feet + Vector2(-60, 0))
	level.plank_stock = 1
	_hit(w, 0, 25.0, "claw", feet + Vector2(-8.0, -24.0))
	await _frames(Breakable.SPLAT_GAP + 0.05)
	spot.force_worker(pid, true)
	await _frames(0.3)
	check("gracz za daleko (%s): serwer nie przybija (postęp %.2f, desek %d)" % [level.nail_reason(on), float(spot.progress), level.boards_of(on)], float(spot.progress) == 0.0 and level.boards_of(on) == 2)
	spot.force_worker(pid, false)
	level.plank_stock = 0
	check("nadłamana barykada: %.0f HP = %d deski, brak desek (%s)" % [float(w.hp), level.boards_of(on), level.nail_reason(on)], level.boards_of(on) == 2 and level.nail_reason(on) == "nomat")
	level.plank_stock = 1
	check("dobita deską: %s — wraca najniższy pas (pasy %s, %.0f HP: nadłamany zostaje nadłamany), zapas %d, komplet (%s)" % [level.nail_board(on), str(w.bands), float(w.hp), int(level.plank_stock), level.nail_reason(on)],
		is_equal_approx(float(w.hp), 55.0) and int(w.band_mask()) == 7 and int(level.plank_stock) == 0 and level.nail_reason(on) == "full")

	# wipe i punkt kontrolny bossa
	_hit(w, 0, 25.0, "claw", feet + Vector2(-8.0, -24.0))
	await _frames(Breakable.SPLAT_GAP + 0.05)
	level.plank_stock = 3
	var st: Dictionary = level.breakables_state()
	level.reset_breakables()
	await _frames(0.1)
	check("wipe: otwór znów wolny (nawigacja przechodzi), zapas desek przepada (%d)" % int(level.plank_stock),
		level._opened_walls.has(on) and level.get_node_or_null(on) == null and not level._wall_cells.has(cell) and int(level.plank_stock) == 0)
	level.reset_breakables(st)
	await _frames(0.1)
	w = level.get_node_or_null(on)
	check("punkt kontrolny bossa: barykada z %d deskami (pasy %s, %.0f HP) i zapas %d wracają" % [level.boards_of(on), str(w.bands) if w else "-", float(w.hp) if w else 0.0, int(level.plank_stock)],
		level.boards_of(on) == 2 and w != null and is_equal_approx(float(w.hp), 30.0) and int(w.band_mask()) == 5 and int(level.plank_stock) == 3 and level._wall_cells.has(cell))
	level.reset_breakables()
	await _frames(0.1)

	# wróg w otworze blokuje; gracz w otworze wypchnięty na bliższą stronę
	level.plank_stock = 2
	var tz := _enemy("trzosek", feet + Vector2(0, -1))
	var blocked := String(level.nail_reason(on))
	tz.queue_free()
	await _frames(0.1)
	check("wróg w otworze: nie da się go zabić (%s), po nim znów można (%s)" % [blocked, level.nail_reason(on)], blocked == "blocked" and level.nail_reason(on) == "ok")
	_place_player(feet + Vector2(3, 0))
	await _frames(0.05)
	var why := String(level.nail_board(on))
	check("gracz w otworze: deska przybita (%s), gracz wypchnięty na bliższą stronę (x %+.0f)" % [why, player.global_position.x - feet.x], why == "ok" and player.global_position.x > feet.x + 8.0)
	level.reset_breakables()
	await _frames(0.1)

	# Stalker: barykada na jedynej drodze do hałasu — dochodzi i rozbija ją, zamiast czekać pod nią
	level.plank_stock = 3
	for k in 3:
		level.nail_board(on)
	_away()
	var goal := feet + Vector2(120, 0)
	var s: CharacterBody2D = await _smasher(feet + Vector2(-160, 0))
	check("pełna barykada zamyka jedyną drogę z korytarza na wschód (%d deski, ścieżka %d punktów)" % [level.boards_of(on), (level.nav.find_path(s.global_position, goal) as Array).size()],
		level.boards_of(on) == 3 and (level.nav.find_path(s.global_position, goal) as Array).is_empty())
	var run := await _smash_run(s, on, goal, feet.x + 40.0)
	var tb := float(run["broke"])
	check("Stalker rozbija barykadę na drodze do hałasu po %.1f s (dojście + 3 ciosy — sekundy, nie azyl) i idzie dalej (x %+.0f)" % [tb, s.global_position.x - feet.x],
		tb >= 2.5 and tb <= 8.0 and s.global_position.x > feet.x + 40.0)
	check("barykada w stanie SMASH: %s, smash_seq %d na %d ciosów, wyprzedzenie %s s (cel %.2f)" % [run["smash"], (run["swing"] as Array).size(), (run["hit"] as Array).size(),
		str(run["lead"]), StalkerScript.SMASH_LEAD], bool(run["smash"]) and (run["swing"] as Array).size() == (run["hit"] as Array).size() and _led(run["lead"]))
	var hold := tb - float(run["stand"])                             # od stanięcia pod deskami do rozbicia: tyle samo co przed ST2c
	var hold_want := StalkerScript.SMASH_FIRST + 2.0 * StalkerScript.SMASH_EVERY
	check("barykada: od stanięcia do rozbicia %.2f s (cel %.2f), ciosy %s (pazury na przemian, ostatni oburącz)" % [hold, hold_want, str(run["move"])],
		absf(hold - hold_want) <= 0.1 and run["move"] == [StalkerScript.Smash.CLAW, StalkerScript.Smash.CLAW, StalkerScript.Smash.BOTH])
	s.queue_free()
	level.reset_breakables()
	await _frames(0.1)

	# wybuch w trakcie zamachu rzuca go na kolana (ST3.5): potem zamach idzie od nowa — cios nie pada znikąd, a ogień kupuje najwyżej tyle
	level.plank_stock = 3
	for k in 3:
		level.nail_board(on)
	s = await _smasher(feet + Vector2(-60, 0))
	run = await _smash_run(s, on, goal, feet.x + 40.0, 0.15)
	var late := float(run["broke"]) - float(run["stand"]) - hold
	var late_want := 0.15 + float(StalkerScript.COWER_TIME)
	check("wybuch %.2f s po zamachu: przerwany bez ciosu, potem od nowa (zamachów %d na %d ciosów, wyprzedzenie %s s), rozbicie %.2f s później (cel %.2f)" % [
		float(run["shot"]) - float((run["swing"] as Array)[0]) if not (run["swing"] as Array).is_empty() else -1.0, (run["swing"] as Array).size(), (run["hit"] as Array).size(),
		str(run["lead"]), late, late_want], float(run["shot"]) > 0.0 and (run["swing"] as Array).size() == (run["hit"] as Array).size() + 1 and _led(run["lead"]) and absf(late - late_want) <= 0.06)
	s.queue_free()
	NoiseMgr.level = 0.0
	level.reset_breakables()
	await _frames(0.1)

## Stalker do prób rozbijania w punkcie `at` (własny egzemplarz — ten z mapy jest zdjęty na czas testu). Budzi się tam, gdzie stoi
## (`lair_on = false`), a nie w kryjówce poza kadrem (ST2b).
func _smasher(at: Vector2) -> CharacterBody2D:
	var s: CharacterBody2D = level.STALKER_SCENE.instantiate()
	s.name = "TStalker%d" % Time.get_ticks_usec()
	s.position = at
	s.lair_on = false
	level.add_child(s)
	await _frames(0.1)
	return s

## Przebieg rozbijania klatka po klatce (STALKER_PLAN.md ST0.2, ST2.6), do przejścia za `past_x` albo 10 s: chwila stanięcia pod przegrodą
## `wname` (`stand`), zamachy widoku (`swing` = `smash_seq`) z rodzajem ciosu (`move`), ciosy serwera (`hit`), ich odstęp od ostatniego
## zamachu (`lead`) i rozbicie (`broke`). `shot_after` ≥ 0: tyle sekund po pierwszym zamachu dostaje wybuchem (`shot`) — pełny kubełek równowagi.
func _smash_run(s: CharacterBody2D, wname: String, goal: Vector2, past_x: float, shot_after := -1.0) -> Dictionary:
	var out := {"stand": -1.0, "broke": -1.0, "shot": -1.0, "swing": [], "move": [], "hit": [], "lead": [], "smash": false}
	var rc: Rect2 = (level.get_node(wname) as Node2D).call("hit_rect")
	var stand_x := rc.position.x - StalkerScript.SMASH_STAND
	s.awake = true
	s.target_pos = goal
	s._seen_serial = NoiseMgr.noise_serial
	var t := 0.0
	while t < 10.0 and s.global_position.x <= past_x:
		NoiseMgr.level = maxf(float(NoiseMgr.level), 70.0)          # poluje dalej (nie zasypia)
		var seq_was: int = s.smash_seq
		var hits_was: int = s.smash_hits
		await get_tree().physics_frame
		t += 1.0 / float(Engine.physics_ticks_per_second)
		var swings: Array = out["swing"]
		if int(s.smash_seq) != seq_was:
			swings.append(t)
			(out["move"] as Array).append(int(s.smash_move))
		if int(s.smash_hits) != hits_was:
			(out["hit"] as Array).append(t)
			(out["lead"] as Array).append(snappedf(t - float(swings[-1]), 0.01) if not swings.is_empty() else -1.0)
		if float(out["stand"]) < 0.0 and absf(s.global_position.x - stand_x) <= 0.5:
			out["stand"] = t
		if float(out["broke"]) < 0.0 and level._opened_walls.has(wname):
			out["broke"] = t
		out["smash"] = bool(out["smash"]) or int(s.st) == StalkerScript.St.SMASH
		if shot_after >= 0.0 and float(out["shot"]) < 0.0 and not swings.is_empty() and t - float(swings[0]) >= shot_after:
			out["shot"] = t
			s.take_hit({"type": "blast", "amount": 60.0, "pos": s.global_position + Vector2(-4, -30), "dir": Vector2.RIGHT})
	return out

## Każdy cios ma zamach SMASH_LEAD s wcześniej (± klatka).
func _led(leads: Array) -> bool:
	return not leads.is_empty() and leads.all(func(v: float) -> bool: return absf(v - StalkerScript.SMASH_LEAD) <= 0.02)

# ---------------------------------------------------------------- 14. zawał (D3)

func _cave_path_through(a: Vector2, b: Vector2, rc: Rect2) -> bool:
	var path: Array = level.nav.find_path(a, b)
	var band := rc.grow_individual(0.0, 0.0, 0.0, 4.0)
	for i in path.size():
		var p: Vector2 = path[i]["pos"]
		if band.has_point(p):
			return true
		if i > 0:                                     # krok przez strefę (węzły grafu bywają rzadsze niż kafle)
			var q: Vector2 = path[i - 1]["pos"]
			var inside_y := p.y >= band.position.y and p.y <= band.end.y and q.y >= band.position.y and q.y <= band.end.y
			if inside_y and minf(p.x, q.x) < band.position.x and maxf(p.x, q.x) > band.end.x:
				return true
	return false

## Lista rozbitych / wolnych przegród zawiera tylko te, które są wolne od startu mapy. Na 1.2 to dwoje drzwi wyważonych na starcie (`DOORS`
## z `"start": "broken"`, W2): wschodnia brama hali stacji i zachodnia pompowni; pustych otworów „:” i stref zawału „^” ta mapa nie ma.
func _only_start_open(arr: Variant) -> bool:
	var a := Array(arr)
	a.sort()
	return a == ["Door2", "Door3"]

## Pusty otwór `:` i zawał sprawdzamy na mapie testowej t_mine (niskie przejście pod skałą); potem z powrotem 1.2 bez wrogów i Stalkera.
func _mine() -> void:
	level.load_map("t_mine")
	await _frames(0.3)
	_isolate()
	check("mapa testowa zawału: %s, stempli %d" % [level.map_id, level.supports_total()], level.map_id == "t_mine" and level.supports_total() == 1)
	await _barricade()
	await _opening_bands()
	await _opening_smash()
	await _cave_body()
	await _support_blast()
	level.load_map("z1_m2")
	await _frames(0.3)
	_isolate()
	var st: Node = level.get_node_or_null("Stalker")
	if st != null:
		st.queue_free()
	await _frames(0.1)

func _cave_body() -> void:
	var sb: Node2D = level.get_node_or_null("Support1")
	var sd: Dictionary = level.support_def("Support1")
	var zn := String(sd.get("wall", ""))
	var wd: Dictionary = level.wall_def(zn)
	var cells: Array = wd.get("cells", [])
	check("stempel na t_mine: Support1 trzyma %s (stempli %d), strefa na starcie wolna (bez węzła, kafle wolne)" % [zn, level.supports_total()],
		sb != null and zn == "Rubble1" and level.supports_total() == 1 and level._opened_walls.has(zn) and level.get_node_or_null(zn) == null
		and not cells.is_empty() and not level._wall_cells.has(cells[0]))
	if sb == null or wd.is_empty() or cells.is_empty():
		return
	var cell: Vector2i = cells[0]
	var rc: Rect2 = level.wall_rect(wd)
	var feet: Vector2 = wd["pos"]
	var a := feet + Vector2(-120.0, -2.0)
	var b := feet + Vector2(40.0, -2.0)                 # niskie przejście za strefą, przed ślepą komorą (jedyne wejście przez strefę)
	var space := level.get_world_2d().direct_space_state
	var c: Vector2 = sb.body_center()
	_place_player(feet + Vector2(-260.0, 0.0))
	await _frames(0.1)
	check("przed zawałem droga wiedzie przez strefę", _cave_path_through(a, b, rc))
	var near_support := sb.global_position + Vector2(20.0, -1.0)
	_place_player(near_support)
	check("cały stempel przepuszcza gracza", not player.test_move(player.global_transform, Vector2(-40.0, 0.0)))
	var expected_hint := Actions.fmt(tr("Timber prop · Pass it, then break it with gunfire, pickaxe [{tool}] or explosives to collapse the tunnel"))
	var prop_prompt := func() -> bool: return String(Msg.current(Msg.Ch.ACTION).get("text", "")) == expected_hint
	var old_hints: bool = Settings.hints_on
	Settings.hints_on = false
	await _frames(0.25)
	check("podpowiedź w pasku akcji przy całym stemplu, nawet z wyłączonym samouczkiem", prop_prompt.call())
	Settings.hints_on = old_hints
	_place_player(feet + Vector2(-260.0, 0.0))
	await _frames(0.25)
	check("podpowiedź gaśnie po odejściu od stempla", not prop_prompt.call())

	# trafienia: maczeta odbija się, kula i śrut ranią (pocisk leci dalej), wybuch rani, cios w stożku sięga belki
	var r_blade: Dictionary = _hit(sb, Weapons.MACZETA, 30.0, "melee", c)
	var hp0 := float(sb.hp)
	var tr := Combat.trace(space, c + Vector2(-40.0, 0.0), Vector2.RIGHT, 200.0, 0)
	var beam_hit := (tr["hits"] as Array).any(func(h: Dictionary) -> bool: return h["collider"] == sb.get_node("Beam"))
	var r_bullet: Dictionary = _hit(sb.get_node("Beam"), Weapons.M83, 20.0, "bullet", c)
	var after_bullet := float(sb.hp)
	_hit(sb, Weapons.SPREAD12, 10.0, "bullet", c)
	var after_pellet := float(sb.hp)
	Combat.explode(get_tree(), c + Vector2(-6.0, 4.0), 48.0, 10.0, 1, Weapons.KILOF, true)
	var after_blast := float(sb.hp)
	var cone := Combat.in_cone(get_tree(), space, c + Vector2(-14.0, 0.0), Vector2.RIGHT, 24.0, 40.0)
	check("stempel: maczeta odbija się (zadane %.0f, HP %.0f), promień kuli trafia belkę i leci dalej (%s), kula %.0f → %.0f (pass %s), śrut → %.0f, wybuch → %.0f, cios w stożku sięga belki (%s)" % [float(r_blade.get("dealt", -1.0)), hp0, str(beam_hit), hp0, after_bullet, str(r_bullet.get("pass")), after_pellet, after_blast, str(cone.has(sb))],
		float(r_blade.get("dealt", -1.0)) == 0.0 and hp0 == 80.0 and beam_hit and after_bullet == 60.0 and bool(r_bullet.get("pass", false))
		and after_pellet == 50.0 and after_blast < after_pellet and cone.has(sb))
	await _frames(0.1)

	# złamanie kilofem; w czasie trzeszczenia do strefy wchodzą wróg, Stalker i gracz
	var ns0 := int(NoiseMgr.noise_serial)
	var picks := 0
	while sb.intact and picks < 6:
		_hit(sb, Weapons.KILOF, Weapons.def(Weapons.KILOF).damage, "melee", c)
		picks += 1
	check("kilof łamie stempel (%d ciosy): kula przez niego przelatuje, złamany u wszystkich (%s), strefa jeszcze wolna (trzeszczy)" % [picks, str(level._supports_down)],
		not sb.intact and level._supports_down.has("Support1") and level._opened_walls.has(zn) and int(sb.get_node("Beam").collision_layer) == 0)
	_place_player(near_support)
	await _frames(0.25)
	check("podpowiedź znika przy złamanym stemplu", not prop_prompt.call())
	_place_player(feet + Vector2(-260.0, 0.0))
	var tz := _enemy("trzosek", feet + Vector2(-2.0, -1.0))
	tz.set_physics_process(false)
	var st: CharacterBody2D = level.STALKER_SCENE.instantiate()
	st.name = "TCaveStalker"
	st.position = feet + Vector2(3.0, -1.0)
	level.add_child(st)
	st.set_physics_process(false)
	_place_player(feet + Vector2(-3.0, -1.0))
	await _frames(level.CAVE_DELAY * 0.5)
	var open_mid := bool(level._opened_walls.has(zn))
	await _frames(level.CAVE_DELAY * 0.5 + 0.15)
	var rw: Node2D = level.get_node_or_null(zn)
	var tz_dead: bool = not is_instance_valid(tz) or tz.is_queued_for_deletion() or tz.get("dead") == true or float(tz.get("hp")) <= 0.0
	check("po %.1f s strefa się zawala (w połowie wolna: %s): gruz %s %.0f HP, kafle i nawigacja zamknięte, hałas przy strefie (%d zgłoszeń)" % [level.CAVE_DELAY, str(open_mid), str(rw.get("mat_id")) if rw else "-", float(rw.get("hp")) if rw else 0.0, int(NoiseMgr.noise_serial) - ns0],
		open_mid and rw != null and String(rw.get("mat_id")) == "rubble" and float(rw.get("hp")) == 200.0 and level._wall_cells.has(cell)
		and not _cave_path_through(a, b, rc) and int(NoiseMgr.noise_serial) > ns0 and NoiseMgr.last_noise_pos.distance_to(rc.get_center()) < 1.0)
	check("zasypani: zwykły wróg ginie (%s), Stalker wypchnięty w prawo (x %+.0f), gracz na bliższą stronę w lewo (x %+.0f)" % [str(tz_dead), st.global_position.x - feet.x, player.global_position.x - feet.x],
		tz_dead and st.global_position.x > rc.end.x and player.global_position.x < rc.position.x)
	st.queue_free()
	if is_instance_valid(tz):
		tz.queue_free()
	if rw == null:
		level.reset_breakables()
		await _frames(0.1)
		return

	# odkopywanie: kula nie rusza gruzu, kilof tak
	_hit(rw, Weapons.M83, 20.0, "bullet", rw.call("body_center"))
	var rhp := float(rw.hp)
	var digs := 0
	while is_instance_valid(rw) and not rw.is_queued_for_deletion() and level._wall_cells.has(cell) and digs < 12:
		_hit(rw, Weapons.KILOF, Weapons.def(Weapons.KILOF).damage, "melee", rw.call("body_center"))
		digs += 1
	await _frames(0.1)
	check("gruz: kula nie rani (%.0f HP), kilof odkopuje w %d ciosów, droga znów przez strefę" % [rhp, digs],
		rhp == 200.0 and digs >= 3 and level._opened_walls.has(zn) and not level._wall_cells.has(cell) and _cave_path_through(a, b, rc))

	# wipe stawia stempel
	level.reset_breakables()
	await _frames(0.1)
	check("wipe: stempel znów cały (%.0f HP), strefa wolna" % float(sb.hp), sb.intact and float(sb.hp) == 80.0 and level._supports_down.is_empty() and level._opened_walls.has(zn))

	# wipe w czasie trzeszczenia odwołuje zawał
	_place_player(feet + Vector2(-260.0, 0.0))
	while sb.intact:
		_hit(sb, Weapons.KILOF, Weapons.def(Weapons.KILOF).damage, "melee", c)
	await _frames(level.CAVE_DELAY * 0.3)
	level.reset_breakables()
	await _frames(level.CAVE_DELAY + 0.2)
	check("wipe w czasie trzeszczenia: zawał odwołany (strefa wolna %s), stempel cały" % str(level._opened_walls.has(zn)),
		level._opened_walls.has(zn) and not level._wall_cells.has(cell) and sb.intact)

	# punkt kontrolny bossa: zawalona strefa i złamany stempel wracają
	while sb.intact:
		_hit(sb, Weapons.KILOF, Weapons.def(Weapons.KILOF).damage, "melee", c)
	await _frames(level.CAVE_DELAY + 0.2)
	var snap: Dictionary = level.breakables_state()
	level.reset_breakables()
	await _frames(0.1)
	var wiped: bool = level._opened_walls.has(zn) and sb.intact
	level.reset_breakables(snap)
	await _frames(0.1)
	check("punkt kontrolny bossa: po wipe'ie wolna (%s), z migawki znów zawalona i stempel złamany" % str(wiped),
		wiped and not level._opened_walls.has(zn) and level._wall_cells.has(cell) and not sb.intact and level._supports_down.has("Support1"))

	# wstrząs finału rozsypuje gruz wszystkich stref
	level._collapse_rpc(level.map_id, [])
	await _frames(0.1)
	check("wstrząs finału: gruz strefy rozsypany (droga powrotna wolna)", level._opened_walls.has(zn) and not level._wall_cells.has(cell))
	level.reset_breakables()
	await _frames(0.1)

## Stempel na t_mine (B0): granat z 2 m nie, z bliska tak, ładunek burzący z 2,5 m tak.
func _support_blast() -> void:
	level.reset_breakables()
	await _frames(0.1)
	var frag: Dictionary = Throwables.KINDS["frag"]
	var fr := float(frag["radius"])
	var sb: Node2D = null
	for s in get_tree().get_nodes_in_group("supports"):
		if s.intact:
			sb = s
	check("stempel na mapie po resecie", sb != null)
	if sb == null:
		return
	var c: Vector2 = sb.body_center()
	var hp0 := float(sb.hp)
	Combat.explode(get_tree(), c + Vector2(-32.0, 0.0), fr, 10.0, 1, Weapons.GNIEW4)
	var far := float(sb.hp)
	Combat.explode(get_tree(), c + Vector2(-6.0, 0.0), fr, 10.0, 1, Weapons.GNIEW4)
	var near := float(sb.hp)
	Combat.explode(get_tree(), c + Vector2(-40.0, 0.0), 80.0, 10.0, 1, Weapons.GNIEW4, true, true)
	var demo := float(sb.hp)
	check("stempel: granat z 2 m nie rani (%.0f → %.0f), z bliska tak (%.0f), ładunek burzący z 2,5 m tak (%.0f)" % [hp0, far, near, demo],
		far == hp0 and near < far and demo < near)
	level.reset_breakables()
	await _frames(0.1)

## Próbna przegroda od podłogi do sufitu tunelu (6 kafli), poza `_wall_cells` — sama mechanika trafień, ruchu i wrogów.
func _barrier(wname: String, feet: Vector2, mat := "planks", rows := 6) -> Node2D:
	var w: Node2D = Breakable.new()
	w.name = wname
	w.mat_id = mat
	w.rows = rows
	w.global_position = feet
	level.add_child(w)
	return w

func _enemy(kind: String, pos: Vector2) -> CharacterBody2D:
	var e := (load("res://scenes/enemy.tscn") as PackedScene).instantiate() as CharacterBody2D
	e.kind = kind
	level.add_child(e)
	e.global_position = pos
	e._home = pos
	e._remote_pos = pos
	e._phys_x = pos.x
	e._last_x = pos.x
	return e

# ---------------------------------------------------------------- 21. drzwi budynków (DESTRUCTION_CONTENT_PLAN.md W1–W2)

const StalkerScript := preload("res://scripts/stalker.gd")
const EnemyDefs := preload("res://scripts/enemy_defs.gd")
const LevelScript := preload("res://scripts/level.gd")

func _gone(w: Variant) -> bool:
	return not is_instance_valid(w) or (w as Node).is_queued_for_deletion() or float((w as Node).get("hp")) <= 0.0

## Ciosy bronią `wid` aż do rozbicia (najwyżej `cap`); zwraca liczbę ciosów.
func _swings(w: Node2D, wid: int, cap: int) -> int:
	var n := 0
	var at: Vector2 = w.call("body_center")
	while not _gone(w) and n < cap:
		_hit(w, wid, Weapons.def(wid).world_damage(), "melee", at)      # jak _server_melee: w element otoczenia `world_damage` (E2)
		n += 1
	return n

## Drzwi mapy od nowa wg `cfg` (jak DOORS): stare przegrody drzwi zdjęte, nowe zarejestrowane i postawione (wyważone na starcie — wolne).
func _redoor(cfg: Dictionary) -> void:
	for wd: Dictionary in (level._wall_defs as Array).duplicate():
		if bool(wd.get("door", false)):
			var nm := String(wd["name"])
			if not level._opened_walls.has(nm):
				level._open_wall(nm, false)
			level._opened_walls.erase(nm)
			(level._wall_defs as Array).erase(wd)
	level.doors = cfg.duplicate(true)
	var n0: int = level._wall_defs.size()
	level._register_doors()
	for wd: Dictionary in (level._wall_defs as Array).slice(n0):
		if not level._opened_walls.has(String(wd["name"])):
			level._close_wall(wd)
	await _frames(0.1)

## Czy prostokąt ciała `size` (stopy na `feet`) zachodzi na bryłę świata (kafle, przegrody).
func _body_blocked(feet: Vector2, size: Vector2) -> bool:
	var sh := RectangleShape2D.new()
	sh.size = size - Vector2(2.0, 2.0)
	var q := PhysicsShapeQueryParameters2D.new()
	q.shape = sh
	q.transform = Transform2D(0.0, feet + Vector2(0.0, -size.y * 0.5 - 0.5))
	q.collision_mask = Layers.WORLD
	return not level.get_world_2d().direct_space_state.intersect_shape(q, 1).is_empty()

func _doors() -> void:
	level.reset_breakables()
	await _frames(0.1)
	# dane (W2): wszystkie wejścia budynków 3D na 1.2 i 1.3 mają drzwi, na trasie po jednych zamkniętych na budynek (od zachodu)
	var m3: Dictionary = (load("res://scripts/maps/z1_m3.gd") as GDScript).get_script_constant_map()
	var dws3: Array = LevelScript.building_doorways(m3.get("FRONT", []), m3.get("MAP", []))
	var d3: Dictionary = m3.get("DOORS", {})
	var all3 := dws3.all(func(d: Dictionary) -> bool: return d3.has(int(d["col"])))
	var kind3 := {}
	for d: Dictionary in dws3:
		kind3[int(d["col"])] = String(d["kind"])
	var vg: Array = (m3.get("VEIN_ARENA", {}) as Dictionary).get("gate", [])
	check("1.3: DOORS w każdym wejściu (%s): posterunek metal + wyważone, Skład brama drewniana + wyważona, hala Żyły metalowa brama w otworze bramy z korzeni, skład saperów zbrojone (W2b)" % str(d3.keys()),
		d3.size() == 6 and String(d3[170]["mat"]) == "steel" and all3 and String(d3[18]["mat"]) == "metal" and kind3.get(18) == "door" and String((d3[36] as Dictionary).get("start", "")) == "broken"
		and String(d3[112]["mat"]) == "wood" and kind3.get(112) == "gate" and String((d3[142] as Dictionary).get("start", "")) == "broken"
		and String(d3[164]["mat"]) == "metal" and kind3.get(164) == "gate" and vg.size() == 3 and int(vg[0]) == 164 and not (d3[164] as Dictionary).has("start"))
	var dws: Array = LevelScript.building_doorways(level.front, level._map)
	var orig: Dictionary = level.doors.duplicate(true)
	var all2 := dws.all(func(d: Dictionary) -> bool: return orig.has(int(d["col"])))
	check("1.2: DOORS w każdym wejściu (%s): hala stacji brama drewniana, wschodnia wyważona; pompownia — zachodnia wyważona (wejście na arenę Rzeźnika), wschodnia metalowa zamknięta; bunkier łączności zbrojone (W2b)" % str(orig.keys()),
		orig.size() == 5 and String(orig[280]["mat"]) == "steel" and all2 and String(orig[66]["mat"]) == "wood" and not (orig[66] as Dictionary).has("start")
		and String((orig[100] as Dictionary).get("start", "")) == "broken" and String((orig[216] as Dictionary).get("start", "")) == "broken"
		and String(orig[246]["mat"]) == "metal" and not (orig[246] as Dictionary).has("start"))
	var defs: Array = level.door_defs()
	check("1.2: przegrody Door1–Door5 od lewej (%s)" % ", ".join(defs.map(func(d: Dictionary) -> String: return "%s %s kol. %d, %d rz." % [d["name"], d["mat"], d["col"], d["rows"]])),
		defs.size() == 5 and int(defs[0]["col"]) == 66 and int(defs[3]["col"]) == 246 and String(defs[0]["mat"]) == "wood" and String(defs[3]["mat"]) == "metal")
	if defs.size() != 5:
		return
	var dw: Node2D = level.get_node_or_null("Door1")
	var dm: Node2D = level.get_node_or_null("Door4")
	var cw := int(defs[0]["col"])
	var cm := int(defs[3]["col"])
	var rb_w := int(defs[0]["rb"])
	var rb_m := int(defs[3]["rb"])
	var rows_m := int(defs[3]["rows"])
	var gate_solid := func(c: int, rb: int, n: int) -> bool:
		for k in n:
			if not level._is_solid(c, rb - k):
				return false
		return true
	check("bramy na całą wysokość (bez furtki): drewniana i metalowa zamknięte na wszystkich %d kaflach otworu" % rows_m,
		dw != null and dm != null and rows_m == 4 and int(defs[0]["rows"]) == 4 and gate_solid.call(cw, rb_w, 4) and gate_solid.call(cm, rb_m, 4))
	check("wyważone na starcie: bez węzła, przejście wolne, miejsce barykady (W4: %s, komplet %d desek)" % [level.nail_reason("Door2"), level.board_total("Door2")],
		level.get_node_or_null("Door2") == null and level._opened_walls.has("Door2") and not level._is_solid(int(defs[1]["col"]), int(defs[1]["rb"]))
		and level.nail_reason("Door2") in ["ok", "nomat"] and level.board_total("Door2") == 4 and level.get_node_or_null("Door3") == null)
	if dw == null or dm == null:
		return
	# wysocy wrogowie: najwyższe ciało (Rzeźnik) mieści się w wyważonej bramie, w zamkniętej nie
	var tall := Vector2.ZERO
	var tall_id := ""
	for k: String in EnemyDefs.DEFS:
		var sz: Vector2 = (EnemyDefs.DEFS[k] as Dictionary).get("size", Vector2.ZERO)
		if sz.y > tall.y:
			tall = sz
			tall_id = k
	var feet_m := Vector2(float(cm) * 16.0 + 8.0, float(rb_m + 1) * 16.0)
	var blk_closed := _body_blocked(feet_m, tall)

	# metalowe: maczeta i kule bez ubytku, komunikat o kilofie; kilof rozbija, jeden granat też
	var mc: Vector2 = dm.call("body_center")
	var hp0 := float(dm.hp)
	var rmz := _hit(dm, Weapons.MACZETA, Weapons.def(Weapons.MACZETA).world_damage(), "melee", mc)
	_hit(dm, Weapons.M83, 20.0, "bullet", mc)
	_hit(dm, Weapons.SRUT8, 10.0, "bullet", mc)
	var txt := String(Msg.live("barrier.Door4").get("text", ""))
	check("metalowe: maczeta, kula i śrut bez ubytku HP (%.0f), komunikat „%s”" % [float(dm.hp), txt],
		not bool(rmz.get("hit")) and float(dm.hp) == hp0 and hp0 == 220.0 and txt.contains("Metal door") and txt.contains("machete"))
	Msg.withdraw("barrier.Door4")
	check("metalowe: pazury Trzoska nic, szarża (Rzeźnik, Stalker barkiem) rani",
		not bool(Combat.apply(dm, {"type": "claw", "amount": 4.0, "pos": mc, "dir": Vector2.RIGHT}).get("hit"))
		and bool(Combat.apply(dm, {"type": "charge", "amount": 20.0, "pos": mc, "dir": Vector2.RIGHT, "src": "stalker"}).get("hit")))
	level.reset_breakables()
	await _frames(0.1)
	# Stalker na jedynej drodze: drzwi metalowe barkiem (STALKER_PLAN.md ST2.6); tu po 160 z 220 HP, żeby próba trwała 3 ciosy
	dm = level.get_node_or_null("Door4")
	Combat.apply(dm, {"type": "charge", "amount": 160.0, "pos": mc, "dir": Vector2.RIGHT})
	var left := float(dm.hp)
	var ram: CharacterBody2D = await _smasher(feet_m + Vector2(-44, 0))       # między bramą a cokołem generatora (kol. 240–242)
	var rr := await _smash_run(ram, "Door4", feet_m + Vector2(50, 0), feet_m.x + 30.0)
	check("metalowe: Stalker taranuje barkiem (%s, ciosów %d przy %.0f HP), zamach %s s przed ciosem, rozbicie %.2f s od stanięcia, idzie dalej (x %+.0f)" % [str(rr["move"]),
		(rr["hit"] as Array).size(), left, str(rr["lead"]), float(rr["broke"]) - float(rr["stand"]), ram.global_position.x - feet_m.x],
		left == 60.0 and rr["move"] == [StalkerScript.Smash.RAM, StalkerScript.Smash.RAM, StalkerScript.Smash.RAM] and _led(rr["lead"])
		and absf(float(rr["broke"]) - float(rr["stand"]) - StalkerScript.SMASH_FIRST - 2.0 * StalkerScript.SMASH_EVERY) <= 0.1 and ram.global_position.x > feet_m.x + 30.0)
	ram.queue_free()
	NoiseMgr.level = 0.0
	level.reset_breakables()
	await _frames(0.1)
	dm = level.get_node_or_null("Door4")
	var want := ceili(220.0 / Weapons.def(Weapons.KILOF).damage)
	var sw := _swings(dm, Weapons.KILOF, 20)
	await _frames(0.15)
	var blk_open := _body_blocked(feet_m, tall)
	check("metalowe: kilof wyważa (%d ciosów, oczekiwane %d), przejście otwarte" % [sw, want],
		sw == want and level._opened_walls.has("Door4") and not level._is_solid(cm, rb_m))
	var bh: Array = level.break_how.get("Door4", [])
	check("W3: przyczyna wyważenia u wszystkich — kilof i strona ciosu (%s)" % str(bh), bh.size() == 2 and String(bh[0]) == "pick" and int(bh[1]) != 0)
	check("wysocy: %s (%.0f px) w zamkniętej bramie zablokowany, w wyważonej (%d px) się mieści" % [tall_id, tall.y, rows_m * 16],
		tall_id == "rzeznik" and blk_closed and not blk_open and tall.y <= float(rows_m * 16))
	level.reset_breakables()
	await _frames(0.1)
	dm = level.get_node_or_null("Door4")
	check("reset: metalowe znów zamknięte (bez przyczyny wyważenia), wyważone na starcie dalej otwarte",
		dm != null and float(dm.hp) == 220.0 and level._is_solid(cm, rb_m) and level.get_node_or_null("Door2") == null and not level.break_how.has("Door4"))
	var frag: Dictionary = Throwables.KINDS["frag"]
	var fr := float(frag["radius"])
	var fd := float(frag["damage"])
	var mrc: Rect2 = dm.hit_rect()
	Combat.explode(get_tree(), Vector2(mrc.position.x - fr + 4.0, mrc.get_center().y), fr, fd, 1, Weapons.GNIEW4)
	await _frames(0.15)
	check("metalowe: jeden granat na brzegu promienia wyważa bramę", _gone(dm) and level._opened_walls.has("Door4"))
	bh = level.break_how.get("Door4", [])
	check("W3: wysadzone — przyczyna `blast`, strona od wybuchu (%s)" % str(bh),
		bh.size() == 2 and String(bh[0]) == "blast" and int(bh[1]) == 1)
	var paths: Dictionary = (load("res://scripts/audio_manifest.gd") as GDScript).get_script_constant_map()["PATHS"]
	var dmd: Dictionary = Breakable.MATERIALS["door_metal"]
	var dsd: Dictionary = Breakable.MATERIALS["door_steel"]
	check("W3: dźwięki drzwi metalowych (blacha i wyważenie, po 3 warianty) w banku; zbrojone tymi samymi niżej",
		[1, 2, 3].all(func(k: int) -> bool: return paths.has("door_metal_hit_%d" % k) and paths.has("door_metal_break_%d" % k))
		and String((dmd["hit_snd"] as Array)[0]) == "door_metal_hit" and String((dmd["break_snd"] as Array)[0]) == "door_metal_break"
		and String((dsd["break_snd"] as Array)[0]) == "door_metal_break" and float((dsd["break_snd"] as Array)[3]) < float((dmd["break_snd"] as Array)[3]))

	# punkt kontrolny bossa: wyważone drzwi zostają wyważone, reset z migawki
	level.save_breakables_checkpoint()
	level.reset_breakables()
	await _frames(0.1)
	var closed_again := level.get_node_or_null("Door4") != null
	level.reset_breakables(level.breakables_checkpoint())
	await _frames(0.1)
	check("punkt kontrolny: wyważone drzwi z migawki znów otwarte (po czystym resecie zamknięte: %s)" % str(closed_again),
		closed_again and level.get_node_or_null("Door4") == null and level._opened_walls.has("Door4"))
	check("W3: migawka pamięta przyczynę (wysadzone zostają wysadzone: %s)" % str(level.break_how.get("Door4", [])),
		String((level.break_how.get("Door4", ["", 0]) as Array)[0]) == "blast")
	level.reset_breakables()
	await _frames(0.1)

	# drewniana brama hali stacji: pasy (kafel na pas, 4 rz.) — maczeta w dolny pas odłupuje go, przejście dalej zamknięte, dźwięk przez szczelinę;
	# maczeta wyważa w tylu ciosach co drzwi (HP po równo na pasy)
	dw = level.get_node_or_null("Door1")
	var full := (1 << 4) - 1
	var low := Vector2(float(cw) * 16.0 + 8.0, float(rb_w) * 16.0 + 8.0)
	_hit(dw, Weapons.MACZETA, Weapons.def(Weapons.MACZETA).world_damage(), "melee", low)
	await _frames(0.1)
	var bm := int(dw.call("band_mask"))
	check("drewniana brama: cios maczety w dolny pas go odłupuje (maska %s z %s), ruch zamknięty, dźwięk przez szczelinę" % [String.num_int64(bm, 2), String.num_int64(full, 2)],
		bm != full and (bm & (1 << 3)) == 0 and level._is_solid(cw, rb_w) and not level._is_sound_solid(cw, rb_w) and level._is_sound_solid(cw, rb_w - 3))
	level.reset_breakables()
	await _frames(0.1)
	dw = level.get_node_or_null("Door1")
	var mwant := ceili(90.0 / Weapons.def(Weapons.MACZETA).world_damage())
	var msw := _swings(dw, Weapons.MACZETA, 10)
	await _frames(0.15)
	check("drewniana brama: maczeta wyważa (%d ciosów, oczekiwane %d), przejście otwarte" % [msw, mwant],
		msw == mwant and level._opened_walls.has("Door1") and not level._is_solid(cw, rb_w))
	level.reset_breakables()
	await _frames(0.1)

	# zbrojone (na 1.2 ich nie ma — wstawione na czas próby w bramę wschodnią hali stacji): kilof, maczeta, kule — nic; granat nie, drugi tak;
	# ładunek burzący od razu
	var cfg := orig.duplicate(true)
	cfg[100] = {"mat": "steel"}
	await _redoor(cfg)
	var ds: Node2D = level.get_node_or_null("Door2")
	check("zbrojone wstawione: Door2 %s" % (str(ds.get("mat_id")) if ds else "-"), ds != null and String(ds.get("mat_id")) == "door_steel")
	if ds != null:
		var sc: Vector2 = ds.call("body_center")
		var rpk := _hit(ds, Weapons.KILOF, Weapons.def(Weapons.KILOF).damage, "melee", sc)
		_hit(ds, Weapons.MACZETA, Weapons.def(Weapons.MACZETA).world_damage(), "melee", sc)
		_hit(ds, Weapons.M83, 20.0, "bullet", sc)
		var stxt := String(Msg.live("barrier.Door2").get("text", ""))
		check("zbrojone: kilof, maczeta i kula bez ubytku (%.0f / 400 HP), komunikat „%s”" % [float(ds.hp), stxt],
			not bool(rpk.get("hit")) and float(ds.hp) == 400.0 and stxt.contains("Reinforced door") and stxt.contains("pickaxe"))
		Msg.withdraw("barrier.Door2")
		check("zbrojone: szarża i pazury nic", not bool(Combat.apply(ds, {"type": "charge", "amount": 60.0, "pos": sc, "dir": Vector2.RIGHT}).get("hit"))
			and not bool(Combat.apply(ds, {"type": "claw", "amount": 6.0, "pos": sc, "dir": Vector2.RIGHT}).get("hit")))
		var src: Rect2 = ds.hit_rect()
		var at := Vector2(src.position.x - fr + 4.0, src.get_center().y)
		Combat.explode(get_tree(), at, fr, fd, 1, Weapons.GNIEW4)
		await _frames(0.05)
		var after_one := float(ds.hp) if is_instance_valid(ds) else 0.0
		Combat.explode(get_tree(), at, fr, fd, 1, Weapons.GNIEW4)
		await _frames(0.15)
		check("zbrojone: po jednym granacie stoją (%.0f / 400 HP), drugi je wyważa" % after_one, after_one > 0.0 and after_one < 400.0 and _gone(ds) and level._opened_walls.has("Door2"))
		level.reset_breakables()
		await _frames(0.1)
		ds = level.get_node_or_null("Door2")
		var ch: Dictionary = Throwables.KINDS["charge"]
		src = ds.hit_rect()
		Combat.explode(get_tree(), Vector2(src.position.x - float(ch["radius"]) + 6.0, src.get_center().y), float(ch["radius"]), 10.0, 1, Weapons.GNIEW4, true, true)
		await _frames(0.15)
		check("zbrojone: jeden ładunek burzący na brzegu promienia je wyważa", _gone(ds) and level._opened_walls.has("Door2"))
	await _redoor(orig)
	level.reset_breakables()
	await _frames(0.1)
	check("1.2 z powrotem wg danych mapy: Door2 i Door3 wyważone, Door1 i Door4 zamknięte",
		level.get_node_or_null("Door2") == null and level.get_node_or_null("Door3") == null and level.get_node_or_null("Door1") != null and level.get_node_or_null("Door4") != null)
	await _door_barricade(defs)
	await _vault()

	# drewniane (próbne w tunelu): kule słabo, śrut, pazury ranią; szarża Wołka tak
	var base := Vector2(BASE_C * 16.0 + 8.0, BASE_FEET)
	var dt := _barrier("DDoorW1", base, "door_wood", 3)
	await _frames(0.1)
	var wc: Vector2 = dt.call("body_center")
	var rk := _hit(dt, Weapons.M83, 20.0, "bullet", wc)
	var rs := _hit(dt, Weapons.SRUT8, 10.0, "bullet", wc)
	var rc := Combat.apply(dt, {"type": "claw", "amount": 4.0, "pos": wc, "dir": Vector2.RIGHT})
	check("drewniane: kula, śrut i pazury ranią (HP %.1f / 90; %s %s %s)" % [float(dt.hp), str(rk.get("dealt")), str(rs.get("dealt")), str(rc.get("dealt"))], bool(rk.get("hit")) and bool(rs.get("hit")) and bool(rc.get("hit")) and float(dt.hp) < 90.0)
	dt.queue_free()
	await _frames(0.1)
	var wolek: Dictionary = EnemyDefs.DEFS["wolek"]
	check("szarże: Wołek łamie drewniane (nie metalowe), Rzeźnik każdą przegrodę z „charge” (metalowe tak, zbrojone nie)",
		(wolek["charge_breaks"] as Array).has("door_wood") and not (wolek["charge_breaks"] as Array).has("door_metal")
		and (Breakable.MATERIALS["door_metal"]["breaks"] as Array).has("charge") and not (Breakable.MATERIALS["door_steel"]["breaks"] as Array).has("charge"))
	check("Stalker na jedynej drodze rozbija deski, drewniane i metalowe drzwi, zbrojonych nie",
		StalkerScript.SMASHES.has("door_wood") and StalkerScript.SMASHES.has("door_metal") and not StalkerScript.SMASHES.has("door_steel"))

## Przedmioty wypadłe w grze (węzły „Item…”) przy kolumnie `col`.
func _shelf_items(col: int) -> Array:
	var out: Array = []
	for n in level.get_children():
		if String(n.name).begins_with("Item") and not n.is_queued_for_deletion() and absf((n as Node2D).global_position.x - (float(col) * 16.0 + 8.0)) < 12.0:
			out.append(n)
	return out

## W2b: pomieszczenia z łupem za drzwiami zbrojonymi — dane 1.2 i 1.3, beczka przy drzwiach rani tylko zbrojone (jeden wybuch z dwóch), beczka
## i granat je otwierają, przy wysadzeniu wypada część broni (raz na próbę), łup leży w środku od początku.
func _vault() -> void:
	level.reset_breakables()
	await _frames(0.1)
	var m3: Dictionary = (load("res://scripts/maps/z1_m3.gd") as GDScript).get_script_constant_map()
	var vl3: Dictionary = m3.get("VAULT_LOOT", {})
	var pc3: Array = m3.get("POWER_CRATES", [])
	check("W2b dane: 1.3 skład saperów — drzwi zbrojone w kol. 170, łup (%d), skrzynia mocy SPECTER-1 w środku" % (vl3.get(170, []) as Array).size(),
		String(((m3.get("DOORS", {}) as Dictionary).get(170, {}) as Dictionary).get("mat", "")) == "steel" and (vl3.get(170, []) as Array).size() == 3
		and pc3.size() == 1 and int(pc3[0][2]) == Weapons.WIDMO1 and int(pc3[0][0]) > 159 and int(pc3[0][0]) < 170)
	var only_barrel := Breakable.MATERIALS.keys().filter(func(k: Variant) -> bool: return bool((Breakable.MATERIALS[k] as Dictionary).get("barrel", false)))
	check("W2b: wybuch beczki rusza tylko drzwi zbrojone (%s)" % str(only_barrel), only_barrel == ["door_steel"])
	var vd: Dictionary = {}
	for d: Dictionary in level.door_defs():
		if int(d["col"]) == 280:
			vd = d
	var dv: Node2D = level.get_node_or_null(String(vd.get("name", "")))
	var loot := level.get_children().filter(func(n: Node) -> bool: return String(n.name).begins_with("MapVault280_") and not n.is_queued_for_deletion())
	var crate := level.get_children().filter(func(n: Node) -> bool: return String(n.name).begins_with("MapPower") and n.get("arg") == Weapons.GNIEW4)
	check("W2b: 1.2 bunkier łączności — %s zbrojone w kol. 280, w środku złom i granat (%d), skrzynia mocy WRATH-4 (%d)" % [String(vd.get("name", "-")), loot.size(), crate.size()],
		dv != null and String(dv.get("mat_id")) == "door_steel" and loot.size() == 2 and crate.size() == 1)
	if dv == null:
		return
	var m2: Dictionary = (load("res://scripts/maps/z1_m2.gd") as GDScript).get_script_constant_map()
	var brow := String((m2["MAP"] as Array)[25])
	check("W2b: na mapie beczka `o` tuż przed drzwiami (kol. 279: %s)" % brow[279], brow[279] == "o")
	var barrel := _crate(Vector2(279.0 * 16.0 + 8.0, 26.0 * 16.0), "barrel")   # beczki mapy zdjęte przy izolacji testu — ta sama w tym samym miejscu
	barrel.explode()
	await _frames(0.3)
	var after := float(dv.hp) if is_instance_valid(dv) and not dv.is_queued_for_deletion() else 0.0
	check("W2b: sama beczka — drzwi stoją, połowa wytrzymałości (%.0f / 400)" % after, after > 0.0 and after <= 200.0 and not level._opened_walls.has(String(vd["name"])))
	var frag: Dictionary = Throwables.KINDS["frag"]
	var rc: Rect2 = dv.hit_rect()
	Combat.explode(get_tree(), Vector2(rc.position.x - float(frag["radius"]) + 4.0, rc.get_center().y), float(frag["radius"]), float(frag["damage"]), 1, Weapons.GNIEW4)
	await _frames(0.3)
	var items := _shelf_items(284)
	var ik := items.map(func(n: Node) -> String: return "%s %d" % [String(n.get("kind")), int(n.get("rounds"))])
	check("W2b: beczka + granat wyważają drzwi zbrojone (przyczyna %s), z półki wypada część albo złom (%s)" % [str(level.break_how.get(String(vd["name"]), [])), str(ik)],
		level._opened_walls.has(String(vd["name"])) and String((level.break_how.get(String(vd["name"]), [""]) as Array)[0]) == "blast"
		and items.size() == 1 and String(items[0].get("kind")) in ["part", "scrap"])
	level.reset_breakables()
	await _frames(0.1)
	dv = level.get_node_or_null(String(vd["name"]))
	var serial0 := int(level._pickup_serial)
	var ch: Dictionary = Throwables.KINDS["charge"]
	rc = dv.hit_rect()
	Combat.explode(get_tree(), Vector2(rc.position.x - float(ch["radius"]) + 6.0, rc.get_center().y), float(ch["radius"]), 10.0, 1, Weapons.GNIEW4, true, true)
	await _frames(0.3)
	check("W2b: drugie wysadzenie w tej samej próbie (ładunek) — część nie wypada drugi raz (nowych przedmiotów: %d)" % (int(level._pickup_serial) - serial0),
		level._opened_walls.has(String(vd["name"])) and int(level._pickup_serial) == serial0)
	for it in items:
		if is_instance_valid(it):
			it.queue_free()
	barrel.queue_free()
	level.reset_breakables()
	await _frames(0.1)
	check("W2b: wipe — drzwi zbrojone znów stoją", level.get_node_or_null(String(vd["name"])) != null)
	level._vaults_opened.clear()

## W4: barykada w wyważonych drzwiach — brama wyważona na starcie (Door2) i metalowa wyważona kilofem (Door4): deski jak w pustym otworze,
## skrzydło leży dalej tak, jak je wyważono, wipe stawia drzwi z powrotem, punkt kontrolny bossa — barykadę.
func _door_barricade(defs: Array) -> void:
	level.reset_breakables()
	await _frames(0.1)
	level.plank_stock = 12
	var c2 := int(defs[1]["col"])
	var rb2 := int(defs[1]["rb"])
	var r1 := String(level.nail_board("Door2"))
	await _frames(0.05)
	var b2: Node2D = level.get_node_or_null("Door2")
	check("W4: wyważona brama zabita pierwszą deską (%s): przegroda `%s` w otworze, najniższy pas (maska %s), przejście i nawigacja zamknięte, miejsce barykady przy drzwiach" % [r1,
		str(b2.get("mat_id")) if b2 else "-", String.num_int64(int(b2.call("band_mask")), 2) if b2 else "-"],
		r1 == "ok" and b2 != null and String(b2.get("mat_id")) == "planks" and b2.has_meta("door") and int(b2.call("band_mask")) == 1 << 3
		and level._is_solid(c2, rb2) and level._wall_cells.has(Vector2i(c2, rb2)) and level.door_planks.has("Door2")
		and level.get_node_or_null("Nail_Door2") != null)
	for k in 3:
		level.nail_board("Door2")
	check("W4: komplet 4 desek w bramie (%d/%d, %s), drzwi w widoku dalej wyważone (bez przyczyny: %s)" % [level.boards_of("Door2"), level.board_total("Door2"), level.nail_reason("Door2"), str(level.break_how.get("Door2", []))],
		level.boards_of("Door2") == 4 and level.nail_reason("Door2") == "full" and not level.break_how.has("Door2"))
	var msw := _swings(b2, Weapons.MACZETA, 12)
	await _frames(0.15)
	check("W4: maczeta rozbija barykadę w bramie (%d ciosów), otwór znów wolny i dalej miejscem barykady (%s)" % [msw, level.nail_reason("Door2")],
		level._opened_walls.has("Door2") and not level.door_planks.has("Door2") and not level._is_solid(c2, rb2) and level.nail_reason("Door2") == "ok"
		and not level.break_how.has("Door2"))
	# metalowe wyważone kilofem, zabite deskami: rozbita barykada nie zmienia obrazu skrzydła (nadal podważone kilofem)
	var dm: Node2D = level.get_node_or_null("Door4")
	_swings(dm, Weapons.KILOF, 20)
	await _frames(0.15)
	var bh0: Array = level.break_how.get("Door4", [])
	check("W4: zamknięte drzwi to nie miejsce barykady, wyważone tak", level._opened_walls.has("Door4") and level.nail_reason("Door4") == "ok" and bh0.size() == 2)
	level.nail_board("Door4")
	level.nail_board("Door4")
	await _frames(0.05)
	var b3: Node2D = level.get_node_or_null("Door4")
	check("W4: metalowe wyważone zabite 2 deskami (%d, `%s`), przyczyna wyważenia zostaje (%s)" % [level.boards_of("Door4"), str(b3.get("mat_id")) if b3 else "-", str(level.break_how.get("Door4", []))],
		b3 != null and String(b3.get("mat_id")) == "planks" and level.boards_of("Door4") == 2 and str(level.break_how.get("Door4", [])) == str(bh0))
	level.save_breakables_checkpoint()
	level.reset_breakables()
	await _frames(0.1)
	var dm2: Node2D = level.get_node_or_null("Door4")
	check("W4: wipe — znów zamknięte metalowe drzwi (%s, %.0f HP), bez barykady i przyczyny" % [str(dm2.get("mat_id")) if dm2 else "-", float(dm2.hp) if dm2 else 0.0],
		dm2 != null and String(dm2.get("mat_id")) == "door_metal" and float(dm2.hp) == 220.0 and level.door_planks.is_empty() and not level.break_how.has("Door4")
		and level.nail_reason("Door4") == "invalid")
	level.reset_breakables(level.breakables_checkpoint())
	await _frames(0.1)
	b3 = level.get_node_or_null("Door4")
	check("W4: punkt kontrolny bossa — barykada z 2 deskami w wyważonych drzwiach wraca (%s, %d desek, przyczyna %s)" % [str(b3.get("mat_id")) if b3 else "-", level.boards_of("Door4"), str(level.break_how.get("Door4", []))],
		b3 != null and String(b3.get("mat_id")) == "planks" and level.boards_of("Door4") == 2 and level.door_planks.has("Door4")
		and str(level.break_how.get("Door4", [])) == str(bh0) and level._is_solid(int(defs[3]["col"]), int(defs[3]["rb"])))
	_swings(b3, Weapons.MACZETA, 12)
	await _frames(0.15)
	check("W4: barykada rozbita maczetą — skrzydło dalej podważone kilofem (%s), nie „maczetą”" % str(level.break_how.get("Door4", [])),
		level._opened_walls.has("Door4") and str(level.break_how.get("Door4", [])) == str(bh0))
	level.reset_breakables()
	await _frames(0.1)
	level.plank_stock = 0

# ---------------------------------------------------------------- 15. dziennik sesji

func _session_log() -> void:
	var rows: Array = []
	if SessionLog.path != "" and FileAccess.file_exists(SessionLog.path):
		for line in FileAccess.get_file_as_string(SessionLog.path).split("\n", false):
			var v: Variant = JSON.parse_string(line)
			if v is Dictionary:
				rows.append(v)
	var by_ev := {}
	for r in rows:
		var ev := String(r.get("ev", ""))
		by_ev[ev] = int(by_ev.get(ev, 0)) + 1
	info("dziennik: %s" % str(by_ev))
	var breaks := rows.filter(func(r: Dictionary) -> bool: return r.get("ev") == "break")
	var mats := {}
	for r in breaks:
		mats[String(r.get("mat", ""))] = true
	check("dziennik: `break` dla cegły, desek i kratki (%s)" % str(mats.keys()), mats.has("brick") and mats.has("planks") and mats.has("grate"))
	check("dziennik: `break` ma czym, kto, hałas i pozycję", not breaks.is_empty() and breaks.all(func(r: Dictionary) -> bool:
		return r.has("by") and r.has("shooter") and r.has("noise") and r.has("pos") and String(r["by"]) != ""))
	check("dziennik: gruz odkopany kilofem to `break` z materiałem rubble",
		breaks.any(func(r: Dictionary) -> bool: return r.get("mat") == "rubble" and r.get("by") == "pick"))
	var srcs := {}
	for r in breaks:
		if r.has("src"):
			srcs[String(r["src"])] = true
	check("dziennik: rozbicie przez wroga ma rodzaj (%s)" % str(srcs.keys()), not srcs.is_empty())
	var held := breaks.filter(func(r: Dictionary) -> bool: return r.has("held"))
	check("dziennik: rozbita przybita barykada ma `held` (%s)" % str(held.map(func(r: Dictionary) -> String: return "%s %s s" % [r.get("src", r.get("by")), r["held"]])),
		not held.is_empty() and held.all(func(r: Dictionary) -> bool: return float(r["held"]) >= 0.0))
	for ev in ["crate", "barricade", "support", "cave"]:
		check("dziennik: zdarzenie `%s`" % ev, int(by_ev.get(ev, 0)) > 0)
	for ev in ["lamp", "window"]:
		var rs := rows.filter(func(r: Dictionary) -> bool: return r.get("ev") == ev)
		check("dziennik: `%s` z rodzajem trafienia" % ev, not rs.is_empty() and rs.any(func(r: Dictionary) -> bool: return String(r.get("by", "")) != ""))
	SessionLog.reset_for_test()                      # zwalnia plik (inaczej Windows nie da go skasować)
	SessionLog.enabled = false
	var d := DirAccess.open(LOG_DIR)
	if d != null:
		for f in d.get_files():
			d.remove(f)
	DirAccess.remove_absolute(ProjectSettings.globalize_path(LOG_DIR))

# ---------------------------------------------------------------- 17. kilof u każdego (BARRIER_FIX_PLAN.md B1)

func _tool_for_all() -> void:
	level.reset_breakables()
	await _frames(0.1)
	var wc: Node = player.weapons
	var base := Vector2(BASE_C * 16.0 + 8.0, BASE_FEET)
	check("gracz ma maczetę jako broń białą, kilof jako narzędzie (niesie: %s)" % str(wc.carries(Weapons.TOOL)),
		wc.melee_id == Weapons.MACZETA and Weapons.def(Weapons.TOOL).slot == Weapons.Slot.TOOL and wc.carries(Weapons.TOOL))
	var picks := {}
	for mat in ["grate", "brick", "rubble", "planks"]:
		var b := _barrier("B1%s" % mat, base, mat)
		await _frames(0.1)
		_place_player(base + Vector2(-14.0, 0.0))
		player.aim_dir = Vector2.RIGHT
		picks[mat] = int(wc.melee_for_target())
		b.queue_free()
		await _frames(0.05)
	check("cios przy kratce, murze i gruzie bierze kilof, przy deskach maczetę (%s)" % str(picks),
		picks["grate"] == Weapons.TOOL and picks["brick"] == Weapons.TOOL and picks["rubble"] == Weapons.TOOL and picks["planks"] == Weapons.MACZETA)
	# kratka z wrogiem w zasięgu: maczeta (szybki cios w wroga, nie wolny kilof)
	var g := _barrier("B1grate2", base, "grate")
	await _frames(0.1)
	var tz := _enemy("trzosek", base + Vector2(-4.0, -1.0))
	tz.set_physics_process(false)
	_place_player(base + Vector2(-14.0, 0.0))
	await _frames(0.05)
	var with_enemy := int(wc.melee_for_target())
	tz.queue_free()
	await _frames(0.05)
	check("kratka z wrogiem w zasięgu ciosu: maczeta (%s)" % Weapons.def(with_enemy).name, with_enemy == Weapons.MACZETA)
	# prawdziwy cios gracza z maczetą: kilof rozbija kratkę (dwa ciosy po 55 przy 90 HP)
	var swings: Array = []
	var t0 := Time.get_ticks_msec()
	while is_instance_valid(g) and not g.is_queued_for_deletion() and float(g.hp) > 0.0 and Time.get_ticks_msec() - t0 < 6000:
		_place_player(base + Vector2(-14.0, 0.0))
		player.aim_dir = Vector2.RIGHT
		if wc.state != WeaponController.State.MELEE:
			wc.try_melee()
			swings.append(int(wc.swing_id))
		await get_tree().physics_frame
	var broke := not is_instance_valid(g) or g.is_queued_for_deletion() or float(g.hp) <= 0.0
	check("gracz z maczetą rozbija kratkę ciosem (%d ciosów, wszystkie kilofem: %s)" % [swings.size(), str(swings.all(func(x: int) -> bool: return x == Weapons.TOOL))],
		broke and not swings.is_empty() and swings.all(func(x: int) -> bool: return x == Weapons.TOOL))
	if is_instance_valid(g):
		g.queue_free()
	await _frames(1.0)
	# klawisz narzędzia: kilof także w pustym korytarzu
	_place_player(base + Vector2(-200.0, 0.0))
	var plain := int(wc.melee_for_target())
	wc.try_melee(Weapons.TOOL)
	var tool_swing := int(wc.swing_id)
	await _frames(1.0)
	check("pusty korytarz: cios maczetą (%s), klawisz narzędzia — kilof (%s)" % [Weapons.def(plain).name, Weapons.def(tool_swing).name],
		plain == Weapons.MACZETA and tool_swing == Weapons.TOOL)
	# serwer: kilof od każdego, inna broń biała spoza zestawu nie
	check("serwer przyjmuje cios kilofem bez kilofa w zestawie (zestaw %s)" % str(player.kit), wc._kit_has(Weapons.TOOL) and int(player.kit.z) == Weapons.MACZETA)
	# masa: kilof w zestawie i w odniesieniu — zestaw startowy daje mnożnik 1
	var ref: float = WeaponController.mass_ref()
	check("masa: kilof liczony w zestawie i w odniesieniu (%.1f kg, odniesienie %.1f kg)" % [wc.kit_mass(), ref],
		absf(ref - (Weapons.def(Weapons.START_PRIMARY_A).mass + Weapons.def(Weapons.START_PRIMARY_B).mass + Weapons.def(Weapons.START_SIDEARM).mass
			+ Weapons.def(Weapons.MACZETA).mass + Weapons.def(Weapons.TOOL).mass)) < 0.01)
	# 1.2 bez kilofa na ziemi; kilof z ziemi nie podmienia maczety
	var tools_on_map := 0
	for it in get_tree().get_nodes_in_group("pickups"):
		if String(it.get("kind")) == "weapon" and int(it.get("arg")) == Weapons.TOOL:
			tools_on_map += 1
	check("1.2 bez kilofa na ziemi (%d)" % tools_on_map, tools_on_map == 0 and not (level.MAPS["z1_m2"] as GDScript).get_script_constant_map()["WEAPONS"].has(Weapons.TOOL))
	wc.grant_weapon(Weapons.TOOL)
	check("przyznany kilof nie podmienia broni białej (%s)" % Weapons.def(wc.melee_id).name, wc.melee_id == Weapons.MACZETA)

# ---------------------------------------------------------------- 16. poprawki po playteście 1.1 (BARRIER_FIX_PLAN.md B0)

func _barrier_fixes() -> void:
	level.reset_breakables()
	await _frames(0.1)
	var base := Vector2(BASE_C * 16.0 + 8.0, BASE_FEET)
	var frag: Dictionary = Throwables.KINDS["frag"]
	var fr := float(frag["radius"])
	var fd := float(frag["damage"])

	# kratka: jeden granat na brzegu promienia (dziś 45 obrażeń przy 90 HP)
	var g := _barrier("FixGrate", base, "grate")
	await _frames(0.1)
	var grc: Rect2 = g.hit_rect()
	Combat.explode(get_tree(), Vector2(grc.position.x - fr + 4.0, grc.get_center().y), fr, fd, 1, Weapons.GNIEW4)
	await _frames(0.1)
	check("kratka: jeden granat na brzegu promienia ją rozbija", not is_instance_valid(g) or g.is_queued_for_deletion() or float(g.hp) <= 0.0)
	if is_instance_valid(g):
		g.queue_free()

	# gruz: jeden granat na brzegu nie, drugi tak
	var r := _barrier("FixRubble", base, "rubble")
	await _frames(0.1)
	var rrc: Rect2 = r.hit_rect()
	var at := Vector2(rrc.position.x - fr + 4.0, rrc.get_center().y)
	Combat.explode(get_tree(), at, fr, fd, 1, Weapons.GNIEW4)
	await _frames(0.05)
	var after_one := float(r.hp) if is_instance_valid(r) else 0.0
	Combat.explode(get_tree(), at, fr, fd, 1, Weapons.GNIEW4)
	await _frames(0.1)
	var gone := not is_instance_valid(r) or r.is_queued_for_deletion() or float(r.hp) <= 0.0
	check("gruz: po jednym granacie stoi (%.0f / 200 HP), drugi go rozbija (%s)" % [after_one, str(gone)], after_one > 0.0 and after_one < 200.0 and gone)
	if is_instance_valid(r):
		r.queue_free()

	# komunikat o złym narzędziu: raz na przegrodę, tylko dla człowieka
	var b := _barrier("FixBrick", base, "brick")
	await _frames(0.1)
	var bc: Vector2 = b.call("body_center")
	_hit(b, Weapons.MACZETA, 30.0, "melee", bc)
	var first := int(b.bounce_shown)
	var shown := Msg.has("barrier.FixBrick")
	_hit(b, Weapons.MACZETA, 30.0, "melee", bc)
	_hit(b, Weapons.M83, 20.0, "bullet", bc)
	Combat.apply(b, Combat.make_info(Weapons.MACZETA, 30.0, bc, Vector2.RIGHT, -1, "melee"))
	var text := String(Msg.live("barrier.FixBrick").get("text", ""))
	check("komunikat o złym narzędziu: raz na przegrodę (%d → %d), tekst „%s”" % [first, int(b.bounce_shown), text],
		first == 1 and shown and int(b.bounce_shown) == 1 and text.contains("machete"))
	b.queue_free()
	Msg.withdraw("barrier.FixBrick")

	# strefy zawału `^` na mapach kampanii (1.7.494 zdjęte z hal 4–5 rzędów; od 1.7.660, DESTRUCTION_CONTENT_PLAN.md W5, wracają tylko w niskich
	# przejściach pod skałą): każda strefa najwyżej 3 rzędy pod stropem `#`, stempli tyle co stref; dziś jedna para w sztolni 1.1
	var caves := []
	var bad_caves := []
	for id in level.CAMPAIGN:
		var rows: Array = (level.MAPS[id] as GDScript).get_script_constant_map().get("MAP", [])
		var props := 0
		for ri in rows.size():
			var row := String(rows[ri])
			for c in row.length():
				if row[c] == "!":
					props += 1
				if row[c] != "^":
					continue
				var h := 1
				while ri - h >= 0 and not "#CM".contains(String(rows[ri - h])[c]):
					h += 1
				caves.append("%s kol. %d (%d rz.)" % [id, c, h])
				if h > 3 or ri - h < 0 or String(rows[ri - h])[c] != "#":
					bad_caves.append("%s kol. %d" % [id, c])
		if props != rows.reduce(func(n: int, row: Variant) -> int: return n + String(row).count("^"), 0):
			bad_caves.append("%s: stempli %d" % [id, props])
	check("W5: zawał na mapach kampanii tylko w niskim przejściu pod skałą (%s; źle: %s)" % [", ".join(caves), ", ".join(bad_caves) if not bad_caves.is_empty() else "nic"],
		bad_caves.is_empty() and caves.size() == 1 and String(caves[0]).begins_with("z1_m1 kol. 146 (3 rz.)"))

	# mapa 1.1: bez kratki i bez otworów bez celu (BARRIER_FIX_PLAN decyzja 3); jedyny otwór `:` to wejście do sztolni z sali (MAPS_PLAN.md §1.6 L2) —
	# zabity deskami za sobą zatrzymuje pościg na drodze powrotu, czyli ten cel, dla którego decyzja 3 dopuszcza otwory
	var m11: Script = load("res://scripts/maps/z1_m1.gd")
	var rows: Array = m11.get_script_constant_map().get("MAP", [])
	var grates := 0
	var openings: Array = []
	for ri in rows.size():
		grates += String(rows[ri]).count("+")
		for ci in String(rows[ri]).length():
			if String(rows[ri])[ci] == ":":
				openings.append(Vector2i(ci, ri))
	check("mapa 1.1 bez kratki `+`, jedyny otwór `:` w sztolni przy sali (kratki %d, otwory %s)" % [grates, str(openings)],
		not rows.is_empty() and grates == 0 and openings == [Vector2i(189, 33)])
	await _frames(0.1)

# ---------------------------------------------------------------- 18. ostrzał (SHOOT_DESTRUCTION_PLAN.md S0, S1)

const Ammo := preload("res://scripts/ammo.gd")
const SHOT_GAP := 0.12              ## s między strzałami w tabeli (pocisk z 24 px dolatuje w 1–4 klatki; paczka plam co 0,1 s)
const SHOT_CAP := 40                ## najwięcej strzałów na pozycję tabeli (M-83 US ok. 28)
## Trafień do rozbicia desek 60 HP wg tabeli S1 (SHOOT_DESTRUCTION_PLAN.md): obrażenia × mnożnik rodzaju × clamp(pen / pen_ref, 0,25, 2).
const SHOT_PLAN := {"P-83": 22, "M-83 PS": 13, "M-83 US": 28, "M-83 BZ": 8, "M-83 HOT": 10, "SPREAD-12 Brenneke": 2, "SINEW-6": 11}
const BOUNCE_TRIES := 3             ## tyle strzałów bez ubytku HP = „odbija się”

## Numer typu naboju `id` w kalibrze broni `w` (0 = zwykły, -1 = brak).
func _ammo_t(w: int, id: String) -> int:
	var ts := Ammo.types_of(String(Weapons.def(w).caliber))
	for i in ts.size():
		if String(ts[i]["id"]) == id:
			return i
	return -1

## Wylot dla strzału nr `k`: wysokość przesuwa się po przegrodzie, bo kolejne pociski w to samo miejsce lecą przez dziury po poprzednich
## (śrut i Brenneke wybijają dziury na wylot), a od S2 przez szczelinę po odpadłym pasie — gracz też przesuwa celownik na deski, które
## jeszcze stoją. Celuje w środek kolejnego stojącego pasu (±3 px); przegroda bez pasów — dawny przesuw po 6 kaflach.
func _aim_row(muzzle: Vector2, k: int, pl: Node2D = null) -> Vector2:
	if pl == null or not is_instance_valid(pl) or not bool(pl.call("uses_bands")):
		return muzzle + Vector2(0.0, 32.0 - float((k * 11) % 72))
	var up: Array = []
	for i in (pl.bands as PackedFloat32Array).size():
		if pl.bands[i] > 0.0:
			up.append(i)
	if up.is_empty():
		return muzzle
	var rc: Rect2 = pl.call("hit_rect")
	var band: int = up[k % up.size()]
	return Vector2(muzzle.x, rc.position.y + (float(band) + 0.5) * 16.0 + float((k * 5) % 7 - 3))

## Jeden strzał prawdziwymi pociskami (wszystkie śruciny) z `muzzle` w prawo; czeka, aż dolecą i paczka plam wyjdzie.
func _fire(w: int, build: int, muzzle: Vector2, seed_v: int) -> void:
	var d := Weapons.def_build(w, build)
	for dd in Weapons.pellet_dirs(d, Vector2.RIGHT, seed_v, 0.0):
		var pr := Projectile.new()
		pr.launch(w, muzzle, dd, 1, true, 0.0, build)
		get_tree().current_scene.add_child(pr)
	await _frames(SHOT_GAP)

func _shooting() -> void:
	level.reset_breakables()
	await _frames(0.1)
	for n in level.get_children():
		if n is RigidBody2D:
			n.queue_free()
	var base := Vector2(BASE_C * 16.0 + 8.0, BASE_FEET)
	_place_player(base + Vector2(-60.0, 0.0))
	var muzzle := Vector2(base.x - 24.0, base.y - 40.0)

	# rodzaj trafienia wg naboju, nie samej broni
	var slug := Weapons.build_of(_ammo_t(Weapons.SPREAD12, "slug"), 0)
	var buck40 := Weapons.build_of(_ammo_t(Weapons.GNIEW4, "buck"), 0)
	var kinds := [Breakable.hit_kind(Combat.make_info(Weapons.M83, 1.0, Vector2.ZERO, Vector2.RIGHT, 1, "bullet")),
		Breakable.hit_kind(Combat.make_info(Weapons.SPREAD12, 1.0, Vector2.ZERO, Vector2.RIGHT, 1, "bullet")),
		Breakable.hit_kind(Combat.make_info(Weapons.SPREAD12, 1.0, Vector2.ZERO, Vector2.RIGHT, 1, "bullet", slug)),
		Breakable.hit_kind(Combat.make_info(Weapons.GNIEW4, 1.0, Vector2.ZERO, Vector2.RIGHT, 1, "bullet", buck40)),
		Breakable.hit_kind(Combat.make_info(Weapons.WIDMO1, 1.0, Vector2.ZERO, Vector2.RIGHT, 1, "rail")),
		Breakable.hit_kind(Combat.make_info(Weapons.LR7, 1.0, Vector2.ZERO, Vector2.RIGHT, 1, "beam")),
		Breakable.hit_kind({"w": Weapons.SPREAD12, "type": "bullet", "amount": 1.0})]
	check("ostrzał: rodzaj trafienia wg naboju — M-83, śrut, Brenneke, kartacz 40 mm, szyna, wiązka, bez danych naboju %s" % str(kinds),
		kinds == ["bullet", "pellet", "slug", "pellet", "rail", "beam", "pellet"])
	var with_slug := true
	for mk in Breakable.MATERIALS:
		var br: Array = Breakable.MATERIALS[mk]["breaks"]
		with_slug = with_slug and br.has("pellet") == br.has("slug")
	check("ostrzał: Brenneke niszczy to samo co śrut (dotychczasowe zachowanie)", with_slug)

	# tabela: prawdziwe pociski każdej broni i naboju w deski, celownik przesuwany po wysokości (S1: liczby z planu ±1)
	var rows := [["P-83", Weapons.P64, ""], ["M-83 PS", Weapons.M83, ""], ["M-83 US", Weapons.M83, "us"], ["M-83 BZ", Weapons.M83, "bz"],
		["M-83 HOT", Weapons.M83, "hot"], ["SPREAD-12 śrut", Weapons.SPREAD12, ""], ["SPREAD-12 Brenneke", Weapons.SPREAD12, "slug"],
		["PELLET-8", Weapons.SRUT8, ""], ["WRATH-4 kartacz", Weapons.GNIEW4, "buck"], ["SINEW-6", Weapons.CIEGNO6, ""]]
	var shots_of := {}
	var events := [0]                    # licznik w tablicy: lambda łapie zmienne lokalne przez wartość
	var on_noise := func(_a: float, _p: Vector2, tag: String) -> void:
		if tag == "wall":
			events[0] += 1
	NoiseMgr.noise_added.connect(on_noise)
	for i in rows.size():
		var row: Array = rows[i]
		var t := 0 if String(row[2]) == "" else _ammo_t(int(row[1]), String(row[2]))
		var build := Weapons.build_of(t, 0)
		var pl := _barrier("Shoot%d" % i, base)
		await _frames(0.1)
		var shots := 0
		var noise0 := NoiseMgr.level
		var broken := false
		while shots < SHOT_CAP:
			var hp0 := float(pl.hp)
			await _fire(int(row[1]), build, _aim_row(muzzle, shots, pl), 100 + shots)
			shots += 1
			if not is_instance_valid(pl) or pl.is_queued_for_deletion():
				broken = true
				break
			if shots >= BOUNCE_TRIES and float(pl.hp) == 60.0 and hp0 == 60.0:
				break
		var holes: int = int(pl.hole_total) if is_instance_valid(pl) else -1
		shots_of[String(row[0])] = shots if broken else -1
		info("ostrzał deski 60 HP: %-20s %s, Uwaga +%.1f, dziur %s" % [String(row[0]),
			("rozbite po %d strzałach" % shots) if broken else ("∞ — odbija się" if is_instance_valid(pl) and float(pl.hp) == 60.0 else "po %d strzałach zostało %.0f HP" % [shots, float(pl.hp)]),
			NoiseMgr.level - noise0, "—" if holes < 0 else str(holes)])
		if is_instance_valid(pl):
			pl.queue_free()
		level._opened_walls.erase("Shoot%d" % i)
		await _frames(0.05)
	check("ostrzał: kartacz 40 mm, śrut i PELLET-8 łupią deski jak w S0: %s / %s / %s" % [str(shots_of.get("WRATH-4 kartacz")), str(shots_of.get("SPREAD-12 śrut")), str(shots_of.get("PELLET-8"))],
		int(shots_of.get("WRATH-4 kartacz", -1)) > 0 and int(shots_of["SPREAD-12 śrut"]) > 0 and int(shots_of["PELLET-8"]) > 0)
	var off := []
	for k in SHOT_PLAN:
		if absi(int(shots_of.get(k, -1)) - int(SHOT_PLAN[k])) > 1:
			off.append("%s %d (plan %d)" % [k, int(shots_of.get(k, -1)), int(SHOT_PLAN[k])])
	check("ostrzał: kule ranią deski wg przebicia — trafień do rozbicia jak w tabeli S1 ±1%s" % ("" if off.is_empty() else ": " + ", ".join(off)), off.is_empty())

	# hałas uderzeń raz na paczkę: snop SPREAD-12 (5 śrucin, deski stoją) to jedno zdarzenie hałasu przegrody, nie pięć; śruciny po odpadnięciu
	# pasu lecą przez szczelinę (S2), więc trafia ich mniej niż pięć
	var pn := _barrier("ShootNoise", base)
	await _frames(0.1)
	events[0] = 0
	await _fire(Weapons.SPREAD12, 0, muzzle, 7)
	var hits := int(pn.splat_total) if is_instance_valid(pn) else 0
	check("ostrzał: snop śrutu w deski — %d śrucin trafiło, zdarzeń hałasu przegrody %d (jedna paczka)" % [hits, int(events[0])],
		hits >= 2 and int(events[0]) == 1 and is_instance_valid(pn) and not pn.is_queued_for_deletion())
	# kolejny strzał po przerwie to nowa paczka — znów słychać
	await _frames(Breakable.SPLAT_GAP)
	events[0] = 0
	await _fire(Weapons.SPREAD12, 0, muzzle + Vector2(0.0, -30.0), 8)
	var gone := not is_instance_valid(pn) or pn.is_queued_for_deletion()          # 2 × 35 > 60: drugi snop zwykle rozbija deski (+ hałas rozbicia)
	check("ostrzał: następny strzał to nowe uderzenie w hałasie (zdarzeń %d, rozbite %s)" % [int(events[0]), str(gone)], int(events[0]) == (2 if gone else 1))
	if is_instance_valid(pn):
		pn.queue_free()
	level._opened_walls.erase("ShootNoise")
	NoiseMgr.noise_added.disconnect(on_noise)

	# cegła: kula ją tylko wyszczerbia — plamy stopnia 0, bez HP i bez komunikatu (decyzja 2)
	var pb := _barrier("ShootBrick", base, "brick")
	await _frames(0.1)
	for k in 3:
		await _fire(Weapons.M83, 0, _aim_row(muzzle, k), 20 + k)
	var chips_ok := int(pb.splat_total) == 3
	for k in (pb.splats as PackedFloat32Array).size() / 4:
		chips_ok = chips_ok and pb.splats[k * 4 + 3] == 0.0
	check("ostrzał: cegła od kul M-83 bez obrażeń, z wyszczerbieniami, bez komunikatu (HP %.0f, plam %d, komunikatów %d)" % [float(pb.hp), int(pb.splat_total), int(pb.bounce_shown)],
		float(pb.hp) == 120.0 and chips_ok and int(pb.bounce_shown) == 0)
	pb.queue_free()
	level._opened_walls.erase("ShootBrick")
	await _frames(0.1)

	await _shot_through(base)
	await _shot_rail(base)
	await _shot_edges(base, muzzle, int(shots_of.get("M-83 PS", -1)))
	await _shot_holes_state()

## S1: kula z dość dużym przebiciem przechodzi przez deski słabsza i trafia skrzynię za nimi; kula pistoletu zostaje w desce.
func _shot_through(base: Vector2) -> void:
	var muzzle := Vector2(base.x - 24.0, base.y - 9.0)          # wysokość skrzyni za deskami
	var share := {}
	for row in [["P-83", Weapons.P64, ""], ["M-83 PS", Weapons.M83, ""], ["M-83 BZ", Weapons.M83, "bz"]]:
		var t := 0 if String(row[2]) == "" else _ammo_t(int(row[1]), String(row[2]))
		var pp := _barrier("ShootPen", base)
		var cr := _crate(Vector2(base.x + 30.0, base.y))
		await _frames(0.1)
		var c0 := float(cr.hp)
		var p0 := float(pp.hp)
		await _fire(int(row[1]), Weapons.build_of(t, 0), muzzle, 300)
		await _frames(0.1)
		var d := Weapons.def_build(int(row[1]), Weapons.build_of(t, 0))
		share[String(row[0])] = [snappedf((c0 - float(cr.hp)) / float(d.damage), 0.01), snappedf(p0 - float(pp.hp), 0.01)]
		cr.queue_free()
		pp.queue_free()
		level._opened_walls.erase("ShootPen")
		await _frames(0.05)
	var ps: Array = share["M-83 PS"]
	var bz: Array = share["M-83 BZ"]
	var pm: Array = share["P-83"]
	check("ostrzał: przebicie desek — za deskami [ułamek obrażeń, HP desek] P-83 %s, M-83 PS %s, BZ %s (plan: 0, ok. 33%%, ok. 67%%)" % [str(pm), str(ps), str(bz)],
		float(pm[0]) == 0.0 and float(pm[1]) > 0.0 and absf(float(ps[0]) - 0.4 / 1.2) < 0.02 and absf(float(bz[0]) - 1.6 / 2.4) < 0.02 and float(ps[1]) > 0.0)

## S1: szyna SPECTER-1 rozbija deski jednym strzałem i leci dalej (skrzynia za nimi); cegłę tylko wyszczerbia.
func _shot_rail(base: Vector2) -> void:
	var muzzle := Vector2(base.x - 24.0, base.y - 9.0)
	var d := Weapons.def(Weapons.WIDMO1)
	var pr := _barrier("ShootRail", base)
	var cr := _crate(Vector2(base.x + 30.0, base.y))
	await _frames(0.1)
	var c0 := float(cr.hp)
	player.weapons._server_rail(d, muzzle, Vector2.RIGHT, 1)
	await _frames(0.2)
	var broke := not is_instance_valid(pr) or pr.is_queued_for_deletion()
	var crate_hit := not is_instance_valid(cr) or cr.is_queued_for_deletion() or float(cr.hp) < c0 or bool(cr.get("exploded"))
	check("ostrzał: szyna rozbija deski jednym strzałem (%s) i leci dalej — skrzynia za nimi trafiona (%s)" % [str(broke), str(crate_hit)], broke and crate_hit)
	if is_instance_valid(pr):
		pr.queue_free()
	if is_instance_valid(cr):
		cr.queue_free()
	level._opened_walls.erase("ShootRail")
	var pb := _barrier("ShootRailBrick", base, "brick")
	await _frames(0.1)
	player.weapons._server_rail(d, muzzle, Vector2.RIGHT, 1)
	await _frames(0.2)
	check("ostrzał: szyna w cegłę — wyszczerbienie bez HP (HP %.0f, plam %d)" % [float(pb.hp), int(pb.splat_total)], float(pb.hp) == 120.0 and int(pb.splat_total) == 1)
	pb.queue_free()
	level._opened_walls.erase("ShootRailBrick")
	await _frames(0.1)

## Decyzja 8: środek dziury przepuszcza pocisk bez obrażeń, krawędź rani połową, przestrzelina kuli (bez środka) — w pełni. Seria M-83 w jeden
## punkt (S2) wybija pas na wysokości celownika najwyżej o 30% wolniej niż wynika z tabeli (`spread_shots` na całość / liczba pasów), z bliska
## i z 5 m; potem kule lecą przez szczelinę, a reszta desek stoi.
func _shot_edges(base: Vector2, muzzle: Vector2, spread_shots: int) -> void:
	var pe := _barrier("ShootEdge", base)
	await _frames(0.1)
	var y0 := base.y - 40.0
	var y1 := base.y - 70.0
	_hit(pe, Weapons.P64, 4.0, "bullet", Vector2(base.x, y0))
	_hit(pe, Weapons.SRUT8, 7.0, "bullet", Vector2(base.x, y1))     # 7 < 10 HP pasu: dziura bez odpadnięcia deski
	await _frames(Breakable.SPLAT_GAP + 0.05)
	var got := [pe.hole_pass(y0), pe.hole_pass(y0 + 0.6), pe.hole_pass(y1), pe.hole_pass(y1 + 1.3), pe.hole_pass(y1 + 2.0)]
	check("ostrzał: mnożnik przelotu — przestrzelina / obok niej / środek dziury śrutu / jej krawędź / obok %s" % str(got),
		got == [1.0, -1.0, 0.0, Breakable.EDGE_DAMAGE, -1.0])
	pe.queue_free()
	level._opened_walls.erase("ShootEdge")
	var limit := ceilf(float(spread_shots) / 6.0 * 1.3) + 1.0
	var res := {}
	var after := {}
	for dist in [16.0, 60.0]:
		var ps := _barrier("ShootPoint", base)
		await _frames(0.1)
		var band := int(ps.call("band_at", muzzle.y))
		var shots := 0
		while shots < SHOT_CAP and float(ps.bands[band]) > 0.0:
			await _fire(Weapons.M83, 0, Vector2(base.x - 8.0 - dist, muzzle.y), 500 + shots)
			shots += 1
		res[dist] = shots if float(ps.bands[band]) <= 0.0 else -1
		var hp1 := float(ps.hp)
		for k in 3:
			await _fire(Weapons.M83, 0, Vector2(base.x - 8.0 - dist, muzzle.y), 700 + k)
		after[dist] = [snappedf(hp1 - float(ps.hp), 0.1), int(ps.call("bands_up")), is_instance_valid(ps) and not ps.is_queued_for_deletion(),
			bool(ps.call("hole_at", muzzle.y)), bool(ps.call("hole_at", muzzle.y - 20.0))]
		if is_instance_valid(ps):
			ps.queue_free()
		level._opened_walls.erase("ShootPoint")
		await _frames(0.1)
	check("ostrzał: seria M-83 w jeden punkt wybija pas po %d strzałach z 1,3 m i %d z 5 m (tabela %d na 6 pasów, limit %d)" % [int(res[16.0]), int(res[60.0]), spread_shots, int(limit)],
		spread_shots > 0 and int(res[16.0]) > 0 and int(res[60.0]) > 0 and float(res[16.0]) <= limit and float(res[60.0]) <= limit)
	var a16: Array = after[16.0]
	check("ostrzał: potem kule lecą przez szczelinę — 3 strzały z bliska [HP mniej, pasów, stoi, szczelina na celowniku, pas wyżej] %s" % str(a16),
		float(a16[0]) == 0.0 and int(a16[1]) == 5 and bool(a16[2]) and bool(a16[3]) and not bool(a16[4]))
	# śrut w jeden punkt — wydruk (od S2 wybija pas lub dwa i dalej leci szczeliną)
	var pg := _barrier("ShootPointG", base)
	await _frames(0.1)
	var gs := 0
	while gs < 6 and is_instance_valid(pg) and not pg.is_queued_for_deletion():
		await _fire(Weapons.SPREAD12, 0, muzzle, 900 + gs)
		gs += 1
	info("SPREAD-12 w jeden punkt: %s" % (("rozbite po %d strzałach" % gs) if not is_instance_valid(pg) or pg.is_queued_for_deletion() else "po %d strzałach %.0f HP, pasów %d" % [gs, float(pg.hp), int(pg.call("bands_up"))]))
	if is_instance_valid(pg):
		pg.queue_free()
	level._opened_walls.erase("ShootPointG")
	await _frames(0.1)

## S1: dziury pamiętane osobno od plam — 70 przestrzelin w deskach mapy 1.2: lista plam trzyma 64 ostatnie, dziur najwyżej MAX_HOLES
## (najbliższe łączą się, żadna wysokość nie ginie); migawka stanu, reset do niej i dołączający mają wszystkie.
func _shot_holes_state() -> void:
	level.reset_breakables()
	await _frames(0.1)
	var mp: Node2D = level.get_node_or_null(_planks_at_col(158))
	check("ostrzał: deski schowka na 1.2 do próby dziur", mp != null)
	if mp == null:
		return
	var rc: Rect2 = mp.call("hit_rect")
	var ys: Array = []
	for k in 70:
		var y := rc.position.y + 3.0 + float(k) * 0.6
		ys.append(y)
		_hit(mp, Weapons.P64, 0.4, "bullet", Vector2(rc.get_center().x, y))
	await _frames(Breakable.SPLAT_GAP + 0.05)
	var all_in := func(n: Node2D) -> bool:
		for y in ys:
			if not bool(n.call("hole_at", y)):
				return false
		return true
	check("ostrzał: 70 przestrzelin — plam %d, dziur %d (limit %d), każda wysokość dalej przestrzelona" % [(mp.splats as PackedFloat32Array).size() / 4, (mp.holes as PackedFloat32Array).size() / 3, Breakable.MAX_HOLES],
		(mp.splats as PackedFloat32Array).size() / 4 == Breakable.MAX_SPLATS and (mp.holes as PackedFloat32Array).size() / 3 == Breakable.MAX_HOLES and all_in.call(mp))
	var st: Dictionary = level.breakables_state()
	var saved: Array = (st["damage"] as Dictionary).get(String(mp.name), [])
	var hl: PackedFloat32Array = (mp.holes as PackedFloat32Array).duplicate()
	level.reset_breakables()
	await _frames(0.1)
	mp = level.get_node_or_null(String(mp.name))
	var clean := mp != null and (mp.holes as PackedFloat32Array).is_empty()
	level.reset_breakables(st)
	await _frames(0.1)
	mp = level.get_node_or_null(String(mp.name)) if mp != null else null
	check("ostrzał: migawka trzyma dziury osobno (%d), reset do niej je przywraca (czysto po wipe %s)" % [(saved[2] as PackedFloat32Array).size() / 3 if saved.size() >= 3 else -1, str(clean)],
		saved.size() >= 3 and clean and mp != null and mp.holes == hl and all_in.call(mp))
	var j := _barrier("ShootJoin", Vector2(-3000.0, -3000.0))
	j.rows = mp.rows if mp != null else 3
	await _frames(0.1)
	if mp != null:
		j._splat_sync(mp.splats, float(mp.hp) / float(mp.max_hp()), mp.holes, mp.bands)
	check("ostrzał: dołączający dostaje wszystkie dziury (%d), nie tylko z 64 ostatnich plam" % ((j.holes as PackedFloat32Array).size() / 3), mp != null and j.holes == mp.holes)
	j.queue_free()
	level.reset_breakables()
	await _frames(0.1)

# ---------------------------------------------------------------- 19. pasy desek (S2)

## S2: deski dzielą się na pasy (pas na kafel wysokości, HP po równo). Cios i kula ranią pas na wysokości trafienia (nadwyżka na sąsiedni),
## wybuch wszystkie; pas na zero to szczelina dla wzroku, promienia, kul i dźwięku tylko na swojej wysokości, ale ruch i nawigacja zostają
## zamknięte, dopóki stoi choć jeden pas. Barykada `:` — przybicie wraca najniższy pas; dołączający, migawka i wipe dostają pasy.
func _bands() -> void:
	level.reset_breakables()
	await _frames(0.1)
	for n in level.get_children():
		if n is RigidBody2D:
			n.queue_free()
	var space := level.get_world_2d().direct_space_state
	var base := Vector2(BASE_C * 16.0 + 8.0, BASE_FEET)
	_place_player(base + Vector2(-60.0, 0.0))
	var pl := _barrier("Bands1", base)
	await _frames(0.1)
	var rc: Rect2 = pl.call("hit_rect")
	check("pasy: deski z 6 kafli to 6 pasów po %.0f HP (suma %.0f, maska %d)" % [float(pl.band_hp()), float(pl.hp), int(pl.band_mask())],
		(pl.bands as PackedFloat32Array).size() == 6 and is_equal_approx(float(pl.band_hp()), 10.0) and is_equal_approx(float(pl.hp), 60.0) and int(pl.band_mask()) == 63)
	var top := rc.position.y + 8.0
	var low := base.y - 9.0
	for k in 3:
		_hit(pl, 0, 4.0, "claw", Vector2(base.x, top))   # słabe drapnięcia (stopień 0) — bez dziur, sam pas
	await _frames(Breakable.SPLAT_GAP + 0.05)
	check("pasy: trzy drapnięcia w górny pas — odpada (pasy %s), nadwyżka 2 HP na pas niżej, przegroda stoi (%.0f HP)" % [str(pl.bands), float(pl.hp)],
		float(pl.bands[0]) == 0.0 and is_equal_approx(float(pl.bands[1]), 8.0) and is_equal_approx(float(pl.hp), 48.0) and is_instance_valid(pl) and not pl.is_queued_for_deletion())
	var a := Vector2(base.x - 40.0, top)
	var b := Vector2(base.x + 40.0, top)
	check("pasy: szczelina tylko na swojej wysokości — wzrok górą tak (%s), przy podłodze nie (%s), cały pas otwarty (%s / %s), pas niżej zamknięty (%s)" % [
			str(Sight.clear(space, a, b)), str(Sight.clear(space, Vector2(a.x, low), Vector2(b.x, low))), str(pl.hole_at(rc.position.y + 1.0)), str(pl.hole_at(rc.position.y + 15.0)), str(pl.hole_at(rc.position.y + 20.0))],
		Sight.clear(space, a, b) and not Sight.clear(space, Vector2(a.x, low), Vector2(b.x, low)) and pl.hole_at(rc.position.y + 1.0) and pl.hole_at(rc.position.y + 15.0)
		and not pl.hole_at(rc.position.y + 20.0) and float(pl.hole_pass(top)) == 0.0)
	var tr := Combat.trace(space, a, Vector2.RIGHT, 80.0, 0)
	var oq := PhysicsRayQueryParameters2D.create(a, b, 1 | 256)
	check("pasy: promień leci szczeliną (koniec x %+.0f), okluzja dźwięku przez nią słabsza, cios przez nią nie sięga" % (float((tr["end"] as Vector2).x) - base.x),
		float((tr["end"] as Vector2).x) > base.x + 20.0 and Sight.first_hit(space, oq).is_empty() and not Combat.clear_line(space, a, b))
	var hp0 := float(pl.hp)
	var through := Projectile.new()
	through.launch(Weapons.M83, Vector2(base.x - 30.0, top), Vector2.RIGHT, 1, true)
	get_tree().current_scene.add_child(through)
	await _frames(0.3)
	var hp1 := float(pl.hp)
	var stuck := Projectile.new()
	stuck.launch(Weapons.P64, Vector2(base.x - 30.0, low), Vector2.RIGHT, 1, true)
	get_tree().current_scene.add_child(stuck)
	await _frames(0.3)
	check("pasy: kula szczeliną przelatuje bez obrażeń (%.1f → %.1f HP), przy podłodze rani dolny pas (%.1f → %.1f)" % [hp0, hp1, hp1, float(pl.hp)],
		hp1 == hp0 and float(pl.hp) < hp1 and float(pl.bands[5]) < 10.0)
	pl.queue_free()
	await _frames(0.1)
	var pb := _barrier("Bands2", base)
	await _frames(0.1)
	_hit(pb, 0, 30.0, "blast", pb.call("body_center"))
	await _frames(Breakable.SPLAT_GAP + 0.05)
	var even := true
	for v in (pb.bands as PackedFloat32Array):
		even = even and is_equal_approx(float(v), 5.0)
	check("pasy: wybuch rani wszystkie pasy po równo (%s)" % str(pb.bands), even and is_equal_approx(float(pb.hp), 30.0))
	pb.queue_free()
	await _frames(0.1)

	# deski schowka na 1.2 (3 kafle): odpadły górny pas otwiera kafel siatki dźwięku na swojej wysokości, niższe zostają zamknięte
	var mp: Node2D = level.get_node_or_null(_planks_at_col(158))
	if mp != null:
		var col := int(mp.global_position.x / 16.0)
		var row0 := int(mp.global_position.y / 16.0) - int(mp.rows)
		for k in 5:
			_hit(mp, 0, 4.0, "claw", Vector2(mp.global_position.x, row0 * 16.0 + 8.0))   # stopień 0 — bez dziur
		await _frames(Breakable.SPLAT_GAP + 0.05)
		check("pasy: górny pas desek na 1.2 otwiera swój kafel dźwięku (%s), środkowy zamknięty (%s), pasy %s" % [str(not level._is_sound_solid(col, row0)), str(level._is_sound_solid(col, row0 + 1)), str(mp.bands)],
			not level._is_sound_solid(col, row0) and level.sound_grid._open(Vector2i(col, row0)) and level._is_sound_solid(col, row0 + 1))
		level.reset_breakables()
		await _frames(0.1)

## Pasy barykady w pustym otworze `:` (t_mine, woła `_mine`): zestrzelenie pasa po pasie — przejście dopiero przy ostatnim; przybicie wraca
## najniższy pas.
func _opening_bands() -> void:
	var on := "Opening1"
	var wd: Dictionary = level.wall_def(on)
	if wd.is_empty():
		check("pasy: pusty otwór na t_mine", false)
		return
	var feet: Vector2 = wd["pos"]
	var cell := _foot_cell(wd)
	level.plank_stock = 3
	for k in 3:
		level.nail_board(on)
	await _frames(0.1)
	var w: Node2D = level.get_node_or_null(on)
	check("pasy: barykada %d/%d (pasy %s)" % [level.boards_of(on), level.board_total(on), str(w.bands) if w else "-"],
		w != null and level.boards_of(on) == 3 and level.board_total(on) == 3 and int(w.band_mask()) == 7)
	if w == null:
		return
	_hit(w, 0, 20.0, "claw", Vector2(feet.x, feet.y - 40.0))
	_hit(w, 0, 20.0, "claw", Vector2(feet.x, feet.y - 24.0))
	await _frames(Breakable.SPLAT_GAP + 0.05)
	var nav_closed := (level.nav.find_path(feet + Vector2(-60, -2), feet + Vector2(60, -2)) as Array).is_empty()
	check("pasy: dwa górne pasy zestrzelone (pasy %s, desek %d) — przejście i nawigacja dalej zamknięte (kafel %s, ścieżka pusta %s)" % [str(w.bands), level.boards_of(on), str(level._wall_cells.has(cell)), str(nav_closed)],
		level.boards_of(on) == 1 and level._wall_cells.has(cell) and not level._opened_walls.has(on) and nav_closed)
	# dołączający i migawka: te same pasy
	var j := _barrier("BandsJoin", Vector2(-3000.0, -3000.0), "planks", 3)
	await _frames(0.1)
	j._splat_sync(w.splats, float(w.hp) / float(w.max_hp()), w.holes, w.bands)
	check("pasy: dołączający dostaje pasy (%s), nie ułamek (maska %d)" % [str(j.bands), int(j.band_mask())], j.bands == w.bands and int(j.band_mask()) == 4)
	j.queue_free()
	var st: Dictionary = level.breakables_state()
	level.reset_breakables()
	await _frames(0.1)
	level.reset_breakables(st)
	await _frames(0.1)
	w = level.get_node_or_null(on)
	check("pasy: wipe i punkt kontrolny bossa — wracają te same pasy (%s)" % (str(w.bands) if w else "-"), w != null and int(w.band_mask()) == 4 and is_equal_approx(float(w.hp), 20.0))
	if w == null:
		return
	level.plank_stock = 1
	var why := String(level.nail_board(on))
	check("pasy: przybicie wraca najniższy brakujący pas (%s, pasy %s, desek %d)" % [why, str(w.bands), level.boards_of(on)],
		why == "ok" and int(w.band_mask()) == 6 and level.boards_of(on) == 2)
	_hit(w, 0, 20.0, "claw", Vector2(feet.x, feet.y - 24.0))
	_hit(w, 0, 20.0, "claw", Vector2(feet.x, feet.y - 8.0))
	await _frames(Breakable.SPLAT_GAP + 0.05)
	check("pasy: ostatni pas zestrzelony — przejście otwarte, nawigacja = pełna budowa (%s)" % level.nav_diff_vs_full(),
		level._opened_walls.has(on) and not level._wall_cells.has(cell) and level.nav_diff_vs_full() == "")
	level.reset_breakables()
	await _frames(0.1)

# ---------------------------------------------------------------- 20. wrogowie i bot przy ostrzale desek (S3)

## S3: ostrzał desek ściąga Trzoska pod barykadę i ten się do niej dobija (nie utyka po swojej stronie), także gdy dolne pasy już odpadły
## (pazury na wysokości szczeliny przechodzą na stojący pas); bot nie strzela we wroga za deskami (promień linii ognia trafia w przegrodę,
## decyzja 7), bez desek — strzela; Stalker przez barykadę z jednym pasem przechodzi po jednym ciosie.
func _s3_enemies() -> void:
	level.reset_breakables()
	await _frames(0.1)
	for n in level.get_children():
		if n is RigidBody2D:
			n.queue_free()
	var base := Vector2(BASE_C * 16.0 + 8.0, BASE_FEET)
	_place_player(base + Vector2(-60.0, 0.0))
	player.aim_dir = Vector2.RIGHT
	var pl := _barrier("S3Planks1", base)
	await _frames(0.1)
	var tz := _enemy("trzosek", base + Vector2(120.0, 0.0))
	await _frames(0.2)
	tz.wake()
	var muzzle := Vector2(base.x - 24.0, base.y - 40.0)
	for k in 3:
		await _fire(Weapons.M83, 0, _aim_row(muzzle, k, pl), 40 + k)
	var hp0 := float(pl.hp)
	await _frames(5.0)
	var hp1 := float(pl.hp) if is_instance_valid(pl) else 0.0
	check("S3: trzy kule M-83 w deski ściągają Trzoska pod barykadę (x %+.0f) i ten drapie po ostrzale (HP %.0f → %.0f), nie utyka" % [tz.global_position.x - base.x, hp0, hp1],
		is_instance_valid(pl) and hp1 <= hp0 - 8.0 and tz.global_position.x > base.x + 8.0 and tz.global_position.x < base.x + 30.0)
	if is_instance_valid(pl):
		var b := (pl.bands as PackedFloat32Array).duplicate()
		b[4] = 0.0
		b[5] = 0.0
		pl.set_bands(b)
		var hp2 := float(pl.hp)
		await _frames(4.0)
		check("S3: dolne dwa pasy odpadły — Trzosek dalej drapie (HP %.0f → %.0f, pazury na wysokości szczeliny idą w stojący pas) i nie przechodzi szczeliną (x %+.0f)" % [hp2, float(pl.hp) if is_instance_valid(pl) else 0.0, tz.global_position.x - base.x],
			(not is_instance_valid(pl) or float(pl.hp) <= hp2 - 8.0) and tz.global_position.x > base.x + 4.0)
	tz.queue_free()
	if is_instance_valid(pl):
		pl.queue_free()
	level._opened_walls.erase("S3Planks1")
	await _frames(0.1)

	# bot nie strzela przez deski: wróg za nimi (zatrzymany — nie drapie), deski stoją; z odpadłym górnym pasem też; bez desek — strzela
	var bot: CharacterBody2D = null
	for p in get_tree().get_nodes_in_group("players"):
		if p.is_bot:
			bot = p
	if bot == null:
		check("S3: bot w drużynie", false)
		return
	_place_player(base + Vector2(-70.0, 0.0))
	var pb := _barrier("S3Planks2", base)
	await _frames(0.1)
	bot.global_position = base + Vector2(-36.0, 0.0)
	bot.velocity = Vector2.ZERO
	bot.set_physics_process(true)                  # sekcja 11 zostawia bota zamrożonego
	var te := _enemy("trzosek", base + Vector2(36.0, 0.0))
	await _frames(0.2)
	te.wake()
	te.set_physics_process(false)
	var shots := [0]                                 # strzały bota (hałas `shot:` — gracz w tej próbie nie strzela)
	var on_shot := func(_a: float, _p: Vector2, tag: String) -> void:
		if tag.begins_with("shot:"):
			shots[0] += 1
	NoiseMgr.noise_added.connect(on_shot)
	var e0 := float(te.hp)
	var p0 := float(pb.hp)
	await _frames(3.0)
	var los := int(bot.brain._los_state(te, Vector2.RIGHT))
	var b2 := (pb.bands as PackedFloat32Array).duplicate()
	b2[0] = 0.0
	pb.set_bands(b2)
	var p1 := float(pb.hp)
	await _frames(2.0)
	var blocked_shots := int(shots[0])
	check("S3: bot nie strzela we wroga za deskami (strzałów %d, linia ognia %d = ściana; deski %.0f → %.0f, z odpadłym górnym pasem %.0f → %.0f)" % [blocked_shots, los, p0, p1 + 10.0, p1, float(pb.hp)],
		blocked_shots == 0 and los == bot.brain.Los.WALL and float(pb.hp) == p1 and p1 == p0 - 10.0)
	pb.queue_free()
	level._opened_walls.erase("S3Planks2")
	await _frames(3.0)
	NoiseMgr.noise_added.disconnect(on_shot)
	check("S3: bez desek bot strzela w tego samego wroga (strzałów %d)" % int(shots[0]), int(shots[0]) > 0)
	if is_instance_valid(te):
		te.queue_free()
	bot.set_physics_process(false)
	await _frames(0.1)

## Stalker: barykada `:` z jednym pasem (dwa górne zestrzelone) pada po jednym ciosie (t_mine, woła `_mine`).
func _opening_smash() -> void:
	var on := "Opening1"
	var wd: Dictionary = level.wall_def(on)
	if wd.is_empty():
		check("S3: pusty otwór na t_mine", false)
		return
	var feet: Vector2 = wd["pos"]
	level.plank_stock = 3
	for k in 3:
		level.nail_board(on)
	var w: Node2D = level.get_node_or_null(on)
	if w == null:
		check("S3: barykada do próby Stalkera", false)
		return
	w.set_bands(PackedFloat32Array([0.0, 0.0, 20.0]))
	_away()
	var s: CharacterBody2D = await _smasher(feet + Vector2(-160, 0))
	var goal := feet + Vector2(120, 0)
	s.awake = true
	s.target_pos = goal
	s._seen_serial = NoiseMgr.noise_serial
	var tb := -1.0
	var t := 0.0
	while t < 10.0 and s.global_position.x <= feet.x + 40.0:
		NoiseMgr.level = maxf(float(NoiseMgr.level), 70.0)
		await get_tree().physics_frame
		t += 1.0 / float(Engine.physics_ticks_per_second)
		if tb < 0.0 and level._opened_walls.has(on):
			tb = t
	check("S3: Stalker przez barykadę z jednym pasem — rozbita po %.1f s (dojście + jeden cios; pełna 2,5–8 s) i idzie dalej (x %+.0f)" % [tb, s.global_position.x - feet.x],
		tb > 0.0 and tb <= 4.5 and s.global_position.x > feet.x + 40.0)
	s.queue_free()
	NoiseMgr.level = 0.0
	level.reset_breakables()
	await _frames(0.1)
