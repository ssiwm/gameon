extends Node
## Ustawienia gracza (autoload „Settings"): głośność, wstrząsy kamery, rozmiar HUD, podpowiedzi,
## pełny ekran. Zapis w user://settings.cfg (sekcja „game"; sekcję „voice" prowadzi voice.gd — rzeczy gracza (porady, rekordy) od 1.7.426
## w player.cfg aktywnej postaci, characters.gd;
## oba moduły wczytują plik przed zapisem, więc sobie nie przeszkadzają).
##
## Dodatkowo `block_game_input()` wycina akcje gry z InputMap na czas menu pauzy (lista: `Actions.blockable()`):
## wszystkie skrypty czytają je przez Input.is_action_*, więc jedno miejsce wystarcza (żeby klik w menu nie strzelał).

signal changed
signal bindings_changed             ## gracz przypisał / zresetował klawisze (ściągi i podpowiedzi się odświeżają)

const SAVE_PATH := "user://settings.cfg"
const PLAYER_FILE := "player.cfg"
const STEP := 0.1
## Wersja demo: ekran końcowy misji zachęca do dodania gry do listy życzeń. STORE_URL uzupełnić, gdy strona
## sklepu Steam będzie publiczna (puste = bez przycisku [O]).
const DEMO := true
const STORE_URL := ""
## Rodzaj głośności → szyny z default_bus_layout.tres. „Mic" (voice.gd) celowo poza listą. Pogoda ma własny suwak (WEATHER_PLAN.md D4):
## szyna „Weather” płynie do „Ambience”, więc suwak otoczenia ścisza też pogodę, a suwak pogody tylko ją.
const VOLUME_BUSES := {"master": ["Master"], "music": ["Music"], "ambience": ["Ambience"], "weather": ["Weather"], "sfx": ["SFX", "UI"]}
const SHAKE_NAMES := ["FULL", "HALF", "OFF"]
## Wibracje pada (feel.gd, rumble.gd). Osobno od „Ogranicz efekty”: tamto dotyczy obrazu, a kto nie widzi błysku, może chcieć poczuć cios.
const RUMBLE_NAMES := ["FULL", "WEAK", "OFF"]
const RUMBLE_MULT := [1.0, 0.45, 0.0]
## Efekty pogody (weather_fx.gd): FULL — pełny błysk błyskawic; REDUCED — miękka poświata zamiast błysku i mniej cząsteczek (fotowrażliwość); OFF — bez efektów.
const WEATHER_FX_NAMES := ["FULL", "REDUCED", "OFF"]
## Pierwszy plan przed płaszczyzną gry (front3d.gd, FOREGROUND_PLAN.md): ON; REDUCED — bez elementów w pasie wokół środka kadru; OFF — bez pierwszego planu.
const FRONT_NAMES := ["ON", "REDUCED", "OFF"]
const WEATHER_FX_FULL := 0
const WEATHER_FX_REDUCED := 1
const WEATHER_FX_OFF := 2
const SHAKE_MULT := [1.0, 0.5, 0.0]
## Okno i obraz (bez restartu): rozmiar okna w trybie okienkowym, synchronizacja pionowa, limit klatek, jakość efektów.
## Rozmiary okna do wyboru (indeksy zapisane w settings.cfg — nowe tylko na końcu). Menu pokazuje tylko te, które z ramką mieszczą się
## w obszarze roboczym ekranu (bez paska zadań); zapisany za duży (inny monitor) zmniejsza się do pasującego (`fit_window`).
const RES_LIST := [Vector2i(1280, 720), Vector2i(1600, 900), Vector2i(1920, 1080), Vector2i(2560, 1440), Vector2i(3200, 1800), Vector2i(3840, 2160)]
## Okno przy pierwszym starcie (gracz nie wybrał rozmiaru): 16:9 na taką część obszaru roboczego ekranu. Do 1.7.570 zawsze 1280 × 720 z
## project.godot — w 4K znaczek na środku ekranu, a na laptopie 1366 × 768 dół okna pod paskiem zadań.
const WINDOW_AUTO_FILL := 0.8
## Ramka okna (pasek tytułu, krawędzie), gdy system jej nie poda: [szerokość, wysokość] całości i [lewo, góra] przesunięcia obszaru gry.
const WINDOW_DECO_FALLBACK := [Vector2i(16, 46), Vector2i(8, 38)]
const VSYNC_NAMES := ["ON", "OFF", "ADAPTIVE"]
const VSYNC_MODES := [DisplayServer.VSYNC_ENABLED, DisplayServer.VSYNC_DISABLED, DisplayServer.VSYNC_ADAPTIVE]
const FPS_LIST := [0, 30, 60, 120, 144, 240]                       ## 0 = bez limitu
## Od tylu wątków procesora „Full CPU speed” startuje włączone: wątek pomocniczy (cpu_awake.gd) zajmuje cały rdzeń, a silnik na Windows
## nie obniża mu priorytetu, więc na mniejszym procesorze zabierałby czas grze.
const CPU_AWAKE_MIN_THREADS := 6
## Widok z oczu (strzelnica FPP, scripts/range3d/): kąt widzenia w pionie (°) i mnożnik czułości myszy i drążka.
const FP_FOV_LIST := [60, 65, 70, 74, 80, 85, 90, 100]
const FP_FOV_DEFAULT := 3                                          ## 74° — tunel jak w szpicu (RANGE_FPS_PLAN.md §7)
const FP_SENS_LIST := [0.4, 0.6, 0.8, 1.0, 1.25, 1.5, 2.0, 2.5]
const FP_SENS_DEFAULT := 3
const QUALITY_NAMES := ["LOW", "MEDIUM", "HIGH"]
## Skala renderu świata 3D (tylko viewport świata; postacie i interfejs jej nie podlegają). Poniżej 100% skaluje AMD FSR 1 —
## w 4K 75% to ok. −3 ms GPU (--perfreport 2026-10-23, RTX 3080); dla słabszych kart największa dźwignia wydajności. Mnoży się ze skalą
## z „Effects quality” (View3D._res_scale / _quality_3d_scale: LOW — viewport 50% okna rozciągany, MEDIUM — render 75% przez FSR 1).
const RENDER_SCALE_LIST := [1.0, 0.85, 0.75, 0.67, 0.5]
const VFX_MULT := [0.4, 0.7, 1.0]                                  ## ile cząsteczek i szczątków (Vfx.burst / gibs)
const POST_MULT := [0.0, 0.6, 1.0]                                 ## siła aberracji (horror_fx.gd)
## Tryb dla osób z zaburzeniami widzenia barw: filtr całego obrazu (colorblind_fx.gd).
const COLORBLIND_NAMES := ["OFF", "PROTANOPIA", "DEUTERANOPIA", "TRITANOPIA"]
## Język interfejsu: tabela tłumaczeń w translations/ui.csv (klucz = tekst angielski). Nazwy języków nie są tłumaczone.
const LOCALES := ["en", "pl"]
const LOCALE_NAMES := ["ENGLISH", "POLSKI"]
const CAM_NAMES := ["WIDE", "NORMAL", "CLOSE"]
const CAM_ZOOM := [1.6, 2.0, 2.4]      ## zoom kamery gracza; baza 640×360 → widać 400×225 / 320×180 / 267×150 j. świata
const UI_NAMES := ["SMALL", "NORMAL", "LARGE"]
## Rozmiar HUD-u: SMALL / NORMAL / LARGE. NORMAL = dawne SMALL (0,85), LARGE = dawne NORMAL (1,0); nowy SMALL jest o tyle samo mniejszy (×0,85).
const UI_MULT := [0.72, 0.85, 1.0]
## Jasność obrazu świata: ekspozycja przed tonemappingiem w EV (krokach przysłony), w wąskim zakresie ±1 EV — tyle wystarcza na monitor
## z „zjedzoną” albo podniesioną czernią, a nie pozwala rozjaśnić nocy (GDD §8.3: ciemność jest mechaniką). Ustawia ją ekran kalibracji
## (brightness_screen.gd) albo wiersz „Brightness” w menu.
const BRIGHTNESS_EV := [-1.0, -0.75, -0.5, -0.25, 0.0, 0.25, 0.5, 0.75, 1.0]
const BRIGHTNESS_DEFAULT := 4
const Actions := preload("res://scripts/actions.gd")
const GpuProbe := preload("res://scripts/gpu_probe.gd")
const SaveFile := preload("res://scripts/save_file.gd")

