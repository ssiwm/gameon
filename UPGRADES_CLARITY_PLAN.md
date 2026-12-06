# Ulepszenia broni — jedna ścieżka, jedna mapa, jeden cel

**Stan:** propozycja 2026-12-06, czeka na decyzje (D1–D10). Prośba: „system upgradu broni jest nieprzejrzysty, zbyt mało czytelny,
przeanalizuj jak to wygląda w innych popularnych grach, zaplanuj i zaproponuj modyfikacje mające na celu usprawnić i rozjaśnić graczom
ten system… przygotuj plan + wizualizację”. Podstawa: main 1.7.791 (PR #947).
Wizualizacja (obecna droga części, porównanie z grami, klikalna makieta teczki ROZWÓJ, karta ławy, cel i raport, decyzje, etapy):
https://claude.ai/artifact/WxNpq5C5An7gDV711TzjpR

Kontynuuje `GUNSMITH_PLAN.md` (części, gniazda, znajdźki), `WORKSHOP_PLAN.md` (stanowiska), `BENCH_CLARITY_PLAN.md` (C1–C5: słowo roli,
paski „teraz / po zamianie”, swobodna zamiana posiadanych części), `LAB_CLARITY_PLAN.md` i `LATHE_CLARITY_PLAN.md` (pasek etapów
PRÓBKI › BADANIE › SCHEMAT › TOKARKA › ŁAWA) oraz analizę ulepszeń z 2026-11-01 (#551–#555). Tamte plany poprawiły **pojedyncze karty**;
ten dotyczy **systemu jako całości**: jak gracz ma zrozumieć, co może ulepszyć, skąd to wziąć i ile go to kosztuje.

## 1. Jak to dziś działa (z punktu widzenia gracza)

| Co | Gdzie | Waluta | Czas | Kod |
|---|---|---|---|---|
| Części broni podstawowych (M-83, P-64/P-83, SPREAD-12, PELLET-8, maczeta, kilof — 29 części) | ława | złom | od razu | `gunsmith_panel.gd`, `stations/bench_view.gd`, `parts.gd` |
| Części broni specjalnych (LR-7, HKM-9, WRATH-4, SPECTER-1, FALCON-6, SINEW-6 — 22 części) | pracownia → tokarka → ława | próbki + ½ ceny, potem ¼ ceny | 2 udane misje | `scrap.gd` (`research_cost`, `machine_price`, `LAB_SLOTS`, `LATHE_SLOTS`), `stations/lab_view.gd` |
| Znajdźki części (skrytka 35%, elita 30%) | misja | — | po ekstrakcji; część specjalna = schemat na tokarkę | `Scrap.pick_find`, `find_part`, `bank_loot` |
| Geody z żył | misja → pracownia | — | otwarcie w kryjówce: próbki / złom / losowa część | `Scrap.GEODE_ODDS` |
| Odblokowanie broni | ława (150–400 złomu), nagroda za bossa, „późniejsza strefa” | złom | od razu | `Scrap.PRICES`, `REWARDS`, `LATER` |
| Próba części | szafa strzelnicy | — | — | `range3d/range_locker.gd` |
| Zestawy, wprawa, stan, nacięcia | karta ławy (nagłówek) | — | — | `Profile.presets`, `mastery`, `cond` |

Kto co ma: części odblokowuje **drużyna** (`Scrap.parts`), montuje **każdy gracz u siebie** (`Profile.fits`). Każda część ma minus
(`Parts.validate`, `dominated_by`) — to wymiana, nie „+1 do wszystkiego”.

## 2. Diagnoza

Dane z dziennika (analiza 2026-11-01, 92 udane misje): M-83 = 75% zabójstw, LR-7/P-64/PELLET-8/HKM-9 ≈ 0; postać z bankiem 1226 złomu
kupiła ok. 8 z 20 dostępnych części i miała 13 nieużytych próbek; badanie w pracowni zlecone w całym dzienniku 2 razy. Zrzuty 1.7.791
(ława M-83, pracownia LR-7, tokarka LR-7) w wizualizacji.

| # | Problem | Skutek dla gracza | Gdzie |
|---|---|---|---|
| U1 | **Dwie różne drogi bez wspólnego obrazu.** Część M-83 kupuje się jednym klawiszem; część LR-7 wymaga pracowni, misji, tokarki, misji i ławy. Pasek etapów widać tylko w pracowni i na tokarce, ława pisze „pracownia” / „schemat” / „na tokarce” bez wyjaśnienia | Gracz nie wie, że broń specjalna w ogóle ma części ani dlaczego nie da się ich kupić | `bench_view.gd` 578–585, 809–847 |
| U2 | **Brak mapy całości.** Nigdzie nie widać wszystkich broni z ich częściami i stanem; kafel gniazda mówi tylko „1/3”, „nowe” | Nie da się zaplanować („co jeszcze jest do zdobycia?”), postęp jest niewidoczny | `bench_view.gd` (kafle gniazd) |
| U3 | **Trzy waluty + czas, koszt w kawałkach.** „2 próbki · 135 złomu” w pracowni, potem „65 złomu · gotowa po misji” na tokarce; łącznego kosztu (próbki + ¾ ceny + 2 misje) nikt nie podaje | Część specjalna wygląda na tańszą, niż jest, a potem „znowu trzeba płacić” | `research_cost`, `machine_price`, `_lathe_cost_tag` (1195–1206) |
| U4 | **Każde stanowisko mówi innym językiem.** „zbadana · zamontuj na ławie”, „schemat ✓ · 65 złomu”, „brak schematu · pracownia, 1 próbka”, „Found · schematic after extraction”, „odblokowano”, „na broni” — ten sam stan części ma kilka nazw | Trzeba nauczyć się słownika każdego mebla | `bench_view.gd`, `lab_view.gd`, `_found_rpc`, `_banked_rpc` |
| U5 | **Brak celu.** Gracz nie może wskazać części, na którą zbiera; misja, raport i kryjówka nie mówią „brakuje ci 1 próbki do Soczewki” | Próbki i złom leżą (13 próbek), bo nie ma powodu ich wydać | — |
| U6 | **Losowość bez kierunku.** Znajdźka i geoda dają losową brakującą część dowolnej odblokowanej broni | Nagroda często trafia w broń, której gracz nie używa | `Scrap.pick_find`, `GEODE_ODDS` |
| U7 | **Karta ławy przeładowana.** W nagłówku: stan, zabójstwa z nacięciami, wprawa z kropkami, 4 kafle gniazd, „Zestawy”, „Oględziny”, „Wszystkie parametry · V”, „Zapisz obecny zestaw” — części to jedna z kilku rzeczy | Wzrok nie trafia w „co mogę zmienić” | `bench_view.gd`, `gunsmith_panel.gd` |
| U8 | **Drużyna vs ja.** „Odblokowano” = drużyna ma, „na broni” = ja mam zamontowane; znaleziona część czeka do ekstrakcji, a wipe ją zabiera | Gracz w co-op nie wie, czy część jest „jego” | `_banked_rpc`, kafle |
| U9 | **Słowa.** Gniazdo „Zasilanie” (magazynek M-83, ogniwo LR-7), „Wylot”, „Mechanizm”; „pracownia” vs „lab” w podpisach | Nazwa gniazda nie mówi, co się zmieni | `Parts.SLOT_ORDER`, `ui.csv` |
| U10 | **Wyniki po misji milczą o warsztacie.** Raport pokazuje znalezione części i próbki, ale nie „badanie skończone — schemat czeka na tokarce” ani postępu celu; o gotowych zleceniach mówi tylko toast w kryjówce | Gotowe rzeczy czekają niezauważone | `result_screen.gd` 810–821, `_queue_summary` |

## 3. Jak to robią inne gry (lekcje)

| Gra | Jak działa | Lekcja dla nas |
|---|---|---|
| **Deep Rock Galactic** | Drzewko modów: każdy poziom to wybór 1 z 2–3 modów, kupujesz raz, zmieniasz za darmo. Overclocki to osobna, wyraźnie nazwana warstwa końcowa (zwykle z wymianą: „clean / balanced / unstable”), rdzenie z Deep Dive'ów i promocji, wytwarzane w Kuźni za kredyty i minerały. Overclock wymaga wykupienia modu na każdym poziomie | Rzędy wyborów per gniazdo czytają się od razu; **nazwana klasa wymiany** (mała / duża) mówi, ile tracisz; warstwa „specjalna” jest osobno opisana, a nie wymieszana |
| **Resident Evil 4 (remake)** | Kupiec: kilka statystyk z poziomami 1–5, a na końcu widoczne od początku „ulepszenie wyłączne” (np. ×2 magazynek) | **Cel widoczny od pierwszej wizyty** i pasek postępu na broń — gracz wie, po co zbiera |
| **Call of Duty (Gunsmith)** | Poziom broni odblokowuje kolejne dodatki; przy każdym zielone plusy / czerwone minusy; krytyka: za dużo dodatków z ciężkimi minusami bez równoważnej korzyści | „Następne odblokowanie” zawsze widoczne; **mało części o wyraźnych rolach** zamiast wielu podobnych |
| **Helldivers 2** | Dodatki odblokowuje doświadczenie z bronią, potem kupuje się je za Requisition; postęp per broń | Dwa jasno nazwane kroki („odblokuj” i „kup”), a nie pięć |
| **Hunt: Showdown (1.96)** | Przebudowa: usunięto blokady broni za ranga Bloodline, warianty za XP broni, **ten sam koszt każdego odblokowania w rodzinie** | Uproszczenie kosztów i kroków było odebrane jako poprawa czytelności |
| **Monster Hunter World** | Drzewo ulepszeń z węzłami jasnymi (stać cię) i szarymi (brak materiałów); **lista życzeń** śledzi materiały i powiadamia, gdy możesz wytworzyć | **Mapa z kolorem dostępności + cel z licznikiem materiałów** |
| **Escape from Tarkov** | Modowanie uchodzi za najtrudniejszą rzecz dla nowych; łatą były **presety** (gotowe zestawy), a ukryte informacje (moduły widoczne dopiero po obejrzeniu) dokładały pracy | Gotowe **zalecane zestawy** jednym klawiszem; nie chować informacji |
| **Warhammer 40K: Darktide** | Rzemiosło losowe z blokadami („cegłowanie” broni) mocno krytykowane; Fatshark zapowiedział odejście od losowości i powtarzalnych czynności | Losowość tylko jako premia, nigdy jako jedyna droga; **deterministyczna ścieżka** do każdej części |

Wspólny wzór: (1) **jedna mapa** wszystkiego, co można zdobyć, z kolorem „stać cię / brakuje / zablokowane”; (2) **jeden cel**, który gra
śledzi poza menu; (3) **mało kroków o stałych nazwach**; (4) **łączny koszt** widoczny przed decyzją; (5) losowość tylko przyspiesza.

## 4. Zasady

1. **Jeden stan części, jedno zdanie, wszędzie to samo.** Każda część ma dokładnie jeden z etapów: `ZABLOKOWANA` (broń niedostępna) →
   `DO KUPIENIA` / `DO ZBADANIA` → `W BADANIU` → `NA TOKARCE` → `GOTOWA` (drużyna ma) → `ZAMONTOWANA` (u mnie). Do tego `ZNALEZIONA`
   (czeka do ekstrakcji). Ten sam napis, kolor i ikona na ławie, w pracowni, na tokarce, w szafie strzelnicy, w raporcie i w kodeksie.
2. **Następny krok zawsze ma miejsce i cenę.** „Kup · ława · 160 złomu”, „Zbadaj · pracownia · 2 próbki · łącznie 200 złomu · 2 misje”.
3. **Łączny koszt przed decyzją.** Część specjalna pokazuje sumę (próbki + złom + misje), nie raty.
4. **Mapa przed szczegółem.** Najpierw widać wszystkie bronie i części (teczka rozwoju), potem kartę jednej części.
5. **Gracz wybiera cel, gra go śledzi.** Odprawa, raport i kryjówka mówią, ile brakuje.
6. **Wymiana zostaje.** Nie robimy „+10% do wszystkiego”; każda część nadal ma minus. Poprawiamy czytelność, nie balans (poza D3, D5).
7. **Prezentacja na istniejących kartach i widżetach** (`workshop_ui.gd`, `station_widgets.gd`, `armory_view.gd`), bez nowego stylu.

## 5. Propozycje

### P1. Teczka rozwoju — mapa wszystkich części (U1, U2, U8)

Nowa zakładka **ROZWÓJ** na karcie ławy (obok BROŃ / ZAOPATRZENIE), dostępna też [TAB] z pracowni i tokarki oraz z kodeksu. Siatka:
wiersz = broń (z miniaturą i licznikiem „3 / 7”), kolumny = gniazda (`SLOT_ORDER` broni), w komórce węzły części z kolorem etapu:

- zielony wypełniony — zamontowana u mnie; zielony obrys — drużyna ma (zamontuj za darmo);
- bursztyn — stać cię teraz (kup / zbadaj); szary obrys z ceną — brakuje złomu lub próbek;
- niebieski z zegarem — w badaniu / na tokarce („po misji”); złota gwiazdka — znaleziona, czeka do ekstrakcji;
- kłódka — broń zablokowana („warsztat · 250”, „po Pijawce”, „strefa 2”).

Wybór węzła pokazuje z boku kartę części (słowo roli, paski z C1, następny krok z miejscem i łącznym kosztem) i akcje:
„[Enter] Kup” / „[Enter] Zbadaj w pracowni” (przenosi do pracowni z zaznaczoną częścią), „[C] Ustaw jako cel”, „[R] Wypróbuj na
strzelnicy” (podpowiedź). U góry podsumowanie: „Części: 14 / 51 · do kupienia teraz: 3 · w toku: 2 · cel: Soczewka skupiająca”.

### P2. Jeden słownik stanów i łączny koszt (U3, U4, U9)

`scripts/upgrades.gd` (statyczny): `Upgrades.state(id, peer_id) -> Dictionary` = `{stage, station, scrap_total, samples, missions,
next_text, color, icon}`; wszystkie stanowiska i raport biorą tekst stąd (zamiast ad hoc w `bench_view.gd` 578–585, 809–847, 1195–1206,
`lab_view.gd`, `_found_rpc`, `_banked_rpc`). Część specjalna pokazuje łączny koszt: „2 próbki · 200 złomu · gotowa po 2 misjach”.
Nazwy gniazd zależne od broni (D8): M-83 „Magazynek”, LR-7 „Ogniwo”; „Wylot” → „Nasada lufy” zostaje do decyzji.

### P3. Zlecenie łączone w pracowni (U1, U3)

W pracowni „Zleć wykonanie” płaci od razu całość (próbki + ½ + ¼ ceny) i zakłada dwa etapy: badanie (po misji) → toczenie (po kolejnej
misji, tokarka bierze schemat sama, gdy ma wolne miejsce). Tokarka zostaje jako miejsce w świecie, gdzie widać pracę (obrabiany detal,
karta zlecenia), ale nie wymaga wizyty ani drugiej płatności. Znaleziony schemat (znajdźka, geoda) też trafia na tokarkę sam, gdy
gracz zatwierdzi koszt toczenia raz — w karcie tokarki albo w teczce. Wariant (b) w D3: jeden etap, część po jednej misji.

### P4. Cel (lista życzeń) (U5, U6, U10)

Gracz oznacza jedną część jako **CEL** (`Profile.target`, per postać; w co-op każdy swój). Cel widać:

- w kryjówce: znacznik nad stanowiskiem, które go posuwa („ŁAWA · możesz kupić cel”), i wiersz na tablicy zadań (`_queue_summary`);
- na odprawie misji: „Cel: Soczewka skupiająca — brakuje 1 próbki (elita, boss, cel poboczny)”;
- w raporcie po misji: pasek celu przed i po („próbki 1 → 2 / 2 · złom 135 / 200”) i pieczątka „CEL W ZASIĘGU”;
- znajdźki i geody (D5): połowa losowań części idzie w brakujące części broni z celu (deterministyczna ścieżka nadal jest zakupem).

### P5. Raport po misji: sekcja WARSZTAT (U10)

W raporcie (`result_screen.gd`) obok łupu: „Badanie skończone: Soczewka skupiająca → toczenie na tokarce”, „Gotowa: Tłumik PBS-1 —
zamontuj na ławie”, „Znaleziona: Bęben RPK → odblokowana dla drużyny”, postęp celu. Każdy wiersz z ikoną etapu z P2 i stanowiskiem.

### P6. Karta ławy: części na pierwszym planie (U7)

Nagłówek tylko: nazwa, słowo roli zamontowanego zestawu, przyciski ZESTAWY. Zabójstwa, nacięcia, wprawa i stan → zakładka KARTA
(oględziny). Cztery kafle „1/3” → wiersze gniazd jak w DRG: gniazdo, a obok węzły opcji (Fabryczny · A · B) w kolorach etapu z P1;
wybór węzła = dzisiejsza lista „ZAMÓWIENIE CZĘŚCI” z paskami. **Zalecane zestawy** (D6): 2 nazwane zestawy na broń z istniejących słów
roli („CICHY”: PBS-1 + …, „SZTURM”: bęben + …) z łączną ceną brakujących części i jednym klawiszem „zamontuj, co mam / ustaw resztę
jako cel”.

### P7. Pierwsza wizyta i kodeks (U1)

Jednorazowa karta „Jak ulepszać broń” przy pierwszym otwarciu ławy z częścią specjalną albo pierwszą próbką: schemat dwóch dróg
(KUP na ławie · ZBADAJ w pracowni → tokarka sama → ława) i słownik etapów; ten sam schemat jako rozdział kodeksu.

## 6. Decyzje (rekomendacje pogrubione)

| # | Temat | Opcje | Rekomendacja |
|---|---|---|---|
| D1 | Mapa części | (a) **zakładka ROZWÓJ na karcie ławy + [TAB] z pracowni i tokarki + kodeks**; (b) tablica 3D w kryjówce; (c) tylko kodeks | (a) — tablica 3D może dojść później jako dekoracja tego samego stanu |
| D2 | Stany części | (a) **jeden moduł `upgrades.gd` ze stanem, tekstem, kolorem i łącznym kosztem dla wszystkich stanowisk i raportu**; (b) poprawić teksty w każdym widoku osobno | (a) — inaczej słownik znowu się rozjedzie |
| D3 | Droga części specjalnej | (a) **zlecenie łączone: płacisz raz w pracowni, tokarka bierze schemat sama, gotowa po 2 misjach**; (b) jeden etap: część po 1 misji, tokarka tylko dla znalezionych schematów i szlifierki; (c) bez zmian, tylko lepsze napisy | (a) — znika druga wizyta i druga płatność, tempo bez zmian |
| D4 | Cel | (a) **jeden cel na postać: odprawa, raport, znacznik w kryjówce**; (b) lista kilku życzeń; (c) bez celu | (a) — jeden cel jest czytelny; lista po playteście |
| D5 | Losowe części | (a) **50% losowań znajdźki / geody z broni celu (gdy ma brakujące części)**; (b) bez zmian | (a) — losowość wspiera wybór gracza zamiast go rozmywać |
| D6 | Zalecane zestawy | (a) **2 nazwane zestawy na broń (z słów roli) z ceną brakujących części**; (b) tylko zestawy gracza (jak dziś) | (a) — wzór presetów Tarkova dla tych, którzy nie chcą czytać pasków |
| D7 | Karta ławy | (a) **wiersze gniazd z węzłami opcji; zabójstwa, wprawa, stan → zakładka KARTA**; (b) zostawić nagłówek, dodać tylko kolory etapów | (a) |
| D8 | Nazwy gniazd | (a) **nazwa gniazda per broń (Magazynek / Ogniwo / Taśma …) przy wspólnym kluczu `feed`**; (b) bez zmian | (a) |
| D9 | Raport po misji | (a) **sekcja WARSZTAT z zakończonymi zleceniami, odblokowaniami i postępem celu**; (b) tylko toasty w kryjówce | (a) |
| D10 | Pierwsza wizyta | (a) **jednorazowa karta „Jak ulepszać broń” + rozdział kodeksu**; (b) tylko kodeks | (a) |

## 7. Etapy

| Etap | Zakres | Pliki | Test |
|---|---|---|---|
| E0 | `upgrades.gd`: `state`, `total_cost`, `next_text`, etapy i kolory; testy wszystkich 51 części (każda ma etap i tekst, suma kosztów = badanie + toczenie) | `scripts/upgrades.gd`, `workshop_test.gd` | `--workshoptest` |
| E1 | Teczka ROZWÓJ (P1): siatka broni × gniazda, karta części z boku, akcje; [TAB] z pracowni / tokarki; zrzut `--shotws --shotwstab=dev` | `stations/bench_view.gd` (zakładka), nowy `stations/dev_board.gd`, `ui.csv` | `--workshoptest`, zrzuty 4K |
| E2 | Jeden słownik na stanowiskach (P2): ława, pracownia, tokarka, szafa strzelnicy, toasty biorą tekst z `Upgrades`; nazwy gniazd per broń | `bench_view.gd`, `lab_view.gd`, `scrap.gd` (`_found_rpc`, `_banked_rpc`), `range_locker.gd`, `parts.gd` | `--workshoptest`, `--rangetest` |
| E3 | Zlecenie łączone (P3, D3): `Scrap.order_chain(id)`, przejście badanie → tokarka w `bank_loot`, zwrot przy wipe jak dziś; zapis zgodny wstecz | `scrap.gd`, `lab_view.gd`, `bench_view.gd` (tokarka) | `--workshoptest`, test sieci (klient zleca) |
| E4 | Cel (P4, D4, D5): `Profile.target`, znacznik w kryjówce, odprawa, `pick_find` z wagą celu | `profile.gd`, `scrap.gd`, `mission.gd` / `hud.gd` (odprawa), `view3d.gd` (znacznik nad stanowiskiem) | `--workshoptest`, `--funtest` |
| E5 | Raport WARSZTAT (P5, D9) | `result_screen.gd` | `--resulttest` |
| E6 | Karta ławy (P6, D6, D7): wiersze gniazd z węzłami, zakładka KARTA, zalecane zestawy w `parts.gd` (`BUILDS`) | `bench_view.gd`, `gunsmith_panel.gd`, `parts.gd` | `--workshoptest`, `--weapontest` (zestawy z istniejących części) |
| E7 | Pierwsza wizyta + kodeks (P7, D10), dokumentacja: `GUNSMITH_PLAN.md`, `WORKSHOP_PLAN.md`, `GDD.md` §ulepszenia, `prototype/README.md` | `codex.gd`, `codex_page.gd`, docs | `--uifittest` (PL mieści się) |

Każdy etap to osobny PR z podbiciem wersji i wierszem CHANGELOG; E0–E2 dają największy zysk czytelności bez zmiany balansu
i mogą wejść przed playtestem; E3–E5 zmieniają tempo i nagrody — warto je sprawdzić na ludziach.

## 8. Jak sprawdzimy, że jest lepiej (dziennik sesji)

- odsetek dostępnych części kupionych / zbadanych na postać (dziś ok. 8 / 20), czas do pierwszej części specjalnej;
- liczba zleceń w pracowni na 10 misji (dziś 2 w całym dzienniku), niewydane próbki w banku;
- udział zabójstw broni innych niż M-83 (dziś 25%);
- czas na karcie ławy do pierwszej akcji (`note_station_end`, `first_act`) i liczba wejść do teczki ROZWÓJ.

## 9. Poza zakresem

Nowe części i balans liczb części (poza D3/D5), ceny broni, próbki z każdej misji (osobna decyzja z `gameon-lab-review`), prasa
i pirotechnika (amunicja), konserwacja, wygląd 3D stanowisk.
