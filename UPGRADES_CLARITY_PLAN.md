# Ulepszenia broni — jedna ścieżka, jedna mapa, jeden cel

**Stan:** przyjęty 2026-12-06 zgodnie z rekomendacjami (D1–D11 opcja (a)); wdrażany etapami E0–E7 (osobne PR-y). Prośba: „system upgradu broni jest nieprzejrzysty, zbyt
mało czytelny, przeanalizuj jak to wygląda w innych popularnych grach, zaplanuj i zaproponuj modyfikacje mające na celu usprawnić
i rozjaśnić graczom ten system… przygotuj plan + wizualizację”, potem „dopracuj ten plan i wizualizację”. Podstawa: main 1.7.791 (PR #947).
Wizualizacja (droga części, dane z dziennika, makieta teczki ROZWÓJ na tle kryjówki z symulacją misji, karta ławy z prawdziwymi
liczbami, cel i raport, lekcje z gier, decyzje, etapy): https://claude.ai/artifact/WxNpq5C5An7gDV711TzjpR

Kontynuuje `GUNSMITH_PLAN.md` (części, gniazda, znajdźki), `WORKSHOP_PLAN.md` (stanowiska), `BENCH_CLARITY_PLAN.md` (C1–C5: słowo roli,
paski „teraz / po zamianie”, swobodna zamiana posiadanych części, karta bez przewijania), `LAB_CLARITY_PLAN.md` i `LATHE_CLARITY_PLAN.md`
(pasek etapów PRÓBKI › BADANIE › SCHEMAT › TOKARKA › ŁAWA) oraz analizę ulepszeń z 2026-11-01 (#551–#555). Tamte plany poprawiły
**pojedyncze karty**; ten dotyczy **systemu jako całości**: jak gracz ma zrozumieć, co może ulepszyć, skąd to wziąć i ile go to kosztuje.

## 1. Jak to dziś działa (z punktu widzenia gracza)

| Co | Gdzie | Waluta | Czas | Kod |
|---|---|---|---|---|
| Części broni podstawowych (M-83, P-83, SPREAD-12, PELLET-8, maczeta, kilof — 29 części) | ława | złom | od razu | `gunsmith_panel.gd`, `stations/bench_view.gd`, `parts.gd` |
| Części broni specjalnych (LR-7, HKM-9, WRATH-4, SPECTER-1, FALCON-6, SINEW-6 — 22 części) | pracownia → tokarka → ława | 1–2 próbki + ½ ceny, potem ¼ ceny | 2 udane misje | `scrap.gd` (`research_cost`, `machine_price`, `LAB_SLOTS` 2, `LATHE_SLOTS` 2), `stations/lab_view.gd` |
| Znajdźki części (skrytka 35%, elita 30%) | misja | — | po ekstrakcji; część specjalna = schemat na tokarkę | `Scrap.pick_find`, `find_part`, `bank_loot` |
| Geody z żył | misja → pracownia | — | otwarcie w kryjówce: próbki / złom / losowa część | `Scrap.GEODE_ODDS` |
| Odblokowanie broni | ława (150–400 złomu), nagroda za Pijawkę (SPECTER-1), „późniejsza strefa” (FALCON-6, SINEW-6) | złom | od razu | `Scrap.PRICES`, `REWARDS`, `LATER` |
| Próba części | szafa strzelnicy | — | — | `range3d/range_locker.gd` |
| Zestawy, wprawa, stan, nacięcia | karta ławy (nagłówek) | — | — | `Profile.presets`, `mastery`, `cond` |

Kto co ma: części odblokowuje **drużyna** (`Scrap.parts`), montuje **każdy gracz u siebie** (`Profile.fits`). Każda część ma minus
(`Parts.validate`, `dominated_by`) — to wymiana, nie „+1 do wszystkiego”.

## 2. Diagnoza

### 2.1 Dane

**Dziennik profilu gracza** (`user://sessions`, 334 pliki od 2026-11-02 do 2026-12-06; są w nim też moje przebiegi testowe, więc wizyty
krótsze niż 2 s są odrzucone, a liczby trzeba czytać jako kierunek, nie pomiar):

| Co | Wynik |
|---|---|
| Udane misje | 33 (42 przerwane, 8 wipe'ów) |
| Zakupy części na ławie | **29** (najczęściej bęben RPK 5×, PBS-1 4×) |
| Badania w pracowni / toczenie | **1 / 1** (Szybkoładowacz WRATH-4) |
| Próbki zebrane w misjach | **69** |
| Wizyty przy ławie ≥ 2 s | 115, z jakąkolwiek akcją **20 (17%)**, mediana wizyty 4,0 s, do pierwszej akcji 7,4 s |
| Wizyty w pracowni / przy tokarce | 27 z akcją 2 · 54 z akcją 8 (do pierwszej akcji na tokarce 17,7 s) |

Wniosek: gracz kupuje części broni podstawowych, a drogi pracowni prawie nie używa, mimo że próbek ma dość (69 zebranych, wydane 1–2).
Większość wizyt przy meblach to „otwórz, popatrz, zamknij” — po 4 s, bez akcji.

**Analiza z 2026-11-01** (92 udane misje, `gameon-upgrades-review`): M-83 = 75% zabójstw; postać z bankiem 1226 złomu kupiła ok. 8 z 20
dostępnych części i miała 13 nieużytych próbek; badanie zlecone w całym dzienniku 2 razy.

**Katalog części** (policzony skryptem z `bench_view._field_changes`, ten sam, który rysuje karty): średnio 1,7 plusa i 2,1 minusa na
część; 11 z 51 części ma jeden plus i co najmniej trzy minusy, a wśród minusów najczęściej są drobne — masa +0,1–0,6 kg, dobycie +0,05 s.
Lista na karcie wygląda groźnie, choć prawdziwy koszt jest mały. `m83_short` (Krótka lufa): plusy dobycie −0,08 s i masa −0,3 kg, minusy
rozrzut +30%, grzanie +25%, zasięg −2,3 m, hałas +15%, rozbłysk +40% — kandydat do przeglądu balansu. Dwie soczewki LR-7 mają tę samą
rolę PRZEBICIE.

Zrzuty 1.7.791 (ława M-83, pracownia LR-7, tokarka LR-7) w wizualizacji.

### 2.2 Problemy

| # | Problem | Skutek dla gracza | Gdzie |
|---|---|---|---|
| U1 | **Dwie różne drogi bez wspólnego obrazu.** Część M-83 kupuje się jednym klawiszem; część LR-7 wymaga pracowni, misji, tokarki, misji i ławy. Pasek etapów widać tylko w pracowni i na tokarce, ława pisze „pracownia” / „schemat” / „na tokarce” bez wyjaśnienia | Gracz nie wie, że broń specjalna w ogóle ma części ani dlaczego nie da się ich kupić; 1 badanie przy 69 próbkach | `bench_view.gd` 578–585, 809–847 |
| U2 | **Brak mapy całości.** Nigdzie nie widać wszystkich broni z ich częściami i stanem; kafel gniazda mówi tylko „1/3”, „nowe” | Nie da się zaplanować („co jeszcze jest do zdobycia?”), postęp jest niewidoczny | `bench_view.gd` (kafle gniazd) |
| U3 | **Trzy waluty + czas, koszt w ratach.** „2 próbki · 135 złomu” w pracowni, potem „65 złomu · gotowa po misji” na tokarce; łącznego kosztu (próbki + ¾ ceny + 2 misje) nikt nie podaje | Część specjalna wygląda na tańszą, niż jest, a potem „znowu trzeba płacić” | `research_cost`, `machine_price`, `_lathe_cost_tag` (1195–1206) |
| U4 | **Każde stanowisko mówi innym językiem.** „zbadana · zamontuj na ławie”, „schemat ✓ · 65 złomu”, „brak schematu · pracownia, 1 próbka”, „Found · schematic after extraction”, „odblokowano”, „na broni” — ten sam stan części ma kilka nazw | Trzeba nauczyć się słownika każdego mebla | `bench_view.gd`, `lab_view.gd`, `_found_rpc`, `_banked_rpc` |
| U5 | **Brak celu.** Gracz nie może wskazać części, na którą zbiera; misja, raport i kryjówka nie mówią „brakuje ci 1 próbki do Soczewki” | Próbki i złom leżą, bo nie ma powodu ich wydać | — |
| U6 | **Losowość bez kierunku.** Znajdźka i geoda dają losową brakującą część dowolnej odblokowanej broni | Nagroda często trafia w broń, której gracz nie używa | `Scrap.pick_find`, `GEODE_ODDS` |
| U7 | **Karta ławy przeładowana.** W nagłówku: stan, zabójstwa z nacięciami, wprawa z kropkami, 4 kafle gniazd, „Zestawy”, „Oględziny”, „Wszystkie parametry · V”, „Zapisz obecny zestaw” — części to jedna z kilku rzeczy | Wzrok nie trafia w „co mogę zmienić”; 83% wizyt bez akcji | `bench_view.gd`, `gunsmith_panel.gd` |
| U8 | **Drużyna vs ja.** „Odblokowano” = drużyna ma, „na broni” = ja mam zamontowane; znaleziona część czeka do ekstrakcji, a wipe ją zabiera | Gracz w co-op nie wie, czy część jest „jego” | `_banked_rpc`, kafle |
| U9 | **Słowa.** Gniazdo „Zasilanie” (magazynek M-83, ogniwo LR-7), „Wylot”, „Mechanizm”; długie nazwy („Przedłużka magazynka rurowego”, 29 znaków) | Nazwa gniazda nie mówi, co się zmieni; nazwy nie mieszczą się w węzłach | `Parts.SLOT_NAMES`, `ui.csv` |
| U10 | **Raport po misji milczy o warsztacie.** Raport pokazuje znalezione części i próbki, ale nie „badanie skończone — schemat czeka na tokarce” ani postępu celu; o gotowych zleceniach mówi tylko toast w kryjówce | Gotowe rzeczy czekają niezauważone | `result_screen.gd` 810–821, `_queue_summary` |
| U11 | **Waga wymiany nieczytelna.** Każdy minus wygląda tak samo: masa +0,1 kg obok rozrzutu +30%; pięć czerwonych wierszy przy jednym zielonym | Części z małym kosztem wyglądają na pułapki, prawdziwe pułapki (Krótka lufa) giną w tłumie | `bench_view._top_changes`, `CompareRow` |

## 3. Jak to robią inne gry (lekcje)

| Gra | Jak działa | Lekcja dla nas |
|---|---|---|
| **Deep Rock Galactic** | Drzewko modów: każdy poziom to wybór 1 z 2–3 modów, kupujesz raz, zmieniasz za darmo. Overclocki to osobna, wyraźnie nazwana warstwa końcowa (zwykle z wymianą: „clean / balanced / unstable”), rdzenie z Deep Dive'ów i promocji, wytwarzane w Kuźni za kredyty i minerały | Rzędy wyborów per gniazdo czytają się od razu; **nazwana klasa wymiany** (lekki / wyraźny / ciężki koszt) mówi, ile tracisz |
| **Resident Evil 4 (remake)** | Kupiec: kilka statystyk z poziomami 1–5, a na końcu widoczne od początku „ulepszenie wyłączne” (np. ×2 magazynek) | **Cel widoczny od pierwszej wizyty** i pasek postępu na broń — gracz wie, po co zbiera |
| **Call of Duty (Gunsmith)** | Poziom broni odblokowuje kolejne dodatki; przy każdym zielone plusy / czerwone minusy; krytyka: za dużo dodatków z ciężkimi minusami bez równoważnej korzyści | „Następne odblokowanie” zawsze widoczne; **mało części o wyraźnych rolach**, bez części-pułapek |
| **Helldivers 2** | Dodatki odblokowuje doświadczenie z bronią, potem kupuje się je za Requisition; postęp per broń | Dwa jasno nazwane kroki („odblokuj” i „kup”), a nie pięć |
| **Hunt: Showdown (1.96)** | Przebudowa: usunięto blokady broni za rangę Bloodline, warianty za XP broni, **ten sam koszt każdego odblokowania w rodzinie** | Uproszczenie kosztów i kroków było odebrane jako poprawa czytelności |
| **Monster Hunter World** | Drzewo ulepszeń z węzłami jasnymi (stać cię) i szarymi (brak materiałów); **lista życzeń** śledzi materiały i powiadamia, gdy możesz wytworzyć | **Mapa z kolorem dostępności + cel z licznikiem materiałów** |
| **Escape from Tarkov** | Modowanie uchodzi za najtrudniejszą rzecz dla nowych; łatą były **presety** (gotowe zestawy), a ukryte informacje (moduły widoczne dopiero po obejrzeniu) dokładały pracy | Gotowe **zalecane zestawy** jednym klawiszem; nie chować informacji |
| **Warhammer 40K: Darktide** | Rzemiosło losowe z blokadami („cegłowanie” broni) mocno krytykowane; Fatshark zapowiedział odejście od losowości i powtarzalnych czynności | Losowość tylko jako premia, nigdy jako jedyna droga; **deterministyczna ścieżka** do każdej części |

Wspólny wzór: (1) **jedna mapa** wszystkiego, co można zdobyć, z kolorem „stać cię / brakuje / zablokowane”; (2) **jeden cel**, który gra
śledzi poza menu; (3) **mało kroków o stałych nazwach**; (4) **łączny koszt** widoczny przed decyzją; (5) **waga wymiany** nazwana, nie
liczona przez gracza; (6) losowość tylko przyspiesza.

## 4. Zasady

1. **Jeden stan części, jedno zdanie, wszędzie to samo.** Każda część ma dokładnie jeden etap (§6.1). Ten sam napis, kolor i ikona na ławie,
   w pracowni, na tokarce, w szafie strzelnicy, w raporcie i w kodeksie.
2. **Następny krok zawsze ma miejsce i cenę.** „Kup · ława · 160 złomu”, „Zleć · pracownia · 2 próbki · łącznie 200 złomu · 2 misje”.
3. **Łączny koszt przed decyzją.** Część specjalna pokazuje sumę (próbki + złom + misje), nie raty.
4. **Mapa przed szczegółem.** Najpierw widać wszystkie bronie i części (teczka rozwoju), potem kartę jednej części.
5. **Gracz wybiera cel, gra go śledzi.** Odprawa, raport i kryjówka mówią, ile brakuje.
6. **Wymiana zostaje i jest nazwana.** Nie robimy „+10% do wszystkiego”; każda część nadal ma minus, ale karta mówi, czy koszt jest lekki,
   czy ciężki. Poprawiamy czytelność, nie balans (poza D3, D5 i przeglądem pułapek w §9).
7. **Bez przewijania** (jak C5 w `BENCH_CLARITY_PLAN.md`): każda karta mieści się w kadrze przy 1280×720 i skali UI 100%.
8. **Prezentacja na istniejących kartach i widżetach** (`workshop_ui.gd`, `station_widgets.gd`, `armory_view.gd`), kolory etapów z
   `UiTheme` (`INK_GAIN`, `INK_MUTED`, `INK_COST`, `ACCENT`, `CALM`; ceny jak dziś `INK_PRICE`), bez nowego stylu.

## 5. Propozycje

### P1. Teczka rozwoju — mapa wszystkich części (U1, U2, U8)

Nowa zakładka **ROZWÓJ** na karcie ławy (obok BROŃ / ZAOPATRZENIE), dostępna też [TAB] z pracowni i tokarki oraz z kodeksu.

**Układ bez przewijania:** dwie podzakładki teczki — **ŁAWA** (M-83, P-83, SPREAD-12, PELLET-8, maczeta, kilof) i **PRACOWNIA** (LR-7,
HKM-9, WRATH-4, SPECTER-1, FALCON-6, SINEW-6), po 6 wierszy. Wiersz = broń (nazwa, licznik „3 / 7”, a przy zablokowanej jeden powód:
„warsztat · 250 złomu”, „po Pijawce”, „strefa 2” — bez węzłów), w wierszu grupy gniazd z nazwą gniazda i węzłami części. Węzeł ma krótką
nazwę (nowe pole `short` w `Parts.PARTS`, do 16 znaków, dodatek A). Na dole karty pas wybranej części (jak dziś „ZAMÓWIENIE CZĘŚCI”):
nazwa, etap, słowo roli, klasa wymiany, 2–3 najważniejsze zmiany, następny krok z miejscem i łącznym kosztem, akcje. Wiersz z gniazdami
w jednej linii mieści do 7 węzłów; 7 części M-83 to najwięcej w katalogu.

Kolory węzłów (etap §6.1): zielony wypełniony — zamontowana u mnie; zielony obrys — drużyna ma (zamontuj za darmo); bursztyn — stać cię
teraz; przerywany obrys z ceną — brakuje złomu lub próbek; szaroniebieski (`CALM`) z zegarem — w toku („po misji”); złota gwiazdka — znaleziona, czeka
do ekstrakcji (widoczna tylko w misji, w pauzie); kreskowany — broń zablokowana. Węzeł celu ma bursztynową obwódkę.

Akcje: „[Enter] Kup” / „[Enter] Zleć w pracowni” (z ławy przenosi kamerę do pracowni z zaznaczoną częścią — jak przejście między
gablotami) / „[Enter] Zamontuj”, „[C] Ustaw jako cel”, „[R] Wypróbuj na strzelnicy” (tylko podpowiedź, bo strzelnica to inna mapa).
U góry podsumowanie: „Części: 14 / 51 · stać cię: 3 · w toku: 2 · cel: Soczewka skupiająca”.

### P2. Jeden słownik stanów i łączny koszt (U3, U4, U9)

`scripts/upgrades.gd` (statyczny, §6.1) liczy etap, teksty, kolor i łączny koszt; wszystkie stanowiska, szafa strzelnicy, toasty
i raport biorą tekst stąd (zamiast ad hoc w `bench_view.gd` 578–585, 809–847, 1195–1206, `lab_view.gd`, `_found_rpc`, `_banked_rpc`).
Część specjalna pokazuje łączny koszt: „2 próbki · 200 złomu · gotowa po 2 misjach”. Nazwy gniazd zależne od broni (D8): M-83, P-83,
SPREAD-12, PELLET-8 „Magazynek”, LR-7 „Ogniwo”, HKM-9 „Zbiornik”, SPECTER-1 „Kondensator”, FALCON-6 „Taśma”, SINEW-6 „Bełty”, WRATH-4
„Ładowanie” — klucz `feed` zostaje.

### P3. Zlecenie łączone w pracowni (U1, U3)

W pracowni „Zleć wykonanie” płaci od razu całość (próbki + ½ + ¼ ceny) i zakłada dwa etapy: badanie (po misji) → toczenie (po kolejnej
misji, tokarka bierze schemat sama, gdy ma wolne miejsce). Tokarka zostaje jako miejsce w świecie, gdzie widać pracę (obrabiany detal,
karta zlecenia), ale nie wymaga wizyty ani drugiej płatności. Znaleziony schemat (znajdźka, geoda) też trafia na tokarkę sam, gdy
gracz zatwierdzi koszt toczenia raz — w karcie tokarki albo w teczce. Wariant (b) w D3: jeden etap, część po jednej misji.

### P4. Cel (lista życzeń) (U5, U6, U10)

Gracz oznacza jedną część jako **CEL** (`Profile.target`, per postać; w co-op każdy swój). Cel widać:

- w kryjówce: klawisz [E] nad stanowiskiem, które go posuwa, świeci bursztynem z podpisem („PRACOWNIA · możesz zlecić cel”), i wiersz
  na tablicy zadań (`_queue_summary`);
- na odprawie misji (karta tytułowa / pauza): „Cel: Soczewka skupiająca — brakuje 1 próbki (elita, boss, cel poboczny)”;
- w raporcie po misji: pasek celu przed i po („próbki 1 → 2 / 2 · złom 180 → 214 / 200”) i pieczątka „CEL W ZASIĘGU”;
- znajdźki i geody (D5): połowa losowań części idzie w brakujące części broni z celów graczy w sesji (deterministyczna ścieżka nadal
  jest zakupem). Cel znika sam, gdy część jest gotowa (toast „Cel gotowy — zamontuj na ławie”).

### P5. Raport po misji: sekcja WARSZTAT (U10)

W raporcie (`result_screen.gd`) obok łupu: „Badanie skończone: Soczewka skupiająca → toczenie na tokarce”, „Gotowa: Tłumik PBS-1 —
zamontuj na ławie”, „Znaleziona: Bęben RPK → odblokowana dla drużyny”, postęp celu. Każdy wiersz z ikoną etapu z P2 i stanowiskiem;
w skrócie najwyżej 2 wiersze, reszta w Szczegółach (limit słów skrótu z RESULTS_PLAN §15 zostaje).

### P6. Karta ławy: części na pierwszym planie (U7, U11)

Nagłówek tylko: nazwa, słowo roli zamontowanego zestawu, zakładki CZĘŚCI / ROZWÓJ / KARTA / ZESTAWY. Zabójstwa, nacięcia, wprawa i stan
→ zakładka KARTA (dawne „Oględziny”). Cztery kafle „1/3” → wiersze gniazd jak w DRG: gniazdo, a obok węzły opcji (Fabryczny · A · B)
w kolorach teczki; wybór węzła rozwija pod wierszem dzisiejsze paski „teraz / po zamianie”.

**Klasa wymiany** (D11, wzór DRG): przy części jedno słowo kosztu — LEKKI / WYRAŹNY / CIĘŻKI — z największego minusa względem progów
pola. Przykładowa reguła sprawdzona na katalogu: minus drobny, gdy masa < 0,5 kg albo czas < 0,2 s; każdy inny minus = 1 punkt,
+1 przy ≥ 30%, ≥ 0,5 s, ≥ 3 m albo ≥ 1,5 kg; 0 pkt — LEKKI, 1–2 — WYRAŹNY, 3+ — CIĘŻKI. Wynik: 9 lekkich, 34 wyraźne, 8 ciężkich
(Magazynek RPK lekki, PBS-1 wyraźny, Bęben RPK i Krótka lufa ciężkie). Drobne minusy zwijają się w jeden wiersz
„drobne: masa +0,45 kg, dobycie +0,05 s”, więc na karcie zostają 1–2 plusy i 1–2 prawdziwe minusy.

**Zalecane zestawy** (D6): 2 nazwane zestawy na broń z istniejących słów roli („CICHY”: PBS-1 + Magazynek RPK + Kolba AKMS; „SZTURM”:
Bęben RPK + Lufa RPK + Płomieniotłumik) z łączną ceną brakujących części i jednym klawiszem „zamontuj, co mam / ustaw resztę jako cel”.
Zestawy w danych (`Parts.BUILDS`), sprawdzane w `validate` (tylko części tej broni, gniazdo raz).

### P7. Pierwsza wizyta i kodeks (U1)

Jednorazowa karta „Jak ulepszać broń” przy pierwszym otwarciu ławy z częścią specjalną albo pierwszej próbce w banku: schemat dwóch dróg
(KUP na ławie · ZLEĆ w pracowni → tokarka sama → ława) i słownik etapów; ten sam schemat jako rozdział kodeksu. Flaga w profilu postaci
(`Profile.seen`), żeby nie wracała.

## 6. Szczegóły techniczne

### 6.1 Etapy i `upgrades.gd`

| Etap (`Upgrades.Stage`) | Warunek (źródło) | Napis PL (przykład) | Kolor `UiTheme` |
|---|---|---|---|
| `LOCKED` | broń niedostępna (`Scrap.is_unlocked`, `is_gated`, `is_later`) | „BROŃ ZABLOKOWANA · warsztat · 250 złomu” | `INK_MUTED` (kreskowany) |
| `BUY` | ława, bank ≥ cena | „DO KUPIENIA · 160 złomu” | `ACCENT` |
| `ORDER` | pracownia, bank ≥ łączny koszt i próbki ≥ wymagane | „DO ZLECENIA · 2 próbki · 200 złomu · 2 misje” | `ACCENT` |
| `SHORT` | jak BUY / ORDER, ale brakuje | „Brakuje 20 złomu i 1 próbki” | `INK_MUTED` (przerywany) |
| `FOUND` | `Scrap.found` (misja trwa) | „ZNALEZIONA · po ekstrakcji” | `ACCENT` (gwiazdka) |
| `RESEARCH` | `Scrap.research` | „W BADANIU · po misji” | `CALM` (zegar) |
| `QUEUED` | `Scrap.schematics` i łańcuch, tokarka pełna | „CZEKA NA TOKARKĘ” | `CALM` |
| `SCHEMATIC` | `Scrap.schematics` bez łańcucha (znaleziony schemat) | „SCHEMAT · zleć toczenie · 65 złomu” | `ACCENT` / `INK_MUTED` |
| `MACHINING` | `Scrap.lathe` | „NA TOKARCE · po misji” | `CALM` |
| `OWNED` | `Scrap.parts`, niezamontowana u mnie | „GOTOWA · zamontuj za darmo” | `INK_GAIN` (obrys) |
| `FITTED` | `Profile.fits` u mnie | „ZAMONTOWANA” | `INK_GAIN` (wypełniony) |

API (statyczne, bez stanu własnego; czyta `Scrap`, `Profile`, `Parts`):

```gdscript
Upgrades.state(id: String, peer_id := -1) -> Dictionary   # {stage, station, scrap, samples, missions, short_scrap, short_samples,
                                                           #  label, next, color, icon} — scrap/samples to łączny koszt z perkiem Smith
Upgrades.weapon_summary(key: String, peer_id := -1) -> Dictionary   # {owned, fitted, total, can_now, locked_reason}
Upgrades.trade_class(id: String) -> int                    # LIGHT / MARKED / HEAVY (D11), progi w TRADE_LIMITS
Upgrades.target_progress(id: String) -> Dictionary         # {scrap: [mam, trzeba], samples: [mam, trzeba], ready}
```

Koszt łączny = `research_cost(id, peer).y + machine_price(id, peer)` złomu, `research_cost(id, peer).x` próbek; `peer_id` liczy cenę
z perkiem Kowala jak dziś (pułapka z #553: cenę klienta liczyć z jego `cid`).

### 6.2 Zapis i sieć

- `Scrap.chain: Dictionary` (id → true) — zlecenia łączone; zapis w `progress.cfg` obok `research` / `schematics` / `lathe`, płatność
  w `job_paid["chain:id"]` (jak #553), zwrot przy anulowaniu = cała kwota i próbki. `bank_loot` po udanej misji: badanie z łańcucha →
  `schematics` → od razu `lathe`, gdy jest wolne miejsce (`LATHE_SLOTS`), inaczej etap `QUEUED` i pierwsze wolne miejsce przy następnym
  `bank_loot`. Stare zapisy bez `chain` działają jak dziś (schemat czeka na ręczne zlecenie toczenia — etap `SCHEMATIC`).
- `Profile.target: String` per postać (`""` — brak), wysyłany hostowi razem z montażem (`fits`), żeby serwer znał cele wszystkich
  ludzi w sesji (D5) i raport mógł pokazać postęp. Bot nie ma celu.
- Zlecenie łączone składa tylko serwer (`_permit_action` jak badanie); klient wysyła RPC z id, odpowiedź jak `_result_rpc`.
- Wipe nie rusza zleceń (jak dziś: badanie kończy się tylko po udanej misji); znaleziona część nadal przepada przy wipe — etap `FOUND`
  mówi „po ekstrakcji”.

### 6.3 Ryzyka

| Ryzyko | Co robimy |
|---|---|
| Tokarka traci powód wizyty (P3) | Zostaje szlifierka, znalezione schematy i widok pracy w świecie (detal na tokarce, karta zlecenia); dziennik pokaże, czy ktoś tam zagląda |
| Teczka dubluje kodeks | Kodeks otwiera tę samą teczkę tylko do odczytu, bez akcji |
| Za dużo kolorów | 5 kolorów z `UiTheme` + kształt (wypełniony / obrys / przerywany / kreskowany) — czytelne też dla daltonistów; test kontrastu `test_note_contrast.gd` rozszerzony o węzły |
| Cel zmienia rozgrywkę w „grind” | Jeden cel, bez nagród za samo ustawienie; D5 tylko przechyla losowanie, nie dodaje znajdziek |
| Co-op: kilka celów | Każdy widzi swój; D5 losuje z sumy celów ludzi w sesji |
| PL nie mieści się w węzłach | Pole `short` ≤ 16 znaków, `--uifittest` sprawdza teczkę po angielsku i po polsku przy 1280×720 |

## 7. Decyzje (rekomendacje pogrubione)

| # | Temat | Opcje | Rekomendacja |
|---|---|---|---|
| D1 | Mapa części | (a) **zakładka ROZWÓJ na karcie ławy (podzakładki ŁAWA / PRACOWNIA, bez przewijania) + [TAB] z pracowni i tokarki + kodeks tylko do odczytu**; (b) tablica 3D w kryjówce; (c) tylko kodeks | (a) — tablica 3D może dojść później jako dekoracja tego samego stanu |
| D2 | Stany części | (a) **jeden moduł `upgrades.gd` ze stanem, tekstem, kolorem i łącznym kosztem dla wszystkich stanowisk i raportu**; (b) poprawić teksty w każdym widoku osobno | (a) — inaczej słownik znowu się rozjedzie |
| D3 | Droga części specjalnej | (a) **zlecenie łączone: płacisz raz w pracowni, tokarka bierze schemat sama, gotowa po 2 misjach**; (b) jeden etap: część po 1 misji, tokarka tylko dla znalezionych schematów i szlifierki; (c) bez zmian, tylko lepsze napisy | (a) — znika druga wizyta i druga płatność, tempo bez zmian |
| D4 | Cel | (a) **jeden cel na postać: odprawa, raport, znacznik w kryjówce**; (b) lista kilku życzeń; (c) bez celu | (a) — jeden cel jest czytelny; lista po playteście |
| D5 | Losowe części | (a) **50% losowań znajdźki / geody z broni celów graczy w sesji**; (b) bez zmian | (a) — losowość wspiera wybór gracza zamiast go rozmywać |
| D6 | Zalecane zestawy | (a) **2 nazwane zestawy na broń (ze słów roli) z ceną brakujących części**; (b) tylko zestawy gracza (jak dziś) | (a) — wzór presetów Tarkova dla tych, którzy nie chcą czytać pasków |
| D7 | Karta ławy | (a) **wiersze gniazd z węzłami; zabójstwa, wprawa i stan → zakładka KARTA**; (b) zostawić nagłówek, dodać tylko kolory etapów | (a) |
| D8 | Nazwy | (a) **nazwa gniazda per broń (Magazynek / Ogniwo / Taśma …) przy wspólnym kluczu `feed` + krótkie nazwy części `short`**; (b) bez zmian | (a) |
| D9 | Raport po misji | (a) **sekcja WARSZTAT z zakończonymi zleceniami, odblokowaniami i postępem celu**; (b) tylko toasty w kryjówce | (a) |
| D10 | Pierwsza wizyta | (a) **jednorazowa karta „Jak ulepszać broń” + rozdział kodeksu**; (b) tylko kodeks | (a) |
| D11 | Waga wymiany | (a) **klasa LEKKI / WYRAŹNY / CIĘŻKI KOSZT + zwinięte drobne minusy (masa, dobycie)**; (b) wszystkie minusy jak dziś | (a) — wzór DRG; liczby zostają w „Wszystkie parametry” |

## 8. Etapy

| Etap | Zakres | Pliki | Test (co sprawdza) | Wielkość |
|---|---|---|---|---|
| E0 | `upgrades.gd`: etapy, łączny koszt, klasa wymiany, postęp celu; pole `short` i nazwy gniazd per broń w `parts.gd` | `scripts/upgrades.gd` (+ `.uid`), `parts.gd`, `workshop_test.gd` | `--workshoptest`: każda z 51 części ma etap i tekst w każdym stanie; koszt łączny = badanie + toczenie (także z Kowalem); `short` ≤ 16 znaków; każda część ma klasę wymiany; `--weapontest` bez zmian | S |
| E1 | Teczka ROZWÓJ (P1): podzakładki ŁAWA / PRACOWNIA, węzły, pas wybranej części, akcje; [TAB] z pracowni i tokarki; zrzut `--shotws --shotwstab=dev` | `stations/bench_view.gd`, nowy `stations/dev_board.gd`, `ui.csv` | `--workshoptest`: 12 wierszy, licznik zgadza się z `Scrap.parts`, akcja Kup = dzisiejszy zakup; `--uifittest`: mieści się EN/PL przy 1280×720 | M |
| E2 | Jeden słownik na stanowiskach (P2): ława, pracownia, tokarka, szafa strzelnicy, toasty biorą tekst z `Upgrades`; klasa wymiany i zwinięte drobne minusy (D11) | `bench_view.gd`, `lab_view.gd`, `scrap.gd` (`_found_rpc`, `_banked_rpc`), `range_locker.gd` | `--workshoptest`, `--rangetest`: ten sam napis etapu w każdym widoku dla tej samej części | M |
| E3 | Zlecenie łączone (P3, D3): `Scrap.order_chain(id)`, przejście badanie → tokarka w `bank_loot`, `QUEUED`, zwrot; zapis zgodny wstecz | `scrap.gd`, `lab_view.gd`, `bench_view.gd` (tokarka) | `--workshoptest`: płatność raz, po 2 udanych misjach część w `parts`, wipe nie rusza, pełna tokarka → QUEUED, stary zapis; `test_net_session.sh`: klient zleca | M |
| E4 | Cel (P4, D4, D5): `Profile.target`, sync z `fits`, znacznik nad stanowiskiem, odprawa, `pick_find` z wagą celów | `profile.gd`, `scrap.gd`, `mission.gd` / `hud.gd` (odprawa), `interact_mark3d.gd` | `--workshoptest`: cel znika po gotowej części; wymuszone losowanie (`stash_part_roll`) trafia w broń celu; `test_interact.gd`: bursztynowy klawisz | M |
| E5 | Raport WARSZTAT (P5, D9) | `result_screen.gd` | `--resulttest`: wiersze zleceń i celu, ≤ 100 słów skrótu EN/PL | S |
| E6 | Karta ławy (P6, D6, D7): wiersze gniazd z węzłami, zakładka KARTA, zalecane zestawy `Parts.BUILDS` | `bench_view.gd`, `gunsmith_panel.gd`, `parts.gd` | `--workshoptest`, `--weapontest` (zestawy tylko z części tej broni, gniazdo raz), `--uifittest` | L |
| E7 | Pierwsza wizyta + kodeks (P7, D10), dokumentacja: `GUNSMITH_PLAN.md`, `WORKSHOP_PLAN.md`, `GDD.md` (ulepszenia), `prototype/README.md` | `codex.gd`, `codex_page.gd`, `profile.gd`, docs | `--uifittest` (PL mieści się) | S |

Każdy etap to osobny PR z podbiciem wersji i wierszem CHANGELOG. **E0–E2** dają największy zysk czytelności bez zmiany balansu i mogą
wejść przed playtestem; **E3–E5** zmieniają tempo i nagrody — warto je sprawdzić na ludziach; **E6–E7** porządkują ławę po tym, jak
teczka już istnieje. Jeśli tylko jeden PR: E0 + E1 + napisy z E2 w teczce.

## 9. Jak sprawdzimy, że jest lepiej (dziennik sesji)

Nowe zdarzenia: `dev_open` (teczka, skąd), `target_set` (id), `chain_order` (id, koszt). Miary (dziś → cel po playteście):

- wizyty przy ławie z akcją: 17% → ponad 40%; czas do pierwszej akcji 7,4 s → poniżej 5 s;
- zlecenia w pracowni: 1 na 33 udane misje → co najmniej 1 na 5 misji; niewydane próbki w banku maleją;
- odsetek dostępnych części kupionych / zleconych na postać (listopad: ok. 8 / 20);
- udział zabójstw broni innych niż M-83 (listopad: 25%).

Przy okazji (poza zakresem tego planu, osobny przegląd balansu): Krótka lufa M-83 i inne części z jednym małym plusem przy ciężkich
minusach; dwie soczewki LR-7 z tą samą rolą.

## 10. Poza zakresem

Nowe części i balans liczb części (poza D3/D5), ceny broni, próbki z każdej misji (osobna decyzja z `gameon-lab-review`), prasa
i pirotechnika (amunicja), konserwacja, wygląd 3D stanowisk.

## Dodatek A. Krótkie nazwy części (`short`, do 16 znaków)

| id | Pełna nazwa | `short` |
|---|---|---|
| hkm_tank | Powiększony zbiornik | Duży zbiornik |
| kf_seismic | Głowica sejsmiczna | Sejsmiczna |
| lr7_cell | Powiększone ogniwo | Duże ogniwo |
| lr7_coil | Cewka przesterowująca | Cewka |
| lr7_lens | Soczewka skupiająca | Skupiająca |
| lr7_diffuser | Soczewka rozpraszająca | Rozpraszająca |
| m83_akms | Kolba składana AKMS | Kolba AKMS |
| mc_honed | Naostrzone ostrze | Naostrzone |
| p64_ext | Przedłużka magazynka | Przedłużka |
| f6_belt | Powiększona taśma | Długa taśma |
| f6_seeker | Ostrzejsza głowica | Ostra głowica |
| sp12_box8 | Magazynek pudełkowy na 8 | Pudełko na 8 |
| sp12_ported | Lufa z portami gazowymi | Lufa z portami |
| s8_tube | Przedłużka magazynka rurowego | Przedłużka |
| s8_pump | Gładka pompka, stopka gumowa | Gładka pompka |
| s8_carrier | Ładownica na komorze | Ładownica |
| s8_slam | Mechanizm slam-fire | Slam-fire |
| w1_cap | Powiększony kondensator | Duży kondensator |
| w1_fast | Szybki kondensator | Szybki |
| w1_over | Kondensator przeładowania | Przeładowanie |

Pozostałe nazwy mają do 16 znaków i zostają bez skrótu. Skróty po angielsku dopisuje E0 (wiersze `ui.csv`).

## Dodatek B. Źródła o innych grach

Deep Rock Galactic Wiki (Overclocks); Gamepressure i Vandal (RE4 remake, ulepszenia i wyłączne); TheGamer (MW2 Gunsmith); PC Gamer
(„don't put too many attachments on your MW2 guns”); Helldivers Wiki (Weapon experience); MP1st (Hunt: Showdown 1.96); Accelerated Ideas
(MHW: drzewo ulepszeń i lista życzeń); PCGamesN (Tarkov a nowi gracze); Gamer Journalist (presety w Tarkovie, krytyka rzemiosła Darktide);
PC Gamer (zmiany rzemiosła Darktide). Linki w wizualizacji.