var volume := {"master": 1.0, "music": 1.0, "ambience": 1.0, "weather": 1.0, "sfx": 1.0}
var shake_idx := 0
var rumble_idx := 0
var weather_fx_idx := WEATHER_FX_REDUCED
var front_idx := 0                         ## indeks FRONT_NAMES (domyślnie ON)
var ui_idx := 1
var cam_idx := 1                       ## zbliżenie kamery: WIDE / NORMAL / CLOSE (CAM_ZOOM) — większe postacie kosztem pola widzenia
var hints_on := true
var interact_mark := true               ## znacznik celu [E] nad obiektem (interact_mark.gd, INTERACT_KEY_PLAN.md)
var hit_marks := true                   ## znak kierunku trafienia wokół postaci (hit_marks.gd)
## AI towarzysz (NOBOT_PLAN.md): host może grać bez bota — sam (upadek = wykrwawienie i powrót na start, druga śmierć w próbie = wipe)
## albo w dwie osoby. Decyduje host; zmiana tylko w lobby i w kryjówce (`Main.companion_editable`). Dev: `--nobot` (bez zapisu).
var ai_companion := true
var _ai_saved: Variant = null          ## wartość z pliku ustawień, gdy `ai_companion` nadpisano na czas przebiegu (`--nobot`); null — bez nadpisania
var last_join_ip := ""                 ## DOŁĄCZ PO IP: ostatni adres, z którym gracz próbował dołączyć (START_FLOW_PLAN.md D6); "" = pole puste
var res_idx := 0                       ## rozmiar okna z RES_LIST (tylko tryb okienkowy)
var vsync_idx := 0
var fps_idx := 0
var focus_pause := true                ## „Pauza po utracie okna”: gra solo otwiera menu pauzy, gdy okno przestaje być aktywne (away_pause.gd)
var cpu_awake := true                  ## „Full CPU speed”: wątek pomocniczy trzyma pełne taktowanie procesora podczas gry (cpu_awake.gd)
var fp_fov_idx := FP_FOV_DEFAULT       ## widok z oczu: indeks FP_FOV_LIST
var fp_sens_idx := FP_SENS_DEFAULT     ## widok z oczu: indeks FP_SENS_LIST
var fp_brace_toggle := false          ## osobny tryb oparcia na strzelnicy: HOLD domyślnie, TOGGLE opcjonalnie
var fp_invert_y := false               ## widok z oczu: ruch myszy / drążka w górę pochyla w dół
var quality_idx := 2                   ## LOW / MEDIUM / HIGH — rozdzielczość świata 3D (view3d.gd `_res_scale`), cienie, mgła, las, pogoda, cząsteczki
var render_scale_idx := 0              ## indeks RENDER_SCALE_LIST (0 = 100%)
var first_run := false                 ## nie było zapisanych ustawień, więc grafikę dobiera gra
var gfx_wait := false                  ## karta właśnie się mierzy (boot.gd); zapis ustawień czeka na wynik (`fit_graphics`)
var gfx_ref := 0.0                     ## wynik pomiaru: ms sceny odniesienia (gpu_probe.gd); 0 — nie było go
var gfx_pick := ""                     ## co gra dobrała do karty (`gfx_name`); „” — nic
var gfx_start := false                 ## jakość i skala to jeszcze stała reguła z pierwszego uruchomienia: nie ma wyniku pomiaru, a gracz ich nie ruszał
var mono_audio := false                ## bez panoramy w dźwięku pozycyjnym (osoby z jednostronnym słuchem)
var captions := false                  ## napisy dla dźwięków (HUD, captions.gd)
var show_fps := true                   ## licznik FPS w prawym górnym rogu (fps_overlay.gd)
var reduce_fx := false                 ## „Reduce Effects": bez wstrząsów, aberracji, pulsu zdrowia, błysku burzy i migotania
var crouch_toggle := false             ## skradanie przełączane klawiszem zamiast trzymania
## Niezawodność broni (GUNSMITH_PLAN §6): OFF — bez zużycia i zacięć, STANDARD, VETERAN — zużycie i szansa zacięcia ×2.
const RELIABILITY_NAMES := ["OFF", "STANDARD", "VETERAN"]
const RELIABILITY_MULT := [0.0, 1.0, 2.0]
## Nowy gracz (bez zapisu ustawień) gra rdzeń bez nauki warsztatu (GDD §16.0a): zacięcia OFF i obsługa CLASSIC. Do 1.7.397 domyślnie
## STANDARD i REALISTIC; zapisany wybór gracza zostaje bez zmian.
const RELIABILITY_DEFAULT := 0
const REALISTIC_DEFAULT := false
var reliability_idx := RELIABILITY_DEFAULT
var realistic_handling := REALISTIC_DEFAULT  ## obsługa broni: podrzut przy myszy, oparcie o krawędź, gorąca lufa i dwa przeładowania (REALISTIC) albo dawne zachowanie (CLASSIC) — GUNSMITH_PLAN etap 3
var colorblind_idx := 0
var locale_idx := 0
var brightness_idx := BRIGHTNESS_DEFAULT
var brightness_calibrated := false     ## gracz przeszedł już ekran kalibracji (inaczej menu główne pokazuje go przy pierwszym starcie)
var _res_dirty := false                ## gracz zmienił rozmiar okna (inaczej zostaje domyślny z projektu)
var dev_nohud: bool = "--nohud" in OS.get_cmdline_user_args()   ## dev: ukrywa HUD, celownik i plakietki graczy (nagrania i zrzuty do materiałów promocyjnych)
var fullscreen := false
var seen_tips: Array = []              ## identyfikatory podpowiedzi, które gracz już widział
var shift_best_cleared := 0            ## Nocny Dyżur: najwięcej ukończonych misji w jednej serii (rekord lokalny)
var shift_best_time := 0.0             ## Nocny Dyżur: najkrótszy czas pełnej serii w s (0 = jeszcze nikt nie ukończył)
var range_board: Array = []            ## strzelnica FPP: tablica drużyny [{who, t, w}, …] rosnąco po czasie; trzyma ją host (range_door.gd)

