# GATE0_PLAN — rdzeń, płynność i playtest przed kolejną zawartością

Uzupełnienie z 17.12.2026 w [planie ulepszeń rozgrywki](GAMEPLAY_IMPROVEMENTS_PLAN.md) obejmuje wiarygodność pościgu,
płynność misji 1.2, pierwszą minutę gry, pomiar użycia wabika i kryteria oceny sesji E6.

Analiza 2026-12-08 na 1.7.811: GDD (§2, §16, §19, §23), kod (`stalker.gd`, `noise_manager.gd`, `weapons.gd`, `enemy.gd`, `leech.gd`,
`player.gd`, `voice.gd`) i dzienniki sesji `user://sessions/*.jsonl` od 1.11 (342 pliki) przepuszczone przez `session_progress.py`,
`fun_report.py` i `session_perf.py`. Zastrzeżenie jak w `FUN_PLAN.md`: to sesje autora, część z nich to testy funkcji — liczby przerwanych
prób nic nie mówią o nudzie, a proporcje (czym się zabija, czego się używa, jak płynnie działa gra) tak.

Cel: dojść do pierwszych zewnętrznych playtestów (GDD §16.0 pkt 2) z rdzeniem, który działa, i płynnym obrazem, a potem do Gate 0 (§16.5).
Zakres zgodny z §16.0a: plan stroi rdzeń, wydajność i krzywą, przygotowuje playtest i decyzje po nim. Nie dodaje stanowisk, broni, wrogów,
map ani warstw warsztatu — część rzeczy chowa (profil demo), niczego nie kasuje.

**Zmiana (2026-12-22):** reguła R0 z E0 (zamrożenie zawartości) jest wyłączona całkowicie decyzją autora. Playtesty (E6) odbędą się w styczniu
2027, a do tego czasu trwa pełny refaktoring do jakości AAA. Pomiary z §2 i etapy E1–E7 zostają bez zmian.

**Stan (2026-12-08):** E0 (1.7.812, zamrożenie i `fun_report.py --gate0`), E1 (1.7.813), E2 (1.7.814), E4 (1.7.815) i E5 P1 / P4 (1.7.816)
wdrożone w stosie PR-ów; H1, H2, H4 w PR-ze higieny, H3 w PR-ze `ci/import-cache` na spodzie stosu. Czekają: E3 (pomiar
wydajności na GPU, w oknie), E5 P2 / P3 / P5 (dogfooding, build, App ID), E6 (playtesty) i E7.

## 1. Stan wyjściowy

| # | Obserwacja | Liczby |
|---|---|---|
| D1 | Zakres rośnie mimo reguły §16.0a | §23.3 pusta; od 22.10 ok. 970 commitów (1.7.366 → 1.7.811), ok. 15% o kryjówce i warsztacie, ok. 3% o bocie i sieci; w sesjach 3–8.12: 119 wejść do kryjówki, 5 misji |
| D2 | Co-op nie był grany | 183 starty misji w dziennikach, każdy z 1 człowiekiem; 119 z `ai_companion=false`; podniesienia 0 |
| D3 | Q (filar 2) nie jest potrzebne | po 1.7.401: 1.2 — 2 użycia na 36 prób, 1.3 — 1 na 8; 1.1 — 0 (Stalker tylko przechodzi, `STALKER_PASS`) |
| D4 | Stalker się budzi, ale nie grozi | 1.2: 72 przebudzenia na 36 prób, 143 zamachy, trafione 15 (10%); 5% upadków ludzi. Cios ma zapowiedź 0,55 s (EASY ×1,3), gracz w tym czasie odchodzi o 52 px przy zasięgu 14 + 6 px; trafienie zabiera 1 serce; Q w trakcie zapowiedzi nie przerywa ciosu |
| D5 | Maczeta wypiera strzelanie | 55% zabójstw, 34% obrażeń (część zabójstw to rój ćm); obrażenia: 1.1 — 45%, 1.3 — 42%, 1.2 — 17%. DPS 71,4 ≈ M-83 72,7, hałas 0, bez amunicji, natychmiastowe zabicie śpiącego **i** odwróconego plecami (`enemy.gd` `backstab`) |
| D6 | Gra nie jest płynna na RTX 3080 | misje 35–50 FPS, p95 30–50 ms, 1% low 15–25, 30–100 przestojów (> 50 ms) na minutę; GPU świata 6–10 ms, główny wątek: szczyty `process` 30–36 ms, 1,4–1,75 kroku fizyki na klatkę (spirala). Menu ok. 2900 wywołań rysowania, 40–55 FPS |
| D7 | Ściana na bossie B1 | 9 prób, 2 sukcesy, 6 wipe'ów (w/s 3,0 przy 0,09 na 1.1); EASY: Pijawce przy porażce zostaje mediana 29% HP; zanurzona leczy się 0,5% HP/s |
| D8 | 1.2 płaci najsłabiej | 24,2 złomu/min < 70% z 1.1 (36,9) |
| D9 | Latarka bez napięcia | świeci 70% czasu, najniższa bateria w próbie — mediana 59%, puste 0,08 na próbę; baterii zebrano 516, wypadło 646; ładowarka 0× |
| D10 | Systemy bez użycia | Nocny Dyżur 0 prób; próbki: 11 w banku, 1 badanie; dym, fosfor, mina po 1–2 użycia; perk założony w 52% startów od L2 |
| D11 | Brak wejścia na Steam | `steam_appid.txt` = 480 (testowe); §17 zakłada stronę sklepu „od dnia 1” |

