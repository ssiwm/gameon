extends RefCounted
## Dziennik sesji (REVIEW_PLAN.md R3): co się działo w misji, w liczbach — do playtestów (GDD §16.0, §23.3).
##
## Jeden plik na uruchomienie gry: `user://sessions/<data>_<godzina>.jsonl`, jeden wiersz JSON na zdarzenie. Pisze tylko
## serwer (host widzi całą symulację), plik zostaje na jego dysku i nigdzie nie jest wysyłany. Tryb headless nie pisze
## (jak profil i zapis złomu), chyba że test poda katalog flagą `--sessionlog=KATALOG`.
##
## Zdarzenia (`ev`), każde z `t` = sekundy od startu misji (przed pierwszą misją: od startu gry):
##   mission_start  build, audio, map, kind, difficulty, mode, attempt, humans, bots, weather, equipment (ludzie: who, kit, fits, mass, a od 1.7.391
##                  także xp, level, perks, look — profil właściciela replikowany przez player.prof_xp), workshop (stan zapisu hosta), hub_seconds,
##                  mic (od 1.7.812, GATE0_PLAN.md E0: OFF / LOW / MED / HIGH / NO MIC — mikrofon hosta; ten sam klucz ma wiersz `system`),
##                  char (od 1.7.1142: id postaci hosta; `system` ma postać z włączenia gry, a w menu można założyć albo wybrać inną)
##   phase          phase (OBJECTIVE / BOSS / EXTRACT / SUCCESS / FAILED)
##   down           who, bot, source (rodzaj wroga / stalker / vein / leech / acid / blast / prop), noise, weapon, pos, phase, aim (mouse / pad / keys —
##                  czym człowiek celował przy ostatnim strzale; brak u bota, przed pierwszym strzałem i w starszych dziennikach)
##   revive         who, bot, after (s leżenia)
##   bleed_out      who, bot (wykrwawienie: powrót na start misji)
##   stalker        what (awake / asleep / swing_hit / swing_miss / close_call — ucieczka o włos od 1.7.401 / pass_in / pass_out — przechodzący
##                  Stalker 1.1), noise, target, bot, pos; od 1.7.901 (STALKER_PLAN.md ST2b) także emerge — skąd wyszedł po pobudce (how: here / spot /
##                  far / wall / dark, near — px do najbliższego człowieka), withdraw — przestał polować i odchodzi (why: sleep / hold), return — hałas
##                  zawrócił go z odejścia (s — po ilu), a asleep ma how (away — poza kadrem / wall — w ścianie / dark — rozpłynął się) i s odejścia
##   strongbox      pos, value, noise, workers — sejf wyważony (FUN_PLAN.md P2.2, od 1.7.403)
##   power          who, weapon, rounds — gracz wziął skrzynię mocy (FUN_PLAN.md P1.3, od 1.7.402)
##   peak           hold, to — Uwaga za długo na 100 opadła i zaczął się oddech (FUN_PLAN.md P1.2, od 1.7.402)
##   overcharge     pos, noise, stale, charges, awake (Stalker obudzony), locked (s przytrzymania na wabiku, 0 przy zwietrzałym — FUN_PLAN.md P0.2)
##   pos            phase, noise, p: lista graczy [{who, bot, pos, hp, crouch, dead, lamp, moths, bat}] — próbka co POS_EVERY s (mapy cieplne tras, MAPS_PLAN.md P1);
##                  `bat` (od 1.7.450) — procent baterii latarki (BATTERY_PLAN.md B0)
##   battery        who, bot, src (pickup), amount (s świecenia), before (% przed) — gracz wziął baterię 4,5 V (BATTERY_PLAN.md B1, od 1.7.450)
##   battery_empty  who, bot, phase, pos — latarka zgasła, bo bateria spadła do zera (B0, od 1.7.450)
##   item           what (flare, frag, phos, smoke, mine, charge, medkit, defib, scanner, cleankit — `Throwables.KINDS`), who, bot, pos, noise — zużyty przedmiot, rozstrzyga serwer (od 1.7.467);
##                  krzyk i Q mają własne wpisy: `noise.scream`, `overcharge`
##   hint           id (`Hints.TIPS`) — podpowiedź pokazana graczowi na hoście, raz na profil (od 1.7.468)
##   objective      what (tag / stash / generator / nest / boss), n, of, pos, who, bot — zaliczony cel lub cel poboczny (czas odcinków trasy, P2)
##   elite          what (spawn — tylko w trakcie próby / wake / kill / scream: stunned / summon: n, alive, wave / summon_break: dmg), kind, src (map / director / finale / dev), pos, hp, max_hp; wake: noise;
##                  kill: by (player_id, 0 = nikt), weapon (ostatnie źródło obrażeń), after (s od przebudzenia), dmg (źródło → obrażenia; od 1.7.466, ELITE_PLACEMENT_PLAN.md E0)
##   crate          pos, scrap, battery, planks, noise — rozbita skrzynia `k` (DESTRUCTION_PLAN.md D1, od 1.7.485)
##   lamp           name, by, shooter, noise — stłuczona lampa misji `I` (D1, od 1.7.487; by / shooter / noise od 1.7.493)
##   window         name, by, shooter, noise — stłuczona szyba okna `|` (D1, od 1.7.488; by / shooter / noise od 1.7.493)
##   break          name, mat (brick / planks / grate / rubble), by (pick / blade / bullet / pellet / blast / charge / claw), shooter (id gracza,
##                  -1 = nie gracz), src (rodzaj wroga, gdy rozbił wróg), pos, noise, held (s od ostatniej przybitej deski — tylko barykada
##                  przybita w tej próbie) — rozbita przegroda albo odkopany gruz (D0–D3, od 1.7.493)
##   barricade      wall, boards (stojące deski po przybiciu), planks (zapas desek), noise — przybita deska (D2b, od 1.7.491)
##   support        name, zone, by, shooter — złamany stempel `!` (D3, od 1.7.492)
##   cave           zone, crushed (zasypani wrogowie) — strefa `^` zawalona (D3, od 1.7.492)
##   dig_find       zone, find (indeks znajdźki w strefie), kind (rodzaj z ziarna), item (co wypadło: scrap / ammo / supply / battery / part,
##                  "" — nic), by (pick / blade / blast), pos, noise — znajdźka odkopana w strefie wydobycia (D5 część 2, od 1.7.503)
##   dig_fall       zone, cells (narożniki bryły), drop (spadek w px), pos, noise — wyspa w strefie wydobycia spadła i wylądowała (od 1.7.504)
##   dig_refresh    map, round — pula znajdziek mapy odnowiona po 3 udanych misjach gdzie indziej (od 1.7.505; w dig_find rodzaj „small” = drobnica
##                  z miejsca wykopanego w puli)
##                  Raport: sekcja „Niszczenie” w tools/session_progress.py (próby od 1.7.485)
##   dig_wake       zone, stage (1 drapanie / 2 bliżej / 3 wyjście), hits, map — zapowiedź K3; od 1.7.829 (DIG_FUN_PLAN.md G0) także stage 0
##                  z `aborted` = true i `from` (najwyższy etap przed zgaśnięciem) — gracz przerwał kopanie i zapowiedź zgasła bez wyjścia;
##                  od G2 przy stage 3 `pocket` (lupacz / trzoski / empty — co było w kieszeni)
##   dig_warn       zone, width (px przęsła), mat, t (s do zawału), by ("" — własne kopanie, inaczej sprawca podkopu), props (stemple
##                  w strefie), pos — nowe ostrzeżenie o zawale stropu w strefie wydobycia (od 1.7.829, G0)
##   dig_prop_offer zone, why (ok / nomat), warned, width, limit, room (px: największe możliwe przęsło w tym wierszu), pos — pasek akcji
##                  zaproponował stempel lokalnemu graczowi hosta (najwyżej co 15 s na strefę; od 1.7.829, G0)
##   dig_prop       zone, pos, props — postawiony stempel; dig_collapse — zone, width, mat, pos, hurt, crushed, props, by (zawał stropu)
##   mission_end    result (success / failed / wipe), time, downs, attempts, peak_noise, side, players, weapons, noise, scrap
##   xp             who, mission (XP za wynik misji), rows (etykiety bonusów), xp (łącznie w profilu po misji), level — po udanej misji,
##                  raport właściciela profilu (u klienta przez RPC do hosta); pisany po mission_end (PROGRESSION_PLAN.md P0.1)
##   hub_buy        clock, who, kind (weapon / part / supply / order / research / machining / service), id, cost, ok, reason, bank (po operacji)
##                  — rozstrzygnięta operacja warsztatu na serwerze, także w kryjówce, poza misją (P0.4); bez odmów „station” i „repeat”;
##                  reason „lost” (od 1.7.1149): gość rozłączył się, zanim potwierdził wymienioną część, a złom wrócił do drużyny
##   hub_enter      clock, map, humans, bots — drużyna weszła do kryjówki (od 1.7.531, plan układu kryjówki E0); dalej wiersze kryjówki mają
##                  `s` = sekundy od tego wejścia
##   hub_pos        s, p: lista graczy [{who, bot, pos}] — próbka co HUB_POS_EVERY s w kryjówce (mapa cieplna, postoje przy stanowiskach)
##   hub_station    s, who, station (bench / locker / service / press / pyro / lab / lathe), cue (od 1.7.869: stan napisu przy podejściu —
##                  collect / urgent / goal / idle, STATION_UX_PLAN.md S2; brak — karta otwarta z kodu) — gracz otworzył panel stanowiska
##                  (klient zgłasza hostowi przez Scrap); raport: sekcja „Kryjówka” w tools/session_progress.py
##   hub_station_end s, who, station, time (s przy stanowisku), first_act (s do pierwszej akcji: zakup, montaż, zamówienie, czyszczenie,
##                  perk, wygląd; -1 — nic) — zamknięty panel stanowiska (od 1.7.702, WORKSHOP_IMMERSION_PLAN.md R5); raport: hub_moves
##   system         gpu, gpu_vendor, cpu, threads, ram_gb, os, screen, window, fullscreen, quality, render_scale, vsync, fps_cap, cpu_awake
##                  (od 1.7.886: ustawienie „Full CPU speed”), debug (true — paczka z `export_build.sh --debug` albo gra ze źródeł: skrypty są w nich
##                  wolniejsze, więc raporty nie liczą takiej płynności razem ze zwykłą paczką), source (true — gra ze źródeł); starsze dzienniki
##                  nie mają obu pól — raz na plik, przy jego otwarciu. Gdy grafikę dobrała gra przy pierwszym uruchomieniu (gpu_probe.gd), także
##                  w następnych sesjach: gfx_pick (co wybrała, np. „MEDIUM 85%”), gfx_own (gracz ma już coś innego) i gfx_ref (ms sceny
##                  odniesienia na tej karcie; brak na zintegrowanej, której się nie mierzy)
##   perf           map („menu” poza sesją, od 1.7.461; wcześniej domyślna mapa spod menu), fps, avg, p50, p95, p99 (od 1.7.461), max (ms klatki),
##                  spikes (klatki > PERF_SPIKE_MS), gpu (ms GPU viewportów widoku 3D), up (s od startu gry); raport: tools/session_perf.py
##                  Od 1.7.462 także główny wątek: v3d (ms skryptu widoku 3D), rcpu (ms CPU renderu), proc i phys (ms, średnie z sekundowych szczytów
##                  silnika — Performance.TIME_*), steps (kroki fizyki na klatkę; powyżej 1 gra nadrabia), mouse (zdarzenia ruchu myszy na sekundę);
##                  od 1.7.464 awake (średnio obudzonych wrogów, tylko host) i onscreen (średnio wrogów w kadrze)
##                  Od 1.7.733 rozbicie GPU: gpu_w (świat), gpu_a (warstwa graczy) — razem `gpu` — i gpu_ui (okno: złożenie warstw,
##                  efekty ekranu, interfejs; poza `gpu`), draws (wywołań rysowania na klatkę), prims (tys. prymitywów na klatkę), vram (MB w chwili
##                  próbki). Skok `gpu` bez zmiany draws / prims / vram wskazuje obce obciążenie karty (inny program), nie scenę gry
##                  Od 1.7.886 spin: część klatek próbki (0–1), w których pracował wątek pełnego taktowania procesora (cpu_awake.gd);
##                  0 przy wyłączonym ustawieniu, w tle i w menu — takich próbek nie porównuj z resztą bez tego pola
##                  window, fullscreen, vsync, fps_cap, cpu_awake, mic (od 1.7.1142): tylko te, które są już inne niż w `system`. Ten wiersz powstaje
##                  przy pierwszym obrazie menu, więc przy pierwszym uruchomieniu nie zna jeszcze odpowiedzi gracza na pytanie o mikrofon
##                  gfx (np. „LOW”): jakość i skala renderu, tylko gdy gracz zmienił je po otwarciu pliku (inne niż w `system`); gfx_est: ile ms karty ma
##                  zająć przy tych ustawieniach i tym oknie największa walka w najdroższym miejscu misji (tylko z gfx_ref; porównuj z `gpu` + `gpu_ui`)
##                  Od 1.7.1119 max_t (chwila najdłuższej klatki próbki, w tych samych sekundach co `t`) i max_pos (gdzie stał wtedy lokalny gracz;
##                  brak w menu, przed wejściem postaci i gdy w tej klatce zmieniła się mapa). Od tej samej wersji `max` i `spikes` nie liczą
##                  pauzy jako jednej długiej klatki
##                  — próbka co PERF_EVERY s, także w kryjówce i u klienta (od 1.7.367): klient pisze własny plik z samymi wierszami system, boot,
##                  load, perf, freeze, error i crash_prev, bo wydajność jest jego sprzętu, a reszta dziennika to symulacja hosta
##   freeze         (od 1.7.1119) obraz stał co najmniej FREEZE_MS poza planszą wczytywania; wiersz powstaje od razu, `t` i `up` (s od startu gry)
##                  to koniec przestoju. ms, n (który w sesji, najwyżej FREEZE_LIMIT), map, from (poprzednia mapa, gdy zmieniła się w tej klatce — obraz stał
##                  między mapami, więc bez phase i pos), phase (jak w `phase`, w kryjówce HUB), pos (lokalny gracz),
##                  panel (otwarte stanowisko, `pause`, a poza sesją ekran menu), pipes (potoki GPU skompilowane w tej klatce: canvas / mesh /
##                  surface / draw / spec — `draw` to kompilacja dopiero przy rysowaniu, czyli materiał, którego rozgrzewka nie objęła), vram (MB przyrostu),
##                  nodes (przyrost węzłów), v3d (ms skryptu widoku 3D), render (ms rysowania z oczekiwaniem na potoki). Zerowych pól nie ma.
##                  `cause` mają wiersze, których nie wolno liczyć jako zacięcia gry: focus (okno straciło albo odzyskało fokus chwilę wcześniej), bg (gra
##                  w tle), size (zmiana rozmiaru okna), window (system trzymał okno: pasek tytułu, przyciski okna), sleep (powyżej SLEEP_MS: uśpiony
##                  komputer), boot (pierwszy obraz po starcie), scene (powrót z sesji do menu); mają osobny limit FREEZE_ODD_LIMIT.
##                  `during` (focus / bg / size) zamiast `cause`: okno zmieniło się w trakcie, ale co najmniej pół klatki zjadła zmierzona praca gry
##                  (v3d albo rysowanie z kompilacją potoków) — to zacięcie, a Alt+Tab bywa tylko reakcją gracza na nie
##   error          (od 1.7.1119) kind (script / shader / engine / more — wspólny wpis ponad limit różnych błędów), text, file, line, func, n (ile razy
##                  dotąd), map (przy tym powtórzeniu), engine (miejsce w silniku, gdy file i line wskazują skrypt, który go wywołał) — jeden wiersz
##                  na różny błąd, kolejne przy 10., 100.… powtórce i przy wyjściu (error_tap.gd)
##   crash_prev     (od 1.7.1119) poprzednie uruchomienie nie zamknęło się czysto: build, start, map, phase (LOADING — pod planszą, BOOT — na pierwszym
##                  obrazie gry, zanim powstało menu), up (s gry, z dokładnością do próbki `perf`), log (jego dziennik), engine_log (kopia logu silnika obok
##                  dzienników), shared (true: dalsza część tej kopii jest wspólna z drugą grą uruchomioną w trakcie na tym komputerze), how (crash — silnik
##                  wypisał ślad, przy `shared` może być drugiej gry / cut — log się urywa: proces zabity, brak prądu albo awaria w wersji release)
##                  (run_mark.gd)
##   boot           menu_s — s od startu procesu do pierwszej klatki interfejsu bez planszy wczytywania (menu albo pierwsze uruchomienie);
##                  autoload_s — do wejścia autoloadów (start silnika, wczytanie i kompilacja skryptów autoloadów z ich preloadami),
##                  boot_s — do pierwszego obrazu gry, czyli tła i tytułu menu (boot.gd, od 1.7.1127; tylko gotowa paczka),
##                  main_s — do `main._ready` (reszta skryptów i scena główna); raz na proces, każdy peer (od 1.7.825, START_FLOW_PLAN.md E0/E3)
##   load           map, from (poprzednia mapa albo „menu”), s (od wejścia planszy do jej zejścia), top (trzy najdroższe kroki budowy
##                  `_build_steps` / etapy rozgrzewki „warmN” → ms) — jedno wczytywanie mapy, każdy peer (od 1.7.825, E0); raport: tools/session_perf.py
## Wipe w kampanii kończy próbę wierszem mission_end, po którym idzie mission_start z kolejnym numerem próby.
## `weapons`: klucz broni → {shots, noise, dmg, kills, hits}; hits — strzały ludzi i botów, które trafiły wroga, liczone jak w `players[id].aim` (brak
## w starszych dziennikach i przy broni bez takich strzałów, np. maczecie i HKM-9). `noise`: źródło → {n, sum} (strzały pod kluczem `shot`; od 1.7.402 świat ma znaczniki
## `enemy` — po limicie budżetu, `alarm`, `boss`, `nest`, `generator`, `handcar`, `prop`, `wall`, od 1.7.403 `strongbox` zamiast wspólnego `world`).
## `mission_end.silent` (od 1.7.403): cichy cel dotrzymany — Uwaga < 60 przez cały cel główny (FUN_PLAN.md P2.1).
## `mission_end.dig` (od 1.7.601, DIG_LOOT_PLAN.md K0): strefa → hits, clink, cracks, blasts, claw, s, ore, finds, first_hit, first_find,
## woke, chamber, enter, people; od 1.7.829 (DIG_FUN_PLAN.md G0) także vein (narożników żyły w strefie, przy pierwszym ciosie), vein_dug
## (wykopanych), warns (ostrzeżeń o zawale), aborted (zgasłych zapowiedzi K3), done (1 — wszystkie cenne znajdźki wyjęte, G3),
## cracks_chain (najdłuższa seria ciosów w szczelinę, G3).
## `players[id]` (od 1.7.391): oprócz name, kills, downs, revived, dmg także `kinds` (rodzaj wroga → zabójstwa) i `xp_kills` (XP za te zabójstwa) — P0.1, P0.3;
## od 1.7.401 (FUN_PLAN.md P0.5) `revives` (podniesienia kolegów), `escapes` (ucieczki o włos), `lures` (udane Q), `noise` (własny hałas gracza).
## `players[id].aim` (starsze dzienniki go nie mają): celność człowieka osobno dla każdego sposobu celowania, żeby porównać pada z myszą:
## {mouse / pad / keys → {s, shots, hits, weak, kills, dmg, guns: klucz broni → te same pola}}; bot nie ma wpisu.
##   mouse — kursor; pad — prawy drążek, a gdy jest puszczony, kierunek ruchu; keys — kierunek ruchu z klawiatury, kiedy mysz nie celuje.
##   shots — naboje przyjęte przez serwer; hits — strzały, które trafiły wroga, więc śrut, przebicie, odłamki i kasety jednego strzału dają najwyżej
##   jedno trafienie; weak — z tego w głowę albo w odsłonięty brzuch i łeb Łupacza (wybuch nigdy); kills, dmg — zadane samym strzałem, bez dopalania.
##   s — sekundy walki: czas od poprzedniego strzału gracza, najwyżej AIM_GAP_MS. Marsz, łup i kryjówka go nie rozmywają, a długie celowanie się liczy.
##   Wiązka LR-7: strzał = tik 0,1 s, czyli jedna jednostka ogniwa, tak jak w `weapons[…].shots`.
##   Strzałem nie jest cios, granat ręczny, mina, ładunek, pułapka, płomień HKM-9 ani nabój dymny i oświetlający (nie celują we wroga).
##   Bossowie, gniazda i Stalker nie dają `weak`: nie mają głowy, a otwarta paszcza Żyły i wynurzenie Pijawki to dobra chwila, nie miejsce.
##   Pudłem jest trafienie w kolegę, skrzynię, beczkę, lampę, szybę i deski; trafieniem — także w gniazdo oraz w Stalkera i płytę Łupacza, choć ich nie rani.
##   Strzał w Ćmę to zawsze pudło (rani ją tylko cios), a wybuch obok Żyły uśpionej albo schowanej pod podłogą to trafienie bez obrażeń.
## `mission_end.items` (od 1.7.467): rodzaj przedmiotu → liczba użyć w tej próbie (te same rodzaje co zdarzenie `item`).
## `mission_start.elites` i `mission_end.elites` (od 1.7.466): [{kind, src, pos, hp, max_hp, woke}] — elity na mapie, także przeżyłe.
## `mission_end.director` (od 1.7.466): run (s fazy celu), relax, breath, stress, groups (s blokady odliczania, mogą się nakładać), open (s odliczania), spawns, no_spot.
## `mission_start.checkpoint` = "boss": próba od punktu kontrolnego walki z bossem (FUN_PLAN.md P0.3), na B1 od 1.7.815 "phase2" / "phase3"
## (punkt kontrolny fazy Pijawki, zdarzenie `checkpoint` {phase}; GATE0_PLAN.md E4 K1); `mission_start.via` = "direct" (od 1.7.404):
## próba wybrana na karcie wyniku jako „od razu następna misja”, bez kryjówki (P0.4). Raport przed / po: `tools/fun_report.py`.
## `scrap` (od 1.7.347, strojenie ekonomii warsztatu): {dropped — złom, który wypadł z wrogów i bossa w tej próbie, loot — zebrany łup,
## bonus — premia za misję (0 przy wipe)}; do banku trafia loot + bonus, tylko przy sukcesie.
## `battery` (od 1.7.450, BATTERY_PLAN.md B0): {dropped — baterie, które wypadły z wrogów, gniazd ćm i sejfów (bez leżących na mapie), picked — zebrane,
## empty — ile razy komuś zgasła pusta latarka, charger — ile razy ktoś zaczął się ładować przy ładowarce (od 1.7.452, B3)}.