var _base_db := {}                     ## szyna → głośność z układu szyn (bez ustawień gracza)
var _stash := {}                       ## akcja → zdarzenia schowane na czas menu
var blocked := false

func _ready() -> void:
	for kind in VOLUME_BUSES:
		for b in VOLUME_BUSES[kind]:
			var i := AudioServer.get_bus_index(b)
			if i >= 0:
				_base_db[b] = AudioServer.get_bus_volume_db(i)
	_load()
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--brightness="):                 # dev: jasność bez zapisu (indeks BRIGHTNESS_EV, 4 = 0 EV) — zrzuty porównawcze
			brightness_idx = clampi(int(a.substr("--brightness=".length())), 0, BRIGHTNESS_EV.size() - 1)
	_apply_all()

## Przebieg testowy: każde uruchomienie headless (gra nie ma serwera dedykowanego — bez okna chodzą tylko testy, skrypty sieciowe
## `tools/test_*.sh` i narzędzia; profil i postać też nie zapisują się headless). Środowisko jak w CI, niezależne od ustawień gracza
## (1.7.738): nie czyta `settings.cfg` (domyślne jak przy pierwszym starcie: AI towarzysz, klawisze, niezawodność broni, obsługa
## CLASSIC), język angielski (chyba że `--lang=`) i nie zapisuje — porady (`mark_tip`) przepisywały wcześniej plik gracza w każdym
## przebiegu, razem z flagami dev (`--camidx=`, `--renderscale=`, `--brightness=`). Lokalnie z polskim językiem albo wyłączonym
## towarzyszem zawodziły m.in. `--bottest`, `--enemytest`, `--stalkertest`, `--destructiontest` i część `test_net_session.sh`
## (host bez flagi trybu), a w CI przechodziły.
static func is_test_run() -> bool:
	return DisplayServer.get_name() == "headless"

func _exit_tree() -> void:
	block_game_input(false)

# ---------------------------------------------------------------- wartości

func shake_mult() -> float:
	return SHAKE_MULT[shake_idx] * fx_mult()

func rumble_mult() -> float:
	return RUMBLE_MULT[rumble_idx]

## 0 przy „Reduce Effects", inaczej 1: mnożnik wszystkiego, co drży, błyska albo pulsuje.
func fx_mult() -> float:
	return 0.0 if reduce_fx else 1.0

func vfx_mult() -> float:
	return VFX_MULT[quality_idx]

## Siła obrazu horroru (aberracja): zależy od jakości, a „Reduce Effects" wyłącza ją całkiem.
func post_mult() -> float:
	return POST_MULT[quality_idx] * fx_mult()

## Efekty pogody po uwzględnieniu jakości i „Reduce Effects": pełny błysk zamienia się w miękką poświatę.
func weather_fx_effective() -> int:
	if weather_fx_idx == WEATHER_FX_FULL and (reduce_fx or quality_idx == 0):
		return WEATHER_FX_REDUCED
	return weather_fx_idx

## Mnożnik ekspozycji obrazu świata (Environment.tonemap_exposure) z ustawienia jasności.
func exposure_mult() -> float:
	return pow(2.0, float(BRIGHTNESS_EV[brightness_idx]))

func brightness_ev() -> float:
	return float(BRIGHTNESS_EV[brightness_idx])

func set_brightness(i: int) -> void:
	brightness_idx = clampi(i, 0, BRIGHTNESS_EV.size() - 1)
	_commit()

func mark_brightness_calibrated() -> void:
	brightness_calibrated = true
	_commit()

func ui_mult() -> float:
	return UI_MULT[ui_idx]

## Rozmiar względem NORMAL (1,0 = domyślny): menu (pauza, lobby) skalują się tym, żeby domyślny wygląd się nie zmniejszył.
func ui_rel() -> float:
	return UI_MULT[ui_idx] / UI_MULT[1]

func set_volume(kind: String, v: float) -> void:
	volume[kind] = snappedf(clampf(v, 0.0, 1.0), STEP)
	_apply_volume(kind)
	_commit()

func cycle_shake() -> void:
	shake_idx = (shake_idx + 1) % SHAKE_NAMES.size()
	_commit()

func cycle_rumble() -> void:
	rumble_idx = (rumble_idx + 1) % RUMBLE_NAMES.size()
	_commit()

func cycle_front() -> void:
	front_idx = (front_idx + 1) % FRONT_NAMES.size()
	_commit()

func cycle_weather_fx() -> void:
	weather_fx_idx = (weather_fx_idx + 1) % WEATHER_FX_NAMES.size()
	_commit()

func cam_zoom() -> float:
	return CAM_ZOOM[cam_idx]

func cycle_cam() -> void:
	cam_idx = (cam_idx + 1) % CAM_NAMES.size()
	_commit()

func cycle_ui() -> void:
	ui_idx = (ui_idx + 1) % UI_NAMES.size()
	_commit()

