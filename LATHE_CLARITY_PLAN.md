# Tokarka — od frontu, bez postaci, karta jak ława i konserwacja (pakiet ławy dla ST-06)

**Stan (2026-12-04):** plan zatwierdzony wg rekomendacji (§3, D1–D6 — wybory pogrubione); L1–L2 zrobione w 1.7.780, L3–L5 w 1.7.781 (z nowym modelem tokarki z Meshy). Podstawa: 1.7.779 (PR #931 — Z5c, mniejsza
SOWA i ciemniejsze zbliżenie ZAOPATRZENIE). Przenosi na tokarkę to, co ława dostała w `BENCH_WORLD_PLAN.md` / `BENCH_CLARITY_PLAN.md` / `SUPPLY_CLARITY_PLAN.md`
i stół konserwacji w `SERVICE_CLARITY_PLAN.md`: maszyna od frontu w wolnym pasie, karta o stałej szerokości z boku, każda informacja raz,
etykiety w świecie, postać poza kadrem. Zmienia się **prezentacja** (`lathe_bench.gd` `shot`, `stations/lab_view.gd`, `workshop_ui.gd`,
`view3d.gd`) i dochodzą modele pomocnicze z kodu (pręt w uchwycie). `Scrap.request_machining`, `machine_price`, `LATHE_SLOTS`, odbiór
po udanej misji, `Profile.edge_of` / `sharpen_time` / `EDGE_*` i rozstrzyganie przez serwer zostają.

Makieta (rendery ujęcia próbnego z 1.7.778 z naniesioną kartą i etykietami; trzy kadry: TOKARKA przed zleceniem i po zleceniu,
SZLIFIERKA) powstała w rozmowie z 2026-12-04 i leży poza repo.

## 1. Diagnoza (zrzut gracza 1.7.778: WRATH-4, Szybkoładowacz wykonany; render QA `--qa-mode=lathe`: LR-7 bez schematów)

| # | Co | Problem | Gdzie |
|---|---|---|---|
| L1 | Postać przy tokarce | Lokalny gracz stoi w miejscu pracy tuż przed maszyną i zasłania ją; na szafce, ławie i konserwacji znika z ujęcia | `view3d.gd` lista stanowisk przy `hide_me` |
| L2 | Kadr i karta | Karta zajmuje 64% ekranu (`CARD_MAX_W`), tokarka ucięta przy lewej krawędzi, kamera daleko i z boku (`eye_z` 2,7) | `lathe_bench.gd` `shot`, `workshop_ui.gd` |
| L3 | Inny język niż reszta warsztatu | Ciemny panel, kafle 2×4 z miniaturami, zielony ekran rysunku, osobne zlecenie na szpikulcu; pod nazwą broni wiersz ławy (odblokowane, zamontowane, zabójstwa, wprawa, amunicja) — nic o tokarce | `lab_view.gd` `_build_lab_lathe`, `_dress_lathe`, wspólna meta karty broni |
| L4 | Powtórzenia | „Brak schematu” cztery razy (wiersz listy, rysunek „BRAK SCHEMATU — ZBADAJ W PRACOWNI”, akapit o próbkach, pasek akcji); zlecenie z ceną przy części bez schematu | `_dress_lathe`, `_fill_lab_chain`, pasek akcji |
| L5 | Kafle bez czynności | Połowa listy to bronie, przy których na tokarce nic się nie zrobi (PÓŹNIEJSZA STREFA, KUP PRZY ŁAWIE) | lista broni stanowiska |
| L6 | Szlifierka schowana | Ostrzenie to kafle MACZETA / KILOF i mała ramka z iskrami 2D pod kaflami; w świecie szlifierka nie gra | `_grinder`, `LabArt.Sparks` |
| L7 | Stan tokarki niewidoczny w świecie | Zlecone części i zajęte pozycje (n / 2) są tylko w karcie | brak |
| L8 | Taśma klawiszy | Stała („WASD wybór · 1/2 czynność · ENTER wykonaj / naostrz”), także gdy nic nie da się zrobić | `lab_view.gd` `hint` |
| L9 | Błąd rysunku | Tytuł części na rysunku nachodzi na liczbę wymiaru („SZYBKOŁADOWACZ” na „18”) | `station_lab_art.gd` `Blueprint` |

## 2. Zasady