const DIR := "user://sessions"
const PHASES := ["OBJECTIVE", "BOSS", "EXTRACT", "SUCCESS", "FAILED"]
const AIMS := ["mouse", "pad", "keys"] ## sposoby celowania w dzienniku; indeks idzie siecią (weapon_controller._aim_request)
const AIM_MOUSE := 0
const AIM_PAD := 1
const AIM_KEYS := 2
const AIM_GAP_MS := 5000               ## najdłuższa przerwa między strzałami liczona jako walka: mieści każde przeładowanie, nie mieści marszu do następnej grupy
const AIM_ZERO := {"s": 0.0, "shots": 0, "hits": 0, "weak": 0, "kills": 0, "dmg": 0.0}
const SHOTS_KEPT := 1024               ## tyle ostatnich strzałów pamięta, czy już trafiły; czterech graczy ogniem ciągłym zużywa je w ok. 20 s, a pocisk leci najwyżej kilka
const SHOT_AIM := 3                    ## bajt strzału w `_shots`: sposób celowania + 1 (0 — bot albo nieznany)…
const SHOT_HIT := 4                    ## …czy już trafił…
const SHOT_WEAK := 8                   ## …i czy już trafił w słaby punkt
const POS_EVERY := 3.0                 ## s między próbkami pozycji graczy (zdarzenie `pos`): ok. 120 B na gracza, 10 min w duecie ≈ 50 KB
const HUB_POS_EVERY := 1.0             ## s między próbkami pozycji w kryjówce (`hub_pos`): ok. 40 B na gracza, pobyt 100 s w duecie ≈ 8 KB
const PERF_EVERY := 10.0               ## s między próbkami wydajności (zdarzenie `perf`): ok. 130 B, godzina gry ≈ 47 KB
const PERF_SPIKE_MS := 50.0            ## klatka dłuższa niż tyle ms to przestój (zacięcie widoczne przy 60 kl./s)
const FREEZE_MS := 200.0               ## od tylu ms klatka dostaje własny wiersz `freeze`
const FREEZE_LIMIT := 200              ## wierszy `freeze` w sesji; dalsze widać już tylko w `perf` (max, spikes)
const FREEZE_ODD_LIMIT := 50           ## osobno wierszy z `cause`: Alt+Tab nie może zjeść miejsca na prawdziwe zacięcia
const SLEEP_MS := 30000.0              ## dłuższa przerwa to uśpiony komputer, nie klatka
const FOCUS_NEAR_US := 2000000         ## zmiana fokusu albo rozmiaru okna do 2 s przed klatką tłumaczy jej długość
const GpuProbe := preload("res://scripts/gpu_probe.gd")
const RunMark := preload("res://scripts/run_mark.gd")
const ErrorTap := preload("res://scripts/error_tap.gd")

