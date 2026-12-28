# Plan: droga do gry — start, menu, odprawa i plansza wczytywania

Status: **E0–E7 wdrożone na gałęzi `start-flow` (1.7.825, 9.12.2026)**, decyzje D1–D6 wg rekomendacji (pogrubione w sekcji 3);
czeka na PR i sprawdzenie na Steam Decku (E7). Baza: **main 1.7.824** (analiza na 1.7.816). Po scaleniu → `docs/plans/`.
Kontynuacja `MAIN_MENU_PLAN.md` (P0–P3 wdrożone w 1.7.447–1.7.448, tło lasu w 1.7.599): tamten plan ustawił wygląd menu,
ten porządkuje drogę od uruchomienia do pierwszego kroku w grze. `MAIN_MENU_PLAN.md` przeniesiony do `docs/plans/` (H2 z `GATE0_PLAN.md`);
ten plan zastępuje jego etykietę `OPEN LOBBY` (§2b), wiersz AI COMPANION w panelu drużyny (§5) i punkt „start misji z pominięciem lobby” (§9).

Wizualizacja w `C:\deadair87\menu_design\start_flow\` (poza repo): `droga_do_gry.html` (przepływ przed / po, czasy, decyzje, etapy),
`plansza.html` (plansza wczytywania: misja, kryjówka, Nocny Dyżur), `ekrany.html` (menu, Odprawa / Dołącz, Przygotowanie).
Źródła `*.src.html`; `python build.py` osadza kroje gry i tło menu.

## 1. Stan wyjściowy

Pomiary: dzienniki `user://sessions/*.jsonl` od 20.11.2026 (i9-11900KF + RTX 3080, 4K, HIGH), `perf.load_s` zsumowane per przejście
(czas pod planszą wczytywania). To sesje autora — liczby mówią o proporcjach, na słabszym sprzęcie testera będzie dłużej.

| # | Obserwacja | Dowód |
|---|---|---|
| O1 | **Ukryta budowa 1.1 przy starcie.** Poziom ładuje 1.1 w `_ready`, widok 3D buduje ją, choć nie ma sesji, a plansza (warstwa 100) zasłania menu. Gracz, który zaczyna w kryjówce, tę pracę wyrzuca i czeka drugi raz | `level.gd:254` `_load(CAMPAIGN[0])`, `view3d.gd:584` (komentarz: „domyślna mapa pod spodem”), `view3d.gd:1046–1048`, `view3d.gd:977`; czas pod planszą „za menu”: **mediana 8,1 s**, p75 9,0, maks. 19,0 (n = 46) |
| O2 | **Plansza to czarny `ColorRect` i „LOADING…”** — bez nazwy miejsca, celu, postępu, porady i przejścia. Trwa długo: kryjówka mediana 5,5 s (p75 12,2, maks. 34,6; n = 53), misje 6,1 s (maks. 13,2; n = 23) | `view3d.gd:970–992` |
| O3 | **Postęp jest policzalny, ale nikt go nie pokazuje:** budowa idzie 23 nazwanymi krokami (`_build_steps`, klatka obrazu między krokami) i 5 etapami rozgrzewki (`_warm_stage`, `WARM_LAST = 4`) | `view3d.gd:1172`, `view3d.gd:1247`, `view3d.gd:160` |
| O4 | **Eksport bez Shader Bakera** (Godot 4.5+): na komputerze testera pierwsze uruchomienie kompiluje potoki shaderów | `export_presets.cfg` (brak wpisu) |
| O5 | **Te same decyzje kilka razy:** tryb (karta w menu i segment w lobby), towarzysz AI (menu, lobby, ustawienia), mikrofon (pierwszy start, lobby, ustawienia). Gracz solo: KAMPANIA → DO LOBBY → HOSTUJ GRĘ | `main_menu.gd:444`, `lobby.gd:206`, `lobby.gd:212`, `lobby.gd:220`, `pause_menu.gd:290` |
| O6 | **Lobby to formularz techniczny, nie lobby:** IP `127.0.0.1`, ręczne ID lobby Steam, ściąga 24 klawiszy, podpis „prototype”; listy graczy nie ma — drużyna zbiera się w kryjówce | `lobby.gd:160`, `lobby.gd:176`, `lobby.gd:260`, `lobby.gd:131` |
| O7 | **Karta kampanii po ukończeniu jest sprzeczna:** „4 / 4” i „NASTĘPNA · 1.1” | `main_menu.gd:608` |
| O8 | **Pierwsze uruchomienie:** jasność → mikrofon → kreator → menu → lobby → plansza: 5 ekranów i 1–2 wczytywania przed pierwszym krokiem | `main.gd:2152–2165`, `mic_screen.gd`, `operators_screen.gd` |
| O9 | **Ustawienia:** ok. 40 opcji na jednej przewijanej stronie, żadna nie mówi, co zmienia (XAG 114) | `pause_menu.gd:246–345` |
| O10 | **Pola tekstowe bez klawiatury ekranowej Steama** (IP, ID lobby, kryptonim) — wymóg Steam Deck Verified | brak `ShowFloatingGamepadTextInput` w `scripts/` |

