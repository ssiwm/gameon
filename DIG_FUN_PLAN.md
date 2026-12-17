# DIG_FUN_PLAN — kopanie, stemple i strefy wydobycia: więcej decyzji i frajdy

Analiza 2026-12-09 na main 1.7.826 (`273d31b3`). Źródła: kod (`dig_zone.gd`, `dig_materials.gd`, `support_beam.gd`, `enemy_mole.gd`,
`scrap.gd`, mapy `z1_m1`–`z1_m3`), plany `DESTRUCTION_PLAN.md` D3 / D5, `DIG_LOOT_PLAN.md` (K0–K6), `LUPACZ_PLAN.md`,
`DESTRUCTION_CONTENT_PLAN.md` W5, `MINING_PLAN.md` (od 2026-12-09 w `docs/plans/`, odłożony), oraz dzienniki sesji (`user://sessions`,
400 plików; kopanie liczone od 1.7.601, kiedy wszedł pomiar K0). **Zastrzeżenie jak w `GATE0_PLAN.md`:** to sesje autora, solo, na RTX
3080 — proporcje są wiarygodne, a to, jak kopie nowy gracz, sprawdzi dopiero playtest E6.

**Stan (2026-12-10, 1.7.829):** decyzje 1–4 (§7) przyjęte — 1, 2 i 4 zgodnie z zaleceniami, 3: **G4 i G5 wchodzą teraz jako wyjątek od R0**
(wpis w GDD §23.3 „Wyjątki od zamrożenia R0”). `MINING_PLAN.md` przeniesiony do `docs/plans/` jako odłożony. **G0–G4 wdrożone w jednym PR
(1.7.829); z G5 tylko głęboka strefa 1.3 ze skały z żyłą.** Przekopy-skróty zastąpiły **zawały na drodze** (`DIG_G5_PLAN.md`, 1.7.830:
chodnik i szyb 1.3, właz 1.2). Drugie miejsce głębokiej strefy czeka na E6. Plan zostaje w katalogu głównym, dopóki G5 nie jest zamknięte.

**Zamrożenie R0 (`GATE0_PLAN.md`):** każdy etap ma w tabeli §5 klasę **R0 ✓** (błąd albo strojenie rdzenia / map kampanii — wolno teraz),
**wyjątek** (nowa mechanika lub zmiana treści map dopuszczona wpisem w GDD §23.3 z 2026-12-09) albo **R0 ✗** (dopiero po E6).

## 1. Co jest dziś (krótko)

| Element | Stan |
|---|---|
| Strefy wydobycia (D5) | 2 na mapę: głęboka w ślepym końcu (1.1 skała z żyłą 10 × 9 kafli, komora z gniazdem ćm, taśma; 1.2 żwir 10 × 4, taśma; 1.3 ziemia 4 × 9, taśma) i krótka przy trasie (ziemia 4–5 × 3–4, jedna główna znajdźka, bez budzenia). Położenie stałe; znajdźki z ziarna, pula odnawia się po 3 udanych misjach na innych mapach. |
| Cios | Kilof (cooldown 0,9 s), kęs na cios; krok tunelu: ziemia 3, skała 6, żyła 9 ciosów; maczeta ciszej, tylko ziemia i żwir. Hałas 1,5 × materiał. |
| Sygnały (K2) | Dzwonienie do 3 kafli, szczelina w snopie latarki (podwójny kęs, pół hałasu), róg znajdźki w ścianie, skaner „Sowa” z klasą i głębokością. |
| Nagrody (K1, K4, K6) | Pakunek 12–20 złomu, główna znajdźka = część broni (połowa losowań z celu ulepszeń), geoda na narożniku żyły, ruda z żyły (1 złom / 24 narożniki), taśmy z ostrożnym wydobyciem, rzadkość widoczna od razu. |
| Zagrożenie (K3, Łupacz L1–L4) | Po 20 / 26 / 30 ciosach drapanie → warczenie → z czoła wychodzi Łupacz (1.3: Ślepiec), raz na strefę. Łupacz przekopuje się do gracza, chwyta spod ziemi, podkopuje strop (2 s × trudność ostrzeżenia), zwija się w kulę. |
| Stemple — dwa systemy | **(a) stempel mapy `!`** (`support_beam.gd`, D3 / W5): jeden w sztolni 1.1 — złamany zasypuje chodnik za drużyną. **(b) stempel gracza w strefie** (P2d): [E] 2,5 s, deska albo 3 złomu; dzieli przęsło stropu szersze niż `span` materiału (ziemia 96 px, skała / żyła 192 px), chroni przed podkopem Łupacza. |
| Oprawa | Bardzo mocna: nieregularne ściany, pył w snopie, akustyka wykopu, kapanie, brud na stroju, zadyszka, osypywanie żwiru, spadające wyspy. |