static var enabled := DisplayServer.get_name() != "headless"
static var dir := DIR                  ## katalog plików; testy podmieniają go flagą --sessionlog=
static var path := ""                  ## plik bieżącej sesji ("" = jeszcze nieotwarty)
static var _file: FileAccess
static var _open_failed := false
static var _in_mission := false
static var _hub_t0 := -1               ## ms zegara silnika przy wejściu do kryjówki (hub_start); -1 = drużyna nie jest w kryjówce
static var _t0 := 0                    ## ms zegara silnika w chwili startu misji
static var _noise := {}                ## źródło → [liczba zdarzeń, suma Uwagi]
static var _weapons := {}              ## klucz broni → {shots, noise, dmg, kills}, a po strzale z note_shot także hits
static var _dmg_by := {}               ## id gracza → {klucz broni → obrażenia}
static var _aim := {}                  ## id gracza → {sposób celowania → {klucz broni → AIM_ZERO}}
static var _aim_last := {}             ## id gracza → ms zegara silnika przy jego ostatnim strzale
static var _shot := 0                  ## numer ostatniego strzału; pocisk niesie swój, żeby kilka trafień liczyło się raz
static var _shot_from := 0             ## strzały do tego numeru padły przed tą próbą
static var _shots := PackedByteArray() ## pierścień SHOTS_KEPT bajtów (SHOT_*)
static var _scrap_drop := 0            ## złom wyrzucony przez wrogów i bossa w tej próbie (podniesiony czy nie)
static var _battery := {}              ## baterie w tej próbie: dropped / picked / empty (mission_end.battery)
static var _items := {}                ## rodzaj przedmiotu → użycia w tej próbie (mission_end.items)
static var _dig := {}                  ## strefa wydobycia → {hits, clink, blasts, s, ore, finds, first_hit, first_find, enter_P<n>} w tej próbie (mission_end.dig, DIG_LOOT_PLAN.md K0)
static var _mole := {}                 ## Łupacz w tej próbie: rises / emerges / hits / dmg / stuck / deaths (mission_end.mole, LUPACZ_PLAN.md L0)
static var _kills_by := {}             ## id gracza → {rodzaj wroga → zabójstwa} (tylko zabójstwa dające XP: ludzie)
static var _xp_by := {}                ## id gracza → XP za zabójstwa w tej próbie
static var _build := ""
static var _gfx := ""                  ## jakość i skala renderu z wiersza `system`; „” — pliku jeszcze nie ma
static var _setup := {}                ## to, co z tego wiersza gracz może zmienić później (_setup_now); „{}” — pliku jeszcze nie ma
static var _ft := PackedFloat32Array()  ## ms klatek od ostatniej próbki `perf`
static var _gpu := 0.0                 ## suma ms GPU obserwowanych viewportów od ostatniej próbki
static var _gpu_each := PackedFloat64Array()  ## suma ms GPU każdego obserwowanego viewportu osobno (gpu_w, gpu_a)
static var _gpu_ui := 0.0              ## suma ms GPU okna (root: złożenie warstw, efekty ekranu, interfejs) od ostatniej próbki
static var _draws := 0.0               ## suma wywołań rysowania po klatkach od ostatniej próbki
static var _prims := 0.0               ## suma prymitywów po klatkach od ostatniej próbki
static var _perf_t := 0.0
static var _load_t := 0.0                ## s pod planszą wczytywania od ostatniej próbki `perf` (klatki budowy mapy nie są przycięciami gry)
static var _boot_logged := false         ## zdarzenie `boot` już zapisane w tym procesie (przeładowanie sceny po sesji go nie powtarza)
static var _marks := {}                  ## etap startu → s od startu procesu (mark), dopisywane do zdarzenia `boot`
static var _started := false           ## start() już był: znacznik pracy, przestoje i błędy działają (raz na proces, scena się przeładowuje)
static var _tap: ErrorTap
static var _prev: Array[Dictionary] = []  ## awarie poprzednich uruchomień, które czekają na swój wiersz `crash_prev`
static var _tick_us := 0               ## zegar przy poprzednim sygnale process_frame (tick)
static var _gap_ms := 0.0              ## dokładny czas od poprzedniego process_frame; 0 — nieznany
static var _drawn_us := 0              ## koniec rysowania w tej klatce (0 — nie było)
static var _drawing_us := 0            ## początek rysowania
static var _awake_us := 0              ## pierwszy znak życia po rysowaniu: zdarzenie wejścia albo krok fizyki
static var _focus_us := -FOCUS_NEAR_US ## ostatnia zmiana fokusu okna
static var _size_us := -FOCUS_NEAR_US  ## ostatnia zmiana rozmiaru okna
static var _map := ""                  ## mapa z ostatniego frame(); "" — żaden widok jeszcze nie działa
static var _loading := false           ## plansza wczytywania w ostatnim frame()
static var _first_view := false        ## ostatni frame() był pierwszy w procesie
static var _scene_id := -1             ## bieżąca scena (przeładowanie po sesji) i ile klatek po jej zmianie jeszcze ją tłumaczy
static var _scene_ticks := 0
static var _base := PackedInt64Array() ## liczniki silnika z poprzedniej klatki (_counters)
static var _v3d_base := 0              ## v3d_us przy poprzednim tick()
static var _freezes := 0
static var _freezes_odd := 0
static var _state_ms := 0              ## kiedy znów zajrzeć, czy mapa albo faza się zmieniły (znacznik pracy)
static var _state_loading := false
static var _max_ms := 0.0              ## najdłuższa klatka próbki `perf`: ms, chwila (zegar silnika) i miejsce
static var _max_at := 0
static var _max_pos := []
static var fake_counters := Callable() ## testy: liczniki zamiast silnika (bez karty graficznej potoki i pamięć to same zera)
static var _gpu_vps: Array = []        ## viewporty widoku 3D z pomiarem czasu GPU (watch_viewports)
static var _rcpu := 0.0                ## suma ms CPU renderu od ostatniej próbki
static var _proc := 0.0                ## suma Performance.TIME_PROCESS (s) po klatkach od ostatniej próbki
static var _phys := 0.0                ## suma Performance.TIME_PHYSICS_PROCESS (s) po klatkach od ostatniej próbki
static var _phys_frame0 := -1          ## Engine.get_physics_frames() przy poprzedniej próbce
static var v3d_us := 0                 ## µs skryptu widoku 3D od ostatniej próbki (dopisuje view3d._process)
static var mouse_events := 0           ## zdarzenia ruchu myszy od ostatniej próbki (dopisuje input_setup._input)
static var awake_ticks := 0            ## suma obudzonych wrogów po krokach fizyki od ostatniej próbki (dopisuje enemy.gd)
static var screen_enemies := 0         ## suma wrogów w kadrze po klatkach od ostatniej próbki (dopisuje view3d._sync_enemies)
static var spin_frames := 0            ## klatki z pracującym wątkiem pełnego taktowania od ostatniej próbki (dopisuje cpu_awake._process)