## 2. Cel

1. **Menu w ≤ 2 s** od zniknięcia ekranu startowego Godota (dziś ok. 8 s czarnego ekranu z „WCZYTYWANIE…”).
2. **Każde wczytywanie mówi: dokąd, po co i ile jeszcze** — tytuł, jedno zdanie odprawy, postęp, porada; wyjście przenikaniem.
3. **Gracz solo: menu → START w dwóch potwierdzeniach**, bez słowa „host”. Co-op: zaproszenie Steam albo IP, bez formularzy na wierzchu.
4. **Każda decyzja raz,** tam, gdzie ma skutek: tryb — karta w menu; trudność, AI i dostęp — odprawa; mikrofon — pierwszy start i ustawienia.
5. **Bez zmian w rozgrywce, protokole sieci, autorytecie serwera i zapisie** (poza zapamiętanym adresem IP, D6).

## 3. Decyzje do potwierdzenia

| # | Pytanie | Rekomendacja | Alternatywa |
|---|---|---|---|
| D1 | Droga gracza solo | **GRAJ → ODPRAWA z fokusem na START** (2 potwierdzenia; trudność widoczna przed startem) | START z karty bez odprawy (1 potwierdzenie; trudność tylko w ustawieniach; odwraca §9 MAIN_MENU_PLAN) |
| D2 | Towarzysz AI w menu głównym | **Usunąć z menu** — zostaje w odprawie (decyzja na sesję) i w ustawieniach | Zostawić przełącznik w panelu drużyny |
| D3 | Wskaźnik postępu | **Strojenie radia:** skala 86,0–88,0, wskazówka dochodzi do kanału misji, „STROJENIE…” → „SYGNAŁ” | Licznik taśmy „000 → 087” / zwykły pasek |
| D4 | Wejście w planszę | **Twarde cięcie + krótki sygnał `ui_radio_rx`, wyjście przenikaniem 0,35 s** | Przenikanie też na wejściu (+ ok. 0,15 s czekania przed budową) |
| D5 | Porady na planszy | **Reguły świata** (hałas, skradanie, Q, flara, latarka) z klawiszami z rejestru; przy wyłączonych poradach tylko odprawa | Zawsze porady |
| D6 | Pole IP przy dołączaniu | **Domyślnie puste, potem ostatni użyty adres** (`Settings.last_join_ip`) | `127.0.0.1` jak dziś |

## 4. Docelowa droga

```
DZIŚ  splash → [czarno ~8 s] → (1. start: jasność → mikrofon → kreator) → MENU → LOBBY (formularz) → [czarno 5–15 s] → kryjówka / misja
PO    splash → (1. start: PRZYGOTOWANIE 1/3–3/3 → kreator) → MENU → ODPRAWA (START) │ DOŁĄCZ → [plansza z postępem] → kryjówka / misja
```