## 2. Co mówią dzienniki (od 1.7.601)

| Miara | 1.1 | 1.2 | 1.3 | Uwagi |
|---|---|---|---|---|
| Próby / z kopaniem | 44 / 55% | 30 / 43% | 4 / 75% | przed K1 kopano w 22% prób (16 / 74) — K0–K6 zadziałały |
| Głęboka strefa: ciosy / sekundy (mediana) | 73 / 126 s | 69 / 90 s | — | ok. 20% czasu misji na 1.1 |
| Pierwsza znajdźka po pierwszym ciosie | 17 s | 20 s | 65 s | dobre tempo nagrody |
| Znajdźki | 77 | 35 | 2 | ok. połowa (59 ze 121) to **główna = część broni**; części to największy wydatek w kryjówce (5335 złomu) |
| Budzenie K3 do końca (Łupacz wyszedł) | **24 / 24** | **11 / 11** | 0 / 1 | nikt nigdy nie przerwał po zapowiedzi |
| Komora z gniazdem przebita | **23 / 23** | — | — | zawsze ten sam przebieg |
| Łupacz | 16 spotkań: **16 zabitych**, 12 trafień w graczy, 1 podkop stropu | | | groźba jest progiem zwalniającym, nie decyzją |
| **Ruda z żyły** | **0 złomu** we wszystkich próbach | — | — | patrz B1 niżej |
| **Stemple gracza w strefach** | 5 postawionych, **1 zawał** (podkop Łupacza, 0 obrażeń) | 0 | 0 | patrz B2 niżej |
| Stempel mapy w sztolni 1.1 | 5 złamań (kilof 4, wybuch 1), **0 zasypanych wrogów** | — | — | łamany „dla zobaczenia”, nie w ucieczce |
| Hałas kopania | pobudki Stalkera / elit do 20 s po zniszczeniach (skrzynie, przegrody, kopanie): 4% | | | kopanie w ślepym końcu prawie nie ma kosztu poza skryptem K3 |
| Co-op | 0 sesji | | | rytm „jeden kopie, drugi pilnuje” niesprawdzony |

### Dwa błędy, które gasiły obietnicę systemu

**B1 — żyła praktycznie nie istnieje.** Wtrącenia to `FastNoiseLite` (simplex, częstotliwość 0,09) powyżej progu `1 − 1,6 × mix`.
Na małej siatce strefy szum rzadko przekracza próg: głęboka strefa 1.1 (ziarno 1101, `mix` 0,3, próg 0,52) ma **3 narożniki żyły na 1677**
(maksimum szumu 0,605 — policzone tym samym kodem w Godocie). Ruda płaci co 24 narożniki, więc nie da się wykopać ani jednego złomu;
geoda stoi na jednym z tych trzech narożników. Tak samo pozostałe strefy z wtrąceniami: żwir 1.2 (`mix` 0,25) ma 7 grud ziemi na 817
narożników, ziemia 1.3 (`mix` 0,2) — 0 głazów na 741. „Żyła płaci” i „nagroda widoczna przed kopaniem” z `DIG_LOOT_PLAN.md` K1 nie
działają, a komentarz `ORE_CORNERS` zakłada 20–30 złomu z żyły.

**B2 — zawał stropu od własnego kopania jest niemożliwy na każdej mapie kampanii.** Najszersze przęsło w strefie to jej szerokość:
`(kafle × 4 + 1) × 4 px`. Głęboka strefa 1.1 (10 kafli) daje 164 px < 192 px skały; strefy z ziemi (4–5 kafli) 68–84 px < 96 px; żwir
(1.2) nie ma stropu z definicji. Jednocześnie pasek akcji proponuje stempel już od 60% limitu (`PROP_HINT`: ziemia od ok. 58 px, skała od
115 px) — gracz klinuje deski pod stropem, który nigdy nie siądzie. Jedyny zawał w dziennikach zrobił Łupacz. Stemple gracza są więc dziś
fałszywym ostrzeżeniem plus kontrą na rzadki podkop.