static func active() -> bool:
	return enabled and not _open_failed and NoiseMgr.is_server()

## Czy zdarzenie zostałoby teraz zapisane — żeby nie składać wiersza (np. próbki pozycji) na próżno.
static func recording() -> bool:
	return active() and _in_mission

## Wersja buildu: `config/version` z project.godot + skrót commita. Eksport dostaje skrót z pliku `build_stamp.txt`
## (tools/export_build.sh, ta sama długość), gra uruchomiona ze źródeł pyta gita. Ta sama wartość jest w stopce menu głównego.
static func build() -> String:
	if _build == "":
		var stamp := ""
		if OS.has_feature("editor"):
			# ze źródeł zawsze git: build_stamp.txt zostaje w drzewie po eksporcie i przypinał stary commit (1.7.435)
			var out: Array = []
			if OS.execute("git", ["-C", ProjectSettings.globalize_path("res://"), "rev-parse", "--short=9", "HEAD"], out) == 0 and not out.is_empty():
				stamp = String(out[0]).strip_edges()
		elif FileAccess.file_exists("res://build_stamp.txt"):
			stamp = FileAccess.get_file_as_string("res://build_stamp.txt").strip_edges()
		var v := String(ProjectSettings.get_setting("application/config/version", "dev"))
		_build = v if stamp == "" else "%s+%s" % [v, stamp]
	return _build

static func xy(v: Vector2) -> Array:
	return [roundi(v.x), roundi(v.y)]

static func _setup_now() -> Dictionary:
	return {"window": xy(Vector2(DisplayServer.window_get_size())), "fullscreen": Settings.fullscreen, "vsync": Settings.VSYNC_NAMES[Settings.vsync_idx],
		"fps_cap": Settings.FPS_LIST[Settings.fps_idx], "cpu_awake": Settings.cpu_awake, "mic": Voice.log_state()}      # mic: GATE0_PLAN.md E0, kto grał z mikrofonem

static func _open() -> bool:
	DirAccess.make_dir_recursive_absolute(dir)
	var base := "%s/%s" % [dir, Time.get_datetime_string_from_system().replace("T", "_").replace(":", "-")]
	path = base + ".jsonl"
	var nr := 2
	while FileAccess.file_exists(path):              # host i klient uruchomione w tej samej sekundzie: każdy ma własny plik
		path = "%s_%d.jsonl" % [base, nr]
		nr += 1
	_file = FileAccess.open(path, FileAccess.WRITE)
	if _file == null:
		_open_failed = true
		push_warning("Session log: cannot write %s" % path)
		return false
	print("[SESSION] log: %s" % ProjectSettings.globalize_path(path))
	RunMark.note({"log": path.get_file()})
	var mem := OS.get_memory_info()
	var row := {"t": 0.0, "ev": "system", "build": build(), "debug": OS.is_debug_build(), "source": OS.has_feature("editor"),
		"gpu": RenderingServer.get_video_adapter_name(), "gpu_vendor": RenderingServer.get_video_adapter_vendor(),
		"cpu": OS.get_processor_name(), "threads": OS.get_processor_count(), "ram_gb": snappedf(float(mem.get("physical", 0)) / 1073741824.0, 0.1),
		"os": OS.get_name(), "screen": xy(Vector2(DisplayServer.screen_get_size())),
		"quality": Settings.QUALITY_NAMES[Settings.quality_idx], "render_scale": Settings.render_scale(),
		"char": Characters.active_id}       # anonimowy id postaci (PROFILES_PLAN.md D2), nie kryptonim
	_setup = _setup_now()
	row.merge(_setup)
	_gfx = Settings.gfx_name()
	if Settings.gfx_pick != "":
		row.merge({"gfx_pick": Settings.gfx_pick, "gfx_own": Settings.gfx_pick != _gfx})
	if Settings.gfx_ref > 0.0:
		row["gfx_ref"] = snappedf(Settings.gfx_ref, 0.001)
	_file.store_line(JSON.stringify(row))
	return true

## Zdarzenie w trakcie misji. Poza misją (kryjówka, menu) nic nie zapisuje.
static func event(ev: String, data := {}) -> void:
	if not active() or not _in_mission:
		return
	_write(ev, data)

static func _write(ev: String, data: Dictionary) -> void:
	if _file == null and not _open():
		return
	var row := {"t": snappedf(float(Time.get_ticks_msec() - _t0) / 1000.0, 0.1), "ev": ev}
	row.merge(data)
	_file.store_line(JSON.stringify(row))
	_file.flush()                       # po każdym wierszu: zawieszenie gry nie zjada dziennika