## Zapis po zmianie przypisań klawiszy (woła `Actions.set_binding` / `reset_defaults`).
func save_bindings() -> void:
	_save()
	bindings_changed.emit()

## Następny rozmiar okna z RES_LIST, który mieści się na bieżącym ekranie (większy od obecnego okna, po największym znów najmniejszy).
func cycle_res() -> void:
	var cur := window_size()
	var sizes := RES_LIST.duplicate()
	if DisplayServer.get_name() != "headless":
		var deco := _window_deco()
		sizes = fitting_sizes(_usable_rect().size, deco[0])
	var next: Vector2i = sizes[0]
	for s in sizes:
		if (s as Vector2i).y > cur.y:
			next = s
			break
	res_idx = maxi(RES_LIST.find(next), 0)           # ekran mniejszy niż 1280 × 720 z ramką: 0, a `fit_window` zmniejsza
	_res_dirty = true
	_apply_window(true)
	_commit()

## Rozmiar okna w trybie okienkowym, jaki pokazuje menu: wybrany przez gracza (dopasowany do ekranu) albo bieżący (pierwszy start).
func window_size() -> Vector2i:
	if DisplayServer.get_name() == "headless":
		return RES_LIST[res_idx]
	if _res_dirty:
		return fit_window(RES_LIST[res_idx], _usable_rect().size, _window_deco()[0])
	return DisplayServer.window_get_size()

func cycle_vsync() -> void:
	vsync_idx = (vsync_idx + 1) % VSYNC_NAMES.size()
	_apply_window()
	_commit()

func cycle_fps() -> void:
	fps_idx = (fps_idx + 1) % FPS_LIST.size()
	_apply_window()
	_commit()

## Widok z oczu: kąt widzenia w pionie (°).
func fp_fov() -> float:
	return float(FP_FOV_LIST[fp_fov_idx])

## Widok z oczu: mnożnik czułości (mysz i drążek).
func fp_sens() -> float:
	return float(FP_SENS_LIST[fp_sens_idx])

func cycle_fp_fov() -> void:
	fp_fov_idx = (fp_fov_idx + 1) % FP_FOV_LIST.size()
	_commit()

func cycle_fp_sens() -> void:
	fp_sens_idx = (fp_sens_idx + 1) % FP_SENS_LIST.size()
	_commit()

func toggle_fp_brace() -> void:
	fp_brace_toggle = not fp_brace_toggle
	_commit()

func toggle_fp_invert_y() -> void:
	fp_invert_y = not fp_invert_y
	_commit()

func cycle_quality() -> void:
	quality_idx = (quality_idx + 1) % QUALITY_NAMES.size()
	gfx_wait = false                       # wybór gracza wygrywa z pomiarem karty
	gfx_start = false
	_commit()

func cycle_render_scale() -> void:
	render_scale_idx = (render_scale_idx + 1) % RENDER_SCALE_LIST.size()
	gfx_wait = false
	gfx_start = false
	_commit()

func render_scale() -> float:
	return float(RENDER_SCALE_LIST[clampi(render_scale_idx, 0, RENDER_SCALE_LIST.size() - 1)])

func toggle_mono_audio() -> void:
	mono_audio = not mono_audio
	_commit()

func toggle_cpu_awake() -> void:
	cpu_awake = not cpu_awake
	_commit()

func toggle_focus_pause() -> void:
	focus_pause = not focus_pause
	_commit()

func toggle_show_fps() -> void:
	show_fps = not show_fps
	_commit()

func toggle_captions() -> void:
	captions = not captions
	_commit()

## Obraz gry jest zawsze w 3D (view3d.gd); wyjątkiem jest tryb headless (testy), który nic nie rysuje. `--view3dheadless`: widok i pogoda
## powstają mimo to — test stanu widoku (węzły, wersje świata, plansza) bez okna i karty graficznej (`--collapseviewtest`).
func view3d_active() -> bool:
	return DisplayServer.get_name() != "headless" or "--view3dheadless" in OS.get_cmdline_user_args()

func toggle_reduce_fx() -> void:
	reduce_fx = not reduce_fx
	_commit()

func toggle_crouch_mode() -> void:
	crouch_toggle = not crouch_toggle
	_commit()

func reliability_mult() -> float:
	return float(RELIABILITY_MULT[clampi(reliability_idx, 0, RELIABILITY_MULT.size() - 1)])

func set_reliability(i: int) -> void:
	reliability_idx = clampi(i, 0, RELIABILITY_NAMES.size() - 1)
	_commit()

func toggle_realistic_handling() -> void:
	realistic_handling = not realistic_handling
	_commit()

func cycle_locale() -> void:
	locale_idx = (locale_idx + 1) % LOCALES.size()
	TranslationServer.set_locale(LOCALES[locale_idx])
	_commit()

func cycle_colorblind() -> void:
	colorblind_idx = (colorblind_idx + 1) % COLORBLIND_NAMES.size()
	_commit()

func toggle_hints() -> void:
	hints_on = not hints_on
	_commit()

func toggle_interact_mark() -> void:
	interact_mark = not interact_mark
	_commit()

func toggle_hit_marks() -> void:
	hit_marks = not hit_marks
	_commit()

func set_ai_companion(on: bool) -> void:
	_ai_saved = null                                     # wybór gracza zastępuje nadpisanie z `--nobot`
	if on == ai_companion:
		return
	ai_companion = on
	_commit()

## Adres z pola DOŁĄCZ PO IP (lobby.gd) — zapisany od razu, bez sygnału `changed` (nic poza polem go nie pokazuje).
func set_last_join_ip(ip: String) -> void:
	if ip == last_join_ip:
		return
	last_join_ip = ip
	_save()

## Dev / testy (`--nobot`): AI towarzysz na czas przebiegu, bez zapisu. Do 1.7.502 flaga zmieniała samo pole, więc każdy inny zapis ustawień
## w przebiegu (np. `mark_tip` po podpowiedzi) utrwalał „bez bota” w profilu — a w CI następny test z botem (`--bottest`) go nie miał.
func override_ai_companion(on: bool) -> void:
	if _ai_saved == null:
		_ai_saved = ai_companion
	ai_companion = on

## Zasoby HD (modele, tekstury) są używane zawsze poza trybem headless — testy liczą wariant bez grafiki.
func hd_active() -> bool:
	return DisplayServer.get_name() != "headless"

func toggle_fullscreen() -> void:
	fullscreen = not fullscreen
	_apply_window()
	_commit()