## 3. Diagnoza

Technicznie i w oprawie kopanie jest najmocniejszym systemem gry, a po K1–K5 autor sięga po nie w połowie prób. Frajdę ograniczają
cztery rzeczy:

1. **Obietnice bez pokrycia.** Żyła wygląda na cenną i nic nie daje (B1); stemple i ostrzeżenia o stropie uczą, że podpowiedzi kłamią (B2).
2. **Skrypt zamiast decyzji.** Głęboka strefa zawsze gra tak samo: 30 ciosów → Łupacz → komora → rój. Zapowiedź „coś drapie” nie daje
   realnego wyboru: żeby licznik spadł o 4 ciosy, trzeba czekać 20 s + 4 × 4 s = 36 s, więc każdy kopie dalej. Łupacz zawsze ginie.
3. **Kopanie odcięte od misji.** Wszystkie strefy to ślepe końce z dala od wrogów: hałas prawie nic nie kosztuje (4% pobudek), a wykop
   nie zmienia drogi, ucieczki ani walki. Zasada z D5 „zniszczenie daje skróty i sekrety” jest spełniona tylko w połowie — są sekrety,
   nie ma skrótów. Stempel mapy w sztolni nigdy nikogo nie zasypał, bo za drużyną zwykle nikt nie idzie.
4. **Niski sufit mistrzostwa i zmienności.** Szczelina daje stały bonus (bez serii), kopanie nie ma postępu, a położenie stref, komory
   i taśmy jest stałe — po kilku przejściach 1.1 nie ma już odkrycia, tylko powtarzanie trasy.

## 4. Zasady zmian

1. **Każdy widoczny system musi móc zadziałać.** Jeśli gra pokazuje żyłę, ostrzeżenie albo stempel, to ma to znaczenie w tej strefie.
2. **Zapowiedź = wybór.** Każde ostrzeżenie daje co najmniej dwie sensowne odpowiedzi z różnym kosztem (cisza i czekanie, przygotowanie, walka).
3. **Kopanie jako narzędzie misji.** Wykop może być skrótem, ucieczką albo pułapką — zawsze obok bezpiecznej drogi (zasada Spelunky z D5).
4. **Umiejętność ponad klikanie.** Celowanie, światło i rytm przyspieszają; zwykłe młócenie dalej działa, tylko wolniej.
5. **Pomiar przed i po każdym etapie** (`session_progress.py`, sekcja „Kopanie”), bez nowych warstw, dopóki dane ich nie uzasadnią.

## 5. Etapy

| Etap | Zakres | R0 | Wielkość |
|---|---|---|---|
| **G0** | Pomiar luk + regresje w `--maptest` — **wdrożone 1.7.829** | ✓ | S |
| **G1** | Naprawa żyły i stropu (B1, B2), lepszy zapas głównej znajdźki — **wdrożone 1.7.829** | ✓ (G1b zmienia decyzję z 2026-11-14 — §7 pkt 1) | S–M |
| **G2** | Budzenie K3 jako wybór, zmienność kieszeni — **wdrożone 1.7.829** | ✓ (strojenie, istniejący wrogowie) | S–M |
| **G3** | Seria szczelin, domknięcie strefy w raporcie — **wdrożone 1.7.829** | ✓ (strojenie + UI) | S |
| **G4** | Stempel jako pułapka, pościg przy stemplu sztolni — **wdrożone 1.7.829** | wyjątek (GDD §23.3) | M |
| **G5** | Przekop-skrót i zmienne położenie stref — **częściowo** (1.3 skała z żyłą 1.7.829; zawały na drodze 1.2–1.3 1.7.830, `DIG_G5_PLAN.md`) | wyjątek (GDD §23.3) | M–L |
| **G6** | Po Gate 0: postęp kopania, ciężkie znalezisko | ✗ | — |

### G0 — pomiar (pierwszy, mały)

- Dziennik: `dig_warn` (ostrzeżenie o stropie z własnego kopania: strefa, szerokość, materiał, czy było podparte), `dig_prop_offer`
  (pasek akcji zaproponował stempel), `dig_wake` z polem `aborted` (etap 1–2 zgasł bez wyjścia — gracz przerwał),
  `mission_end.dig`: `vein` (narożniki żyły w strefie i wykopane), `done` (wszystkie cenne znajdźki wyjęte), `cracks_chain` (od G3).