1. Karta odpowiada na trzy pytania: **co mogę wykonać**, **co da ta część**, **ile kosztuje i kiedy ją dostanę**.
2. Każda informacja pada raz; czynność, której nie da się wykonać, mówi dlaczego w wierszu części.
3. Maszyna jest głównym obrazem: od frontu, na środku wolnego pasa, jak broń w imadle.
4. Stan tokarki widać w świecie (pręt w uchwycie, licznik pozycji), także u kolegów.

## 3. Decyzje (zatwierdzone 2026-12-04 wg rekomendacji — pogrubione)

| # | Pytanie | Opcje | Decyzja |
|---|---|---|---|
| D1 | Tokarka i szlifierka | (a) **dwie zakładki TOKARKA / SZLIFIERKA z osobnym ujęciem, jak BROŃ / ZAOPATRZENIE**; (b) jedna karta jak dziś | (a) |
| D2 | Bronie bez części na tokarce | (a) **zakładki tylko dla broni, przy których coś da się wykonać albo zbadać; reszta jedną linijką „+2 w późniejszej strefie”**; (b) wszystkie zakładki, niedostępne przygaszone | (a) |
| D3 | Rysunek części | (a) **tusz na papierowej karcie zlecenia (z tabliczką rysunkową)**; (b) zielony ekran jak dziś | (a) |
| D4 | Zlecona część w świecie | (a) **pręt w uchwycie tokarki (walec z kodu), po jednym na zajętą pozycję, etykieta „część · po misji”**; (b) tylko pieczątka w karcie | (a) |
| D5 | Ostrzenie | (a) **tryb pracy jak czyszczenie: karta zjeżdża, kamera na tarczę, broń biała przy kamieniu, iskry 3D, pasek**; (b) przycisk w karcie jak dziś | (a), jako osobny krok L4 — można go odłożyć |
| D6 | Chowanie postaci | (a) **na każdym stanowisku z ujęciem (tokarka, pracownia, prasa, pirotechnika)**; (b) tylko tokarka | (a) |

## 4. Kroki

- **L1 — postać i kadr.** `view3d.gd`: lokalny gracz znika przy `lathe` (i wg D6 przy `lab`, `press`, `pyro`). `lathe_bench.gd` `shot`:
  od frontu na tokarkę (próbne `eye_h` 1,45, `eye_z` 2,1, `fov` 40, `aim_h` 0,85, `aim_v` 0,05 — tokarka ok. 70% szerokości wolnego pasa).
  Karta o stałej szerokości po prawej jak ława ARMS (`BENCH_CARD_W`), pas kamery z `focus_band`. Przygaszenie zbliżenia jak Z5c, jeśli
  zrzut tego wymaga (`shot_exposure`).
- **L2 — karta zlecenia.** Zakładki TOKARKA / SZLIFIERKA (D1) i zakładki broni (D2) zamiast kafli. Papierowa karta: nazwa broni, jedno
  zdanie odręczne (co teraz), wiersz na część — gniazdo, nazwa, jeden stan (wykonana · montuj na ławie / schemat ✓ · cena / na tokarce ·
  po misji / brak schematu · badanie N próbek / po poprzedniej części), zakreślony wybrany; rysunek tuszem z tabliczką (D3, bez L9);
  droga PRÓBKI › BADANIE › SCHEMAT › TOKARKA › ŁAWA; słupki „teraz → po” jak C3 ławy; jeden przycisk z ceną albo z powodem; pieczątka
  PRZYJĘTO po zleceniu. Bez wiersza ławy i bez osobnego zlecenia na szpikulcu.
  *Zrobione (1.7.780):* `view3d.gd` chowa postać przy `lathe`, `lab`, `press`, `pyro`; `lathe_bench.gd` `LATHE_SHOT` (`eye_z` 2,35 — przy 2,1
  tokarka wypełniała cały pas) i `GRIND_SHOT` (szlifierka, przejście w `StationShot.TIME`), lampa 0,55 i ekspozycja 0,8. Zakładki na przyciskach
  stron karty (`workshop_ui.gd` `_grind`, `_lathe_tabs`), karta w skórce konserwacji (`service_view.gd` `_service_skin`, `_present_lathe`),
  wiersze części `bench_view.gd` `_lathe_tail` z gniazdem w wierszu (bez nagłówków gniazd), porównanie do trzech wierszy (`lab_view.gd`
  `LATHE_STATS`), `station_lab_art.gd` `Blueprint.paper`. Klawisze: W / S — broń, A / D — część (jak konserwacja; makieta miała A / D — broń).
  W 1.7.781 porównanie „teraz → po” jako słupki C3 ławy (`bench_view.gd` `_lathe_bars`, najwyżej `LATHE_BARS` = 3; w 1.7.780 była tabela).
