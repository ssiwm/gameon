# Rozłożona broń — detale przy czyszczeniu i ulepszeniach

**Stan (2026-12-24):** E0 (usterki stołu konserwacji i ławy) i E1 (pilot na P-83) wdrożone w 1.7.980; pilot przyjęty przez autora 2026-12-23.
Z E2 gotowe M-83 (1.7.983), SPREAD-12 (1.7.985), PELLET-8 (1.7.992), WRATH-4 (1.7.996), FALCON-6 (1.7.999, w grze jeszcze zablokowany), SPECTER-1 (1.7.1004), LR-7 (1.7.1007), HKM-9 (1.7.1035) i SINEW-6 (1.7.1041, w grze jeszcze zablokowany) — to cała broń palna. Trzy decyzje autora z 2026-12-22 w §2. Propozycja z wizualizacją: `reports/rozlozona-bron-2026-12-22/`.
Kontynuuje `SERVICE_WORK_PLAN.md` i zmienia dwie jego decyzje: ujęcie pracy (D1) i brak napisów w kadrze (D3).

Zmienia się **tylko prezentacja**: `Profile.clean_time`, `clean_cap`, koszty, wynik, moment zapisu i rozstrzyganie w sesji zostają. Koledzy
widzą na stole to samo co dotąd (`clean_table.gd`, `mount_table.gd`); rozłożoną broń widzi gracz, który przy niej pracuje.

## 1. Diagnoza (1.7.970)

| # | Fakt | Skutek |
|---|---|---|
| R1 | W ujęciu pracy broń rozpadała się na cztery bryły modelu (korpus, zamek, lufa, magazynek) na płótnie, widziane z 3/4 | Nie widać mechanizmu; P-83 zajmowała ok. 1/5 szerokości ekranu |
| R2 | Korpus po rozbiórce stał na samym chwycie | Wyglądał, jakby wisiał nad stołem |
| R3 | Lampa stanowiska po zbliżeniu miała zawsze pełną moc: `_sync_dormant` (`view3d.gd`) co klatkę przywracał jasność, którą gasił najazd | Przepalona stal i drewno |
| R4 | Bursztynowa gradacja kryjówki (`horror_fx.gd`, jasne tony ×1,18 / 1 / 0,78) i poświata ekranu | Stal z bliska wygląda jak mosiądz, drobne części mają aureolę |
| R5 | Modele broni to zewnętrzne bryły z jednej siatki — nie ma w nich iglicy, sprężyn ani zaczepu | Prawdziwą rozbiórkę trzeba wymodelować dla każdej broni |

## 2. Decyzje (2026-12-22)

| # | Decyzja |
|---|---|
| D1 | Widok z boku na broń rozłożoną w rzędach wzdłuż osi lufy zastępuje ujęcie 3/4 całego stołu |
| D2 | Nazwy części domyślnie włączone, [V] je chowa (część w robocie zostaje podpisana) |
| D3 | Najpierw usterki (E0) i pilot na P-83 (E1), potem ocena w grze |

## 3. Etapy

### E0 — usterki (1.7.980)

Korpus leży na boku na płótnie, `_sync_dormant` nie nadpisuje przygaszenia lampy, jasność stołu i ławy dobrana na nowo, tekstury 4K broni ze
stanowiska wczytywane w tle (`near_gun.gd`).

### E1 — pilot P-83 (1.7.980)

- **Części:** `tools/gun_strip.py` tnie model gry na zewnętrzne bryły (z jego teksturami) i dorabia wnętrze z brył z kodu: 31 części
  (z nabojem i szkieletem), do tego lufa wyborowa i długa oraz cztery narzędzia. Wynik: `art/char3d/strip/gunstrip_p64.glb` (97 tys. trójkątów, 3,3 MB,
  bez tekstur — drobne części mają materiały z kodu) i `gunstrip_p64.json` (układ w milimetrach, kolejność, podpisy, kadry, czynności).