- `session_progress.py`, sekcja „Kopanie”: odsetek przerwanych budzeń, zawały i stemple na kopiącą próbę, zasypani wrogowie, ruda na próbę.
- `--maptest` (regresja B1 i B2): wypisuje dla każdej strefy udział wtrąceń i najszersze możliwe przęsło; **FAIL**, gdy udział odbiega od `mix`
  o więcej niż 0,05 albo gdy strefa z materiałem o `span > 0` nie może go przekroczyć (chyba że strefa ma opcję `{"roof": false}`).
- `PLAYTEST.md` (E5 P4): pytania „Czy kopałeś? Co cię skłoniło / zniechęciło? Czy wiedziałeś, co oznacza trzeszczenie stropu?”.

**Stan G0 (1.7.829):** jak wyżej, a `--maptest` sprawdza też, że w danych mapy żadne przęsło nie siada bez kopania, pościg G4 (`CHASE`)
i że skrzynia komory nie jest punktem drogi (stoi w zamkniętej komorze). Dziennik dodatkowo: `dig_prop_knock`, `chase`, `knocked` w
`mission_end.dig`.

### G1 — naprawa obietnic (B1, B2)

**G1a — żyła i wtrącenia jako udział, nie próg.** `dig_zone.gd setup`: próg wtrąceń z percentyla szumu tej strefy (posortowane wartości,
próg = wartość na pozycji `(1 − mix) × n`), więc `mix` znaczy dokładnie „taki ułamek narożników”. Szum zostaje (ten sam u każdego peera),
żyła dalej układa się w plamy. Ponieważ dziś wtrąceń prawie nie ma nigdzie, `mix` trzeba wybrać od nowa dla każdej strefy:

| Strefa | `mix` dziś → faktycznie | Start po G1a | Po co |
|---|---|---|---|
| 1.1 głęboka (skała + żyła) | 0,3 → 0,2% | 0,22 (ok. 370 narożników ≈ 15 złomu z całej żyły) | widoczna nagroda w ścianie, geoda w żyle |
| 1.2 głęboka (żwir + ziemia) | 0,25 → 0,9% | 0,10 | grudy ziemi trzymają małe nawisy w żwirze — punkty oparcia, nie ściana |
| 1.3 głęboka (ziemia + głazy) | 0,2 → 0% | 0,12 | głazy wymagają kilofa — wybór narzędzia w ziemi |

Skutki do obsłużenia:
- miejsce geody zależy od żyły, a pule w zapisach (`[dig]` w `progress.cfg`) wskazują id znajdziek — przy wdrożeniu podbić `round`
  pul (nowe ziarno, jak po odnowieniu) zamiast migrować;
- `--digtest` na `t_dig` (sekcje 11b, K2) — sprawdzić oczekiwania ilościowe;
- toast rudy dostaje sumę i mały brzęk przy każdym złomie (dziś tylko napis) — żyła ma być nagrodą słyszalną jak w DRG.

**Stan G1a (1.7.829), pomiar `--maptest`:** 1.1 — 317 narożników żyły przy 0,22 (ok. 13 złomu z całej żyły przy `ORE_CORNERS` 24),
1.2 — 70 narożników ziemi przy 0,10, 1.3 — skała z żyłą 0,22, 138 narożników (G5 zamiast ziemi z głazami), `t_dig` skała 0,35 —
289. Pule w zapisach: `Scrap.DIG_VER` 2 (starszy zapis — `round + 1`). Przy udziale 35% pazur Łupacza utykał w żyle (siła 64 zostawiała
narożnik na 127, tuż pod progiem bryły), więc pazur bierze żyłę jak skałę (96). Domyślne `mix` materiałów znaczą teraz dosłowny udział
(żwir 0,25 = co czwarty narożnik ziemią) — wszystkie strefy kampanii podają `mix` jawnie.