**Korekta względem pierwszej analizy:** „Uwaga < 40% przez 70% czasu” to głównie 1.1, gdzie Stalker tylko przechodzi. Na 1.2 budzi się
dwa razy na próbę — problemem nie jest częstość przebudzeń, tylko to, że jego zamach nic nie kosztuje. Plan **nie** dodaje sztucznego
narastania Uwagi.

## 2. Karta celów (przed playtestem i w nim)

| Miara | Teraz | Cel | Skąd |
|---|---|---|---|
| Q na próbę, 1.2 / 1.3 | 0,06 / 0,13 | ≥ 0,5 | `fun_report.py --by-map` (E0) |
| Udział Stalkera w upadkach ludzi, 1.2 + 1.3 | 5% | 15–30% | `fun_report.py` |
| Trafione zamachy Stalkera, 1.2 | 10% | 20–35% | zdarzenia `stalker` `swing_hit` / `swing_miss` |
| Wipe'y na sukces, 1.2 (bezpiecznik) | 0,33 | ≤ 0,6 | `session_progress.py` |
| Udział maczety w obrażeniach, każda mapa | do 45% | ≤ 25% | `mission_end.players[].dmg` (E0) |
| Wipe'y na sukces, 1.1 (bezpiecznik) | 0,09 | ≤ 0,15 | `session_progress.py` |
| B1: wipe'y na sukces / czas walki (bez powtórzonych faz) | 3,0 / — | ≤ 1,5 / 3–5 min | `session_progress.py`, `leech_report.py` |
| 1.2: złom na minutę | 24,2 | ≥ 26 | `session_progress.py` |
| Najniższa bateria w próbie (mediana) / puste na próbę | 59% / 0,08 | 25–40% / ≤ 0,3 | `fun_report.py` |
| Misje na RTX 3080 (rozdzielczość autora) | 35–50 FPS, p95 30–50 ms | ≥ 58 FPS, p95 ≤ 18,5 ms, ≤ 5 przestojów/min | `session_perf.py` |
| Menu | ~2900 wywołań, 40–55 FPS | ≤ 800 wywołań, PŁYNNIE | `session_perf.py` |
| Słabszy sprzęt testera (grafika, którą dobrała gra) | nie mierzono | ≥ 45 FPS | dzienniki testerów (E3 W4) |
| Sesje z osobami z zewnątrz w §23.3 | 0 | ≥ 5, w tym 3 co-op i 1 czteroosobowa przez internet | GDD §23.3 |

Paczka debug (`export_build.sh --debug`) nie liczy się do celów z tej tabeli ani do sesji bez awarii (E7 D3). Jest do łapania błędów: ma wolniejsze
skrypty i gra dalej tam, gdzie zwykła by się wyłączyła. Raporty poznają jej dzienniki po polach `system.debug` i `system.source`: `fun_report.py`,
`session_progress.py` i `leech_report.py` je pomijają, a `session_perf.py` pokazuje osobno.

## 3. Etapy

### E0 — zamrożenie i pomiar

- **R0 reguła w CLAUDE.md — wyłączona 2026-12-22, treść zostaje jako historia** (sekcja „Zasady”): do zamknięcia E6 PR może naprawiać błędy, stroić rdzeń (Uwaga, Stalker, broń, baterie,
  mapy kampanii), poprawiać wydajność, przygotowywać playtest i demo oraz porządkować repo. Nie dodaje stanowisk, broni, modeli, wrogów,
  map, trybów ani warstw warsztatu i nie przebudowuje kart stanowisk. Wyjątek tylko z wpisem w §23.3, który go uzasadnia.