- **Logika** `strip_job.gd` — funkcja postępu 0..1 jak `clean_job.gd`: rozbiórka, wycior → lufa, szczotka → zamek, szmatka → szkielet i magazynek,
  szczotka → sprężyna, olej, składanie, próba zamka. Od 5,9 s pełna rozbiórka, krócej cztery zespoły, poniżej 3 s dwie czynności.
- **Obraz** `strip_view.gd` — węzeł nad stanowiskiem: broń wyjeżdża ze stołu przed kamerę (kąt 14°, prawie bez skrótu), własne lampy
  i świecące ekrany (`AreaLight3D`) tylko dla części, za nimi przyciemniony i rozmyty warsztat. Nagar schodzi z części nad którą pracuje narzędzie.
  Na czas widoku gradacja kryjówki przechodzi w neutralną, a poświata ekranu spada do 1/5 (`HorrorFx.work`).
- **Podpisy** `stations/strip_labels.gd` — nazwy, zużycie lufy i sprężyn, przy wymianie skutek nowej lufy.
- **Oględziny** — [C] na karcie konserwacji: wybór części myszą albo strzałkami, przeciąganie obraca, [ENTER] / kółko przybliża.
- **Wymiana lufy** na ławie: zamek w górę, sprężyna w bok, stara i nowa lufa obok siebie. Inne części P-83 montuje dotychczasowa animacja.
- **Części z montażu:** przedłużka, tłumik i kolba grają swoimi modelami; lufa wyborowa ma teraz bryłę także w podglądzie na filcu.
- **„Ogranicz efekty”:** cięcie do rozłożonej i złożonej broni, bez narzędzi i ruchu części.
- Broń bez pliku `gunstrip_*` zachowuje się jak dotąd.

Test: `tools/test_strip_view.gd` (kadr i podpisy w 16:9, 16:10, 21:9 i 4:3, EN / PL, wszystkie zestawy części, przerwanie, wymiana, oględziny).

**Koszt** (RTX 3080, 1080p, komputer obciążony innymi zadaniami): +1,4 ms GPU przy rozłożonej broni; pierwsze otwarcie karty z P-83 — jedna klatka ok. 0,1 s
więcej (kompilacja materiałów) i jedna ok. 70 ms przy pierwszym starcie czyszczenia. Samo otwarcie karty przycina na ok. 0,5 s także bez tego widoku.
Odbicia dają ekrany `AreaLight3D`, nie sonda odbić: jej pierwszy przebieg kompilował dodatkowy wariant każdego materiału (potoki powierzchni przy otwarciu
widoku 195 → 287, potem przy wczytaniu 1.1 +298 zamiast +220). Z ekranami: 190 → 190 i +220, czyli tyle co bez widoku.

### E2 — M-83 (1.7.983)

- **Części:** 46 w broni fabrycznej, do tego lufa krótka i RPK z dwójnogiem (każda z łożem, nakładką i rurą gazową) oraz kolba AKMS. Z modeli gry są
  bryły zewnętrzne; suwadło, zamek, sprężyny, zespół spustowy, wnętrze komory, koryto łoża i wargi magazynka — z kodu.
  `gunstrip_m83.glb`: 229 tys. trójkątów, 8,1 MB, w jednym zestawie części na ekranie poniżej 180 tys.
- **Warianty:** skóra lufy i kolby z `gunpart_m83_*.glb`, wczytywana dopiero przy tym montażu; magazynki i urządzenia wylotowe grają swoimi modelami.
- **Kadr:** układ ma ok. 1,1 m szerokości, więc broń stoi pomniejszona (`strip_view.gd` `_sc`) — oko, lampy i ostrość te same co przy P-83. Przybliżenie
  nie schodzi oka poniżej 0,40 m od części, dalej zwęża kąt.
- **Wymiana lufy:** schodzi cały przód broni, stary i nowy zestaw jeden nad drugim, urządzenie wylotowe czeka z boku i wchodzi na nowy wylot.