**G1b — strop, który może siąść.** `dig_materials.gd span`: skała i żyła 192 → **112 px** (7 kafli), ziemia 96 → **56 px** (3,5 kafla);
`warn` bez zmian (ziemia 6 s, skała 8 s — dość, żeby się nauczyć). Skutek: galeria przez całą głęboką strefę 1.1 potrzebuje jednego stempla,
przekop krótkiej strefy z ziemi — jednego; wąski szyb i wnęki zostają bezpieczne. Do tego:
- pasek akcji proponuje stempel tylko wtedy, gdy przęsło naprawdę może przekroczyć limit (dziś `span_over` nie patrzy na `SPAN_COVER`
  ani na możliwą szerokość) — koniec fałszywych ostrzeżeń;
- pierwsze ostrzeżenie w profilu: porada „Strop trzeszczy — podeprzyj go stemplem [E] albo wyjdź spod niego” (`hints.gd`, raz na profil);
- bezpiecznik: zawał od własnego kopania ≤ 0,2 utraconego serca na próbę; jeśli więcej — najpierw dłuższy `warn`, potem szerszy `span`.

**Stan G1b (1.7.829):** limity jak wyżej, oferta stempla dopiero, gdy przęsło ma ≥ 80% limitu i może go przekroczyć (`PROP_HINT`), porada raz na profil. Przy wdrożeniu
wyszła kaskada: płaski łuk zawału był nowym przęsłem ponad limit, więc strop siadał raz za razem. Zawał zapisuje teraz łuk (`arches`,
do 12, w stanie strefy i u dołączającego), a przęsło w jego obrysie już nie siada.

**G1c — zapas głównej znajdźki.** Gdy drużyna ma wszystkie części, główna znajdźka daje dziś próbkę, a próbek prawie nikt nie używa
(`GATE0_PLAN.md` D10: 1 badanie). Zamiast próbki: pakunek 25–30 złomu (rzadki), a próbka tylko wtedy, gdy pracownia ma otwarte badanie.

### G2 — budzenie jako wybór (K3 + Łupacz)

- **Cisza się opłaca:** `WAKE_CALM` 20 → 8 s, `WAKE_DECAY` 4 → 1,5 s na cios. Po „coś drapie” przerwa ok. 14 s gasi zapowiedź — kopanie
  seriami z nasłuchiwaniem staje się realną drogą skradającego się gracza (filar ciszy z GDD), a niecierpliwy dostaje walkę.
- **Progi nie do policzenia:** `WAKE_SCRATCH / NEAR / EMERGE` z ziarna strefy i odnowienia (np. 16–24 / +6 / +4), żeby gracz słuchał,
  a nie liczył ciosy.
- **Zmienna kieszeń** (istniejący wrogowie i łup, bez nowej treści): z ziarna strefy — Łupacz (dziś), para Trzosków albo **pusta stara
  wnęka górnicza** z pakunkiem lub baterią (drapanie okazuje się szczurem — chwila ulgi i nagroda za odwagę). Proporcje startowe 50 / 30 / 20.
- **Komora** zostaje, ale jej zawartość też z ziarna: gniazdo ćm albo cisza ze skrzynką (dziś 23 / 23 razy ten sam rój).
- Cel G2 w dzienniku: przerwane zapowiedzi 20–40% (dziś 0%), wyjście Łupacza ≤ 70% kopiących prób, trafienia Łupacza w graczy bez spadku.

**Stan G2 (1.7.829):** `WAKE_CALM` 8 s, `WAKE_DECAY` 1,5 s, progi 16–24 / +6 / +4, kieszeń 50 / 30 / 20 (pusta wnęka: 12–20 złomu
i napis „Tylko szczury”), komora 60 / 40 (gniazdo ćm albo cisza ze skrzynią zapasów).
Od 1.7.880 kieszeń losuje się przy każdym podejściu (sól `wake_salt`: wczytanie mapy, wipe, nowa misja), a nie tylko przy odnowieniu puli — na 1.1 nowa postać dostawała tam zawsze Trzoski. Dopóki postać hosta nie zna wroga strefy (bestiariusz), kieszeń to on.
Od 1.7.881 komora przy pierwszej puli strefy (odnowienie 0) to zawsze gniazdo ćm, dalej 60 / 40 z ziarna — pula nie odnawiała się w żadnym dzienniku, więc na 1.1 każda postać miała na zawsze cichą skrzynię. Komora zostaje bez soli podejścia: skrzynię i ćmy buduje z mapą każdy peer.

### G3 — mistrzostwo i domknięcie