static func mission_start(data: Dictionary) -> void:
	if not active():
		return
	var row := {"clock": Time.get_datetime_string_from_system(), "build": build(), "mic": Voice.log_state(), "char": Characters.active_id}      # build() pyta gita — przed startem zegara
	_in_mission = true
	_hub_t0 = -1
	_t0 = Time.get_ticks_msec()
	_clear_counters()
	row.merge(data)
	_write("mission_start", row)

static func _clear_counters() -> void:
	_noise = {}
	_weapons = {}
	_dmg_by = {}
	_scrap_drop = 0
	_battery = {"dropped": 0, "picked": 0, "empty": 0}
	_items = {}
	_dig = {}
	_mole = {}
	_kills_by = {}
	_xp_by = {}
	_aim = {}
	_aim_last = {}
	_shot_from = _shot                 # pocisk z poprzedniej próby, który jeszcze leci, nie trafia w nowej
	_shots.resize(SHOTS_KEPT)

## Koniec sesji (main._reset_autoloads): liczniki poprzedniej nie przechodzą do następnej, choć skrypt żyje dalej. Plik zostaje ten sam.
static func reset_session() -> void:
	_in_mission = false
	_hub_t0 = -1
	_clear_counters()

static func mission_end(data: Dictionary) -> void:
	if not active() or not _in_mission:
		return
	var noise := {}
	for k in _noise:
		noise[k] = {"n": int(_noise[k][0]), "sum": snappedf(float(_noise[k][1]), 0.1)}
	var weapons := {}
	for k in _weapons:
		var w: Dictionary = _weapons[k]
		weapons[k] = {"shots": int(w["shots"]), "noise": snappedf(float(w["noise"]), 0.1), "dmg": roundi(float(w["dmg"])), "kills": int(w["kills"])}
		if w.has("hits"):
			weapons[k]["hits"] = int(w["hits"])
	var row := data.duplicate()
	row["weapons"] = weapons
	row["noise"] = noise
	var players: Dictionary = row.get("players", {})
	for id in _dmg_by:
		if players.has(id):
			var by := {}
			for k in _dmg_by[id]:
				by[k] = roundi(float(_dmg_by[id][k]))
			(players[id] as Dictionary)["dmg"] = by
	for id in _kills_by:
		if players.has(id):
			(players[id] as Dictionary)["kinds"] = (_kills_by[id] as Dictionary).duplicate()
			(players[id] as Dictionary)["xp_kills"] = int(_xp_by.get(id, 0))
	for id in _aim:
		if players.has(id):
			(players[id] as Dictionary)["aim"] = _aim_summary(_aim[id])
	var scrap: Dictionary = row.get("scrap", {})
	scrap["dropped"] = _scrap_drop
	row["scrap"] = scrap
	row["battery"] = _battery.duplicate()
	row["items"] = _items.duplicate()
	var dig := dig_summary()
	if not dig.is_empty():
		row["dig"] = dig
	if not _mole.is_empty():
		var mole := {}
		for k in _mole:
			mole[k] = roundi(float(_mole[k]))
		row["mole"] = mole
	_write("mission_end", row)
	_in_mission = false

# ---------------------------------------------------------------- kryjówka (plan układu kryjówki E0)

## Drużyna weszła do kryjówki (mission.log_start przy kind == "hub"): koniec próby misji i początek zegara `s` wierszy kryjówki.
static func hub_start(data := {}) -> void:
	_in_mission = false
	if not active():
		return
	_hub_t0 = Time.get_ticks_msec()
	note("hub_enter", data)

## Czy wiersz kryjówki zostałby teraz zapisany (próbki pozycji nie składają się na próżno).
static func hub_recording() -> bool:
	return active() and _hub_t0 >= 0

## Wiersz kryjówki `ev` z `s` = sekundy od wejścia (hub_start); poza kryjówką nic nie pisze.
static func hub_note(ev: String, data := {}) -> void:
	if not hub_recording():
		return
	var row := {"s": snappedf(float(Time.get_ticks_msec() - _hub_t0) / 1000.0, 0.1)}
	row.merge(data)
	_write(ev, row)

# ---------------------------------------------------------------- liczniki do mission_end

static func _weapon(key: String) -> Dictionary:
	if not _weapons.has(key):
		_weapons[key] = {"shots": 0, "noise": 0.0, "dmg": 0.0, "kills": 0}
	return _weapons[key]

## Uwaga dodana przez źródło `tag` (noise_manager._apply). Strzały przychodzą jako "shot:<klucz broni>", trafienia bronią białą jako "melee_hit:<klucz>".
static func note_noise(tag: String, amount: float) -> void:
	if not active() or not _in_mission:
		return
	var src := tag if tag != "" else "world"
	if src.begins_with("shot:"):
		var w := _weapon(src.substr(5))
		w["shots"] = int(w["shots"]) + 1
		w["noise"] = float(w["noise"]) + amount
		src = "shot"
	elif src.begins_with("melee_hit:"):
		# głośny cios w ciało (od 1.7.814, GATE0_PLAN.md E2 M2): hałas broni bez liczenia zamachu drugi raz
		var mw := _weapon(src.substr(10))
		mw["noise"] = float(mw["noise"]) + amount
		src = "melee_hit"
	if not _noise.has(src):
		_noise[src] = [0, 0.0]
	_noise[src][0] = int(_noise[src][0]) + 1
	_noise[src][1] = float(_noise[src][1]) + amount

## Obrażenia zadane bronią `key` przez gracza `shooter` (combat.apply, serwer).
static func note_damage(shooter: int, key: String, dealt: float, killed: bool) -> void:
	if not active() or not _in_mission or (dealt <= 0.0 and not killed):
		return
	var w := _weapon(key)
	w["dmg"] = float(w["dmg"]) + dealt
	if killed:
		w["kills"] = int(w["kills"]) + 1
	if not _dmg_by.has(shooter):
		_dmg_by[shooter] = {}
	_dmg_by[shooter][key] = float((_dmg_by[shooter] as Dictionary).get(key, 0.0)) + dealt

## Zabójstwo wroga `kind` przez człowieka `shooter` za `xp` XP (Profile.server_award_kill, serwer).
static func note_kill(shooter: int, kind: String, xp: int) -> void:
	if not active() or not _in_mission:
		return
	if not _kills_by.has(shooter):
		_kills_by[shooter] = {}
	_kills_by[shooter][kind] = int((_kills_by[shooter] as Dictionary).get(kind, 0)) + 1
	_xp_by[shooter] = int(_xp_by.get(shooter, 0)) + xp

## Strzał gracza `shooter` z broni `key`, przyjęty przez serwer; `aim` — sposób celowania (AIM_*, -1: bot albo jeszcze nieznany).
## Zwraca numer, który pocisk oddaje przy trafieniu (note_shot_hit); 0 — tego strzału nie liczymy.
static func note_shot(shooter: int, key: String, aim: int) -> int:
	if not recording():
		return 0
	var w := _weapon(key)
	if not w.has("hits"):
		w["hits"] = 0
	_shot += 1
	_shots[_shot % SHOTS_KEPT] = aim + 1
	if aim >= 0:
		var now := Time.get_ticks_msec()
		var g := _aim_gun(shooter, aim, key)
		g["shots"] = int(g["shots"]) + 1
		g["s"] = float(g["s"]) + float(mini(now - int(_aim_last.get(shooter, now - AIM_GAP_MS)), AIM_GAP_MS)) / 1000.0
		_aim_last[shooter] = now
	return _shot

## Strzał `nr` trafił wroga (combat.apply); `weak` — w słaby punkt. Trafienia i słabe punkty raz na strzał, obrażenia i zabójstwa za każdym razem.
static func note_shot_hit(nr: int, shooter: int, key: String, weak: bool, dealt: float, killed: bool) -> void:
	if not recording() or nr <= maxi(_shot_from, _shot - SHOTS_KEPT):
		return
	if killed and dealt <= 0.0:
		return                             # zwłoki bossa: przyjmują kule i za każdym razem odpowiadają „zabity”
	var i := nr % SHOTS_KEPT
	var was := _shots[i]
	_shots[i] = was | SHOT_HIT | (SHOT_WEAK if weak else 0)
	var hit := 0 if was & SHOT_HIT else 1
	var w := _weapon(key)
	w["hits"] = int(w.get("hits", 0)) + hit
	var aim := (was & SHOT_AIM) - 1
	if aim < 0:
		return
	var g := _aim_gun(shooter, aim, key)
	g["hits"] = int(g["hits"]) + hit
	if weak and not was & SHOT_WEAK:
		g["weak"] = int(g["weak"]) + 1
	if killed:
		g["kills"] = int(g["kills"]) + 1
	g["dmg"] = float(g["dmg"]) + dealt

static func _aim_gun(shooter: int, aim: int, key: String) -> Dictionary:
	if not _aim.has(shooter):
		_aim[shooter] = {}
	var modes: Dictionary = _aim[shooter]
	if not modes.has(aim):
		modes[aim] = {}
	var guns: Dictionary = modes[aim]
	if not guns.has(key):
		guns[key] = AIM_ZERO.duplicate()
	return guns[key]