func tip_seen(id: String) -> bool:
	return seen_tips.has(id)

func mark_tip(id: String) -> void:
	if not seen_tips.has(id):
		seen_tips.append(id)
		_save()

func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("fullscreen"):
		toggle_fullscreen()

# ---------------------------------------------------------------- zastosowanie

func _apply_all() -> void:
	var loc: String = "en" if is_test_run() else LOCALES[locale_idx]
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--lang="):
			loc = a.substr("--lang=".length())             # dev: język bez zapisu (zrzuty, testy)
	TranslationServer.set_locale(loc)
	for kind in VOLUME_BUSES:
		_apply_volume(kind)
	_apply_window(true)
	_redraw_boot_splash()

## Ekran uruchamiania silnik rysuje raz, w oknie z project.godot, zanim `_apply_window` przełączy pełny ekran albo powiększy okno;
## do pierwszej klatki gry nic go nie odświeża, więc na pełnym ekranie zajmował tylko róg (4K: lewa górna ćwiartka). Po zmianie
## okna rysujemy go jeszcze raz w nowym rozmiarze, z tymi samymi ustawieniami co silnik (`application/boot_splash/*`).
func _redraw_boot_splash() -> void:
	if DisplayServer.get_name() == "headless" or Engine.get_frames_drawn() > 0:
		return
	if not ProjectSettings.get_setting("application/boot_splash/show_image", true):
		return
	var path := String(ProjectSettings.get_setting("application/boot_splash/image", ""))
	if path == "" or not ResourceLoader.exists(path):
		return
	var tex := load(path) as Texture2D
	var img := tex.get_image() if tex else null
	if img == null or img.is_empty():
		return
	RenderingServer.set_boot_image_with_stretch(img, ProjectSettings.get_setting("application/boot_splash/bg_color", Color.BLACK),
			int(ProjectSettings.get_setting("application/boot_splash/stretch_mode", 1)),
			bool(ProjectSettings.get_setting("application/boot_splash/use_filter", true)))

func _apply_volume(kind: String) -> void:
	var v: float = volume[kind]
	for b in VOLUME_BUSES[kind]:
		var i := AudioServer.get_bus_index(b)
		if i < 0:
			continue
		AudioServer.set_bus_mute(i, v <= 0.001)
		AudioServer.set_bus_volume_db(i, float(_base_db.get(b, 0.0)) + linear_to_db(maxf(v, 0.001)))

## `place` — ustaw rozmiar i położenie okna (start gry, zmiana rozmiaru w menu). Po wyjściu z pełnego ekranu ([F11], menu) okno
## ustawiamy od nowa tak samo — wybrany rozmiar albo okno pierwszego startu, zawsze w całości na ekranie.
func _apply_window(place := false) -> void:
	if DisplayServer.get_name() == "headless":
		return
	var was_full := DisplayServer.window_get_mode() in [DisplayServer.WINDOW_MODE_FULLSCREEN, DisplayServer.WINDOW_MODE_EXCLUSIVE_FULLSCREEN]
	var cli := _window_from_cli()
	if place and not was_full and not cli:
		_place_window()
	DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_FULLSCREEN if fullscreen else DisplayServer.WINDOW_MODE_WINDOWED)
	if not fullscreen and was_full and not cli:
		_place_window()                     # po wyjściu z pełnego ekranu system oddawał przypadkowy prostokąt (pomiar: 1920 × 1080 zamiast okna ze startu)
	DisplayServer.window_set_vsync_mode(VSYNC_MODES[vsync_idx])
	Engine.max_fps = FPS_LIST[fps_idx]

## Rozmiar i położenie okna na ekranie, na którym leży: wybrany rozmiar (dopasowany) albo `auto_window_size`, wyśrodkowane w obszarze
## roboczym tak, żeby pasek tytułu i dół okna nie wychodziły poza ekran ani pod pasek zadań.
func _place_window() -> void:
	var usable := _usable_rect()
	var deco := _window_deco()
	var sz := fit_window(RES_LIST[res_idx], usable.size, deco[0]) if _res_dirty else auto_window_size(usable.size, deco[0])
	DisplayServer.window_set_size(sz)
	DisplayServer.window_set_position(window_pos(sz, usable, deco[0], deco[1]))

func _usable_rect() -> Rect2i:
	return DisplayServer.screen_get_usable_rect(DisplayServer.window_get_current_screen())

## [rozmiar ramki (całość − obszar gry), przesunięcie obszaru gry względem lewego górnego rogu ramki].
func _window_deco() -> Array:
	var full := DisplayServer.window_get_size_with_decorations() - DisplayServer.window_get_size()
	var tl := DisplayServer.window_get_position() - DisplayServer.window_get_position_with_decorations()
	if full.x <= 0 or full.y <= 0 or tl.y <= 0 or DisplayServer.window_get_mode() != DisplayServer.WINDOW_MODE_WINDOWED:
		return WINDOW_DECO_FALLBACK
	return [full, tl]

## Rozmiar okna narzucony z zewnątrz: `--resolution`, nagrywanie (Movie Maker), skrypt `-s` / `--script` i narzędzia deweloperskie
## zrzutów i pomiarów (`--shot*`, `--perf*`) — tam zostaje okno z wiersza poleceń / project.godot, jak dotąd.
func _window_from_cli() -> bool:
	if Engine.get_write_movie_path() != "":
		return true
	for a in OS.get_cmdline_args():
		if a == "--resolution" or a == "-s" or a == "--script":
			return true
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--shot") or a.begins_with("--perf"):
			return true
	return false

## Okno pierwszego startu: największe 16:9 (wielokrotność 16 × 9 px), które z ramką zajmuje do WINDOW_AUTO_FILL obszaru roboczego.
## Z ramką Windows 11: 4K (3840 × 2100 bez paska) → 2912 × 1638, 1920 × 1032 → 1392 × 783, 1366 × 728 → 960 × 540. Nie mniej niż 640 × 360.
static func auto_window_size(usable: Vector2i, deco: Vector2i) -> Vector2i:
	var room := Vector2(usable - deco) * WINDOW_AUTO_FILL
	var k := maxi(40, mini(floori(room.x / 16.0), floori(room.y / 9.0)))
	return Vector2i(16 * k, 9 * k)