### E2 — SPREAD-12 (1.7.985)

- **Części:** 46 w broni fabrycznej, do tego lufa obcięta i z dławikiem (każda z łożem, nakładką, rurą gazową i nasadą), większy bęben i magazynek na 8.
  Bęben rozkłada się na korpus, pokrywę, koło, sprężynę, oś, kluczyk i donośnik; zamek 12 ga, zaczep zamka i nabój 12/70 z kodu.
  `gunstrip_spread12.glb`: 260 tys. trójkątów, 8,9 MB, w jednym zestawie części na ekranie poniżej 190 tys.
- **Rodzina AK:** suwadło, sprężyna, zespół spustowy, okucia drewna i zatrzask magazynka wspólne z M-83 — `gun_strip_ak.py`.
- **Krótka rozbiórka:** bęben schodzi w całości, obrócony tarczą do gracza; zespół części obraca się razem ze swoją częścią główną.
- **Drewno:** `tone` w układzie przygasza skórę części, bo jasna okładzina w lampach widoku była prześwietlona.
- **Koszt:** jak M-83 (pomiar na przemian w jednym oknie, 1080p: 21–22 ms na klatkę i ok. 6 ms GPU obu broni przy procesorze zajętym innymi zadaniami).

### E2 — PELLET-8 (1.7.992)

- **Części:** 44 w broni fabrycznej, do tego długa lufa, przedłużka magazynka, ładownica na 5 naboi, amortyzowana stopka i przerywacz ognia ciągłego.
  Z modelu gry są kolba, komora, osłona lufy, czółenko, ładownica, przyrządy i płyta spustowa; zamek z suwakiem i blokiem ryglowym, listwy
  czółenka, rura ze sprężyną, podajnik, zatrzaski i zespół spustowy — z kodu.
  `gunstrip_srut8.glb`: 219 tys. trójkątów, 8,2 MB, w jednym zestawie części na ekranie poniżej 190 tys.
- **Naprawa bryły:** prawy bok komory pod ładownicą był w modelu gry płaską łatą, a zamek i podajnik były namalowane. Bok jest odbiciem lewego,
  okno wyrzutowe i otwór ładowania są wycięte na wylot, a wgniecenia osłony lufy zamienione na okrągłe otwory.
- **Wymiana lufy** (`kind` „tube”): nakrętka magazynka schodzi na bok, lufa wychodzi z obejmą do przodu, stara odjeżdża w górę (pod nią jest rura).
- **Próba zamka:** cały ruch czółenka w tył i w przód z nagraniem pompki (`check` w `action`).

### E2 — WRATH-4 (1.7.996)

- **Części:** 53 w broni fabrycznej (43 podpisy: granaty i kołki mają wspólne), do tego skrócona rura, szybkoładowacz i dwa rodzaje głowic.
  Z modelu gry są kolba, komora, bęben, rama, lufa, chwyty, kolimator i kabłąk; oś, sprężyna i koło zapadkowe bębna, szyna, bateria, zespół
  spustowy, iglica, rygiel i granaty — z kodu. `gunstrip_gniew4.glb`: 241 tys. trójkątów, 8,0 MB, w jednym zestawie na ekranie poniżej 195 tys.
- **Cięcie:** model jest jedną zamkniętą powłoką, więc części powstają działaniami na bryłach (`take`, `carve` w `gun_strip_gniew4.py`), a nie
  podziałem płaszczyznami. Bęben ma w modelu siedem nierównych żłobków; poszycie z dwóch najlepszych powtarza się co 60 stopni nad sześcioma komorami.
- **Pułapka:** `materials.clear()` w Blenderze zeruje numery materiałów ścian. Wycięte wnętrza dostawały teksturę modelu z zerowym UV (czarne albo
  brązowe plamy); `export` przerywa teraz, gdy takich ścian jest więcej niż 25 mm².