Czas pod planszą (mediany z O1–O2; start w kryjówce): dziś 8,1 + 5,5 = **13,6 s**, po E1 **5,5 s** (z postępem i treścią).
Start na 1.1: dziś 8,1 s przed menu, po E1 ok. 8 s po START — tyle samo pracy, ale menu od razu i plansza z treścią.

## 5. Etapy

### E0 — pomiar (0,5 dnia)

1. `session_log.gd`: zdarzenie `boot` `{menu_s}` — od startu procesu do pierwszej klatki interaktywnego menu (bez planszy na wierzchu).
2. Zdarzenie `load` `{map, from, s, top: {krok: ms ×3}}` przy zejściu planszy — zamiast składania `perf.load_s` z kilku próbek.
3. `tools/session_perf.py`: sekcja „Wczytywanie” (mediana / p75 / maks. per mapa i `boot.menu_s`). Wartości wyjściowe = tabela O1–O2.

### E1 — start bez ukrytej budowy (0,5–1 dnia)

1. `view3d.gd` `_tick`: bez sesji (`not NoiseMgr.has_network()`) i przy `curtain_enabled` — po `SessionLog.frame`, rozgrzewce broni
   (`_warm_loadouts`, `GunModel.poll`) `return` przed `_sync_geometry`. Zrzuty, pomiary i skrypty `-s` (`curtain_enabled = false`)
   budują jak dziś — narzędzia i CI się nie zmieniają.
2. `view3d.gd`: `has_world() -> bool` (`_geo_key != ""`). `main.gd` `_begin_hosting`: `_curtain_first(first_map)` także wtedy,
   gdy `first_map == level.map_id`, a świat 3D jeszcze nie stoi — bez pustej klatki między odprawą a planszą.
3. Klient bez zmian: świat buduje się po przyjściu mapy (`_load_map_rpc`) pod planszą jak dziś.
4. `level.gd:254` zostaje (poziom 2D i kolizje są tanie, a testy i narzędzia na nim stoją) — sprawdzić w E0, ile kosztuje; ruszać tylko,
   jeśli `boot.menu_s` po kroku 1 dalej > 2 s.

Testy: `--maptest`, `--uifittest`, CI `--loadshot`, `--hitchtest` (przycięcia po pierwszym wejściu bez wzrostu), `tools/test_net_session.sh`,
`tools/shot_ui.gd --screen=main`. Pomiar w opisie PR-a: `boot.menu_s` i pierwsze `load` przed / po (1.1 i kryjówka).

### E2 — plansza wczytywania 2.0 (2–3 dni)

1. **Wydzielenie:** nowy `scripts/load_curtain.gd` (`CanvasLayer`, warstwa 100) — rysowanie i treść planszy. W `view3d.gd` zostaje logika
   „kiedy” (`_show_curtain`, `_tick_curtain`, `pre_curtain`, klucze). API: `open(info: Dictionary)`, `set_progress(f: float)`,
   `close(fade: bool)`, `is_up() -> bool`; `view3d.curtain_up()` dla narzędzi — `tools/shot_interact_key.gd:66`,
   `tools/shot_station_state.gd:74` i `scripts/hitch_test.gd:119` przestają czytać prywatne `_curtain`.
2. **Treść** (`LoadCurtain.info_for(map_id)`): numer i tytuł (`TITLE`), jedno zdanie `BRIEF` (pierwsze zdanie, ≤ 3 linie), rodzaj —
   misja / KRYJÓWKA („dalej: 1.2 …” z `after_hub`) / NOCNY DYŻUR n / 5 z modyfikatorami; porada z puli `LOAD_TIPS` (D5) przez `Actions.fmt`.
   `main._curtain_first(id)` przekazuje id: `_pre_curtain_rpc(id)` → `view3d.pre_curtain(id)` — plansza od pierwszej klatki zna cel.