## Celność jednego gracza do `mission_end`: sposób celowania → liczniki razem i osobno dla każdej broni (`guns`).
static func _aim_summary(modes: Dictionary) -> Dictionary:
	var out := {}
	for aim in modes:
		var all := AIM_ZERO.duplicate()
		var guns := {}
		for key in modes[aim]:
			var g: Dictionary = modes[aim][key]
			for f in all:
				all[f] += g[f]
			guns[key] = _aim_rounded(g)
		out[AIMS[aim]] = _aim_rounded(all)
		out[AIMS[aim]]["guns"] = guns
	return out

static func _aim_rounded(g: Dictionary) -> Dictionary:
	var row := g.duplicate()
	row["s"] = snappedf(float(g["s"]), 0.1)
	row["dmg"] = roundi(float(g["dmg"]))
	return row

## Zdarzenie spoza próby misji (zakupy w kryjówce, raport XP po mission_end): pisze, gdy dziennik jest aktywny, z zegarem ściennym.
static func note(ev: String, data := {}) -> void:
	if not active():
		return
	var row := {"clock": Time.get_datetime_string_from_system()}
	row.merge(data)
	_write(ev, row)

## Strefa wydobycia (K0): dolicza `amount` do pola `field` strefy `zone` w tej próbie (ciosy, sekundy w strefie, ruda…).
static func note_dig(zone: String, field: String, amount := 1.0) -> void:
	if not recording():
		return
	var z: Dictionary = _dig.get(zone, {})
	z[field] = float(z.get(field, 0.0)) + amount
	_dig[zone] = z

## Strefa wydobycia: pole `field` strefy `zone` dostaje `value`, jeśli to więcej niż dotąd (najdłuższa seria — G3 `cracks_chain`).
static func note_dig_max(zone: String, field: String, value: float) -> void:
	if not recording():
		return
	var z: Dictionary = _dig.get(zone, {})
	z[field] = maxf(float(z.get(field, 0.0)), value)
	_dig[zone] = z

## Łupacz (LUPACZ_PLAN.md L0): dolicza `amount` do licznika `field` w tej próbie (mission_end.mole).
static func note_mole(field: String, amount := 1.0) -> void:
	if not recording():
		return
	_mole[field] = float(_mole.get(field, 0.0)) + amount

## Strefa wydobycia (K0): zapisuje czas od startu próby w polu `field`, jeśli jeszcze go nie ma. True — to był pierwszy raz.
static func note_dig_first(zone: String, field: String) -> bool:
	if not recording():
		return false
	var z: Dictionary = _dig.get(zone, {})
	if z.has(field):
		return false
	z[field] = snappedf(float(Time.get_ticks_msec() - _t0) / 1000.0, 0.1)
	_dig[zone] = z
	return true

## Podsumowanie stref do `mission_end.dig`: liczniki jako liczby całkowite, sekundy do 0,1 s, wejścia graczy (`enter_P<n>`) jako
## najwcześniejsze `enter` i liczba osób `people`.
static func dig_summary() -> Dictionary:
	var out := {}
	for zone in _dig:
		var z: Dictionary = _dig[zone]
		var row := {}
		var people := 0
		for f in z:
			var key := String(f)
			if key.begins_with("enter_"):
				people += 1
				row["enter"] = minf(float(row.get("enter", INF)), float(z[f]))
			elif key == "s" or key.begins_with("first_"):
				row[key] = snappedf(float(z[f]), 0.1)
			else:
				row[key] = roundi(float(z[f]))
		if people > 0:
			row["people"] = people
		out[zone] = row
	return out

## Złom `n`, który wypadł z wroga albo bossa (enemy.gd, boss_base.gd; serwer).
static func note_scrap_drop(n: int) -> void:
	if not active() or not _in_mission or n <= 0:
		return
	_scrap_drop += n

## Licznik baterii do mission_end.battery: "dropped" (wypadła), "picked" (zebrana), "empty" (zgasła pusta latarka); serwer.
static func note_battery(what: String) -> void:
	if not active() or not _in_mission:
		return
	_battery[what] = int(_battery.get(what, 0)) + 1

## Gracz `p` zużył przedmiot `kind` (arsenal.gd, noise_manager.gd; serwer): zdarzenie `item` i licznik do mission_end.items. `p` = null, gdy nie wiadomo kto.
static func note_item(kind: String, p: Node2D) -> void:
	if not active() or not _in_mission:
		return
	_items[kind] = int(_items.get(kind, 0)) + 1
	var row := {"what": kind, "noise": roundi(NoiseMgr.level)}
	if p != null:
		row["who"] = "P%d" % int(p.display_id)
		row["bot"] = bool(p.is_bot)
		row["pos"] = xy(p.global_position)
	_write("item", row)

# ---------------------------------------------------------------- start i koniec procesu (host i klient)

## Raz na proces, w gotowej paczce od pierwszego obrazu (boot.gd), bez niego z main._ready: awaria poprzedniego uruchomienia, znacznik tego, błędy
## i przestoje. Bez dziennika (tryb headless bez `--sessionlog=`) nic nie robi.
static func start() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--sessionlog="):               # dziennik sesji także w headless, do wskazanego katalogu (testy)
			enabled = true
			dir = a.trim_prefix("--sessionlog=")
	var tree := Engine.get_main_loop() as SceneTree
	if _started or not enabled or tree == null:
		return
	_started = true
	var up := float(Time.get_ticks_msec()) / 1000.0
	_prev = RunMark.begin(dir, {"pid": OS.get_process_id(), "build": build(), "start": Time.get_datetime_string_from_system(),
		"unix": roundi(Time.get_unix_time_from_system() - up), "map": "menu", "phase": _phase()})
	_tap = ErrorTap.new()
	OS.add_logger(_tap)
	tree.process_frame.connect(tick)
	tree.physics_frame.connect(_awake)
	tree.root.window_input.connect(_on_input)
	tree.root.focus_entered.connect(_on_focus)
	tree.root.focus_exited.connect(_on_focus)
	tree.root.size_changed.connect(_on_resize)
	tree.root.tree_exiting.connect(finish)
	RenderingServer.frame_pre_draw.connect(_on_draw)
	RenderingServer.frame_post_draw.connect(_on_drawn)

## Koniec procesu: korzeń drzewa wychodzi przy każdym czystym zamknięciu (menu, okno, `--autoquit`, goły `quit()`), więc brak tego wywołania
## znaczy awarię. Funkcja podpięta do RenderingServer dłużej niż do tej chwili wywracała silnik przy zamykaniu.
static func finish() -> void:
	if not _started:
		return
	_started = false
	_write_errors(_map if _map != "" else "menu", true)
	OS.remove_logger(_tap)
	_tap = null
	RenderingServer.frame_pre_draw.disconnect(_on_draw)
	RenderingServer.frame_post_draw.disconnect(_on_drawn)
	var tree := Engine.get_main_loop() as SceneTree
	tree.process_frame.disconnect(tick)
	tree.physics_frame.disconnect(_awake)
	tree.root.window_input.disconnect(_on_input)
	tree.root.focus_entered.disconnect(_on_focus)
	tree.root.focus_exited.disconnect(_on_focus)
	tree.root.size_changed.disconnect(_on_resize)
	tree.root.tree_exiting.disconnect(finish)
	RunMark.finish()

## Awarie poprzednich uruchomień i błędy tego.
static func _write_errors(map: String, all := false) -> void:
	for row in _prev:
		_write_own("crash_prev", row)
	_prev.clear()
	for row in _tap.drain(map, all):
		_write_own("error", row)

## Zdarzenie własnego procesu, nie symulacji: pisze je także klient (jak `perf`).
static func _write_own(ev: String, data: Dictionary) -> void:
	if enabled and not _open_failed:
		_write(ev, data)

# ---------------------------------------------------------------- przestoje obrazu (host i klient)

## Raz na klatkę silnika, przed `_process` węzłów, także na pauzie (SceneTree.process_frame). Odcinek między dwoma wywołaniami to jedna klatka:
## skrypty, rysowanie, kolejka okna, fizyka następnej. Potoki silnik liczy w chwili zlecenia, a na te z `draw` czeka w tej samej klatce, więc
## różnica liczników trafia do klatki, która przez nie stała. Czasów z karty (`gpu`, `rcpu`) tu nie ma: przychodzą kilka klatek później.
static func tick() -> void:
	var now := Time.get_ticks_usec()
	_gap_ms = float(now - _tick_us) / 1000.0 if _tick_us != 0 else 0.0
	_tick_us = now
	var c := _counters()
	var scene := (Engine.get_main_loop() as SceneTree).current_scene
	var id := scene.get_instance_id() if scene != null else 0
	_scene_ticks = 3 if id != _scene_id else maxi(0, _scene_ticks - 1)      # przeładowanie, wejście widoku 3D i pierwszy obraz
	_scene_id = id
	if _gap_ms >= FREEZE_MS and _map != "" and not _loading and _base.size() == c.size():
		_freeze(now, c)
	_base = c
	_v3d_base = v3d_us
	_first_view = false
	_drawing_us = 0
	_drawn_us = 0
	_awake_us = 0
	if (_tap.waiting() or not _prev.is_empty()) and not Settings.gfx_wait:      # pierwszy wiersz otwiera plik, a jego `system` ma już znać wynik pomiaru karty
		_write_errors(_where())
	if Time.get_ticks_msec() >= _state_ms or _loading != _state_loading:
		_state_ms = Time.get_ticks_msec() + 1000
		_state_loading = _loading
		var state := {"map": _where(), "phase": "LOADING" if _loading else _phase()}
		if _map == "":
			state["s"] = Time.get_ticks_msec() / 1000               # przed pierwszym frame() nie ma jeszcze próbek `perf`: czas awarii bierze się z tego znaku życia
		RunMark.note(state)

