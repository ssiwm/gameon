# Stół konserwacji — broń w kadrze i karta bez powtórzeń (pakiet ławy dla ST-02)

**Stan (2026-12-03):** plan zatwierdzony wg rekomendacji (§3, D1–D4 — wybory pogrubione). K1 wdrożone w 1.7.765 (żółta kartka znika już w K1 — nie mieści się obok formularza w stałej szerokości karty), K2 w 1.7.766, K3 w 1.7.767, K4 w 1.7.768, K5 w 1.7.769 — plan wdrożony. Podstawa: 1.7.764 (PR #912). Przenosi na stół
konserwacji to, co ława ARMS dostała w `BENCH_WORLD_PLAN.md` (broń w świecie, karta z boku), `BENCH_CLARITY_PLAN.md` (C1–C5: każda
informacja raz, porównanie „teraz / po”, klawisze wg kontekstu, znaczniki w świecie), 1.7.763 (stała szerokość karty) i 1.7.764 (bez
dymków). Zmienia się **tylko prezentacja** karty konserwacji (`service_view.gd`, `workshop_ui.gd`, `station_widgets.gd`) i ujęcie kamery:
`Profile.clean_time`, `clean_cap`, `condition`, `part_wear`, ceny `Scrap.SERVICE_COST`, progi `SERVICE_DUE` / `SERVICE_URGENT`,
rozstrzyganie wymiany przez serwer i tryb pracy czyszczenia (`SERVICE_WORK_PLAN.md` E1–E3) zostają.

Makieta (wycinek renderu ujęcia pracy stołu z 1.7.764 z naniesioną kartą i etykietami na broni; trzy stany karty) powstała w rozmowie
z 2026-12-03 i leży poza repo.

## 1. Diagnoza (zrzut 1.7.764: M-83 przy stanie 92%, nic do zrobienia; render QA: M-83 przy 35%)

| # | Co | Problem | Gdzie |
|---|---|---|---|
| K1 | Karta na ok. 63% szerokości ekranu | Broń na płótnie stoi przy krawędzi kadru albo pod kartą; na ławie broń w imadle jest głównym obrazem | `workshop_ui.gd` (karta poza `immersive`), `service_bench.gd` `shot` |
| K2 | Powtórzenia | „Nic do zrobienia” trzy razy (wpis odręczny, żółta kartka, wyłączony przycisk „Broń jest czysta”); stan cztery razy (zakładka, skala, wiersz „Stan”, „czyszczenie do 92%”); numer ewidencyjny dwa razy (tabliczka i nagłówek druku) | `_fill_service_panel`, `_refresh_service_todo`, `sync_tabs`, `_print_skin` |
| K3 | Meta pod nazwą broni | Wiersz z ławy (odblokowane, zamontowane, zabójstwa, wprawa, nabój) nic nie mówi o konserwacji | wspólna meta karty broni |
| K4 | Trzy skale `PaperGauge` | Czyszczenie pokazuje stan (wysoko = dobrze), lufa i sprężyny zużycie (wysoko = źle); skale bez liczb, a wiersze formularza pod nimi powtarzają te same wartości | `_fill_service_panel` |
| K5 | „LUFA 40 złomu” przy zużyciu 12% | Cena wygląda na ofertę, a wymiana działa od `SERVICE_DUE` (40%) — gracz dowiaduje się po przytrzymaniu ENTER („early”) | `_fill_service_panel`, `_on_service_result` |
| K6 | Opis i pasek klawiszy | Akapit opisu czynności; taśma zawsze „A D przyrząd · ENTER przytrzymaj: czyść / wymień”, także gdy nic nie da się zrobić | `_d_text`, `hint` |
| K7 | Szerokość karty | Zależy od treści (zakładki w `HFlowContainer`, broń biała z jednym paskiem, broń energetyczna bez lufy i sprężyn) | `workshop_ui.gd` `_card` |

## 2. Zasady

1. Karta odpowiada na trzy pytania: **co jest nie tak**, **co da czynność**, **ile kosztuje (czas / złom)**.
2. Każda informacja pada raz.
3. Paski zawsze „dłuższy = lepiej” — sprawność, nie zużycie; skutek w języku gry (zacięcia, rozrzut, limit czyszczenia).
4. Czynność, której nie da się wykonać, mówi dlaczego, zanim gracz ją spróbuje.

## 3. Decyzje (zatwierdzone 2026-12-03 wg rekomendacji — pogrubione)

| # | Pytanie | Opcje | Decyzja |
|---|---|---|---|
| D1 | Skale czy paski | (a) **paski sprawności „teraz → po”, dłuższy = lepiej**; (b) papierowe skale z dopisanymi liczbami | (a) — ten sam język co słupki ławy (C3) |
| D2 | Żółta kartka „do zrobienia” | (a) **usunąć — zakładki z czerwonym rogiem mówią, które bronie czekają**; (b) zostawić z listą pozostałych broni | (a) |
| D3 | Etykiety na broni w świecie | (a) **tak — CZYSZCZENIE / LUFA / SPRĘŻYNY jak etykiety gniazd ławy**; (b) nie | (a) |
| D4 | Kamera przy otwartej karcie | (a) **bliżej, 3/4 na płótno, kadr wg długości broni (broń ok. 60% kadru)**; (b) jak dziś | (a) — tryb pracy czyszczenia bez zmian |

## 4. Etapy (jeden PR na etap, w tej kolejności)

### K1 — broń w kadrze, karta z boku o stałej szerokości

- Stół konserwacji jak ława: karta z prawej, szerokość `BENCH_CARD_W` (ta sama skala co karta ARMS), stała dla każdej broni (także białej
  i energetycznej); zakładki broni w jednym rzędzie bez zawijania (same nazwy, K2).
- Wdrożone (1.7.765): `service_bench.gd` `card_shot` / `focus_frame` / `focus_target`, `workshop_ui.gd` (`side`, taśma 460 px),
  `view3d.gd` (lokalny gracz ukryty w ujęciu konserwacji). Żółta kartka (D2) znika już tu: obok formularza w 570 px się nie mieści.
- `service_bench.gd`: ujęcie karty (`shot` poza trybem pracy) 3/4 na płótno z kadrem wg długości broni (`StationShot.frame` jak `fit`
  ławy), pas pod kartę; tryb pracy (`shot.work`, pasek faz) bez zmian. Lokalny gracz nie zasłania płótna (jak przy ławie).
- „Reduce effects”: cięcie do ujęcia bez najazdu (jak R1).

**Testy:** `--workshoptest`: szerokość karty konserwacji ta sama dla wszystkich broni z listy po angielsku i po polsku i ≤ `BENCH_CARD_W`;
broń na płótnie w kadrze, nie pod kartą (rzut obrysu broni kamerą świata). `test_hub_camera.gd`: ujęcie karty mieści płótno przy 16:9,
21:9, 16:10. Zrzuty: `workbench_qa.gd --qa-mode=service` dla M-83, SPREAD-12, P-83 i maczety.

### K2 — każda informacja raz

- Bez wiersza meta z ławy (odblokowane, zamontowane, zabójstwa, wprawa, nabój).
- Nagłówek druku bez numeru ewidencyjnego (jest na tabliczce stanowiska).
- Stan broni raz: w wierszu nazwy („Stan 35%”, czerwonym poniżej `JAM_FROM`); zakładki bez procentów — czerwony róg przy pilnej.
- Żółta kartka „do zrobienia” znika (D2) — zrobione w K1.
- Gdy nic do zrobienia: tylko pieczątka „SPRAWNA”; bez wpisu „Sprawna — nic do zrobienia” i bez przycisku (miejsce zostaje, żeby karta
  nie skakała). Zalecenie odręczne zostaje tylko wtedy, gdy jest co robić (jedna linia czerwonym ołówkiem).
- Wdrożone (1.7.766): `service_view.gd` `_name_row` (nazwa + „Stan” z przekreślonym starym wpisem), `present` (stała pieczątka w linii
  zalecenia — linia ma wysokość pieczątki, więc karta tej samej wysokości; przycisk `modulate.a = 0` jak C2 ławy), `Stamp.held`.

**Testy:** `--workshoptest`: brak mety ławy, numer tylko na tabliczce, zakładki bez „%”, brak kartki, przy broni czystej pieczątka bez
przycisku i bez wpisu, wysokość karty ta sama przy broni czystej i brudnej.

### K3 — trzy wiersze „teraz → po” zamiast skal i formularza

- Wiersze CZYSZCZENIE / LUFA / SPRĘŻYNY (`Widgets.CompareRow` albo nowy `JobRow` w `station_widgets.gd`): pasek sprawności (stan;
  100 − zużycie lufy; 100 − zużycie sprężyn), wypełnienie „teraz”, kreskowanie „po czynności”, czerwony zakres (zacięcia poniżej
  `JAM_FROM`; część od `SERVICE_URGENT`), kreska progu wymiany (`100 − SERVICE_DUE`) i limitu sprężyn na czyszczeniu.
- Pod paskiem skutek (zacięcia „1 na N strzałów → brak”, „rozrzut +N%”, „czyszczenie do N%”) i czynność: „11 s · bez złomu”, „20 złomu”
  albo — przed progiem — „wymiana poniżej 60%” wyszarzone (K5: bez prób, które serwer odrzuci jako „early”).
- Wybrany wiersz w ramce (A / D albo klik); kursor startuje na wierszu zalecenia (`_service_advice` `id`).
- Opis czynności: jedno zdanie (np. „Bez złomu, tylko czas. Każdy strzał brudzi broń — gorąca i z tłumikiem szybciej.”).
- Przycisk z czasem albo ceną („Przytrzymaj ENTER — wyczyść · 11 s”); przy braku złomu pasek „Złom 12 / 20 — brakuje 8” jak na ławie
  (`bench_view.gd` `_scrap_progress` — wspólna funkcja).
- Broń biała: jeden wiersz OSTRZE („62% → 100%”, czas ostrzenia), ta sama szerokość karty.
- Po czyszczeniu: przekreślony stary stan obok nowego zostaje (E2), pieczątka „SPRAWNA” jak dziś.
- Wdrożone (1.7.767): `station_widgets.gd` `JobRow` / `HealthBar` (zastępują `PaperGauge` / `PaperDial`), `service_view.gd`
  `_fill_service_panel` / `_job`, `present` (bez przycisku przy czynności, której nie ma po co robić; pasek złomu), `ui._jobs`. Skutek
  czyszczenia broni eksperymentalnej to awarie (`fault`, ta sama krzywa co zacięcia). Wiersze trzymają wysokość linii ze strzałką „→”
  (krój odręczny jej nie ma), więc karta nie skacze między „35% → 100%” a „100%”.

**Testy:** `--workshoptest`: trzy wiersze dla broni palnej, jeden dla białej, bez `PaperGauge` w konserwacji; wartości „teraz / po” zgodne
z `Profile` (stan → `clean_cap`, sprężyny → 100%); wymiana przed `SERVICE_DUE` wyszarzona z progiem; brak złomu → pasek z brakującą
kwotą; czas i wynik czyszczenia jak dziś; tryb pracy rusza z przycisku i z wiersza.

### K4 — klawisze wg kontekstu

- Taśma: „W S broń” zawsze; „A D czynność” tylko przy więcej niż jednej czynności możliwej do wyboru; „ENTER przytrzymaj: wyczyść /
  wymień / naostrz” tylko gdy wybrana czynność jest wykonalna (nazwa czynności zamiast „czyść / wymień”); „ESC zamknij”.

- Wdrożone (1.7.768): `service_view.gd` `hint` / `_doable` / `_accept_verb`; wymiana działa na naciśnięcie, więc „ENTER wymień lufę”
  (bez „przytrzymaj”), czyszczenie — „ENTER przytrzymaj: wyczyść”. Brak złomu też zdejmuje ENTER. `workshop_ui.gd` `_refresh` odświeża
  taśmę konserwacji razem z kartą (jak C4 ławy).

**Testy:** `--workshoptest`: taśma przy broni czystej bez ENTER i A / D, przy brudnej z „wyczyść”, przy wymianie przed progiem bez ENTER.

### K5 — etykiety na broni w świecie

- Etykiety CZYSZCZENIE (zamek / komora), LUFA (wylot), SPRĘŻYNY (komora zamkowa) nad bronią na płótnie, w tym samym stylu i z tym
  samym rzutem co etykiety gniazd ławy (`gunsmith_panel.gd` `_present_slots`, `StationShot.project`); wartość sprawności przy nazwie,
  czerwona kropka przy pilnej, wybrana czynność świeci, klik wybiera wiersz. Punkty zaczepienia z modelu broni (te same znaczniki co
  części czyszczenia w `clean_job.gd` / obrysy z `station_state3d.gd`).
- Ukryte w trybie pracy i przy „Reduce effects” bez zmian (etykiety statyczne zostają).

- Wdrożone (1.7.769): `service_view.gd` `build_labels` / `sync_labels` / `anchor` / `_model_points`, `gun_stage.gd` `model_bounds_of`.
  Punkty z modelu broni z montażem gracza (budowany raz na montaż, ułożony jak w `clean_table.gd`): CZYSZCZENIE — zamek (`bolt` / `action` /
  `pump`), LUFA — przód z lufą (`barrel` / `front`), SPRĘŻYNY — korpus; bez podzespołu — punkt na długości broni na wysokości bryły, która
  tam jest (pistolet: lufa w zamku ślizgowym). Broń bez modelu (biała) — obrys `stable_bounds`. Zrzut HKM-9 zamiast „ze sprężynami do
  wymiany”: HKM-9 jest bronią energetyczną (samo czyszczenie) — sprężyny pokazuje M-83 i P-83.

**Testy:** `--workshoptest`: trzy etykiety dla broni palnej (jedna dla białej, bez lufy i sprężyn dla energetycznej), w kadrze i poza
kartą, wybór wiersza podświetla etykietę, klik w etykietę zmienia wiersz, w trybie pracy niewidoczne. Zrzuty: M-83 przy 35% i HKM-9
ze sprężynami do wymiany.