3. **Postęp:** wagi kroków `STEP_W` z pomiaru `[V3D-BUILD]` (`--verbose`) na z1_m1, z1_m2, z1_m3, z1_b1 i z1_hub; kroki budowy = 0–85%,
   etapy `_warm_stage` = 85–97%, `CURTAIN_HOLD` = 100%. Wskazówka nigdy się nie cofa i rusza po każdym kroku (klatka między krokami już jest).
4. **Wskaźnik (D3):** skala strojenia z podziałką, wskazówka, cyfrowy odczyt „86,4 → 87,3”, podpis „STROJENIE…” / „SYGNAŁ”.
   Między krokami brak animacji (klatki zajmuje budowa) — skoki maskuje podziałka; na końcu krótkie „złapanie” sygnału.
5. **Przejścia (D4):** wejście twarde + `ui_radio_rx`; wyjście — przezroczystość 1 → 0 w 0,35 s nad już rysowanym światem.
   „Ogranicz efekty”: bez przenikania i ruchu wskazówki poza skokami.
6. **Dźwięk:** `radio_static_loop` na `BUS_UI` ok. −26 dB przez czas planszy (`Audio.start_loop` / `stop_loop`), cichnie razem z nią.
7. **Teksty:** ok. 14 porad + etykiety (LOADING, TUNING…, SIGNAL, NEXT UP, NIGHT SHIFT %d / %d) w `translations/ui.csv` (EN/PL).

Testy: `--uifittest` — plansza dla każdej mapy z `Level.MAPS` w EN i PL (bez przycięć, ≥ 12 px na siatce 1280, odprawa ≤ 3 linie,
porada ≤ 2 linie); dev `--curtainshot=PLIK` (zrzut w połowie budowy) w CI obok `--loadshot`; `--hitchtest` bez zmian liczb.

### E3 — Shader Baker i pierwsze uruchomienie (0,5 dnia + pomiar)

1. Włączyć Shader Baker w presetach eksportu (Windows, Linux) w oknie eksportu edytora i zapisać `export_presets.cfg`.
2. Pomiar na czystym profilu (`override.cfg` QA, osobny katalog użytkownika): pierwsze i drugie uruchomienie eksportu z bakerem i bez —
   `boot.menu_s` oraz `load` dla 1.1 i kryjówki. Tabela wyników tutaj i w `PLAYTEST.md` (krok P3 z `GATE0_PLAN.md`).
3. Zostawić baker tylko, jeśli pierwsze uruchomienie skraca się wyraźnie, a paczka i czas eksportu rosną w rozsądnych granicach.

**Wynik pomiaru (2026-12-09, eksport Windows 1.7.825, i9-11900KF + RTX 3080, Vulkan, profil QA; „zimny” = usunięte `shader_cache/` i
`vulkan/`, potem kolejno menu → 1.1 → kryjówka; „ciepły” = drugie uruchomienie):**

| | bez bakera, zimny | z bakerem, zimny | bez bakera, ciepły | z bakerem, ciepły |
|---|---|---|---|---|
| `boot.autoload_s` | 6,65 | 5,86–5,95 | 5,89 | 5,80 |
| `boot.main_s` | 7,58 | 6,66–6,83 | 6,71 | 6,58 |
| `boot.menu_s` | 8,30–8,34 | 7,36–7,86 | 7,30–7,60 | 7,12–7,24 |
| `load` 1.1 (s) | 33,3–34,8 | 31,5–31,7 | 24,3–24,7 | 23,8–24,0 |
| `load` kryjówka (s) | 9,58 | 9,45 | 8,18 | 8,43 |

- **Dopisek 2026-12-12 (`docs/plans/COLLAPSE_LOAD_PLAN.md` E4):** „zimny” w tej tabeli miał ciepłą pamięć shaderów sterownika karty. Na komputerze,
  na którym gra nigdy nie działała, 1.1 wczytuje się 67,8–77,4 s (z bakerem), bo potoki kompiluje dopiero sterownik.