- **`fun_report.py --by-map`**: Q, przebudzenia, zamachy i trafienia Stalkera, upadki wg źródła — osobno dla każdej mapy (1.1 ma tryb
  przechodzący i zaciemnia średnie).
- **`fun_report.py`**: udział broni liczony z `dmg`, nie z zabójstw (rój ćm zawyża maczetę); zabójstwa bez ćm osobno.
- **`fun_report.py --gate0`**: karta z §2 z PASS / FAIL dla każdej miary i liczbą prób, na których stoi.
- **Dziennik:** `mic` (OFF / LOW / MED / HIGH) w wierszu `system` i `mission_start` — dziś nie da się zmierzyć, kto grał z mikrofonem
  (zmiana gry: numer wersji i wiersz w CHANGELOG; reguła i narzędzia — PR-y bez numeru).
- **Punkt odniesienia wydajności:** E3 W0 (pomiar przed zmianami).

### E1 — Stalker grozi, Q ratuje (D3, D4)

Kierunek: zamach Stalkera ma kosztować, a Q ma być na niego odpowiedzią w chwili paniki, nie planem na zapas.

| # | Zmiana | Gdzie | Start (do strojenia) |
|---|---|---|---|
| S1 | **Wypad w ciosie:** po zapowiedzi Stalker doskakuje do celu o `LUNGE` px; odejście w ostatniej chwili już nie wystarcza, trzeba zareagować na początku zapowiedzi | `stalker.gd` `_tick_windup`, `Difficulty` `stalker_lunge` | 16 px; EASY ×0,5, HARD ×1,3 (od 1.7.903 ×0,8, `STALKER_PLAN.md` ST3.2) |
| S2 | **Q przerywa zapowiedź:** udane (nie „zwietrzałe”) Przesterowanie w trakcie `_windup` odwołuje cios i zawraca Stalkera na wabik; dziennik `stalker` `what: "baited"`, `player_stats[id].saves`, gdy celem był ktoś inny | `stalker.gd` (sprawdzenie `NoiseMgr.lure_left` przed `_tick_windup`), `mission.gd` | — |
| S3 | **Cios mocniejszy wg trudności:** `deliver_hit(Difficulty.m("stalker_dmg"))` | `stalker.gd`, `difficulty.gd` | EASY 1, NORMAL 2, HARD 3 serca |
| S4 | **Podpowiedź ratunku:** pierwsza zapowiedź ciosu na mnie, gdy mam ładunek → „{overcharge} — odciągnij go”; raz na misję, aż do pierwszego udanego Q | `hints.gd`, `ui.csv` | — |
| S5 | **Okno strzału po wabiku:** toast „HE TAKES THE BAIT” (dziś 2,5 s) zostaje przez cały `LURE_LOCK` (15 s, nowy hałas go wtedy nie zawraca) z odliczaniem i dopiskiem „teraz możecie strzelać” — łączy filar 1 z filarem 2 | `hud.gd` (`hud.lured`), `ui.csv` | — |
| S6 | **Bot uczy przykładem:** bot przy ≥ 2 ładunkach drużyny używa Q, gdy Stalker zapowiada cios na człowieka w 120 px | `player.gd` `_bot_brain` | 120 px, ≥ 2 ładunki |

Mapa 1.1 zostaje bez zmian (Stalker przechodzący jako wprowadzenie). Testy: `--stalkertest` (wypad, przerwanie zapowiedzi przez Q,
obrażenia wg trudności, bot z Q), `--funtest` (`saves`, podpowiedź), `--nobottest` (solo bez bota: Q jedynym ratunkiem), test sieci
(przerwany cios u klienta). Bezpiecznik: wipe'y na sukces 1.2 ≤ 0,6 — jeśli rosną ponad to, najpierw S1 w dół, potem S3.

### E2 — maczeta jako narzędzie, nie główna broń (D5)