- **Seria szczelin (Rust):** kolejne trafienia w szczelinę: kęs ×2 → ×2,5 → ×3 (strop serii), hałas ×0,5; pudło albo cios obok zeruje
  serię. Dźwięk ciosu w serii o pół tonu wyżej na stopień, krótki błysk okruchów — rytm, który czuć bez HUD. Dziennik `cracks_chain`.
- **Domknięcie strefy:** po wyjęciu ostatniej cennej znajdźki napis „Strefa wybrana” i znak KOP na rzucie mapy gaśnie z krótkim akcentem
  (dziś znika bez słowa). Raport po akcji: wiersz „Strefa wydobycia 1.1 — 4/6 · taśma ✓ · geoda ✓ · ruda 9” (`RESULTS_PLAN.md`).
- **Żwir 1.2** (mediana 90 ciosów; 107 spadających brył w dziennikach): porada „Podkop żwir od dołu — osypisko samo odsłoni to, co w nim
  leży” — fizyka już to robi, gracz o tym nie wie. Jeśli po poradzie mediana ciosów nie spadnie poniżej 60 — przejrzeć rozmiar strefy w G5.

**Stan G3 (1.7.829):** seria liczy trafienia w szczelinę z przerwą ≤ 4 s; od drugiego stopnia jaśniejsze okruchy. „Cenna” znajdźka to
każda poza amunicją i drobnicą; zniszczona taśma nie blokuje kompletu, ale wiersz raportu pokazuje „taśma zniszczona”.

### G4 — stempel jako narzędzie i pułapka

Dwa systemy stempli mają dziś odwrotną logikę (stempel mapy się łamie, stempel gracza się stawia) i nie spotykają się. Po G1b strop
ma znaczenie, więc można je połączyć:

- **Wybicie własnego stempla** (wyjątek R0 — nowa mechanika): stempel gracza w strefie łamie cios kilofem, strzał albo wybuch (jak materiał
  `support` stempla mapy); po `CAVE_DELAY` 0,8 s przęsło siada, jeśli bez stempla przekracza limit. Zawał już dziś zabija zwykłych wrogów
  i zrywa płytę Łupaczowi. Powstaje plan na K3: „podeprzyj galerię, odejdź, gdy wyjdzie — wybij stempel”, a w ucieczce: zasyp wykop za sobą.
- **Dwie osoby przy stemplu** (R0 ✓, strojenie): drugi gracz trzymający [E] przy tym samym stemplu przyspiesza klinowanie ×1,6
  (`_tick_prop_work` liczy dziś tylko pierwszego) — wspólna robota pod trzeszczącym stropem to dobry moment co-op.
- **Stempel sztolni 1.1 ma po co pęknąć** (R0 ✓, strojenie mapy i dyrektora): 5 złamań, 0 zasypanych. W drodze powrotnej po finale dyrektor
  wypuszcza grupę z sali przez sztolnię, gdy drużyna mija stempel (`director.gd` `spawn_at`, istniejący wrogowie), a zawał pokazuje
  „Zasypani: N”. Cel: wrogowie zasypani w ≥ 50% złamań.

**Stan G4 (1.7.829):** stempel gracza ma ciało celu (grupa `shootables`, warstwa `Combat.LAYER_SUPPORT`, `Combat.in_cone` dla ciosów)
z materiałem `support` (80 HP). Cios stojąc przy samym stemplu kopie ścianę, nie stempel (inaczej gracz wybijałby go przy dalszym
kopaniu), maczeta go nie łamie, kilof z boku wybija dwoma ciosami. Przęsło po wybiciu albo przewróceniu wybuchem dostaje 0,8 s
ostrzeżenia (`KNOCK_WARN`) zamiast `warn` materiału. Napis „Zasypani: N” dla graczy do 640 px — przy zawale strefy i stempla mapy.
Pościg 1.1: `CHASE` w `z1_m1.gd` — po finale, gdy gracz minie stempel sztolni (kol. 144) w stronę wyjścia, z kol. 184 ruszają
3 Trzoski (`Director.spawn_at`), raz na finał.

### G5 — lokalizacje (wyjątek R0 — zmiany treści map)

Granice wyjątku (GDD §23.3): tylko dane map kampanii (`DIG_ZONES`, kafle skały wokół stref) i istniejąca oprawa wejść stref
(`DIG_ENTRANCE_PLAN.md`); bez nowych modeli, wrogów i map; na każdej mapie zostaje bezpieczna droga do celu i wyjścia bez kopania
(`--maptest`).

