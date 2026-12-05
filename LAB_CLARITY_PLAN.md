# Pracownia — od frontu, karta jak tokarka, próbki i badane części w świecie z Meshy (pakiet ławy dla ST-05)

**Stan (2026-12-05):** plan zatwierdzony wg rekomendacji (§3, D1–D8 — wybory pogrubione). Podstawa: 1.7.784 (PR #937 — nowa szlifierka).
Przenosi na pracownię to, co dostały ława (`BENCH_WORLD_PLAN.md`, `BENCH_CLARITY_PLAN.md`, `SUPPLY_CLARITY_PLAN.md`), stół konserwacji
(`SERVICE_CLARITY_PLAN.md`) i tokarka (`LATHE_CLARITY_PLAN.md`): stanowisko od frontu w wolnym pasie, papierowa karta stałej szerokości
z boku, każda informacja raz, porównanie słupkami, etykiety i stan w świecie, postać poza kadrem. Do tego modele z Meshy: preparaty
w słojach (dziś znaczki rysowane w 2D) i części badane w pracowni, które nie mają modelu. Zmienia się **prezentacja** (`lab_bench.gd`
`shot`, `stations/lab_view.gd`, `station_lab_art.gd`, `workshop_ui.gd`, `station_state3d.gd`) i dochodzą modele (`art_src/world/meshy/`
→ `prep_items3d.py` → `art/items3d/`). `Scrap.request_research`, `research_cost`, `LAB_SLOTS`, próbki w banku, odbiór po udanej misji,
geody i rozstrzyganie przez serwer zostają.

## 1. Diagnoza (zrzut gracza 1.7.784: WRATH-4, Szybkoładowacz zbadany i zamontowany, 11 próbek, 276 złomu)

| # | Co | Problem | Gdzie |
|---|---|---|---|
| P1 | Kadr | Karta zajmuje ok. 65% ekranu; biurko pracowni ucięte przy lewej krawędzi, gablota z preparatami poza kadrem. Postać jest już ukryta (L1 tokarki), ale kamera stoi jak przed L1 | domyślne ujęcie `station.gd`, `workshop_ui.gd` |
| P2 | Inny język niż reszta warsztatu | Ciemny panel z kaflami 2×3 i miniaturami; ława, konserwacja i tokarka mają już papierową kartę z zakładkami broni | `lab_view.gd` `_build_lab_lathe`, kafle `workshop_ui.gd` |
| P3 | Kafle bez czynności | Pięć z sześciu kafli to KUP PRZY ŁAWIE albo PÓŹNIEJSZA STREFA — badać można tylko WRATH-4 | lista broni stanowiska |
| P4 | Powtórzenia | Liczba próbek trzy razy (droga „11 w słojach”, wiersz „PRÓBKI 11”, rejestr „W słojach 11”); stan części trzy razy („[zbadana]” w spisie, „Zamontowana w twojej broni.”, pasek „Zbadana · zamontuj przy ławie”); schemat trzy razy („Schemat: Skrócona rura — zanieś do tokarki”, „[schemat]”, PROJEKTY „Schematy na tokarkę: Skrócona rura”) | `_dress_lab_lathe`, `_fill_lab_board`, `_fill_lab_chain`, pasek akcji |
| P5 | Wiersz ławy pod nazwą | „Broń główna · ODBLOKOWANE 1 / 4 · ZAMONTOWANE 1 · ZABÓJSTWA 14 · WPRAWA I (116 / 200) · PRÓBKI 11 · AMUNICJA HE grenade” — prawie nic o pracowni, nazwa amunicji bez tłumaczenia | wspólna meta karty broni |
| P6 | Odczyt | Zielony wydruk z 18 wierszami (Obrażenia … Grzanie), ucięty u dołu i przewijany; pełna karta broni zamiast „co da ta część” | `ui._printout`, `_d_stats` |
| P7 | Droga z lukami | PRÓBKI ✓ BADANIE ✓ SCHEMAT TOKARKA ŁAWA ✓ — część zamontowana, a dwa kroki bez ptaszka | `_fill_lab_chain` |
| P8 | Próbki jako znaczki | Rejestr próbek to sześć słojów rysowanych w 2D z białymi znaczkami (zarodek, macka, narząd, oko); w świecie stoi sześć innych słojów z brył kodu (walec i kula) — dwa różne obrazy tych samych próbek i żaden nie wygląda na preparat | `LabArt.Jars`, `station_state3d.gd` `_jar` |
| P9 | Badana część bez obrazu | Część to wiersz tekstu; w świecie nic nie leży. 5 z 22 części pracowni nie ma modelu: `lr7_coil`, `hkm_mix`, `g4_heavy`, `g4_cluster`, `w1_over` | `art/char3d/gunpart_*` |
| P10 | Projekty | „1. wolne stanowisko / 2. wolne stanowisko” — dwie linie o pustym miejscu; stan badań (n / 2) widać tylko w karcie | `_fill_lab_board` |
| P11 | Taśma klawiszy | Stała „WASD wybór · 1 / 2 część · ENTER badaj · ESC” — także przy części już zbadanej | `lab_view.gd` `hint` |
| P12 | Akta | Nagłówek „ОБЪЕКТ 86 · ОТДЕЛ 3 · TECZKA WRATH-4” i linia z zaczernieniami zajmują dwa wiersze nad nazwą broni | `_dossier_head`, `LabArt.Redacted` |

## 2. Zasady

1. Karta odpowiada na trzy pytania: **co mogę zbadać**, **co da ta część**, **ile kosztuje (próbki i złom) i kiedy ją dostanę**.
2. Każda informacja pada raz; czynność, której nie da się wykonać, mówi dlaczego w wierszu części.
3. Stanowisko jest głównym obrazem: biurko z aparaturą od frontu, słoje i badana część na blacie, karta z boku jak na tokarce.
4. Stan pracowni widać w świecie, także u kolegów: słoje z preparatami (liczba próbek), część na tacy przy każdym zajętym stanowisku badań.
5. W świecie tylko 3D: preparaty i części jako modele, bez znaczków rysowanych w 2D.

## 3. Decyzje (zatwierdzone 2026-12-05 wg rekomendacji — pogrubione)

| # | Pytanie | Opcje | Decyzja |
|---|---|---|---|
| D1 | Karta | (a) **papierowa karta stałej szerokości z boku (skórka konserwacji i tokarki), zakładki broni, wiersz na część**; (b) kafle jak dziś | (a) |
| D2 | Bronie bez czynności | (a) **zakładki tylko dla kupionych broni specjalnych; reszta jedną linijką „+3 kup przy ławie · +2 w późniejszej strefie”**; (b) wszystkie zakładki, niedostępne przygaszone | (a) |
| D3 | Rejestr próbek | (a) **słoje tylko w świecie — liczba próbek raz w karcie (w koszcie i w nagłówku), etykieta „PRÓBKI 11” nad słojami**; (b) słoje w karcie i w świecie | (a) |
| D4 | Odczyt części | (a) **słupki „teraz → po” najwyżej trzy, jak ława i tokarka; pełne porównanie zostaje na ławie**; (b) wydruk jak dziś | (a) |
| D5 | Preparaty | (a) **6 modeli z Meshy (zarodek, macka, narząd, oko, pazur, wyrostek z korzeniem), rodzaj wg numeru słoja**; (b) rodzaj wg pochodzenia próbki — wymaga zapisu źródeł w `Scrap` (poza zakresem) | (a) |
| D6 | Badana część w świecie | (a) **model części na tacy pod lampą biurka, po jednym na zajęte stanowisko badań, z etykietą „część · po misji”; części z modelem broni z `gunpart_*`, brakujące 5 z Meshy**; (b) tylko pieczątka w karcie | (a) |
| D7 | Brakujące części | (a) **Meshy (obraz Flux → image-to-3D, jak szlifierka)**; (b) bryły z `gun_proc.py` (głowice i cewka są proste, ale wyglądają jak klocki) | (a) — zgodnie z prośbą z 2026-12-05 |
| D8 | Akta z zaczernieniami | (a) **jedna linijka pod nazwą broni (klimat zostaje)**; (b) usunąć | (a) |

## 4. Kroki

- **P1 — kadr i karta.** `lab_bench.gd` `shot`: od frontu na biurko (jak `LATHE_SHOT`; próbne `eye_z` ok. 2,3, biurko i słoje ok. 70%
  wolnego pasa, gablota na brzegu), lampa i ekspozycja jak tokarka (0,55 / 0,8), jeśli zrzut tego wymaga. Karta w skórce konserwacji
  (`service_view.gd` `_service_skin`) o szerokości `BENCH_CARD_W`, zakładki broni zamiast kafli (D1–D2). Pod nazwą broni jedna linijka akt
  (D8) i jedno zdanie odręczne (co teraz). Wiersz na część: gniazdo, nazwa, jeden stan — zbadana · montuj na ławie / schemat · zanieś do
  tokarki / w badaniu · po misji / zbadaj · N próbek · cena / zabraknie próbek (masz N). Droga PRÓBKI › BADANIE › SCHEMAT › TOKARKA › ŁAWA
  z ptaszkami bez luk (P7). Słupki „teraz → po” (D4, `bench_view.gd` `_lathe_bars`). Jeden przycisk z ceną albo z powodem; pieczątka
  ZBADANO. Bez wiersza ławy pod nazwą (P5), bez wydruku i bez tablicy PROJEKTY; geody — wiersz w karcie tylko, gdy są. Taśma klawiszy wg
  stanu (P11): [ENTER] tylko przy części, którą da się zbadać.
- **P2 — modele z Meshy.** Obraz koncepcyjny z Flux (ComfyUI lokalnie), potem image-to-3D (geometria 2K, tekstury 4K → 2K w grze), wyniki
  w `art_src/world/meshy/` z `.json` zadania, przygotowanie przez `prep_items3d.py` (`TRIPO_MODELS`: oś, szerokość, ściany; `ALBEDO_GAIN`
  przy przepaleniu pod lampą), import → `tools/tex_vram.py` → import.
  - **Preparaty (6):** zarodek, macka z przyssawkami, narząd z naczyniem, gałka oczna z nerwem, pazur z kawałkiem łapy, wyrostek z korzeniem
    (Żyła). Blada, ziemista skóra, bez płynu i szkła — słój i formalina zostają z kodu (przezroczystość). Wysokość 6–9 cm w słoju 12 cm.
  - **Części (5):** cewka LR-7 (`lr7_coil`), kanister mieszanki HKM-9 (`hkm_mix`), ciężka głowica i głowica kasetowa WRATH-4
    (`g4_heavy`, `g4_cluster`), moduł przeciążenia SPECTER-1 (`w1_over`). Tylko do pracowni — w broni ich nie widać (amunicja, wnętrze).
  - Koszt: 11 × 35 = 385 kredytów, z jedną poprawką na trzy modele ok. 490; saldo 564 (same stałe). Jeśli trzeba oszczędzać: najpierw
    preparaty (6 × 35 = 210), części po zatwierdzeniu P4.
- **P3 — słoje w świecie.** `station_state3d.gd` `_jar`: szkło i płyn jak dziś, w środku model preparatu (`lab_spec_*`) z lekkim kołysaniem;
  „słyszenie” pracy (D2a: preparaty zwracają się ku dźwiękowi) przenosi się z rysunku 2D na model; „Reduce effects” — bez ruchu. Etykieta
  `PRÓBKI n` nad słojami (`Widgets.world_label`, jak TOKARKA n / 2), przy więcej niż 6 próbkach „+n”. `LabArt.Jars` i rejestr próbek
  znikają z karty (D3).
- **P4 — badanie w świecie.** Taca pod lampą biurka (z kodu albo wycinek `lab_desk`), na niej model części z każdego wpisu
  `Scrap.research` (D6), etykiety „PRACOWNIA n / 2” i „część · po misji”, klik w etykietę wybiera broń i wiersz karty (jak
  `sync_lathe_labels`). Stan z replikowanego `Scrap.research` — u kolegów ten sam widok. Wybrana część na karcie (bez badania) leży
  przygaszona obok tacy, jak część na ławie.
- **P5 — testy i dokumenty.** `--workshoptest`: biurko w wolnym pasie, karta stałej szerokości, zakładki tylko dla broni z czynnością,
  liczba próbek, stan części i schemat raz, droga bez luk, słupki ≤ 3, [ENTER] tylko przy części do zbadania, słoje z modelem preparatu
  i etykieta próbek, część na tacy i etykieta po zleceniu badania. `test_proportions.gd`: preparat mieści się w słoju, części na tacy
  w naturalnej skali. Zrzuty `workbench_qa.gd --qa-mode=lab`. `tex_vram.py --check`. CHANGELOG, README / GDD, jeśli opisują pracownię.

## 5. Poza zakresem

Koszty i czasy badań, przepływ próbek (ok. 0,8 na misję), drzewo części, reguły geod, pochodzenie próbek (D5 b), model biurka i gabloty.