| # | Zmiana | Gdzie | Start |
|---|---|---|---|
| M1 | Obrażenia 30 → 22 (DPS 71 → 52): Trzosek (30 HP) dwa cięcia, ćma (18 HP) dalej jedno | `weapons.gd` `maczeta` | 22 |
| M2 | Hałas trafienia w ciało 0,6 — jak pojedynczy zimny strzał M-83 (próg budzenia wrogów 0,5); zamach w powietrze i cios w deski bez zmian | `weapons.gd`, `weapon_controller.gd` (trafienie melee) | 0,6 |
| M3 | Natychmiastowe zabicie tylko śpiącego albo nieświadomego (`not active`); cios w plecy świadomego ×1,5 | `enemy.gd` (warunek `backstab`) | ×1,5 |
| M4 | Części maczety (+20% obrażeń, „Executioner”) przeliczone tak, żeby z pełnym zestawem nie wracała do jednego cięcia na Trzoska | `weapons.gd`, `WEAPONS.md` §6 | — |

Testy: `test_weapons.sh` (obrażenia, hałas trafienia u hosta i klienta), `--enemytest` (backstab tylko śpiący i nieświadomy).
Dokumenty: tabela DPS i TTK w `WEAPONS.md`, GDD §6.3. Bezpiecznik: wipe'y na sukces 1.1 ≤ 0,15 (wataha Trzosków bez jednego cięcia).

### E3 — płynność (D6)

Ograniczenie jest po stronie CPU (GPU świata 6–10 ms), więc najpierw pomiar, potem poprawki — bez zgadywania.

- **W0 — pomiar przed zmianami.** Pomiary `--perf*` idą w oknie: **najpierw kopia `characters/` i `settings.cfg`** z `user://` (okno
  zapisuje profil) albo potwierdzenie w kodzie, że `--perf` wyłącza `Profile.persist` i `Scrap.persist`. `tools/perf_bench.sh`,
  `--perf=30 --perfsweep=8` na z1_m1, z1_m2, z1_m3 i w menu, w rozdzielczości autora; tabela wyników dopisana do tego planu.
- **W1 — kto zjada główny wątek.** `[PERF-PASS]`, `[PERF-KIND]`, `[PERF-V3D]`, `--perfprocs=…`. Hipotezy do sprawdzenia (nie do przyjęcia
  z góry): rój ćm (na 1.1 ok. 80 zabitych na próbę; `--perfmobs`), `View3D._tick` (`_sync_*`), spirala fizyki (1,5–1,75 kroku na klatkę —
  długa klatka wymusza dodatkowy krok, który wydłuża następną).
- **W2 — trzy najdroższe pozycje z W1,** każdy PR z wynikiem przed / po w opisie. Podział `view3d.gd` tylko tam, gdzie poprawka i tak go dotyka.
- **W3 — menu:** `menu_forest.gd` / `menu_stage.gd` z ok. 2900 do ≤ 800 wywołań rysowania (MultiMesh drzew, scalenie statycznych siatek,
  odcinanie poza kadrem). *1.7.963: z 1400 + 1450 (obraz + cienie) do 698 + 441, czas procesora z 3,1–3,4 do 1,8–2,1 ms; próg ≤ 800 jest
  spełniony dla obrazu, z cieniami jeszcze nie.*
- **W4 — słabszy sprzęt:** każdy egzemplarz gry (także klient) pisze `system` i `perf`, więc dzienniki testerów dają pomiar na ich
  sprzęcie. W `PLAYTEST.md`: zbierać `sessions/` od **wszystkich** uczestników, nie tylko od hosta.

Limit czasu: ok. tydzień. Jeśli cele z §2 nie padną, playtest i tak się odbywa. Grafikę dobiera gra (od 1.7.1141) i nikt jej za testera nie zmienia,
bo ten cel mierzy właśnie jej wybór. Gdy obraz się przycina, tester sam obniża „Effects quality” i mówi nam o tym (`prototype/PLAYTEST.md` §1).

### E4 — krzywa i zasoby (D7, D8, D9)

| # | Zmiana | Gdzie | Start |
|---|---|---|---|
| K1 | **B1: punkt kontrolny co fazę** — wipe wraca do początku bieżącej fazy z HP na jej progu (jak P0.3 dla 1.3); zdarzenie `phase` już jest | `leech.gd`, `main.gd` | — |
| K2 | **B1 EASY bez leczenia pod wodą:** `REGEN_FRAC` × `Difficulty.m("boss_regen")` | `leech.gd`, `difficulty.gd` | EASY 0, NORMAL 1 |
| K3 | **1.2 złom:** najpierw `session_heatmap.py` (gdzie idzie 622 s próby), potem +60 złomu na drodze powrotnej (sejf przy drezynie) albo krótszy powrót | `maps/z1_m2.gd` | +60 |
| K4 | **Baterie rzadziej:** `BATTERY_PICKUP` 90 → 60 s i ok. ⅓ mniej znaczników `y` na 1.1–1.2; ładowarka zostaje — przy niedoborze dopiero ma sens | `player.gd`, `maps/z1_m1.gd`, `maps/z1_m2.gd` | 60 s, −⅓ |