- **Próba mechanizmu:** `action.spin` obraca bęben z granatami o komorę, `action.cock` odwodzi i spuszcza kurek.
- **Wymiana lufy** (`kind` „screw”): chwyt przedni i jego śruba na bok, lufa wykręca się z ramy, stara odjeżdża w górę.

### E2 — FALCON-6 (1.7.999)

- **Dostępność:** broń jest w `Scrap.LATER` (`scrap.gd`), więc `is_unlocked` jest fałszem i stół konserwacji jej nie pokazuje. Widok czeka na strefę,
  która ją odblokuje. Do zrzutów QA blokadę zdejmuje się tylko w procesie skryptu, nigdy w `scrap.gd`.
- **Części:** 58 w broni fabrycznej, do tego długa taśma, ostra głowica (siedem brył) i potrójna salwa. Z modelu gry są kolba, komora, łoże, noktowizor
  z montażem, dwójnóg, dysza i bęben; wnętrze noktowizora, mechanizm, lufa, wnętrze bębna, taśma i rakieta — z kodu.
  `gunstrip_sokol6.glb`: 260 tys. trójkątów, 9,1 MB.
- **Cięcie:** `gun_strip_solid.py` ma działania na bryłach wydzielone z WRATH-4 i `unwall`, które usuwa ściany działowe wewnątrz modelu z Meshy —
  bez tego zszyta powłoka nie jest zamknięta i pierwsze cięcie ją psuje.
- **Pułapki:** wypiek nie ma wnętrza bębna, więc po zdjęciu pokrywy widać było tło; dno, ściana i prowadnica taśmy są wkładką z kodu. Soczewka
  potrzebuje wyraźnej wypukłości i strony zwróconej do kamery — płaska jest czarna albo cała biała.
- **Wymiana lufy:** nie ma. Gniazda tej broni to zasilanie, celownik i mechanizm.

### E2 — SPECTER-1 (1.7.1004)

- **Części:** 67 w broni fabrycznej, do tego duża bateria, siedem szybkich uzwojeń, rura z hartowanymi szynami i kondensator przeładowania. Z modelu gry
  są kolba, komora, pokrywa, tarcza, nakrętka wylotu, łoże, wiązka przewodów, uzwojenia i koryto baterii; rura z tekstolitu, szyny, blok zamkowy,
  dosyłacz, łódka z pociskami, elektronika i osiem kondensatorów — z kodu. `gunstrip_widmo1.glb`: 197 tys. trójkątów, 7,7 MB.
- **Dostępność:** broń jest trofeum za misję `z1_b1` (`Scrap.REWARDS`), więc QA musi ustawić trofeum, zanim otworzy stół.
- **Cięcie:** korpus, uzwojenia i bateria to trzy osobne zamknięte powłoki — tnie się je osobno, każde uzwojenie jako blok wzdłuż rury. Rura modelu jest
  wycięta razem ze środkiem uzwojeń, a na jej miejsce wchodzi bryła z kodu.
- **Wymiana lufy** (`kind` „coil”): nakrętka i tarcza schodzą na bok, uzwojenia zjeżdżają z rury po kolei od wylotu i stają w rzędzie, stara rura wychodzi
  z komory, nowa wchodzi, a uzwojenia wracają od strony zamka. Czasy są w `SWAP_TIMES` i `SLIP` w `strip_view.gd`.
- **Pułapki:** miedź o pełnym połysku świeci w lampach widoku jak rozżarzona — szyny mają materiał `busbar`, a `copper` zostaje dla drutu.
  Język spustowy z modelu ma dziury i zadzior, więc jest z kodu.

### E2 — LR-7 (1.7.1007)