## Rozmiar z listy, zmniejszony z zachowaniem 16:9, gdy z ramką nie mieści się w obszarze roboczym ekranu.
static func fit_window(sz: Vector2i, usable: Vector2i, deco: Vector2i) -> Vector2i:
	var room := usable - deco
	if sz.x <= room.x and sz.y <= room.y:
		return sz
	var k := maxi(40, mini(floori(room.x / 16.0), floori(room.y / 9.0)))
	return Vector2i(16 * k, 9 * k)

## Rozmiary z RES_LIST, które z ramką mieszczą się w obszarze roboczym; gdy żaden, jeden dopasowany (`fit_window` najmniejszego).
static func fitting_sizes(usable: Vector2i, deco: Vector2i) -> Array:
	var out := []
	for s in RES_LIST:
		if (s as Vector2i).x + deco.x <= usable.x and (s as Vector2i).y + deco.y <= usable.y:
			out.append(s)
	if out.is_empty():
		out.append(fit_window(RES_LIST[0], usable, deco))
	return out

## Położenie obszaru gry: ramka wyśrodkowana w obszarze roboczym, ale nigdy ponad jego górną ani lewą krawędzią (pasek tytułu na ekranie).
static func window_pos(sz: Vector2i, usable: Rect2i, deco: Vector2i, deco_tl: Vector2i) -> Vector2i:
	var outer := sz + deco
	var pos := usable.position + (usable.size - outer) / 2
	pos = Vector2i(maxi(pos.x, usable.position.x), maxi(pos.y, usable.position.y))
	return pos + deco_tl

func _commit() -> void:
	_save()
	changed.emit()

## Wynik pomiaru karty z pierwszego uruchomienia (gpu_probe.gd): najładniejsze ustawienie, z którym nawet duża walka zmieści się w 60 kl./s na tym ekranie.
## 0 — karty nie dało się zmierzyć, zostaje `first_run_graphics`. Gracz, który w tym czasie sam wybrał jakość albo skalę, zostaje przy swoim.
func fit_graphics(ref_ms: float, path := SAVE_PATH) -> void:
	if not gfx_wait:
		return
	gfx_wait = false
	if gfx_start and _other_game_fitted(path):
		return
	var px := gfx_screen()
	var step := GpuProbe.pick(ref_ms, px)
	if not step.is_empty():
		quality_idx = int(step[0])
		render_scale_idx = RENDER_SCALE_LIST.find(step[1])
		gfx_ref = ref_ms
		gfx_pick = gfx_name()
		gfx_start = false
		print("[GPU] %s: scena odniesienia %.2f ms, ekran %d × %d → %s (w misji do %.1f ms)" % [RenderingServer.get_video_adapter_name(), ref_ms, px.x, px.y, gfx_pick,
			GpuProbe.mission_ms(ref_ms, quality_idx, render_scale(), px)])
	_commit()

## Druga gra włączona przy pierwszym uruchomieniu zmierzyła tę samą kartę wcześniej i zapisała ustawienia, a gracz mógł już coś w niej zmienić: ta je
## przejmuje, zamiast nadpisać.
func _other_game_fitted(path: String) -> bool:
	var cf := ConfigFile.new()
	if not _read_saved(cf, path) or not cf.has_section_key("gfx", "pick"):
		return false
	_from_file(cf)
	gfx_start = false
	_apply_all()
	changed.emit()
	return true

## Ekran, do którego dobiera się grafikę: ten z oknem gry, bo pełny ekran włącza się potem jednym klawiszem.
static func gfx_screen() -> Vector2i:
	return _screen() if GpuProbe.screen == Vector2i.ZERO else GpuProbe.screen

## Jakość i skala renderu jednym napisem: „HIGH”, „MEDIUM 85%”.
func gfx_name() -> String:
	return QUALITY_NAMES[quality_idx] + ("" if render_scale_idx == 0 else " %d%%" % roundi(render_scale() * 100.0))

# ---------------------------------------------------------------- blokada wejścia (menu pauzy)

func block_game_input(on: bool) -> void:
	if on == blocked:
		return
	blocked = on
	if on:
		for a in Actions.blockable():           # wszystkie akcje poza oznaczonymi „menu" (pause, F2, F11)
			if InputMap.has_action(a):
				_stash[a] = InputMap.action_get_events(a)
				InputMap.action_erase_events(a)
				Input.action_release(a)       # trzymany klawisz nie zostaje „wciśnięty" po wycięciu zdarzeń
	else:
		for a in _stash:
			for e in _stash[a]:
				InputMap.action_add_event(a, e)
		_stash.clear()

# ---------------------------------------------------------------- Nocny Dyżur: rekord

## Zapisuje wynik serii (host). Rekord = więcej ukończonych misji albo, przy pełnej serii, krótszy czas.
## Zwraca true, gdy wynik jest nowym rekordem.
func record_shift(cleared: int, secs: float, completed: bool) -> bool:
	var better := cleared > shift_best_cleared
	if completed and (shift_best_time <= 0.0 or secs < shift_best_time):
		shift_best_time = secs
		better = true
	if cleared > shift_best_cleared:
		shift_best_cleared = cleared
	if better:
		_save()
	return better

## Zapis tablicy strzelnicy (host, range_door.gd). Testy bez okna nie nadpisują prawdziwych ustawień gracza.
func save_range_board(board: Array) -> void:
	range_board = board.duplicate(true)
	if DisplayServer.get_name() == "headless":
		return
	_save()

# ---------------------------------------------------------------- zapis

## Język przy pierwszym starcie (brak zapisu ustawień): język systemu, jeśli gra go ma (`pl_PL` → POLSKI), inaczej angielski.
## Wcześniej gra zawsze startowała po angielsku, a testerzy dostają instrukcję po polsku.
static func system_locale_idx(os_lang: String) -> int:
	return maxi(LOCALES.find(os_lang.substr(0, 2).to_lower()), 0)

## Grafika przy pierwszym starcie (brak zapisu ustawień), zanim zmierzy się karta: na zintegrowanej (laptop) MEDIUM i 75% rozdzielczości świata
## zamiast HIGH i 100%. Reguła jest ostateczna, gdy pomiaru nie ma: na zintegrowanej, w OpenGL, w uruchomieniu ze źródeł. Na pozostałych poprawia ją
## `fit_graphics`. Zwraca [quality_idx, render_scale_idx]; zapis gracza ma pierwszeństwo.
static func first_run_graphics(adapter: int) -> Array:
	if adapter == RenderingDevice.DEVICE_TYPE_INTEGRATED_GPU:
		return [1, RENDER_SCALE_LIST.find(0.75)]
	return [2, 0]