Testy: `--leechtest` (punkt kontrolny fazy, leczenie wg trudności), `--batterytest`, `--maptest` (1.2 po zmianie). GDD §4 (punkty
kontrolne), §7.4, `BATTERY_PLAN.md`.

### E5 — przygotowanie playtestu

- **P1 — mikrofon:** pytanie przy pierwszym uruchomieniu „Gra słyszy twój krzyk. Włączyć mikrofon?” z miernikiem poziomu i kalibracją
  (`voice.gd`, `lobby.gd`, `ui.csv`). Nadal opt-in, ale zadany wprost, a nie schowany w lobby — to hak gry (GDD §8.2, §17).
- **P2 — gra na ustawieniach nowego gracza:** autor przechodzi 3 razy 1.1 → B1 z botem, CLASSIC, zużyciem OFF i na EASY (kopia
  `settings.cfg` przed i przywrócenie po). Od listopada wszystkie próby były bez bota i z REALISTIC — to nie ta gra, którą dostanie tester.
- **P3 — build:** `tools/export_build.sh Windows --both` i `tools/package_build.sh Windows --both` z kompletem `audio_licensed/`, sprawdzenie na
  komputerze bez Godota (`PLAYTEST.md` §1). Testerzy grają na zwykłej paczce; debug czeka na kogoś, komu gra sama się wyłącza.
- **P4 — `PLAYTEST.md`:** dzienniki od wszystkich uczestników (W4), pytania o Stalkera („czy bałeś się jego ciosu?”), Q („kiedy go
  użyłeś?”) i maczetę, ustawienie mikrofonu z P1 zamiast ręcznego MED.
- **P5 — Steam (poza kodem, robi autor):** własne App ID zamiast 480 i strona sklepu (§17: „Steam page od dnia 1”). Playtest może się odbyć
  bez tego (paczka + ENet / Steam 480, a z własnym App ID także klucze Steam Playtest, jeszcze przed publiczną stroną), ale wishlisty nie
  rosną, a Next Fest wymaga publicznej strony przed 25 kwietnia 2027. Formalności trwają 15–30 dni, więc konto trzeba założyć w styczniu.

### E6 — playtest

- **T1:** 5 sesji: 2 solo z botem, 3 co-op (2–4 osoby), w tym co najmniej jedna czteroosobowa przez internet (Steam P2P). Zasady z
  `PLAYTEST.md` §2: bez tłumaczenia gry, nagranie z dźwiękiem i mikrofonem, 5 pytań po sesji.
- **T2:** `fun_report.py --gate0 --since …`, `session_progress.py --min-humans 2`, `session_perf.py` dla każdego uczestnika,
  `station_time` z `session_progress.py` (otwarcia stanowisk bez akcji).
- **T3:** wpisy w §23.3 GDD i pytania o progresję z §23.3.

### E7 — decyzje po playteście (warunkowe)

- **D1 — profil demo:** cecha eksportu `demo` (`OS.has_feature("demo")`, osobny preset w `export_presets.cfg`) chowa to, czego testerzy
  nie używali albo w czym się gubili (GDD §16.0a zasada 1). Propozycja wyjściowa do potwierdzenia danymi z T2: Nocny Dyżur, strzelnica FPP,
  pracownia i próbki, tokarka, prasa, stół pirotechniczny, dym / fosfor / mina w łupie (`throwables.gd` `DROP_WEIGHTS`); kampania demo
  1.1–1.2. Reguła: stanowisko otwierane bez akcji w ponad połowie wizyt albo nieotwierane wcale → chowamy w demie.
- **D2 — tożsamość co-opu,** tylko jeśli sesje co-op pokażą, że drużyna nie musi się porozumiewać: dwa najtańsze gadżety ról z GDD §3 —
  podniesienie z dystansu (Igła) i skaner ciszy (Sowa; przedmiot `scanner` już jest). Inaczej odkładamy.
- **D3 — droga do Gate 0:** pozostałe 15 z 20 playtestów i 10 kolejnych sesji czteroosobowych bez awarii (§16.5),
  w których cała czwórka gra na zwykłej paczce.