- **Części:** 57 w broni fabrycznej (66 brył w pliku razem z wariantami). Z modelu gry są kolba, komora, łoże, radiator, uchwyt przedni, stożek wylotu, celownik
  z montażem i ogniwo; z kodu jest układ optyczny jak w dalmierzach rubinowych z epoki — pręt, lampa ksenonowa, złocony odbłyśnik, zwierciadła, pryzmat
  przesłony na suwadle, rura lasera, soczewki — oraz elektronika: kondensatory, dławik, przetwornica, płytka, zapłonnik piezo i wiązka.
  Zespół spustowy, żerdź i zaczep daje `gun_strip_ak.py`. `gunstrip_lr7.glb`: 225 tys. trójkątów, 7,8 MB.
- **Wymiana na ławie:** LR-7 nie ma wymiennej lufy, ma soczewki w gnieździe wylotu. `SWAP_SLOT` w `strip_view.gd` mówi, które gniazdo gra w tym widoku
  (domyślnie lufa), a `swap.part` w układzie — która część wychodzi i wchodzi (tu stożek `cone`, `kind` „screw”).
- **Warianty:** soczewka skupiająca i rozpraszacz (własny stożek i soczewka), duże ogniwo z osłoną, celami i kablem, dławik po podkręceniu.
- **Podpisy:** układanie nazw kosztowało przy tylu częściach 26 ms na klatkę procesora, bo każda linia sprawdzała się z każdą. `strip_labels.gd` pomija teraz
  podpisy bez linii i odrzuca pary po prostokątach — wynik ten sam, 4,7 ms (M-83 z 17–19 na 3,3 ms).
- **Pułapki:** model ma luźne płatki na krawędziach z trzema ścianami, przez które działania na bryłach zwracają puste wyniki — `flaps()` w `gun_strip_solid.py`
  usuwa je przed `close`. Małe resztki po cięciach przesuwają środek części, więc każda ma własny próg `shed`.

### E2 — HKM-9 (1.7.1035)

- **Części:** 54 w broni fabrycznej (64 bryły w pliku razem z wariantami). Z modelu gry są kolba, chwyt, komora z pokrywą, osłona termiczna, dysza, uchwyt
  z trzema nabojami, obejmy, zbiornik z pokrywą, zawór i manometr; z kodu jest cała droga paliwa — butla z gazem, rurka syfonowa z koszem, zawór zwrotny,
  wrzeciono, przewód, gniazdo z iglicą na suwadle, rura, wtryskiwacz, zawirowywacz i siatka ogniowa — oraz mechanizm manometru i mieszalnik dodatku.
  Zespół spustowy, żerdź i zaczep daje `gun_strip_ak.py`. `gunstrip_hkm9.glb`: 201 tys. trójkątów, 6,9 MB.
- **Wymiana na ławie:** dysza w gnieździe wylotu (`SWAP_SLOT`, `swap.part` = `nozzle`), tak jak stożek LR-7.
- **Warianty:** długa dysza z większą siatką, dysza żelowa z płytką dozującą, duży zbiornik z pokrywą, uszczelką i obejmami, mieszalnik na dwie ampuły.
- **Pułapki:** import Godota czyta końcówki nazw brył — `valve_wheel` stało się kołem pojazdu i część zniknęła (test: „bryła …”), stąd `valve_knob`.
  Powierzchnie, które w modelu gry są zlane z sąsiednią częścią (spód dyszy i nabój, wierzch manometru i osłona), zasłania czysty wycinek tej samej części
  obrócony wokół osi: `sector` i `reskin` w `gun_strip_hkm9.py`.

### E2 — SINEW-6 (1.7.1041)

- **Części:** 51 w broni fabrycznej (56 brył w pliku razem z wariantami). Z modelu gry są belka, głowica, kolba ze stopką, chwyt, gniazdo i lotki bełtu, kabłąk prowadzący,
  obudowa i kabłąk spustu, druty cięgien, bęben, stopa i korba kołowrotka oraz grot; z kodu są szyna, trzon bełtu, cięgna z wiązaniami, mechanizm (blachy, zaczep z rolką,
  spust, sprężyny, bezpiecznik z zatrzaskiem), hamulec i zapadka kołowrotka, linka z krętlikiem, śruby i kołki. `gunstrip_ciegno6.glb`: 176 tys. trójkątów, 6,0 MB.