- **L3 — stan w świecie.** Etykieta `TOKARKA n / 2` nad uchwytem (`Widgets.WorldLabel`), pręt w uchwycie dla każdej części w `Scrap.lathe`
  (D4), etykieta części z terminem odbioru; synchronizacja przez istniejący stan `Scrap.lathe` (u hosta zapis, u klientów ten sam widok).
  *Zrobione (1.7.781):* `station_state3d.gd` — pierwsze zlecenie to wałek w uchwycie (kręci się), następne leży na przedniej prowadnicy
  łoża (`LATHE_REST`); `lathe_anchors()` daje punkty etykiet. `lab_view.gd` `sync_lathe_labels` — rząd etykiet nad maszyną jak K5 / Z5,
  linie do punktów, klik w zlecenie wybiera jego broń i wiersz. Nowy model tokarki (Meshy z obrazu Flux, 1,6 × 1,26 m, dwie szafki,
  suport, konik): stary był za wysoki, z krótkim łożem i „wyświetlaczem” na wrzecienniku; miary uchwytu i łoża zmierzone na siatce.
- **L4 — szlifierka.** Ujęcie na szlifierkę (`main` = `bench_grinder`), etykieta ostrza nad tarczą, karta OSTRZENIA (pasek ostrza
  „teraz → po”, obrażenia ×0,89 → ×1,00, czas, bez złomu), ostrzenie jako tryb pracy (D5): maczeta / kilof przy kamieniu, iskry 3D,
  pasek, „Reduce effects” — cięcie. Taśma klawiszy wg zakładki i stanu (L8).
  *Zrobione (1.7.781):* etykieta OSTRZE NN% nad prawą tarczą (czerwona kropka, gdy tępe); [E] na karcie OSTRZENIA zaczyna tryb pracy
  (`workshop_ui.gd` `work_mode`, kamera `GRIND_WORK` na tarczę, pasek faz „Szlifowanie → Wygładzanie”); `station_act` „grind|broń” —
  maczeta / kilof przy kamieniu z iskrami 3D (`_build_grind`, `_tick_grind`) widzi cała drużyna; „Reduce effects” — ostrze stoi, bez iskier.
  Dźwięk (1.7.782, odsłuch 2026-12-04 — sześć scen i sześć wersji Stable Audio, wybrana hybryda F): `grind_start` (rozruch silnika
  `GRIND_SPINUP` 0,9 s — ostrze już przy tarczy, iskry i ruch głowni dopiero po nim), pętla `grind_loop` (4 pociągnięcia w rytmie
  `GRIND_RATE`, silnik zwalnia pod naciskiem) i `grind_stop` (wybieg); gra je stan stanowiska w świecie, więc słyszy cała drużyna.
  Silnik i iskry z syntezy, styk z nagrania SoundBits „Grinding-Lathe” (`audio_licensed/`); bez nagrań — sama synteza.
- **L5 — testy i dokumenty.** `--workshoptest`: postać ukryta przy tokarce, tokarka w pasie, karta stałej szerokości, każda informacja raz
  (brak schematu jeden raz), zakładki tylko dla broni z czynnością, pręt w uchwycie i etykieta po zleceniu, szlifierka — ujęcie i ostrzenie;
  zrzuty `workbench_qa.gd --qa-mode=lathe` (tryb dodany przy tym planie); CHANGELOG, README / GDD, jeśli opisują tokarkę.
  *Zrobione (1.7.781):* `--workshoptest` sprawdza postać chowaną przy tokarce, pracowni, prasie i pirotechnice (`view3d.gd` `HIDE_ME_MODES`),
  tokarkę w wolnym pasie kadru, słupki „teraz → po” na karcie zlecenia, wałki dwóch zleceń i punkty etykiet, etykiety TOKARKA 2 / 2 i zleceń, etykietę ostrza,
  odczyt `grind|broń`, tryb pracy ostrzenia (pasek „sharpen”, kadr na tarczę, ostrze przy tarczy) i przerwanie; `workbench_qa.gd`
  `--qa-mode=lathe --qa-page=1 --qa-clean=…` — zrzut ostrzenia.

## 5. Poza zakresem

Ceny, czasy i reguły tokarki i szlifierki, drzewo badań w pracowni, nowe części, model tokarki i szlifierki.