- **Przekop-skrót:** na każdej mapie jedna strefa łączy dwie przestrzenie (np. 1.1: dolna galeria ↔ sztolnia odwadniająca; 1.2: piwnica ↔
  tunel drezyny; 1.3: izba pod tartakiem ↔ pierwsza podziemna sala). Na starcie strefa jest bryłą, więc żadna trasa przez nią nie biegnie
  (`--maptest` bez zmian), a przekopanie daje krótszy powrót albo obejście Stalkera kosztem hałasu. Wtedy hałas kopania naprawdę kosztuje,
  bo strefa leży między wrogami, a nie w ślepym końcu.
- **Zmienne położenie głębokiej strefy:** mapa definiuje 2 miejsca, aktywne wybiera `Scrap.dig_round` (drugie to zwykła skała). Komora
  i taśma też z ziarna w obrębie strefy, nie ze stałych współrzędnych. Po odnowieniu puli gracz znów szuka, a nie powtarza trasę.
- **1.3:** głęboka strefa 4 × 9 z ziemi (0 znajdziek w jedynej kopiącej próbie) — poszerzyć do ≥ 6 kafli albo zamienić na skałę z żyłą,
  żeby trzecia mapa miała najlepsze kopanie, a nie najsłabsze.

**Stan G5 (1.7.829) — częściowo.** Wdrożone: głęboka strefa 1.3 ze skały z żyłą (`mix` 0,22, `{"roof": false}`). Poszerzyć się jej nie
da: od wschodu kończy się mapa, od zachodu sala. Odłożone, bo każde wymaga projektu poziomu i oceny w oknie (`shot_dig_entrances.sh`
z `override.cfg` QA), a nie samych danych:
- 1.1 przekop: dolna galeria, sala i szyb serwisowy są już połączone; strefa sięgająca sztolni zrobiłaby z podłogi sali grunt do kopania,
  a taśma (najdalej od wejścia) leżałaby tuż pod nią;
- 1.2 przekop: strefa żwiru nad komorą drezyny — przedłużona w dół osypałaby się na starcie;
- 1.3 przekop: pierwsza sala i izba pod tartakiem dzieli ok. 165 kolumn;
- dwa miejsca głębokiej strefy i komora / taśma z ziarna: drugie miejsce na każdej mapie to nowe kafle skały, wejście i oprawa — do
  zaprojektowania razem z przekopami.

**Stan G5 (1.7.830).** Projekt poziomów i pomiar tras: `DIG_G5_PLAN.md`. Przekop-skrót zastąpił **zawał na drodze** (opcja strefy
`{"plug": true}`, wariant A — z objazdem bez kopania): 1.3 — ziemia w chodniku między szybem 1 a salą 2 i zasypany szyb ze startu do sali 1;
1.2 — zasypany właz w piwnicy do tunelu drezyny; 1.1 bez zawału. Drugie miejsce głębokiej strefy (P4) — po E6.

**Stan G5 (1.7.883).** Głęboka strefa 1.3 (skała z żyłą, 3 kafle głębi wszerz) dostała geodę: `_plan_geode` przy braku pełnego
odstępu FIND_SPACING schodzi do 2, a potem 1 kafla (jak taśma). Geoda jest w 40 / 40 odnowieniach puli na 1.1 i 1.3 (`--maptest`;
na 1.1 wcześniej 35 / 40, przy odnowieniu 0 to samo miejsce).

### G6 — po Gate 0 (tylko z danymi z E6)

- **Postęp kopania:** część do kilofa w warsztacie (np. „hartowane ostrze”: −25% ciosów, szczelina widoczna dalej). Najsilniejszy znany
  hak gatunku (SteamWorld Dig) — ale to nowa część, więc po zdjęciu R0.