- **Lufy nie ma:** gniazdo „lufa” zużywa szynę bełtu (`barrel`), a „sprężyny” — cięgna. Przy próbie mechanizmu bełt wysuwa się do przodu i wraca na zaczep (`action.forward`).
- **Wymiana na ławie:** grot w gnieździe specjalnym (`SWAP_SLOT`, `swap.part` = `tip`); kadr pokazuje sam przód broni, belka wychodzi z niego w lewo.
- **Warianty:** grot z hakami, podwójne cięgno, drugi bełt z dwoma zaciskami (części dodane, `base` puste).
- **Oględziny:** część niemal na cały układ (bełt, belka, szyna) też się przybliża, a przy drugiej sztuce z pary podpis idzie za nią — dotyczy wszystkich broni.
- **Pułapki:** cięgna w modelu gry są zlane z belką i zostawiły na niej swój kolor. `reskin` w `gun_strip_ciegno6.py` przenosi na te miejsca teksturę z czystego odcinka
  belki, odbijanego wzdłuż broni. Cienka blacha z otworami musi być cieniowana płasko (`flat`).
- **Odblokowanie:** broń jest w `Scrap.LATER`, więc na razie widać ją tylko w testach.

### E3 — broń biała: maczeta (1.7.1044)

- **Decyzje autora (2026-12-24):** ostrzenie zostaje przy szlifierce obok tokarki, zmienia się sam obraz; pełna rozbiórka tylko poniżej 50% ostrza (od 6 s),
  przy lżejszym stępieniu zbliżenie na krawędź złożonej broni; najpierw maczeta, kilof w osobnym PR. Czas, koszt i wynik bez zmian.
- **Części:** 13 w broni fabrycznej — głownia z trzpieniem, jelec, dwie okładziny, dwie przekładki, wkładka trzpienia, trzy nity i trzy nakrętki; w pliku 29 brył z wariantami.
  Z modelu gry są głownia, jelec i rękojeść (rozcięta wzdłuż na okładziny), reszta z kodu. `gunstrip_maczeta.glb`: 96 tys. trójkątów, 3,0 MB.
- **Krawędź** (`strip_blade.gd`): shader głowni liczy odległość od krawędzi z tablicy `edge` układu. Szczerby są dziurami w sylwetce i rosną ze stępieniem; tarcza zostawia
  grubą fazę, osełka ją wygładza. Wszystko zależy od postępu czynności, więc przerwanie i dołączenie w połowie nie mają stanu.
- **Widok przy szlifierce** (`station_state3d.gd` `_tick_lathe_strip`): tylko u ostrzącego; koledzy widzą ostrze przy tarczy jak dotąd. Silnik rusza przed zetknięciem z tarczą.
- **Wymiana na ławie w trzech gniazdach** (`swaps` układu): rękojeść i głownia („hilt”), a „Honed edge” robi pilnik na tej samej głowni („edge”).
- **Pola układu:** `core` (część, która zostaje na miejscu), `whole` (krótka czynność bez rozbiórki), `follow` (kadr jedzie za narzędziem), `split` (udział tarczy i osełki),
  `field_ends`, `edge`, `wheel` (promień tarczy), `finish` (część z montażu bez bryły → narzędzie), `tool_sounds`.
- **Pułapki:** import Godota gubi węzeł z końcówką `_wheel` (koło pojazdu), stąd narzędzie `disc`. Faza odchylona w dół odbija ciemny dół kadru i jest czarna, dlatego normalna
  idzie ku lampie. Płaskie części z otworami potrzebują normalnych ważonych polem (`even`).

### E4 — broń biała: kilof (1.7.1056)