- **D4 — demo na Next Fest 14–21 czerwca 2027** (decyzja autora z 2026-12-28; gra może wystąpić tylko w jednej edycji). Zakres dema z D1 zamykamy
  w lutym, demo idzie do sprawdzenia do 10 maja, najpóźniej 24 maja. Jeśli cele z §2 dalej nie padają, przed 24 maja wycofujemy zapis i
  przechodzimy na październik. Pełny kalendarz: `prototype/STEAM_RELEASE.md`.

### H — higiena (równolegle, PR-y bez numeru wersji)

- **H1:** opisy testów z `CLAUDE.md` (dziś 56 KB, pojedyncze wiersze po kilka tysięcy znaków) do `prototype/TESTS.md`; w `CLAUDE.md`
  zostają zasady, komendy i jedno zdanie o celu każdego testu (cel: < 12 KB). Każda sesja z AI czyta ten plik w całości.
- **H2:** zamknięte plany (wszystkie etapy ✅) z katalogu głównego do `docs/plans/` (`git mv`, poprawione odnośniki); w katalogu głównym
  tylko plany w toku.
- **H3:** CI — cache katalogu importu (`.godot/imported`) z kluczem z hashy plików `*.import` i wersji Godota; import trwa ok. 13 min
  z ok. 30 min całego przebiegu, a limity były już przekraczane. *Stan:* cache `prototype/.godot` był (`.github/actions/godot-setup`),
  ale nie działał: `actions/cache` zapisuje tylko po udanym zadaniu, a cache PR-ów (po 1,6–2,1 GB) wypychały z limitu 10 GB cache
  `main`. Bez niego import trwał ok. 25 min, przebiegi przekraczały limit czasu i nic nie zapisywały. Naprawa (`ci/import-cache`): zapis
  zaraz po imporcie — z `main`, a z PR-a tylko przy braku jakiegokolwiek cache — i limity 75 / 70 / 60 min.
- **H4:** CHANGELOG (850 KB) — starsze wiersze do `docs/CHANGELOG-1.x.md`, w głównym ostatnie ~200 wersji.

## 4. Kolejność i orientacyjny kalendarz

```
E0 ──► E1 (Stalker, Q) ──┐
   ├─► E2 (maczeta) ─────┼─► E4 (krzywa, zasoby) ─► E5 (przygotowanie) ─► E6 (playtest) ─► E7 (decyzje)
   └─► E3 (płynność) ────┘
H — w tle, w przerwach
```

| Etap | Termin orientacyjny |
|---|---|
| E0 | 9–10.12 |
| E1, E2 | 10–16.12 |
| E3 | 10–18.12 (równolegle) |
| E4 | 16–19.12 |
| E5 | 19–22.12 |
| E6 | styczeń 2027 (zmiana z 2026-12-22; pierwotnie 23.12–6.01) |
| E7 | luty 2027 |
| Next Fest (D4) | zapisy do 25.04, demo do sprawdzenia do 10.05 (ostatecznie 24.05), festiwal 14–21.06.2027 |

Każdy PR zmieniający grę podbija `config/version` i dopisuje wiersz do `CHANGELOG.md` (CLAUDE.md, „Zasady”); mechanika opisana w GDD,
README albo WEAPONS.md — aktualizacja w tym samym PR.

## 5. Czego plan świadomie nie robi

- Nie dodaje narastania Uwagi z czasem (korekta w §1) ani nie zmienia Stalkera przechodzącego na 1.1.
- Nie kasuje systemów warsztatu — chowa je w profilu demo dopiero po danych z playtestu (E7 D1).
- Nie refaktoruje kodu dla samego porządku — `view3d.gd` dzielimy tylko tam, gdzie wymaga tego poprawka wydajności.
- Nie zaczyna Strefy II ani nowych map (to zakres tego planu, nie zakaz — zamrożenie R0 wyłączone 2026-12-22).

## 6. Ryzyka planu

| Ryzyko | Bezpiecznik |
|---|---|
| Stalker po S1 + S3 karze zamiast straszyć | wipe'y na sukces 1.2 ≤ 0,6; mnożniki trudności; najpierw cofamy S1 |
| Maczeta po E2 za słaba na watahę 1.1 | wipe'y na sukces 1.1 ≤ 0,15; M1 do 25 przed cofnięciem M2 |
| Przyczyny przestojów rozproszone, E3 się przeciąga | limit tygodnia; playtest na grafice, którą dobrała gra |
| Pomiary autora ≠ nowi gracze | cele z §2 sprawdzane drugi raz w E6 na danych testerów (`--min-humans 2`) |
| Trudno zebrać 4 osoby przez internet | sesja czteroosobowa może być ostatnia z pięciu; reszta nie czeka |