## „Full CPU speed” bez zapisu gracza (pierwszy start albo plik sprzed 1.7.886): włączone od CPU_AWAKE_MIN_THREADS wątków procesora.
static func first_run_cpu_awake(threads: int) -> bool:
	return threads >= CPU_AWAKE_MIN_THREADS

## Ekran do FIRST_RUN_UI_MAX_H px wysokości (Steam Deck 1280 × 800, laptop 1366 × 768) dostaje przy pierwszym starcie rozmiar LARGE.
const FIRST_RUN_UI_MAX_H := 900
## Rozmiar interfejsu, gdy w ustawieniach nie ma jeszcze wyboru gracza (STATION_UX_PLAN.md S0, D1a): na małym ekranie LARGE — karty
## stanowisk mają wtedy tekst ≥ 12 px (próg Steam Deck Verified), z NORMAL tylko ok. 10 px; na większym NORMAL jak dotąd. `saved` —
## indeks z pliku ustawień albo -1 (brak klucza): wybór gracza zawsze wygrywa.
static func first_run_ui(screen_h: int, saved := -1) -> int:
	if saved >= 0:
		return clampi(saved, 0, UI_NAMES.size() - 1)
	return 2 if screen_h > 0 and screen_h <= FIRST_RUN_UI_MAX_H else 1

## Ekran, na którym stoi okno gry (px; 0 — nieznany).
static func _screen() -> Vector2i:
	return DisplayServer.screen_get_size(DisplayServer.window_get_current_screen())

func _load() -> void:
	_load_global()
	_load_player()

## Rzeczy gracza (PROFILES_PLAN.md D5): obejrzane porady, rekord Nocnego Dyżuru i tablica strzelnicy żyją w `player.cfg` aktywnej postaci
## (Characters.file), nie w ustawieniach komputera. Bez postaci (headless) — tylko w pamięci.
func _load_player() -> void:
	var path := Characters.file(PLAYER_FILE)
	var cf := ConfigFile.new()
	if SaveFile.read(cf, path) == SaveFile.MISSING:
		return
	seen_tips = Array(cf.get_value("game", "seen_tips", []))
	shift_best_cleared = int(cf.get_value("shift", "best_cleared", 0))
	shift_best_time = float(cf.get_value("shift", "best_time", 0.0))
	var rb = cf.get_value("range", "board", [])
	range_board = rb if rb is Array else []

## Przełączenie postaci (Characters.activate): rzeczy gracza od zera, potem z player.cfg nowej postaci.
func reload_player() -> void:
	seen_tips = []
	shift_best_cleared = 0
	shift_best_time = 0.0
	range_board = []
	_load_player()
	changed.emit()

func _save_player() -> void:
	var path := Characters.file(PLAYER_FILE)
	if path == "":
		return
	var cf := ConfigFile.new()
	SaveFile.read(cf, path)             # trudność (difficulty.gd) leży w tym samym pliku
	cf.set_value("game", "seen_tips", seen_tips)
	cf.set_value("shift", "best_cleared", shift_best_cleared)
	cf.set_value("shift", "best_time", shift_best_time)
	cf.set_value("range", "board", range_board)
	SaveFile.write(cf, path)

## Czy w pliku ustawień jest co wczytać (do `cf`). Pusty albo nieczytelny, bez kopii, znaczy pierwsze uruchomienie, tak samo jak brak pliku: komputer
## zgasł zaraz po pierwszym zapisie. Plik zajęty przez inny program — nie: w środku są ustawienia gracza.
static func _read_saved(cf: ConfigFile, path: String) -> bool:
	return SaveFile.read(cf, path) != SaveFile.MISSING and (not cf.get_sections().is_empty() or not SaveFile.broken(path))

func _load_global() -> void:
	var cf := ConfigFile.new()
	if not is_test_run() and _read_saved(cf, SAVE_PATH):
		_from_file(cf)
		return
	locale_idx = system_locale_idx(OS.get_locale_language())
	var adapter := RenderingServer.get_video_adapter_type()
	var gfx := first_run_graphics(adapter)
	quality_idx = int(gfx[0])
	render_scale_idx = int(gfx[1])
	cpu_awake = first_run_cpu_awake(OS.get_processor_count())
	if is_test_run():                                           # testy headless zostają przy NORMAL (stałe układy)
		return
	ui_idx = first_run_ui(_screen().y)
	first_run = true
	gfx_start = true
	if adapter == RenderingDevice.DEVICE_TYPE_INTEGRATED_GPU:
		gfx_pick = gfx_name()