- Baker skraca pierwsze uruchomienie o ok. 1 s do menu i 2–3 s na 1.1 (−5–10%), przy kolejnych nic nie zmienia. Paczka +13 MB (+0,4%
  z 2,9 GB), pierwszy eksport +45 s (816 kroków wypiekania), kolejne ok. +0–10 s. Na słabszych kartach i sterownikach (AMD, Intel, Deck)
  kompilacja shaderów trwa dłużej, więc zysk będzie większy — **baker zostaje włączony** (`shader_baker/enabled=true` w obu presetach).
- **Pułapka:** eksport z `--headless` po cichu pomija baker (paczka o tym samym rozmiarze, brak kroku `baking_shaders`).
  `tools/export_build.sh` eksportuje więc z oknem; `HEADLESS_EXPORT=1` wymusza stary tryb (bez bakera) tam, gdzie nie ma ekranu. Edytor z oknem przepisuje przy tym
  `project.godot` (kolejność sekcji, usunięte wartości domyślne) — skrypt przywraca plik sprzed eksportu.
- **Gdzie naprawdę idzie czas:** menu rysuje się 0,4–0,7 s po `main._ready`, czyli zaraz po zejściu ekranu startowego Godota — kryterium
  „≤ 2 s od zniknięcia ekranu startowego” jest spełnione, ale sam ekran startowy trwa ok. 6 s: to start silnika i wczytanie skryptów
  autoloadów z łańcuchami `preload` (`autoload_s` ≈ 5,9 s; z kodu źródłowego ok. 12–13 s). Na 1.1 ok. 8 s zajmuje sam krok `front`
  (`Front3D.build`, także na ciepło — to CPU, nie shadery), kolejne 2 s `warm0`. Oba to osobne zadania wydajnościowe (dozwolone w R0),
  poza tym planem: profil łańcucha `preload` autoloadów i budowy pierwszego planu. (Zrobione po audycie kodu z 2026-12-27: pierwszy obraz
  gry od razu po starcie silnika — `boot.gd`, 1.7.1127; wczytywanie map — `docs/plans/FIRST_LAUNCH_PLAN.md`.)

### E4 — ODPRAWA i DOŁĄCZ zamiast lobby (2–3 dni)

1. `lobby.gd` → dwa widoki w tym samym węźle; sygnały (`host_requested`, `join_requested`, `steam_host_requested`,
   `steam_join_requested`, `back_requested`, `settings_requested`) bez zmian, więc `main.gd` prawie nietknięty.
   - **ODPRAWA** (wpis `host` / `night`): START W [KRYJÓWKA | MISJA 1.x] dla kampanii albo opis Nocnego Dyżuru; TRUDNOŚĆ; TOWARZYSZ AI;
     DOSTĘP [TYLKO JA / LAN | ZNAJOMI (STEAM)] — bez Steama wiersz zablokowany z podpisem; jedyny wypełniony przycisk **START** z fokusem.
     START → `host_requested` albo `steam_host_requested` (wg DOSTĘP). Obok STARTU skrót: „zaproś znajomych w kryjówce: F2”.
   - **DOŁĄCZ** (wpis `join`): ZAPROSZENIE STEAM (opis: „przyjmij zaproszenie w Steam — gra połączy się sama”), DOŁĄCZ PO IP
     (pole wg D6 + przycisk), ZAAWANSOWANE zwinięte: ID lobby Steam.
   - **Usunięte:** segment trybu (decyduje karta w menu), mikrofon (pierwszy start i ustawienia), ściąga STEROWANIE (zakładka w menu pauzy
     i porady na planszy), podpis „prototype”.
2. `main_menu.gd`: przycisk kampanii `OPEN LOBBY` → `PLAY` (PL „GRAJ”); wiersz misji `NEXT UP` → `CONTINUE` (PL „KONTYNUUJ”),
   nowy gracz bez zmian (`START CAMPAIGN · 1.1`); ukończona kampania — „CAMPAIGN COMPLETE · REPLAY FROM 1.1”,
   pasek 4 / 4 w `OK`; panel drużyny (D2): status Steam i DOŁĄCZ bez wiersza TOWARZYSZ AI; siatka fokusu z §5 MAIN_MENU_PLAN bez tego wiersza.