- **Ciężkie znalezisko** (`DIG_LOOT_PLAN.md` decyzja 6) — tylko jeśli G1–G3 nie podniosą kopania u testerów.
- **`MINING_PLAN.md` (kopalnia FPP z wokseli) — zrobione 2026-12-09 (decyzja 4):** plan „zatwierdzony” 2026-10-18, Etap 0 nigdy nie ruszył,
  a wymaga wyjątku od symulacji 2D i dużej pracy wydajnościowej w czasie, gdy E3 walczy o płynność. Strefy D5 dały w 2.5D rdzeń tej
  fantazji i działają w co-op. Przeniesiony do `docs/plans/MINING_PLAN.md` ze statusem „odłożony”; jego pomysły (sektory z kartami, łuki,
  lampy, wagonik) to bank pomysłów dla Strefy III „Kopalnia Kości” w 2.5D.

## 6. Karta celów kopania

| Miara | Teraz | Cel | Po etapie |
|---|---|---|---|
| Ruda na kopiącą próbę w głębokiej strefie 1.1 | 0 | 6–12 złomu | G1a |
| Zawały od własnego kopania / kopiącą próbę | 0 | 0,2–0,5 (≥ 1 stempel na próbę) | G1b |
| Utracone serca od zawału / próbę | 0 | ≤ 0,2 | G1b (bezpiecznik) |
| Przerwane zapowiedzi K3 | 0% | 20–40% | G2 |
| Wyjście wroga z kieszeni / kopiącą próbę | 100% | ≤ 70% | G2 |
| Wrogowie zasypani przy złamaniu stempla sztolni | 0 / 5 | ≥ 50% złamań | G4 |
| Próby z kopaniem (1.1, nowi gracze) | 55% (autor) | ≥ 40% | E6 |
| Złom na minutę kopania vs. na minutę misji | — | ≥ 1,0× | G0–G3 |
| Odpowiedź „kopanie było przyjemne” (playtest) | — | ≥ 3 / 5 testerów | E6 |

## 7. Decyzje (przyjęte 2026-12-09)

1. **Progi zawału (G1b):** `DIG_LOOT_PLAN.md` zapisał 2026-11-14 „progi zawału zostają”, a przy tych progach zawał z kopania jest
   niemożliwy. **Przyjęte: obniżyć** (`span` skała / żyła 112 px, ziemia 56 px) i pokazywać ofertę stempla tylko pod przęsłem, które może
   siąść. Odrzucone: zostawić progi i usunąć ofertę.
2. **Żyła (G1a):** **przyjęte: udział wtrąceń jako percentyl szumu strefy**, przy wdrożeniu podbicie `round` pul w zapisach (nowe ziarno
   zamiast migracji). Odrzucone: ręczne pasma żyły w `DIG_ZONES`.
3. **G4 i G5:** **wchodzą teraz jako wyjątek od R0** (decyzja autora), z wpisem w GDD §23.3 „Wyjątki od zamrożenia R0”. Granice wyjątku:
   istniejący wrogowie, modele i oprawa; tylko mapy kampanii 1.1–1.3; bezpieczna droga bez kopania na każdej mapie; ocena w playteście E6.
4. **`MINING_PLAN.md`:** **przyjęte: odłożony**, przeniesiony do `docs/plans/`.

## 8. Kolejność

```
G0 (pomiar) ──► G1a + G1b + G1c (jeden PR „obietnice”) ──► G2 ──► G3 ──► G4 ──► G5 (mapy, PR na mapę) ──► playtest E6 ──► G6 wg danych
```

G4 stoi po G1b (bez stropu, który może siąść, wybicie stempla nic nie robi) i przed G5 (przekop-skrót korzysta z zawału za sobą).
G5 idzie mapa po mapie (1.1, 1.2, 1.3), każda z `--maptest` (objazd, anty-pułapka, droga bez kopania) i zrzutami wejść
(`shot_dig_entrances.sh`). Cała seria powinna wejść przed E6, żeby playtest oceniał kopanie już po zmianach — inaczej G4 / G5 czekają
na następny playtest, a wyjątek w §23.3 dostaje dopisek.

Każdy PR z wersją, wierszem `CHANGELOG.md`, opisem w GDD (Łupacz, strefy, stemple) i testami: `--digtest` (żyła, strop, budzenie,
seria szczelin, wybicie stempla), `--maptest` (udział wtrąceń, możliwe przęsła, przekopy), `--destructiontest` (stempel sztolni),
`test_net_session.sh` (stempel, wybicie i zawał u klienta i dołączającego).

1.7.829 złożył G0–G4 i część G5 w jeden PR (decyzja autora: „implementuj kompleksowo”), więc wyjątek w §23.3 ma dopisek o zakresie.