- **Części:** 5 — trzonek z czopem i rzazem, głowica, klin drewniany, dwa kliny stalowe; w pliku 15 brył (każda głowica ma własny koniec trzonka i kliny).
  Z modelu gry są trzonek i głowice, czop, oko i kliny z kodu. `gunstrip_kilof.glb`: 120 tys. trójkątów, 3,2 MB.
- **Szpice** (`strip_tip.gd`, następca `strip_blade.gd`): stępienie spłaszcza czubek w siatce (shader wierzchołków), szlif zaczyna się od nasady szpica i dochodzi do czubka.
  Dwa szpice robi się bez przestawiania tarczy: głowica (w zbliżeniu cały kilof) obraca się o pół obrotu wokół trzonka. Ostrzenie poniżej 3 s pokazuje jeden szpic.
- **Wymiana głowicy** („wedge”, `_pose_wedge`): model głowicy z Meshy ma w sobie kawałek trzonka przed okiem i za okiem, a w każdej głowicy inny. To drewno przeszło do trzonka,
  więc odmiany trzonka zamieniają się dokładnie wtedy, gdy oko nowej głowicy zakrywa oba końce (`ends` układu).
- **Pola układu:** `ends` (fazy pełnej rozbiórki, gdy części jest mało), `edge` z `tip` / `tips` / `rows` (obrys szpica od czubka), `aim` (miejsce, do którego dochodzi kreska podpisu).

### E5 — pozostałe gniazda na ławie (1.7.1057)

- **Zakres:** 17 gniazd w dziewięciu broniach — M-83 i P-83 (magazynek, wylot, kolba), SPREAD-12 (magazynek, wylot), PELLET-8 (magazynek, ładownica), FALCON-6 (magazynek,
  celownik, dysza), LR-7, HKM-9, SPECTER-1 i SINEW-6 (magazynek). Ostatnie dziesięć modułów (`action` PELLET-8, LR-7, HKM-9, SPECTER-1
  i SINEW-6 oraz `feed` i `special` WRATH-4) dodał etap E5b.
- **Ruch** (`strip_slot.gd`): jedna funkcja fazy montażu dla wszystkich broni. Broń stoi złożona, stara część luzuje się, wychodzi, kładzie się obok, nowa wjeżdża, obie widać
  przez chwilę razem, potem nowa wchodzi tą samą drogą. Bez drugiej części (tłumik P-83, drugi bełt SINEW-6) biegną czasy `T_ALONE`.
- **Rodzaje (`kind`):** „drop” — magazynek (`rock`: przedni zaczep i kąt), „thread” — gwint (`turn` obrotów, `axis` osi; kadr idzie za długością lufy), „draw” — wsuwane
  i wkręcane, „rail” — szyna albo zaciski. Rodzaj wybiera też dźwięki.
- **Pola gniazda w `swaps`:** `view` (kadr), `part` (część fabryczna), `dir` (droga z gniazda), `old` / `new` (miejsca odłożenia), `gone` / `come` (zejście z kadru i wjazd),
  `out` (wkręty i stopka schodzą wcześniej), `tags` (miejsca podpisów), `inside` (to, co siedzi wewnątrz wymienianej części w obu wariantach — znika na czas wymiany).
- **Pułapka:** część z własnym modelem (`extra`) po wymianie nie jest już w zestawie broni, więc widok doczytuje bryłę zdejmowanej części osobno.

### E5b — ostatnie dziesięć modułów (1.7.1063)

- **Zakres:** PELLET-8 „Slick pump” (stopka kolby) i „Slam-fire” (rozłącznik), LR-7 „Overdrive coil”, HKM-9 „Hot mix”, WRATH-4 „Speed loader”, „Heavy warhead” i „Cluster warheads”,
  SPECTER-1 „Fast capacitor” (siedem uzwojeń) i „Overcharge capacitor” (opornik), SINEW-6 „Double bands”. Każdy z 51 modułów ma teraz wymianę w tym widoku.
  Zwykły widok ławy zostaje przy zmianie kilku gniazd naraz (zapisany zestaw) i u kolegów.