const _PIPES := ["canvas", "mesh", "surface", "draw", "spec"]      ## kolejność jak w _counters

## Liczniki rosnące od startu gry: potoki po rodzajach (_PIPES), zajęta pamięć karty i węzły drzewa. Silnik trzyma je w zmiennych, odczyt to
## ok. 1 µs na klatkę — taniej niż rozstrzygać, kiedy są potrzebne, a potrzebna jest zawsze wartość sprzed długiej klatki.
static func _counters() -> PackedInt64Array:
	if fake_counters.is_valid():
		return fake_counters.call()
	return PackedInt64Array([
		int(Performance.get_monitor(Performance.PIPELINE_COMPILATIONS_CANVAS)), int(Performance.get_monitor(Performance.PIPELINE_COMPILATIONS_MESH)),
		int(Performance.get_monitor(Performance.PIPELINE_COMPILATIONS_SURFACE)), int(Performance.get_monitor(Performance.PIPELINE_COMPILATIONS_DRAW)),
		int(Performance.get_monitor(Performance.PIPELINE_COMPILATIONS_SPECIALIZATION)),
		int(Performance.get_monitor(Performance.RENDER_VIDEO_MEM_USED)), int(Performance.get_monitor(Performance.OBJECT_NODE_COUNT))])

static func _freeze(now: int, c: PackedInt64Array) -> void:
	var pipes := {}
	for i in _PIPES.size():
		if c[i] > _base[i]:
			pipes[_PIPES[i]] = c[i] - _base[i]
	var v3d := roundi(float(v3d_us - _v3d_base) / 1000.0)
	var render := roundi(float(_drawn_us - _drawing_us) / 1000.0) if _drawing_us != 0 and _drawn_us != 0 else 0
	var cause := _freeze_cause(now)
	# Zniecierpliwiony gracz robi Alt+Tab właśnie w trakcie zacięcia, a zdarzenie powrotu przychodzi zaraz po tej klatce. Rysowanie samo nie jest
	# dowodem pracy gry (przełączanie pełnego ekranu też je wstrzymuje), dopiero razem z potokami.
	var during := ""
	if cause in ["focus", "bg", "size"] and float(v3d + (render if not pipes.is_empty() else 0)) >= _gap_ms * 0.5:
		during = cause
		cause = ""
	if cause == "":
		_freezes += 1
		if _freezes > FREEZE_LIMIT:
			return
	else:
		_freezes_odd += 1
		if _freezes_odd > FREEZE_ODD_LIMIT:
			return
	# `_map` jest z początku klatki, faza i gracz z jej końca. Gdy mapa zmieniła się w środku (dołączający dostaje ją od serwera przed planszą),
	# obraz nie stał w żadnym miejscu misji: zostaje samo „skąd → dokąd”.
	var here := _where()
	var row := {"ms": roundi(_gap_ms), "n": _freezes if cause == "" else _freezes_odd, "map": here, "up": snappedf(float(now) / 1000000.0, 0.1)}
	if cause != "":
		row["cause"] = cause
	if during != "":
		row["during"] = during
	if here != _map:
		row["from"] = _map
	else:
		var phase := _phase()
		if phase != "":
			row["phase"] = phase
		var me := _me()
		if me != null:
			row["pos"] = xy(me.global_position)
	var panel := _panel()
	if panel != "":
		row["panel"] = panel
	if not pipes.is_empty():
		row["pipes"] = pipes
	var extra := {"vram": roundi(float(c[5] - _base[5]) / 1048576.0), "nodes": c[6] - _base[6], "v3d": v3d, "render": render}
	for k in extra:
		if extra[k] != 0:
			row[k] = extra[k]
	_write_own("freeze", row)

## Dlaczego klatka nie jest zacięciem gry ("" — jest). Nazwy opisane w nagłówku pliku przy `freeze`.
static func _freeze_cause(now: int) -> String:
	var from := now - int(_gap_ms * 1000.0)
	if _gap_ms >= SLEEP_MS:
		return "sleep"
	if _first_view:
		return "boot"
	if _scene_ticks > 0:
		return "scene"
	if _focus_us > from - FOCUS_NEAR_US:
		return "focus"
	if DisplayServer.get_name() == "headless":
		return ""
	if not DisplayServer.window_is_focused():
		return "bg"
	if _size_us > from - FOCUS_NEAR_US:
		return "size"
	# Wciśnięty pasek tytułu albo przycisk okna zatrzymuje pętlę gry w systemie. Sam czas poza klatką nie wystarczy za dowód: w tym samym
	# miejscu silnik odbiera pakiety sieci, a mapa od serwera buduje się właśnie wtedy. Dlatego kursor musi stać poza obrazem gry.
	if _drawn_us != 0 and DisplayServer.window_get_mode() == DisplayServer.WINDOW_MODE_WINDOWED:
		var idle := (_awake_us if _awake_us != 0 else now) - _drawn_us
		var client := Rect2i(DisplayServer.window_get_position(), DisplayServer.window_get_size())
		if float(idle) / 1000.0 >= _gap_ms * 0.5 and not client.has_point(DisplayServer.mouse_get_position()):
			return "window"
	return ""

static func _awake() -> void:
	if _awake_us == 0:
		_awake_us = Time.get_ticks_usec()

static func _on_input(_e: InputEvent) -> void:
	_awake()

static func _on_draw() -> void:
	_drawing_us = Time.get_ticks_usec()

static func _on_drawn() -> void:
	_drawn_us = Time.get_ticks_usec()
	_awake_us = 0

static func _on_focus() -> void:
	_focus_us = Time.get_ticks_usec()

static func _on_resize() -> void:
	_size_us = Time.get_ticks_usec()

## Postać gracza, który siedzi przy tym komputerze (null — menu, wczytywanie).
static func _me() -> Node2D:
	var tree := Engine.get_main_loop() as SceneTree
	if tree == null:
		return null
	var id := NoiseMgr.local_id()
	for p in tree.get_nodes_in_group("players"):
		if p is Node2D and not bool(p.get("is_bot")) and p.get_multiplayer_authority() == id:
			return p
	return null

## Mapa w tej chwili: z widoku 3D (view3d.gd `shown_map`), a bez niego (tryb headless) ze sceny. `_map` nie wystarcza, bo pochodzi z poprzedniej klatki.
static func _where() -> String:
	var scene := (Engine.get_main_loop() as SceneTree).current_scene
	var view := scene.get_node_or_null("View3D") if scene != null else null
	if view != null:
		return str(view.call("shown_map"))
	var level: Variant = scene.get("level") if scene != null else null
	return str(level.get("map_id")) if level is Node and NoiseMgr.has_network() else "menu"

static func _phase() -> String:
	var scene := (Engine.get_main_loop() as SceneTree).current_scene
	if scene != null and scene.scene_file_path == "res://scenes/boot.tscn":
		return "BOOT"
	var m: Variant = scene.get("mission") if scene != null and _where() != "menu" else null
	if not m is Node:
		return ""
	if str(m.get("kind")) == "hub":
		return "HUB"
	var i := int(m.get("phase"))
	return PHASES[i] if i >= 0 and i < PHASES.size() else ""

## Co było otwarte na ekranie: stanowisko kryjówki, menu pauzy albo — poza sesją — ekran menu. "" — sama gra.
static func _panel() -> String:
	var tree := Engine.get_main_loop() as SceneTree
	var ws := tree.get_first_node_in_group("workshop_ui")
	if ws != null and ws.has_method("is_open") and bool(ws.call("is_open")):
		return str(ws.get("_mode"))
	var ui := tree.current_scene.get_node_or_null("UI") if tree.current_scene != null else null
	if ui == null:
		return ""
	var screens := {"PauseMenu": "pause" if NoiseMgr.in_session() else "settings", "FirstRun": "first_run", "OperatorsScreen": "operators", "Lobby": "lobby",
		"MainMenu": "main_menu"}
	for n in screens:
		var c := ui.get_node_or_null(n) as CanvasItem
		if c != null and c.is_visible_in_tree():
			return screens[n]
	return ""

# ---------------------------------------------------------------- wydajność (host i klient)

## Viewporty, których czas GPU trafia do próbek `perf` (view3d.setup: świat i warstwa graczy); zastępuje poprzednią listę.
static func watch_viewports(vps: Array) -> void:
	_gpu_vps = vps
	_gpu_each.resize(vps.size())
	_gpu_each.fill(0.0)
	for v in vps:
		RenderingServer.viewport_set_measure_render_time((v as Viewport).get_viewport_rid(), true)
	var w := _root_viewport()
	if w != null:
		RenderingServer.viewport_set_measure_render_time(w.get_viewport_rid(), true)

## Okno gry (root drzewa sceny); null poza drzewem (narzędzia -s bez okna też mają root).
static func _root_viewport() -> Viewport:
	var tree := Engine.get_main_loop() as SceneTree
	return tree.root if tree != null else null