3. `settings.gd`: `last_join_ip` (D6).
4. `README.md` / `GDD.md`: opis lobby, jeśli go zawierają.

Testy: `--uifittest` (odprawa i dołączanie EN/PL, 1280 × 720 / 1920 × 1080 / 2560 × 1440 / 1280 × 800, siatka fokusu, START z fokusem),
`tools/shot_ui.gd --screen=lobby --entry=host|night|join`, `tools/test_net_session.sh`, `--leavetest`.

**Wdrożone (1.7.825):** jak wyżej; DOSTĘP domyślnie TYLKO JA / LAN także przy działającym Steamie (P2P Steam nie był jeszcze sprawdzony
z żywym klientem — README), wybór ZNAJOMI (STEAM) daje w opisie skrót zaproszenia [F2]. Utrata hosta / inna wersja wraca od razu do DOŁĄCZ
z komunikatem. Dev: `--shotlobby[=host|night|join]` w grze, `tools/shot_ui.gd --screen=lobby --entry=… [--steam]`.

### E5 — pierwsze uruchomienie: PRZYGOTOWANIE (1,5–2 dni)

1. Nowy `scripts/first_run.gd`: jeden panel z krokami **1/3 JĘZYK I DOSTĘPNOŚĆ** (język, napisy dźwięków, ograniczenie efektów, rozmiar HUD),
   **2/3 JASNOŚĆ**, **3/3 MIKROFON**; DALEJ / WSTECZ, Esc = pomiń z ustawieniami domyślnymi. Potem kreator, po kreatorze fokus na GRAJ.
2. `brightness_screen.gd` i `mic_screen.gd` dostają tryb osadzony (bez własnego tła i stopki) — samodzielnie zostają dla ustawień.
3. `main.gd` `_setup_main_menu`: zamiast łańcucha jasność → mikrofon — `first_run.gd`, gdy `not Settings.brightness_calibrated or not Voice.asked`.

Testy: `--uifittest` (każdy krok EN/PL), ręcznie na czystym profilu przez `override.cfg` QA.

**Wdrożone (1.7.825):** `first_run.gd` (pasek kroków, licznik n / N, POMIŃ / Esc = jasność bez zmian i mikrofon wyłączony, bez ponownego
pytania); kroki 2–3 tylko, gdy ich jeszcze nie było, więc gracz sprzed 1.7.825 panelu nie widzi. Kreator i menu czekają pod spodem
ukryte (inaczej łapałyby fokus strzałek / pada) — kolejność: PRZYGOTOWANIE → kreator → menu z fokusem na GRAJ. Sprawdzone w oknie na
świeżym profilu QA; zrzut `tools/shot_ui.gd --screen=firstrun --step=0..3`.

### E6 — ustawienia z opisami (1–1,5 dnia; po playteście)

`pause_menu.gd`: `_slider` / `_toggle` / `_seg` / `_drop` z parametrem `desc`; pasek opisu pod siatką pokazuje opis wiersza z fokusem
(co zmienia; przy opcjach obrazu „koszt: niski / średni / wysoki”); „Przywróć domyślne” na sekcję. Ok. 40 opisów EN/PL.

**Wdrożone (1.7.825, przed playtestem — to tylko tekst w UI):** 34 opisy EN/PL (każdy wiersz karty SETTINGS), pasek na 2 linie pod
stronami, tylko na SETTINGS; fokus z klawiatury / pada albo mysz nad wierszem; „Wpływ na wydajność: mały / średni / duży” przy efektach
pogody, jakości efektów, skali renderu i pierwszym planie. **Bez „Przywróć domyślne”:** `settings.gd` nie ma tabeli wartości domyślnych
(część zależy od karty graficznej — `first_run_graphics`), więc to osobne zadanie z własnym testem.

### E7 — Steam Deck: klawiatura ekranowa (0,5–1 dnia; przed Deck Verified)

`steam_net.gd`: `show_text_input(rect: Rect2)` → `Steam.showFloatingGamepadTextInput(...)`, gdy działa Steam; wołane przy fokusie
z pada na polach DOŁĄCZ i kreatora.