- **„open”** — moduł w środku: to, co go zasłania, odchodzi po kolei (trzecia liczba w `out`, liczba kroków w `steps`) i wraca w odwrotnej kolejności. Czasy `T_OPEN`.
- **„row”** — komplet sztuk (granaty, uzwojenia): odkładają się w rzędzie (`row`), każda chwilę po poprzedniej (`ROW_STEP`). `clear` — sztuki zjeżdżają z lufy za wylot,
  `over` — łuk do kamery, żeby sztuka w drodze minęła bęben i sąsiednie sztuki.
  Czwarta liczba w `out` wysuwa część do kamery, zanim zjedzie na bok: tak wychodzi bęben WRATH-4 z granatami.
- **`by` i `both`** — dwa moduły jednego gniazda w różnych miejscach broni (PELLET-8: stopka i rozłącznik, SPECTER-1: uzwojenia i opornik). Każdy ma swój układ, a przy zmianie
  jednego na drugi obie wymiany idą naraz w szerszym kadrze `both`: wraca część fabryczna pierwszego i wchodzi moduł drugiego.
- **`yaw`, `tilt`** — obrót odłożonej części do kamery (pierścień z boku jest kreską). `tags` działa też dla części, które odchodzą na chwilę (pokrywa, suwadło).
- **Nazwa:** główna bryła kompletu nosi przy wymianie nazwę modułu, choć w rozbiórce ma nazwę części (`piece`).

### E6 — dalej

1. Wczytanie i kompilacja materiałów widoku przed otwarciem karty (za planszą kryjówki).

## 4. Dodanie broni

1. Skrypt części `tools/gun_strip_<klucz>.py`: cięcia modelu gry, bryły wnętrza i `LAYOUT`; wspólne narzędzia (`split`, `shed`, `solidify`, `prism`,
   `revolve`, `coil`, `P`, `export`) są w `gun_strip_lib.py`, działania na zamkniętych bryłach (`take`, `carve`, `close`, `unwall`) w `gun_strip_solid.py`,
   a mechanizm rodziny AK (suwadło, sprężyna, spust, okucia) w `gun_strip_ak.py`. Pola układu poza częściami: `view` / `field_view` / `swap_view` (kadry), `bore`, `muzzle`,
   `lips`, `action` (co cofa się przy próbie zamka i o ile, `check` — własne dźwięki tej próby, `spin` — obrót bębna, `cock` — ruch kurka, `forward` — ruch do przodu zamiast do tyłu), `work` / `oil` (czynności), `swap` (`kind` „slide”, „front”, „tube”, „screw” albo „coil”, a w `swaps` także rodzaje gniazd z E5 i E5b; `gone` — dokąd odjeżdża stara lufa; części z `slip` zjeżdżają z lufy po kolei: `clear` — x za wylotem, `slips` — ile ich jest; `part` — wymieniana część, gdy nie jest to lufa, wtedy też gniazdo w `SWAP_SLOT`), `extra` (części
   z własnym modelem). Część wariantu ma `opt`, `base` i `piece`, a w razie potrzeby `drops`, `dx` (przesunięcie wylotu) i `move`; `tone` przygasza skórę modelu (jasne drewno), `twin` — jednakowe części pod jednym podpisem, `tilt` — pochylenie wokół osi lufy.
2. `blender -b --factory-startup -P prototype/tools/gun_strip.py -- p64|m83|spread12|srut8|gniew4|sokol6|widmo1|lr7|hkm9|ciegno6|maczeta|kilof`, import headless, `python tools/tex_vram.py --check`.
3. Nazwy części: angielski klucz w `LAYOUT`, wiersz w `translations/ui.csv`.
4. Zestawy części w `KITS` / `SWAPS` testu; test znajduje układy sam i zgłasza brak zestawu.