## Co klatkę obrazu (view3d._process): czas klatki do próbki `perf`, zapis co PERF_EVERY s. Pisze każdy peer do własnego pliku.
## `loading`: klatka pod planszą wczytywania (budowa mapy po kroku na klatkę) — liczy się tylko do `load_s`. Do 1.7.448 te klatki
## (do 1,4 s każda) wchodziły do `max` i `spikes`, więc każdy start misji wyglądał w dzienniku jak ok. 20 przycięć.
static func frame(delta: float, map_id: String, loading := false) -> void:
	if not enabled or _open_failed:
		return
	# `delta` silnik przycina do max_physics_steps_per_frame (8 kroków fizyki ≈ 133 ms przy 60 Hz), więc przestój 0,5 s zapisywał się jako
	# ok. 133–150 ms (dziennik do 1.7.389). Długą klatkę liczy zegar z tick(), krótszą delta. Do 1.7.1118 zegar chodził od poprzedniego
	# frame(), więc przycięcie tuż po pauzie zapisywało całą pauzę jako jedną klatkę. Uśpiony komputer nie jest klatką: zostaje delta.
	var ms := delta * 1000.0
	if _gap_ms > 0.0 and _gap_ms < SLEEP_MS and maxf(ms, _gap_ms) >= 120.0:
		ms = _gap_ms
	_first_view = _map == ""
	var moved := _map != map_id
	_map = map_id
	_loading = loading
	if not loading and not _boot_logged and map_id == "menu":
		_boot_logged = true
		var b := _marks.duplicate()
		b["menu_s"] = snappedf(float(Time.get_ticks_msec()) / 1000.0, 0.01)
		_write("boot", b)
	if _first_view:
		return                                  # w tej klatce powstaje scena główna (1–2 s): czas startu ma zdarzenie `boot`, a nie próbka
	if loading:
		_load_t += ms / 1000.0
		_perf_t += ms / 1000.0
		v3d_us = 0
		_v3d_base = 0
		mouse_events = 0
		awake_ticks = 0
		screen_enemies = 0
		spin_frames = 0
		_phys_frame0 = Engine.get_physics_frames()
		return
	if _phys_frame0 < 0:
		_phys_frame0 = Engine.get_physics_frames()
	_ft.append(ms)
	if ms > _max_ms:
		_max_ms = ms
		_max_at = Time.get_ticks_msec()
		var me := _me()
		_max_pos = xy(me.global_position) if me != null and not moved else []
	if ms > PERF_SPIKE_MS and OS.is_stdout_verbose():
		print("[SPIKE-MARK] %.0f ms (%s)" % [ms, map_id])       # z --verbose: wiersze tuż nad znacznikiem mówią, co się wczytywało w tej klatce
	if _gpu_each.size() != _gpu_vps.size():
		_gpu_each.resize(_gpu_vps.size())
	for i in _gpu_vps.size():
		var v: Variant = _gpu_vps[i]
		if is_instance_valid(v):
			var g := RenderingServer.viewport_get_measured_render_time_gpu((v as Viewport).get_viewport_rid())
			_gpu += g
			_gpu_each[i] += g
			_rcpu += RenderingServer.viewport_get_measured_render_time_cpu((v as Viewport).get_viewport_rid())
	var root_vp := _root_viewport()
	if root_vp != null:
		_gpu_ui += RenderingServer.viewport_get_measured_render_time_gpu(root_vp.get_viewport_rid())
	_rcpu += RenderingServer.get_frame_setup_time_cpu()
	_draws += Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME)
	_prims += Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME)
	_proc += Performance.get_monitor(Performance.TIME_PROCESS)
	_phys += Performance.get_monitor(Performance.TIME_PHYSICS_PROCESS)
	_perf_t += ms / 1000.0
	if _perf_t < PERF_EVERY:
		return
	var n := _ft.size()
	var s := _ft.duplicate()
	s.sort()
	var sum := 0.0
	var spikes := 0
	for t in s:
		sum += t
		if t > PERF_SPIKE_MS:
			spikes += 1
	var row := {"map": map_id, "fps": roundi(float(n) / maxf(_perf_t - _load_t, 0.001)), "avg": snappedf(sum / float(n), 0.01), "p50": snappedf(s[n / 2], 0.01),
		"p95": snappedf(s[mini(n - 1, int(float(n) * 0.95))], 0.01), "p99": snappedf(s[mini(n - 1, int(float(n) * 0.99))], 0.01),
		"max": snappedf(s[n - 1], 0.1), "max_t": snappedf(float(_max_at - _t0) / 1000.0, 0.1), "spikes": spikes,
		"gpu": snappedf(_gpu / float(n), 0.01), "up": snappedf(float(Time.get_ticks_msec()) / 1000.0, 1.0)}
	var phys_frame := Engine.get_physics_frames()
	var steps := phys_frame - _phys_frame0
	row.merge({"v3d": snappedf(float(v3d_us) / 1000.0 / float(n), 0.01), "rcpu": snappedf(_rcpu / float(n), 0.01),
		"proc": snappedf(_proc * 1000.0 / float(n), 0.01), "phys": snappedf(_phys * 1000.0 / float(n), 0.01),
		"steps": snappedf(float(steps) / float(n), 0.01), "mouse": roundi(float(mouse_events) / maxf(_perf_t - _load_t, 0.001)),
		"awake": snappedf(float(awake_ticks) / float(maxi(steps, 1)), 0.1), "onscreen": snappedf(float(screen_enemies) / float(n), 0.1)})
	row.merge({"gpu_w": snappedf(_gpu_each[0] / float(n), 0.01) if _gpu_each.size() > 0 else 0.0,
		"gpu_a": snappedf(_gpu_each[1] / float(n), 0.01) if _gpu_each.size() > 1 else 0.0, "gpu_ui": snappedf(_gpu_ui / float(n), 0.01),
		"draws": roundi(_draws / float(n)), "prims": roundi(_prims / float(n) / 1000.0),
		"vram": roundi(Performance.get_monitor(Performance.RENDER_VIDEO_MEM_USED) / 1048576.0),
		"spin": snappedf(minf(float(spin_frames) / float(n), 1.0), 0.01)})
	if _gfx != "" and Settings.gfx_name() != _gfx:
		row["gfx"] = Settings.gfx_name()
	var now := _setup_now()
	for k: String in _setup:
		if now[k] != _setup[k]:
			row[k] = now[k]
	if Settings.gfx_ref > 0.0:
		row["gfx_est"] = snappedf(GpuProbe.mission_ms(Settings.gfx_ref, Settings.quality_idx, Settings.render_scale(), DisplayServer.window_get_size()), 0.1)
	if not _max_pos.is_empty():
		row["max_pos"] = _max_pos
	if _load_t > 0.0:
		row["load_s"] = snappedf(_load_t, 0.1)
	_max_ms = 0.0
	_load_t = 0.0
	_ft.clear()
	_gpu = 0.0
	_gpu_each.fill(0.0)
	_gpu_ui = 0.0
	_draws = 0.0
	_prims = 0.0
	_rcpu = 0.0
	_proc = 0.0
	_phys = 0.0
	_phys_frame0 = phys_frame
	v3d_us = 0
	_v3d_base = 0
	mouse_events = 0
	awake_ticks = 0
	screen_enemies = 0
	spin_frames = 0
	_perf_t = 0.0
	_write("perf", row)

## Znacznik etapu startu procesu (`autoload_s`, `main_s`): pierwsze wywołanie wygrywa, trafia do zdarzenia `boot`.
static func mark(stage: String) -> void:
	if not _marks.has(stage):
		_marks[stage] = snappedf(float(Time.get_ticks_msec()) / 1000.0, 0.01)


## Jedno wczytywanie mapy (view3d.gd, zejście planszy; START_FLOW_PLAN.md E0). Pisze każdy peer — to czas jego sprzętu. `after_ms`: budowa
## drugiej wersji świata („po zawale”, 1.1 i 1.2); do 1.7.839 jej kroki wliczały się do `top`. `pipes`: potoki skompilowane pod planszą,
## `frame_ms`: najdłuższa klatka (od 1.7.845); `first` (od 1.7.846): karta dopiero przygotowywała obraz — pierwsze uruchomienie albo nowy
## sterownik (gfx_ready.gd), takich wczytań nie wolno mieszać z resztą.
static func load_done(map_id: String, from: String, s: float, top: Dictionary, after_ms := 0, pipes := 0, frame_ms := 0, first := false) -> void:
	if not enabled or _open_failed:
		return
	var row := {"map": map_id, "from": from, "s": snappedf(s, 0.01), "top": top}
	if after_ms > 0:
		row["after_ms"] = after_ms
	if pipes > 0:
		row["pipes"] = pipes
	if frame_ms > 0:
		row["frame_ms"] = frame_ms
	if first:
		row["first"] = true
	_write("load", row)

## Testy: stan jak po starcie gry (nowy plik przy następnym zdarzeniu).
static func reset_for_test() -> void:
	finish()
	_tick_us = 0
	_gap_ms = 0.0
	_map = ""
	_loading = false
	_first_view = false
	_scene_id = -1
	_scene_ticks = 0
	_base = PackedInt64Array()
	_freezes = 0
	_freezes_odd = 0
	_state_ms = 0
	_max_ms = 0.0
	_file = null
	_gfx = ""
	_setup = {}
	path = ""
	_open_failed = false
	reset_session()