**Wdrożone (1.7.825):** `W.pad_text_input(edit, numeric)` na polu IP, ID lobby Steam (klawiatura cyfr) i kryptonimie w kreatorze —
klawiatura wyskakuje przy rozpoczęciu edycji z pada (`LineEdit.editing_toggled`, A na polu), nie przy samym przejściu fokusu,
żeby nawigacja przez DOŁĄCZ nie zasłaniała ekranu. GodotSteam 4.23 ma `showFloatingGamepadTextInput(mode, x, y, w, h)`, ale nie ma
`isSteamRunningOnSteamDeck` — poza Deckiem i Big Picture Steam zwraca false i nic się nie dzieje. **Do sprawdzenia na Decku.**

## 6. PR-y i reguła R0

| PR | Etapy | Dni | Uzasadnienie w R0 (`GATE0_PLAN.md`) |
|---|---|---|---|
| 1 | E0 + E1 | 1–1,5 | wydajność (czas startu) |
| 2 | E2 | 2–3 | przygotowanie playtestu (testerzy widzą planszę co mapę) |
| 3 | E3 | 0,5 + pomiar | wydajność, build E5 P3 |
| 4 | E4 | 2–3 | przygotowanie playtestu (dołączanie testerów, gracz solo) |
| 5 | E5 | 1,5–2 | przygotowanie playtestu (pierwsze uruchomienie u testera) |
| — | E6, E7 | 1,5–2,5 | po E6 Gate 0 |

Żaden etap nie dodaje stanowisk, broni, modeli, wrogów, map ani trybów. Każdy PR podbija `config/version` i dopisuje wiersz do `CHANGELOG.md`.
**Razem: 7,5–11 dni** (bez E6–E7: 5,5–8).

## 7. Kryteria akceptacji

Stan 1.7.825: 1 — tak (menu 0,4–0,7 s po `main._ready`, E3; sam ekran startowy ok. 6 s to osobne zadanie, od 1.7.1127 zastępuje go `boot.gd`); 3–6 — `--uifittest`
(plansza, odprawa, menu, PRZYGOTOWANIE); 7 — `test_net_session.sh`; 8 — bez zmian w rozgrywce i protokole, zapis tylko `net/last_join_ip`.

- [ ] Menu interaktywne **≤ 2 s** od zniknięcia ekranu startowego Godota (`boot.menu_s`, sprzęt autora); dziś ok. 8 s.
- [ ] Start w kryjówce: **jedna** budowa świata; start na 1.1: `load` w granicach ±10% dzisiejszego czasu za menu.
- [ ] Każda plansza: tytuł, odprawa (≤ 3 linie), postęp, porada albo „dalej: …”; EN i PL bez przycięć, ≥ 12 px, kontrast ≥ 4,5 : 1.
- [ ] Wskaźnik postępu rusza po każdym kroku budowy i nigdy się nie cofa; plansza schodzi przenikaniem (bez niego przy „Ogranicz efekty”).
- [ ] Gracz solo: z menu na planszę w **2 potwierdzeniach** (GRAJ, START) — mysz, klawiatura i pad.
- [ ] Przed sesją każda decyzja w jednym miejscu: tryb — karta; trudność, AI, dostęp — odprawa; mikrofon — pierwszy start / ustawienia.
- [ ] Dołączanie po IP bez Steama i przez zaproszenie Steam działa jak dziś (`test_net_session.sh`).
- [ ] Zero zmian w rozgrywce, protokole sieci i zapisie (poza `last_join_ip`); testy z `CLAUDE.md` zielone.

## 8. Ryzyka