func _from_file(cf: ConfigFile) -> void:
	for kind in volume:
		# otoczenie miało kiedyś wspólny suwak z muzyką: zapis sprzed rozdzielenia daje mu tę samą wartość
		var fallback: float = float(cf.get_value("game", "vol_music", 1.0)) if kind == "ambience" else 1.0
		volume[kind] = clampf(float(cf.get_value("game", "vol_" + kind, fallback)), 0.0, 1.0)
	shake_idx = clampi(int(cf.get_value("game", "shake", 0)), 0, SHAKE_NAMES.size() - 1)
	rumble_idx = clampi(int(cf.get_value("game", "rumble", 0)), 0, RUMBLE_NAMES.size() - 1)
	weather_fx_idx = clampi(int(cf.get_value("game", "weather_fx", WEATHER_FX_REDUCED)), 0, WEATHER_FX_NAMES.size() - 1)
	front_idx = clampi(int(cf.get_value("game", "foreground", 0)), 0, FRONT_NAMES.size() - 1)
	ui_idx = first_run_ui(_screen().y, int(cf.get_value("game", "ui", -1)))     # stary plik bez klucza: jak pierwszy start
	cam_idx = clampi(int(cf.get_value("game", "cam", 1)), 0, CAM_NAMES.size() - 1)
	for a in OS.get_cmdline_user_args():                    # dev (spike F2b): --camidx=N wymusza WIDE / NORMAL / CLOSE na zrzucie
		if a.begins_with("--camidx="):
			cam_idx = clampi(int(a.get_slice("=", 1)), 0, CAM_NAMES.size() - 1)
	hints_on = bool(cf.get_value("game", "hints", true))
	interact_mark = bool(cf.get_value("game", "interact_mark", true))
	hit_marks = bool(cf.get_value("game", "hit_marks", true))
	ai_companion = bool(cf.get_value("game", "ai_companion", true))
	last_join_ip = String(cf.get_value("net", "last_join_ip", ""))
	fullscreen = bool(cf.get_value("game", "fullscreen", false))
	res_idx = clampi(int(cf.get_value("game", "res", 0)), 0, RES_LIST.size() - 1)
	_res_dirty = cf.has_section_key("game", "res")
	vsync_idx = clampi(int(cf.get_value("game", "vsync", 0)), 0, VSYNC_NAMES.size() - 1)
	fps_idx = clampi(int(cf.get_value("game", "fps", 0)), 0, FPS_LIST.size() - 1)
	focus_pause = bool(cf.get_value("game", "focus_pause", true))
	cpu_awake = bool(cf.get_value("game", "cpu_awake", first_run_cpu_awake(OS.get_processor_count())))
	fp_fov_idx = clampi(int(cf.get_value("fp", "fov", FP_FOV_DEFAULT)), 0, FP_FOV_LIST.size() - 1)
	fp_sens_idx = clampi(int(cf.get_value("fp", "sens", FP_SENS_DEFAULT)), 0, FP_SENS_LIST.size() - 1)
	fp_brace_toggle = bool(cf.get_value("fp", "brace_toggle", false))
	fp_invert_y = bool(cf.get_value("fp", "invert_y", false))
	quality_idx = clampi(int(cf.get_value("game", "quality", 2)), 0, QUALITY_NAMES.size() - 1)
	render_scale_idx = clampi(int(cf.get_value("game", "render_scale", 0)), 0, RENDER_SCALE_LIST.size() - 1)
	gfx_ref = float(cf.get_value("gfx", "ref_ms", 0.0))
	gfx_pick = String(cf.get_value("gfx", "pick", ""))
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--renderscale="):                 # dev: skala renderu w procentach (pomiar --perf), bez zmiany zapisu, dopóki gracz nie zmieni ustawień
			var want := float(a.substr("--renderscale=".length())) / 100.0
			for i in RENDER_SCALE_LIST.size():
				if absf(float(RENDER_SCALE_LIST[i]) - want) < absf(float(RENDER_SCALE_LIST[render_scale_idx]) - want):
					render_scale_idx = i
	reduce_fx = bool(cf.get_value("game", "reduce_fx", false))
	captions = bool(cf.get_value("game", "captions", false))
	show_fps = bool(cf.get_value("game", "show_fps", true))
	mono_audio = bool(cf.get_value("game", "mono_audio", false))
	crouch_toggle = bool(cf.get_value("game", "crouch_toggle", false))
	realistic_handling = bool(cf.get_value("game", "realistic_handling", REALISTIC_DEFAULT))
	reliability_idx = clampi(int(cf.get_value("game", "reliability", RELIABILITY_DEFAULT)), 0, RELIABILITY_NAMES.size() - 1)
	colorblind_idx = clampi(int(cf.get_value("game", "colorblind", 0)), 0, COLORBLIND_NAMES.size() - 1)
	locale_idx = clampi(int(cf.get_value("game", "locale", system_locale_idx(OS.get_locale_language()))), 0, LOCALES.size() - 1)
	brightness_idx = clampi(int(cf.get_value("game", "brightness", BRIGHTNESS_DEFAULT)), 0, BRIGHTNESS_EV.size() - 1)
	brightness_calibrated = bool(cf.get_value("game", "brightness_calibrated", false))
	Actions.load_from(cf)

func _save() -> void:
	if is_test_run() or gfx_wait:
		return
	_save_global(SAVE_PATH)
	_save_player()

func _save_global(path: String) -> void:
	var cf := ConfigFile.new()
	SaveFile.read(cf, path)
	_to_file(cf)
	if SaveFile.write(cf, path) and first_run:
		DirAccess.remove_absolute(GpuProbe.MARK)            # przy zapisanych ustawieniach nikt nie mierzy, a po ich skasowaniu znów wolno

func _to_file(cf: ConfigFile) -> void:
	for kind in volume:
		cf.set_value("game", "vol_" + kind, volume[kind])
	cf.set_value("game", "shake", shake_idx)
	cf.set_value("game", "rumble", rumble_idx)
	cf.set_value("game", "weather_fx", weather_fx_idx)
	cf.set_value("game", "foreground", front_idx)
	cf.set_value("game", "ui", ui_idx)
	cf.set_value("game", "cam", cam_idx)
	cf.set_value("game", "hints", hints_on)
	cf.set_value("game", "interact_mark", interact_mark)
	cf.set_value("game", "hit_marks", hit_marks)
	cf.set_value("game", "ai_companion", ai_companion if _ai_saved == null else bool(_ai_saved))
	cf.set_value("net", "last_join_ip", last_join_ip)
	cf.set_value("game", "fullscreen", fullscreen)
	if _res_dirty:
		cf.set_value("game", "res", res_idx)
	cf.set_value("game", "vsync", vsync_idx)
	cf.set_value("game", "fps", fps_idx)
	cf.set_value("game", "focus_pause", focus_pause)
	cf.set_value("game", "cpu_awake", cpu_awake)
	cf.set_value("fp", "fov", fp_fov_idx)
	cf.set_value("fp", "sens", fp_sens_idx)
	cf.set_value("fp", "brace_toggle", fp_brace_toggle)
	cf.set_value("fp", "invert_y", fp_invert_y)
	if not (gfx_start and cf.has_section_key("gfx", "pick")):       # druga otwarta gra zdążyła dobrać grafikę i zapisać, a tej pomiar się nie udał: jej wynik zostaje
		cf.set_value("game", "quality", quality_idx)
		cf.set_value("game", "render_scale", render_scale_idx)
	if gfx_pick != "":
		cf.set_value("gfx", "ref_ms", gfx_ref)
		cf.set_value("gfx", "pick", gfx_pick)
	cf.set_value("game", "reduce_fx", reduce_fx)
	cf.set_value("game", "captions", captions)
	cf.set_value("game", "show_fps", show_fps)
	cf.set_value("game", "mono_audio", mono_audio)
	cf.set_value("game", "crouch_toggle", crouch_toggle)
	cf.set_value("game", "realistic_handling", realistic_handling)
	cf.set_value("game", "reliability", reliability_idx)
	cf.set_value("game", "colorblind", colorblind_idx)
	cf.set_value("game", "brightness", brightness_idx)
	cf.set_value("game", "brightness_calibrated", brightness_calibrated)
	cf.set_value("game", "locale", locale_idx)
	Actions.save_to(cf)
	# kluczy gracza sprzed postaci (Characters.PLAYER_KEYS) tu nie ruszamy: zabiera je migracja, a ta mogła zostać odłożona do następnego startu