| Ryzyko | Mitygacja |
|---|---|
| Coś zależało od świata 1.1 zbudowanego za menu (np. rozgrzana pamięć shaderów przed pierwszą misją) | Zrzuty i pomiary idą starą drogą (`curtain_enabled = false`); `--hitchtest` porównuje przycięcia po pierwszym wejściu przed / po |
| Pusta klatka między odprawą a planszą | `_curtain_first` także dla mapy domyślnej, gdy świat nie stoi (E1 krok 2) |
| Postęp skacze (pojedynczy krok trwa 1–2 s) | Wagi z pomiaru; podziałka skali maskuje skoki; wskazówka nigdy nie wraca |
| `_pre_curtain_rpc(id)` zmienia sygnaturę RPC | Sprawdzenie wersji przy łączeniu już odrzuca peerów z innym buildem |
| Usunięcie trybu i AI z lobby myli osoby przyzwyczajone do starego układu | Odprawa pokazuje wszystko przed START; etykiety mówią, co się stanie |
| Shader Baker wydłuża eksport i powiększa paczkę | Decyzja po pomiarze w E3 |
| Porady na planszy dublują podpowiedzi HUD-u | Pula ogólnych reguł bez podpowiedzi kontekstowych; wyłącznik porad obejmuje też planszę (D5) |

## 9. Poza zakresem (po zamknięciu R0)

- Przejście kryjówka → misja w świecie gry, które ukrywa wczytywanie (drezyna, nadawanie radia) — nowa animacja i scena.
- „Okładka kasety VHS” każdej misji na planszy (wzorzec: plakaty kampanii Left 4 Dead) — nowe grafiki z generatora jak `tools/menu_backdrop.py`.
- Diorama 3D w menu, przeglądarka sesji, lista znajomych w grze.
- Zmiana trudności w kryjówce (np. przy tablicy odpraw).

## 10. Wzorce i źródła

| Gra / źródło | Co bierzemy |
|---|---|
| Lethal Company | Najpierw decyzja „graj / dołącz”, LAN jako osobna droga ([GameSkinny](https://www.gameskinny.com/tips/does-lethal-company-have-matchmaking-answered/)) |
| Deep Rock Galactic | Hub jest lobby: terminal misji i kapsuła z odliczaniem ([DRG Wiki](https://deeprockgalactic.wiki.gg/wiki/Rig)) |
| Helldivers 2 | Start misji jako wspólny moment z muzyką; statek jako hub ([GamesRadar](https://www.gamesradar.com/the-secret-to-helldivers-2s-success-the-last-of-us-and-god-of-war-designer-points-to-immersive-element-i-dont-see-people-talking-about-enough)) |
| GTFO | Zjazd windą z minimalnym czasem, lądowanie po wygenerowaniu poziomu ([GtfoSkipDrop](https://thunderstore.io/c/gtfo/p/MindAttic/GtfoSkipDrop/changelog)) |
| Left 4 Dead | Plakat kampanii na planszy wczytywania ([PGDA](https://peoplesgdarchive.org/item/15449/left-4-dead-1-2-andnbsp-campaign-posters)) |
| Alien: Isolation | Plansze i UI przegrane na VHS i kineskop — estetyka epoki jako wskaźnik ([Engadget](https://www.engadget.com/2014-10-07-alien-isolation-launch-interview.html)) |
| Apple HIG, Loading | Postęp zamiast pustego ekranu; pasek, który stoi, wygląda jak zawieszenie ([HIG](https://developer.apple.com/design/human-interface-guidelines/loading.md)) |
| Steamworks, Steam Deck | Tekst ≥ 9 px (zalecane 12) przy 1280 × 800; klawiatura ekranowa dla pól tekstowych ([compat](https://partner.steamgames.com/doc/steamdeck/compat), [recommendations](https://partner.steamgames.com/doc/steamdeck/recommendations)) |
| Xbox Accessibility Guidelines | Spójna nawigacja (XAG 112), kontekst i podgląd ustawień (XAG 114) ([XAG 114](https://learn.microsoft.com/en-us/gaming/accessibility/xbox-accessibility-guidelines/114)) |
| Godot 4.5+ | Shader Baker i prekompilacja potoków przy wczytywaniu ([dokumentacja](https://docs.godotengine.org/en/4.7/tutorials/performance/pipeline_compilations.html)) |
