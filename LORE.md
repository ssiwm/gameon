# DEAD AIR ’87 — Biblia Świata i Fabuły (LORE)

> **Status:** Kanon fabularny (rewizja 2026-12-25 — lokalizacja: **Polska / PRL, jesień 1987**).  
> **Źródło prawdy dla:** `GDD.md`, tekstów w grze (`prototype/scripts/`, `prototype/translations/ui.csv`) oraz strony `da87-site/`.  
> **Podstawa historyczna:** stan sieci baz Północnej Grupy Wojsk Armii Radzieckiej (PGW AR) w Polsce w 1987 r., tajne składy broni jądrowej „Zamierzenie 3000”, system łączności troposferycznej BARS (1987) oraz przedwojenne podziemia Międzyrzeckiego Rejonu Umocnionego (MRU).

---

## 1. High concept i kanon nazewniczy

### Jedno zdanie (premise)
**Październik 1987, zachodnia Polska.** W zamkniętej, wykreślonej z map enklawie Armii Radzieckiej między **Kęszycą Leśną**, podziemiami **MRU** a tajnym składem atomowym **Obiekt 3003 (Templewo)** zamilkła cała obsada utajnionego węzła **Obiekt 86**. Czternaście dni po ostatniej transmisji — czterdziestu sekundach oddechu i szepcie *„Nie strzelajcie. On nie widzi. On słyszy.”* — w las wchodzi czteroosobowy oddział specjalny **„Cicha Godzina”**.

### Słownik kanonu (obowiązujący w grze, GDD i `da87-site`)

| Pojęcie | Polski (kanon) | Angielski (kanon) | Uwagi |
|---|---|---|---|
| Tytuł gry | **Dead Air ’87** | **Dead Air ’87** | Bez tłumaczenia tytułu |
| Oddział graczy | **Oddział „Cicha Godzina”** | **Squad “Silent Hour”** | Zastępuje dawne `Quiet Hour` w `station_kit.gd` |
| Zaginiony patrol | **Patrol Siedem** (JW 2187) | **Patrol Seven** (Unit 2187) | Zastępuje `Patrol Siódmy` w `ui.csv` |
| Utajniony kompleks łączności i badań | **Obiekt 86** *(na tabliczkach ZSRR: `ОБЪЕКТ 86`, `ЛАБ. 3`)* | **Facility 86** *(na tabliczkach ZSRR zostaje cyrylica)* | Tajna komórka badawczo-łącznościowa wewnątrz enklawy PGW AR |
| Skład głowic jądrowych („Zamierzenie 3000”) | **Obiekt 3003 (Templewo)**, schrony **T-7** i **„Granit”** | **Site 3003 (Templewo)**, **T-7** & **“Granit”** bunkers | Autentyczny skład jądrowy PGW AR czynny w 1987 r. |
| Sieć łączności z 1987 r. | **BARS** (łączność troposferyczna) | **BARS** (tropospheric relay network) | Przyjęta do eksploatacji doświadczalnej w 1987 r. |
| Baza wypadowa (Hub) | **Kryjówka / Stacja Dead Air** | **Safe Room / Dead Air Station** | Dawny schron nasłuchowy na skraju enklawy, z drzwiami **D-7** |
| Zjawisko / rdzeń anomalii | **Pierwszy Głos** | **The First Voice** | Niewyjaśniona anomalia zamurowana pod MRU w 1945 r. |
| Nieśmiertelny prześladowca | **Stalker** („On”) | **Stalker** (“Him”) | Bez nazwy własnej; obsada mówi o nim „On” albo „To” |
| Podstawowy wróg stada | **Trzosek** (l.mn. **Trzoski**) | **Cutpurse** (l.mn. **Cutpurses**) | Zostaje z `codex.gd`; poprawić angielskie teksty na stronie `da87-site` (z `Trzoski`/`Trzosek` na `Cutpurses`/`Cutpurse`) |
| Drobny wróg pasożytniczy (z GDD §7.1) | **Kleszcz** | **Bloodtick** | Rozdzielenie od bossa B1 (**Pijawka / The Leech**) |
| Boss 1.3 vs Boss B3 | **Żyła** *(Odnoga / Matka Gniazd)* vs **Matka Żył** | **The Vein** *(Offshoot)* vs **Mother of Veins** | Żyła w 1.3 to peryferyjna odnoga organizmu spod MRU |
| Elita 1.1 vs Boss B2 | **Kapłan** *(elita)* vs **Dzwonnik** *(boss B2)* | **The Priest** *(elite)* vs **The Bell-Ringer** *(boss B2)* | Brak dublowania nazwy między elitą a bossem Strefy II |
| Pistolet boczny | **P-83 „Wanad”** | **P-83 “Wanad”** | Usunąć nieaktualne `P-64` z `GDD.md` i `da87-site/src/dossier.ts` |

---

## 2. Świat i tło historyczne (PRL, jesień 1987)

### 2.1. Enklawa PGW AR na Ziemi Lubuskiej
W 1987 roku na terenie PRL wciąż stacjonuje ok. 55–60 tys. żołnierzy **Północnej Grupy Wojsk Armii Radzieckiej (PGW AR)**. Największe garnizony skupiają się na zachodzie kraju, na poniemieckiej infrastrukturze: w **Legnicy („Małej Moskwie”)** mieści się nadrzędne **Główne Dowództwo Wojsk Kierunku Zachodniego**, a w **Świdnicy** tymczasowa siedziba sztabu PGW.

Garnizony radzieckie są **strefami eksterytorialnymi** — ogrodzonymi, niedostępnymi dla polskich władz cywilnych, na powszechnych mapach oznaczonymi jako puste kompleksy leśne. Na Ziemi Lubuskiej w obrębie jednego zwartego pasa borów sosnowych, torfowisk i jezior stykają się trzy realne elementy zimnowojennej układanki:

1. **Kęszyca Leśna** — ukryty w lasach garnizon, w którym od 1984 roku stacjonuje frontowa **3. Samodzielna Warszawska Brygada Łączności Naczelnego Dowództwa** wraz z batalionami łączności dalekosiężnej i **troposferycznej**.
2. **Międzyrzecki Rejon Umocniony (MRU)** — sąsiadujący bezpośrednio z Kęszycą system przedwojennych fortyfikacji niemieckich z dziesiątkami kilometrów podziemnych tuneli, szybów, zalanych komór i tras **podziemnej kolejki wąskotorowej**, który Armia Radziecka penetrowała od 1945 roku.
3. **Obiekt 3003 (Templewo / Wędrzyn)** — kilkanaście kilometrów na zachód, w sercu lasów przy poligonie Wędrzyn: jeden z trzech ściśle tajnych radzieckich składów broni jądrowej programu **„Zamierzenie 3000”** (zbudowanych przez PRL w latach 1967–1970, w pełni czynnych w 1987 r.). Skład tworzą dwa zagłębione w ziemi, bliźniacze schrony typu **T-7** (po niecałe 1000 m² każdy, z suwnicą, czterema komorami po 20 głowic, stałym chłodzeniem do **6°C** oraz **gazoszczelnymi wrotami pancernymi z elektromagnesami, odblokowywanymi wyłącznie przez dowódcę obiektu po potwierdzeniu przez radiotelefon**) oraz tunelowe schrony **„Granit”**.

### 2.2. Czym jest Obiekt 86 (Facility 86) i dlaczego rok 1987?
Rok **1987** to moment, w którym Układ Warszawski przyjmuje do eksploatacji doświadczalnej ściśle tajną sieć łączności troposferycznej **BARS** — schowane pod leśnymi wydmami, dwu- i trzykondygnacyjne bunkry z klatkami Faradaya, śluzami dekontaminacyjnymi i autonomią na 30 dni.

W obrębie strefy zamkniętej między Kęszycą Leśną, MRU a Templewem powstała dodatkowa, nieujęta w zwykłych wykazach jednostka techniczna o kryptonimie **Obiekt 86** (z podziemnym wydziałem **Lab 3 / ЛАБ. 3**). Jej oficjalnym zadaniem dla dowództwa okręgu była rozbudowa podziemnego okablowania i węzła troposferycznego BARS oraz osłona łączności Obiektu 3003. Podczas drążenia głębokiego szybu technicznego poniżej starego, zamurowanego w 1945 roku odcinka podziemi MRU brygady górniczo-inżynieryjne przebiły poniemiecki beton — i obudziły coś, co spało tam od niepamiętnych czasów.

> **Zasada realizmu podziemi:** W przeciwieństwie do miejskich legend o „podziemnych miastach” pod zwykłymi garnizonami, podziemia w grze mają konkretne, historycznie osadzone źródło: są to płytkie wyrobiska saperskie, przedwojenne tunele i kolejka MRU oraz rzeczywiste żelbetowe bunkry specjalne (węzły łączności w typie BARS i schrony atomowe T-7).

### 2.3. Dlaczego oddział „Cicha Godzina” — i dlaczego tylko 1–4 ludzi?
- **Skład i pochodzenie:** Na mocy tajnego porozumienia PRL–ZSRR z 25 lutego 1967 r. w razie konfliktu część głowic z Obiektu 3003 miała zostać przekazana Ludowemu Wojsku Polskiemu. Przy sztabach operacyjnych utrzymywano więc niewielkie, sprawdzone komórki łącznikowo-osłonowe. **Oddział „Cicha Godzina”** (*Squad “Silent Hour”*) to właśnie taka nieoficjalna grupa specjalna — polscy i sojuszniczy operatorzy bez przypisanych nazwisk (gracze tworzą własnych operatorów i kryptonimy), wyposażeni w sprzęt Układu Warszawskiego: polski pistolet **P-83 „Wanad”**, karabinek **M-83**, płaskie baterie 4,5 V, maski GP-5 i kombinezony przeciwchemiczne.
- **Powód ciszy politycznej:** Enklawa leży niedaleko granicy z NRD i kryje kilkadziesiąt głowic jądrowych. Wprowadzenie tam dywizji z Legnicy, Świdnicy czy Bornego Sulinowa albo blokada dróg przez milicję natychmiast ściągnęłyby uwagę wywiadu NATO i ludności cywilnej PRL. Po zaginięciu pierwszego patrolu zwiadowczego (**Patrol Siedem, JW 2187**) dowództwo w Legnicy decyduje się na operację całkowicie czarną: czteroosobowa grupa wchodzi z opuszczonego schronu na skraju lasu z rozkazem:
  1. **Odnaleźć ślad Patrolu Siedem** i ustalić skalę skażenia strefy.
  2. **Przebić się do Obiektu 86 i komór T-7 Obiektu 3003**, żeby sprawdzić, czy głowice są bezpieczne.
  3. **Jeśli kompleksu nie da się odzyskać — potwierdzić lub dokończyć jego likwidację**, zanim cokolwiek przekroczy granicę lasu.

---

## 3. Natura zagrożenia — „Pierwszy Głos” i zasady świata

### 3.1. Tajemnica 1945 roku (czego NIE tłumaczymy)
**Pochodzenie Pierwszego Głosu pozostaje niewyjaśnione.** Gra nie wprowadza kosmitów, meteorytów ani naukowej ekspozycji. W aktach Lab 3 pojawiają się jedynie poszlaki:
- W 1944–1945 roku niemieccy saperzy budujący najniższy poziom odcinka MRU natrafili pod warstwą gliny i skały na pustą komorę o podwyższonej temperaturze. Zamiast ją zaminować, w pośpiechu **zamurowali dojścia grubym betonem** i zniszczyli część dokumentacji.
- Przez 42 lata nic się nie działo — beton i cisza trzymały anomalię w uśpieniu.
- Dopiero w **1987 roku** połączyły się dwa bodźce: **drgania kilofów i wierceń** w Szurfie nr 7 (2 IX) oraz **ciągła nośna radiowa wysokiej mocy** z nowej sieci troposferycznej BARS (28–29 IX).

### 3.2. Jak działa „Pierwszy Głos” — żywa antena
Pierwszy Głos nie jest pojedynczym potworem. To podziemna, rozgałęziona struktura biologiczno-akustyczna, która **odczuwa świat drganiami i falami radiowymi**:
- **Słyszy, nie widzi:** większość jej wytworów jest ślepa albo nadwrażliwa na światło; zmysłem dominującym jest rezonans dźwięku (w powietrzu i przez grunt).
- **Węzeł BARS stał się jej uchem:** kiedy 29 IX obsada Obiektu 86 nakazała radiostacji nadawać nośną 24/7, próbując „zagłuszyć” buczenie z ziemi, osiągnęła skutek odwrotny. Nośna troposferyczna sprzęgła się z podziemną siecią żył — cały pas lasu między Kęszycą a Templewem zaczął działać jak wielokilometrowa membrana.
- **Pamięć głosu:** anomalia zapamiętuje i odtwarza ludzkie dźwięki zarejestrowane przez mikrofony, radiostacje i własne receptory (śmiech, rozkazy, wezwania o pomoc), ale nie rozumie ich sensu — powtarza je jak przynętę, zwykle o pół sekundy za późno i o ton za nisko.
- **Próbki i geody:** skrystalizowane narośla wycinane z żył rudnych i zwłok elit (badane w **Lab 3** kryjówki) wykazują niezwykłe właściwości przewodzące i akustyczne — stąd eksperymentalne części do broni specjalnych (soczewki LR-7, cewki SPECTER-1, naprowadzanie FALCON-6), rozwijane pierwotnie w utajnionych pracowniach Obiektu 86.

### 3.3. Reguły świata obecne w rozgrywce
- **Uwaga (0–100):** miara tego, jak mocno membrana lasu i podziemi rezonuje od działań oddziału. Od 40 coś zaczyna nasłuchiwać; od 60 rusza Stalker.
- **Przesterowanie (`Q`):** celowy impuls radiowy / akustyczny, który chwilowo zagłusza właściwy kierunek i ściąga uwagę na punkt nadania.
- **Światło i bateria 4,5 V:** noc w borze jest czarna. Żarówka na płaską baterię 4,5 V ratuje orientację, ale światło zdradza pozycję i ściąga roje ciem oraz Stalkera.
- **Pasmo 86–108 MHz:** na ekranach wczytywania radio stroi się między 86,0 a 88,0 MHz; w kryjówce odbiornik łapie wyblakłą balladę z radzieckiej estrady, instrumental i **stację numeryczną Morse’a** powtarzającą grupy cyfr z zaszytym rokiem `87` i kodem `86` (`19870`, `31586`, `00427`, `87087`).

---

## 4. Chronologia wydarzeń (1945 – 16 X 1987)

| Data / godzina | Zdarzenie | Ślad w świecie gry |
|---|---|---|
| **Zima 1945** | Przed nadejściem frontu niemiecka załoga MRU w pośpiechu betonuje najniższą sztolnię pod wschodnim odcinkiem lasu. | Stary beton za strefą kopania w 1.1; akta w Lab 3 |
| **1945–1967** | PGW AR przejmuje teren wokół Kęszycy Leśnej i poligonu Wędrzyn jako strefę zamkniętą; polskie wsie na styku poligonu zostają wysiedlone. | Martwa Wieś (Strefa II) |
| **25 II 1967 – 1970** | Powstaje **Obiekt 3003 (Templewo)** — schrony atomowe **T-7** i **„Granit”**. Cały kwadrat znika z map cywilnych PRL. | Strefa V (Sarkofag) |
| **1984** | **3. Samodzielna Warszawska Brygada Łączności** zajmuje garnizon w Kęszycy Leśnej; Legnica staje się siedzibą Dowództwa Kierunku Zachodniego, Świdnica — sztabu PGW. | Tło operacyjne |
| **Lato 1987** | Eksperymentalny rozruch sieci troposferycznej **BARS**; wydzielona jednostka **Obiekt 86 / Lab 3** rozpoczyna pomiary sejsmiczne (linie geofonów) i drążenie korytarza kablowego pod starymi sztolniami. | Tabliczki `ИНВ. № 86/...`, geofony |
| **2 IX 1987, 06:10** | Górnicy **W. Siemionow** (marka `214`) i **N. Kolesnikow „Kola”** (marka `227`) zjeżdżają w Szybie 2 do **Szurfu nr 7**. Przebijają poniemiecki beton i trafiają na ciepłą żyłę. Kola uderza kilofem — coś z głębi odpowiada trzema uderzeniami w tym samym rytmie. Siemionow nagrywa taśmę i zostawia magnetofon. Obaj nie wracają na powierzchnię; w książce zjazdów ktoś dopisuje ołówkiem: *„szurf zasypany z polecenia”*. | Taśma `m1_dig` + marki `m1_214`, `m1_227` |
| **19 IX 1987, 03:00–03:20** | Geofizyk **I. Orłowa** przy linii geofonów B (przy stacji przekaźnikowej) rejestruje powolne, ciężkie kroki zatrzymujące się pod masztem. Gdy technik **G. Fiedin („Grisza”**, marka `3105`) upuszcza klucz, wszystkie zapisy skaczą i milkną. O 03:20 Fiedin wypisuje się do sprawdzenia linii B — nie wraca. Orłowa zakopuje szpule z czujnikami. | Taśma `m2_dig` + marka `m2_3105` |
| **24 IX 1987** | Brygadzista **A. Riabow** (brygada 3) melduje szare, ciepłe „korzenie” przerastające glinę w stronę tartaku i Składu. Po przecięciu siekierą krwawią, ściana drży, a następnego ranka nowe wyrastają dokładnie tam, gdzie było najgłośniej. Dyrekcja Obiektu 86 każe ciąć dalej. | Taśma `m3_dig` |
| **28 IX 1987 (noc)** | Wszystkie 4 generatory radiostacji stają na 11 minut. W absolutnej ciszy maszt zaczyna buczeć sam z siebie — niskim tonem, jak człowiek nucący z zamkniętymi ustami. Monter linii **P. Zajcew** (marka `3112`) schodzi spleść kabel pod masztem i znika; jego wciąż zapaloną lampę znaleziono po zewnętrznej stronie ogrodzenia. | Taśma `m2_box` + marka `m2_3112` |
| **29 IX 1987** | **Rozkaz stacji 86/14**: kierownik radiostacji **sierż. Dubin** odczytuje rozkaz z Obiektu 86 — nadawać wyłącznie ciągłą nośną 24/7, bez korespondencji głosowej, bez gaszenia generatorów. Dubin przestaje sypiać w budce pod masztem. | Taśma `m2_box` |
| **1 X 1987** | Enklawa zaczyna pękać. Górnik **P. Gusiew** i siedmiu ludzi (w tym **Misza**) ukrywają się bez światła na antresoli nad Składem. Na dole coś chodzi między regałami, a radio w biurze odtwarza ich własne głosy z zeszłego tygodnia. Gusiew szepcze pożegnalną taśmę dla **Ani**. | Taśma `m3_stash` |
| **2 X 1987** | **Dzień ciszy.** W schronie **T-7 (Obiekt 3003)** warta słyszy przez radiotelefon głos dowódcy obiektu i zwalnia elektromagnesy gazoszczelnych wrót. Obsada Obiektu 86 przestaje odpowiadać. Na **87,1 MHz** zostaje przechwycona **ostatnia transmisja #14/87**: 40 sekund oddechu i szept: *„Nie strzelajcie. On nie widzi. On słyszy.”* Jeszcze tego samego wieczoru w las wchodzi zwiad — **Patrol Siedem (JW 2187)**. | Transmisja #14/87 (menu / strona / start 1.1) |
| **4 X 1987** | **Dzień trzeci Patrolu Siedem.** Przy brodzie ginie **Petrenko** — woła z drzew, patrol odpowiada (błąd). Porucznik zakazuje używania głosu i każe zostawiać nieśmiertelniki przy poległych, żeby następni trafili śladem. Radiotelegrafista **kpr. Łaskin** zamyka taśmę i zapasową baterię w skrzyni pod strażnicą. Patrol zostaje wybity. | Taśma `m1_box` + 7 ciał i 6 nieśmiertelników w 1.1 |
| **16 X 1987** | **14 dni od ostatniej transmisji.** Z zapasowego schronu na skraju lasu (**Stacja Dead Air**) wyrusza oddział **„Cicha Godzina”**. | Początek kampanii (Misja 1.1) |

---

## 5. Kluczowe miejsca, frakcje i tajemnice

### 5.1. Kryjówka: „Stacja Dead Air” (i drzwi D-7)
- **Położenie:** Dwupoziomowy, obsypany ziemią żelbetowy schron łączności na samym skraju zamkniętego kwadratu Kęszycy. Pierwotnie zapasowy punkt techniczny **Obiektu 86** (stąd radziecki inwentarz `ИНВ. № 86/0101–0106` na warsztacie, prasie, pirotechnice, tokarce i w `ЛАБ. 3`).
- **Ślad oddziału:** Zielona szafka osobista w śluzie (`ODDZIAŁ „CICHA GODZINA”`), prycze w kwaterach, ściana wyników, pamiątki z taśm (zdjęcie patrolu, mapa radiostacji, plan Składu, magnetofon szpulowy).
- **Właz w stropie pionu:** Prowadzi ku zasypanej nadbudówce antenowej (widoczny kanał kablowy do radiostacji; w późniejszej fazie projektu — zaplecze medyczne i punkt nasłuchu).
- **Tajemnica drzwi D-7 (maszynownia):** Ciemne, pancerne drzwi zabite na krzyż deskami ze śrubami i zamknięte kłódką, spod których co 30–80 sekund słychać głuche stuknięcie i mruga czerwona poświata. To zamurowane przejście techniczne do dawnego kanału kablowego łączącego schron z płytką nitką podziemi MRU — **dowód, że kryjówka jest bezpieczna tylko dlatego, że nikt jeszcze tych desek nie zdjął**.

### 5.2. Ludzie i jednostki
- **Obsada Obiektu 86 i 3. Brygady (PGW AR):** personel radziecki — górnicy-saperzy (Siemionow, Kolesnikow, Riabow, Gusiew, Misza), geofizycy (Orłowa, Fiedin), łącznościowcy (Dubin, Zajcew). Ich głosy żyją na taśmach i w martwym radiu.
- **Patrol Siedem (JW 2187):** siedmioosobowy zwiad wysłany 2 X (m.in. porucznik, kpr. Łaskin, szer. Petrenko). Ich ciała znaczą trasę misji 1.1; jedno ciało przy strażnicy jest bez nieśmiertelnika.
- **Oddział „Cicha Godzina” (*Squad “Silent Hour”*):** 1–4 operatorów (gracze + ewentualny towarzysz AI). Brak sztywnych postaci fabularnych (system z dawnego GDD — Borsuk/Igła/Wulkan/Sowa — został zastąpiony własnymi operatorami w [characters.gd](file:///C:/deadair87/gameon/prototype/scripts/characters.gd); słowo **„Sowa / OWL”** pozostało jako kryptonim wojskowego skanera ruchu).
- **Centrala Nasłuchu („Baza”):** głos po drugiej stronie krótkofalówki (punkt łączności poza strefą / kierunek Legnica–Świdnica). Koordynuje wejście, odczytuje sejsmikę w finale 1.1 i odbiera raporty po ekstrakcji (`KANAŁ n · BAZA ODEBRAŁA`). W Strefie VI ten sam kanał zostaje przejęty przez Pierwszy Głos.

> **Korekta dla strony `da87-site` ([mimicLogic.ts](file:///C:/deadair87/da87-site/src/scripts/mimicLogic.ts) vs [radio.ts](file:///C:/deadair87/da87-site/src/radio.ts)):** W radiu `91.4 MHz` (Patrol Siedem, 1.1) należy użyć nazwiska z kanonu patrolu (np. **Petrenko** albo **„dwójka”** zamiast `K-2`), natomiast w próbie Mimika (1.2) kryptonimy czterech operatorów „Cichej Godziny” powinny pozostać wyłącznie przykładowym składem oddziału graczy (np. `S-1`..`S-4` zamiast `K-1`..`K-4`, bez kolizji z Orłową z `m2_dig`).

---

## 6. Ekologia potworów (Bestiariusz fabularny)

Stwory wokół Obiektu 86 nie są przypadkową menażerią — to zmutowana fauna lasu i podziemi lubuskich oraz biologiczne wytwory sieci Pierwszego Głosu, ukształtowane przez **ciemność, rezonans dźwięku i wilgoć podziemi**.

### Wrogowie standardowi
- **Trzosek (*Cutpurse*, l.mn. *Cutpurses*):** Czworonożne, wychudłe drapieżniki stadne, zmutowane z leśnej zwierzyny i psów wartowniczych garnizonu. Polują w watahach pod wodzą przewodnika; płoszy je ogień, a śmierć lidera łamie morale stada.
- **Łupacz (*Shalebreaker*):** Ślepy kopacz z głębokich wyrobisk i zawalonych sztolni. Wkleja w swój grzbiet płyty skały, gruzu, a nawet hełmy i lampy benzynowe pochłoniętych górników (stąd mosiężne **marki lampowe** pod płytą karku). Prawie głuchy na dźwięki z powietrza, ale bezbłędnie wyczuwa drgania gruntu przez beton i skałę.
- **Wołek (*Bullock*):** Masywny, opancerzony taran, zdeformowany z najcięższych organizmów/ofiar skażenia. Reaguje furią na światło i ogień, rzuca skrzyniami i głazami, rozbija barykady.
- **Skoczek (*Leaper*):** Cichy drapieżnik stropów i wiązarów — wisi nad przejściami w halach, sztolniach i strażnicach, spada pionowo na ofiarę, gdy ta przystanie pod nim.
- **Ślepiec (*Blind One*):** Pozbawiony wzroku łowca z głębszych sektorów. Całkowicie ignoruje latarki i flary; klika, nasłuchuje echa i szarżuje wprost na źródło głośnego dźwięku.
- **Podsłuchacz (*Eavesdropper*):** Żywy przekaźnik sieci. Nieruchomy, o przerośniętych małżowinach; czuwa albo drzemie, dopóki nie wyczuje intruza. Jego wrzask wytwarza chwilowe pole rezonansowe (−90% obrażeń od kul) i budzi falą całą okolicę.
- **Mimik (*Mimic*):** Najgroźniejszy narzędziowy pasożyt Pierwszego Głosu. Przybiera sylwetkę poległych żołnierzy albo żywych członków „Cichej Godziny” i odtwarza ich głosy przez radio. Nie rozumie fizjologii — nie ma tętna (brak serc na telemetrii), nie krwawi pod ciałem, nigdy nie unosi broni do strzału i odpowiada na krzyk echem spóźnionym o pół sekundy, o ton za nisko.
- **Ćma (*Moth*):** Światłolubne roje gnieżdżące się w wilgotnych stropach i komorach. Przyciąga je każdy żarnik i płomień — obsiadają szkło latarki, pożerają baterię 4,5 V i trzepotem ściągają Ślepców.
- **Kleszcz (*Bloodtick*, Strefy II i V):** Mały, pełzający pasożyt piwnic i zalanych komór (dawna „mała Pijawka” z GDD §7.1 — przemianowana, żeby nie mylić się z bossem B1).

### Elity
- **Kapłan (*The Priest*):** Wysoka, koścista postać dowodząca watahami Trzosków. Wzywa je z ciemności, zasklepia ich rany i ogłusza ludzi falą rezonansowego krzyku.
- **Rzeźnik (*The Butcher*):** Przerośnięta, zdegenerowana forma Wołka uzbrojona w ciężki tasak/narzędzie rzeźnickie z zaplecza garnizonu. Przebija zamurowane przejścia i barykady.
- **Żerca (*The Devourer*):** Niewidzialny padlinożerca wyczuwający zapach krwi powalonych ludzi. Ujawnia się dopiero w chwili porwania i wlecze ofiarę do podziemnego legowiska.

### Stalker („On”)
- Nieśmiertelny, najwyższy strażnik nasłuchu Pierwszego Głosu. Kiedy poziom Uwagi przekracza próg 60, wychodzi z mroku albo wprost z pękających ścian. Kule zostawiają w nim tylko czarną maź, która zasklepia się w sekundę — skupiony ogień potrafi go jedynie spowolnić lub rzucić na chwilę na kolana. W ciszy poniżej 45 potrafi podejść w ciemności, obwąchać kucającego człowieka i odejść. Nierówny rytm jego kroków (ciągnięta prawa stopa) słychać, zanim ciało wyłoni się z mroku.

### Bossowie kampanii (6 stref)
1. **Żyła — Odnoga (*The Vein*, finał misji 1.3):** Peryferyjna, rozrośnięta w hali Składu matka gniazd — pierwszy widoczny wykwit sieci spod MRU.
2. **PIJAWKA (*The Leech*, Boss B1):** Gigantyczny wodny drapieżnik zalęgły w zalanej przepompowni pod rzeką między lasem Kęszycy a Martwą Wsią.
3. **DZWONNIK (*The Bell-Ringer*, Boss B2):** Zdeformowany strażnik dzwonnicy Martwej Wsi — używa rezonansu dzwonu i czterech totemów akustycznych; gdy „nasłuchuje”, każdy strzał wywołuje niszczycielską falę krzyku.
4. **MATKA ŻYŁ (*Mother of Veins*, Boss B3):** Właściwy, gigantyczny organizm oplatający główne tunele MRU; pościg podziemną kolejką wąskotorową.
5. **BLIŹNIAK (*The Twin*, Boss B4):** Najdoskonalsza forma Mimika z kwarantanny Lab 3 — kopiuje nie tylko sylwetkę i głos losowego członka oddziału, ale i jego uzbrojenie.
6. **KOLEKCJONER (*The Collector*, Boss B5):** Strażnik komór schronu T-7 w Obiekcie 3003 — zamyka powalonych graczy w celach technologicznych i przejmuje ich broń.
7. **PIERWSZY GŁOS (*The First Voice*, Boss B6):** Serce anomalii zrośnięte z ekranowaniem i okablowaniem węzła BARS. Finałowa walka polega na walce ciszą (mikrofon / bezruch, gdy mówi głosami oddziału) i przeciążeniu anteny wspólnym krzykiem.

---

## 7. Kampania — 6 stref, łączniki fabularne i 3 zakończenia

### STREFA I: BÓR CIEMNY (*Dark Pinery*) — Obrzeża Kęszycy Leśnej *(zaimplementowana)*
> **Wątek przewodni:** Wejście w wykreślony z map las, ślad Patrolu Siedem i odkrycie, że zagrożenie wyrosło z podziemi pod garnizonem.

| # | Misja | Cel główny | Motywacja i łącznik fabularny |
|---|---|---|---|
| **1.1** | **Zaginiony Patrol** | 6 nieśmiertelników Patrolu Siedem | Przechwycone nagranie z 4 X prowadzi przez bród, obóz pod zerwanym mostem, jaskinię i strażnicę do starego wyrobiska z 1945 r. Po zebraniu 6. nieśmiertelnika centrala ostrzega o wstrząsie — rampa się zawala, drużyna ucieka szybem albo sztolnią do wyjścia. **Łącznik → 1.2:** Taśma z sejfu i zrzut sejsmiczny wskazują na leśną radiostację przekaźnikową. |
| **1.2** | **Przerwa w Nadawaniu** | 4 generatory radiostacji → ucieczka drezyną | Radiostacja 3. Brygady zamilkła, odcinając zasilanie podziemnej kolei technicznej prowadzącej ku Składowi i głębszym tunelom. Odpalenie 4 generatorów uruchamia **drezynę**, ale maszt zrywa ciszę i budzi Stalkera. **Łącznik → 1.3:** Tor drezyny wywozi drużynę pod zewnętrzny posterunek i Skład przy tartaku. |
| **1.3** | **Gniazdo** | 4 gniazda + Odnoga Żyły | Z podziemi pod Składem wylała się pierwsza wielka narośl (wspominana przez Riabowa i Gusiewa). Po zniszczeniu gniazd w hali budzi się Odnoga Żyły. **Łącznik → B1:** Pod Składem znajduje się zejście do zalanej przepompowni odwadniającej przepust pod rzeką. |
| **B1** | **PIJAWKA** | Zabić Pijawkę w zalanej hali | Przepompownia pod rzeką stoi pod wodą. Zabicie Pijawki pozwala spuścić falę i wyjść na wschodni brzeg. **Łącznik → Strefa II:** Na radiu przebija się słaba nośna **106,8 MHz** zza rzeki — głuchy dzwon we mgle i drapanie za drzwiami piwnic. |

### STREFA II: MARTWA WIEŚ (*Dead Village*) — Wysiedlona wieś przy poligonie Wędrzyn
> **Wątek przewodni:** Za rzeką leży poniemiecka wieś wysiedlona przy tworzeniu strefy zamkniętej; ocalali z obrzeży garnizonu i technicy ukryli się w zalanych piwnicach.

- **2.1 Cisza:** Przejście przez mglistą wioskę pełną Ślepców bez alarmu.
- **2.2 Piwnice:** Ewakuacja 4 ocalałych z piwnic — pierwszy raz Mimik udaje cywila/ocalałego; pamiętnik górnika.
- **2.3 Dzwon:** Obrona dzwonnicy przed 3 falami hordy (gdy dzwon zaczyna bić sam od drgań) i ucieczka.
- **B2 DZWONNIK:** Zniszczenie 4 totemów rezonansowych i walka z bossem z fazami absolutnej ciszy. **Łącznik → Strefa III:** Za dzwonnicą w lesie stoi zamaskowany szyb windowy do głównego systemu podziemi MRU.

### STREFA III: PODZIEMIA MRU (*Bone Tunnels*) — Główna linia fortyfikacji
> **Wątek przewodni:** Zjazd 30 metrów pod ziemię w przedwojenne tunele, zalane syfony i trasę kolejki wąskotorowej — tam, gdzie wszystko się zaczęło w 1945 i 1987 roku.

- **3.1 Zjazd:** Obrona opadającej windy szybowej przed 3 falami (Trzoski, Skoczki, Rzeźnik).
- **3.2 Ciemność:** 3 bezpieczniki w zalanych komorach, ładowarki latarek co 90 s, ślad zaginionej brygady górniczej.
- **3.3 Żyły:** Zniszczenie 5 węzłów sieci żył i ostrzał w ruchu z podziemnej kolejki.
- **B3 MATKA ŻYŁ:** Pościg kolejką przez główne korytarze MRU i zabicie centralnego organizmu. **Łącznik → Strefa IV:** Podziemna nitka prowadzi wprost pod żelbetową śluzę tajnego węzła **Obiekt 86 (BARS / Lab 3)**.

### STREFA IV: OBIEKT 86 (*Facility 86*) — Podziemny węzeł BARS i Lab 3
> **Wątek przewodni:** Bunkier kwarantanny z klatkami Faradaya i serwerownią nasłuchu. Zwrot fabularny: w dokumentach Lab 3 oddział odkrywa, że nośna BARS nie stłumiła anomalii, tylko **zamieniła cały sektor w żywą antenę**.

- **4.1 Kwarantanna:** Uratowanie ocalałego naukowca z bloku B; obejście lub wyłączenie automatycznych wieżyczek.
- **4.2 Eksperyment 9:** Pobranie 3 próbek z kwarantanny (jeden gracz z objawami rezonansu akustycznego ma 5 min na dotarcie do punktu medycznego).
- **4.3 Wyciek:** 6-minutowa ucieczka przed awaryjnym odcięciem śluz z Bliźniakiem depczącym po piętach.
- **B4 BLIŹNIAK:** Demaskacja i pokonanie bossa kopiującego ekwipunek i komunikaty drużyny. **Łącznik → Strefa V:** Korytarz techniczny wysokiego napięcia łączy Lab 3 z podziemiami **Obiektu 3003 (Templewo)**.

### STREFA V: SARKOFAG — OBIEKT 3003 (*Sarcophagus — Site 3003*) — Schrony jądrowe T-7
> **Wątek przewodni:** Dwa bliźniacze schrony atomowe T-7 (6°C, suwnice, 4 komory na głowice). Zapisy dyżuru z 2 X ujawniają, że warta otworzyła pancerne wrota, bo **usłyszała głos dowódcy w radiotelefonie**.

- **5.1 Komory T-7:** Uzbrojenie/zabezpieczenie 3 modułów w strefach skażenia przy rozszczelnionej komorze głowic (licznik Geigera, skafandry); 5 taśm z nocy upadku.
- **5.2 Rdzeń:** Wyłączenie 3 paneli blokady w sekcji absolutnej ciszy (jeden strzał = natychmiastowa horda; tylko kusza, maczeta, wabiki).
- **5.3 Zejście:** Zejście szybem technicznym wykopanym pod najniższą komorą T-7.
- **B5 KOLEKCJONER:** Walka w hali przeładunkowej z suwnicą i odbijanie pojmanych członków oddziału z klatek. **Łącznik → Strefa VI:** Pod posadzką komory leży wejście do najgłębszej, zrośniętej z kablami membrany.

### STREFA VI: MARTWA CISZA (*Dead Air*) — Komora Antenowa
> **Wątek przewodni:** Organiczna pustka splątana z ekranowaniem Faradaya i masztami BARS. Centrala milknie — teraz w radiu mówi już tylko Pierwszy Głos.

- **6.1 Membrana:** Przejście przez 3 sekcje zniekształconej, rezonującej przestrzeni; 3 ostatnie taśmy-wspomnienia.
- **6.2 Głosy:** Kanał centrali podaje **fałszywe rozkazy ewakuacji**; tylko 4-słowne hasło oddziału pozwala odróżnić prawdziwy sygnał od pułapki.
- **6.3 Martwa Cisza:** Finałowy marsz ku rdzeniowi anteny przy skrajnym deficycie amunicji.
- **B6 PIERWSZY GŁOS:** Żywa antena. Faza 1: absolutna cisza (mikrofon / bezruch), gdy antena odtwarza głosy drużyny. Faza 2: tarcza rezonansowa pęka dopiero pod wspólnym **krzykiem** (mikrofon lub przycisk krzyku).

### Trzy zakończenia kampanii (zależne od ocalałych NPC i zebranych taśm)
1. **„Likwidacja” (*Containment*):** Oddział odpala procedurę zawalenia/likwidacji Obiektu 3003 i węzła BARS. W raportach PGW z jesieni 1987 pojawia się lakoniczna notatka o „pożarze magazynu amunicji i likwidacji poligonu”. Na mapach PRL kwadrat Kęszycy nadal jest pustym lasem.
2. **„Powrót” (*Return*):** Z kompletem taśm i uratowanymi świadkami oddział wydostaje się poza strefę. Prawda o Obiekcie 86 trafia na biurka sztabu; w 1989–1993 Rosjanie pospiesznie betonują wszystkie zejścia przed wycofaniem wojsk z Polski — a zza zamurowanych drzwi D-7 nigdy już nic nie stuka… przez jakiś czas.
3. **„Dead Air” (*Dead Air*):** Zbyt mało dowodów lub utrata ocalałych — antena zostaje uciszona tylko na chwilę. Ekran gaśnie, a z głośnika radia na częstotliwości **87,1 MHz** słychać znajomy szum i głos z kryptonimem twojego oddziału wzywający kolejną drużynę między drzewa.

---

## 8. Gotowe teksty fabularne do gry i na stronę (PL / EN)

Poniższe teksty rozwiązują wszystkie błędy i luki wykryte w audycie (w tym brakujące tłumaczenie finału 1.1, sprzeczność *„when we dug”*, brak ekspozycji #14/87 w samej grze, puste `RADIO` w 1.2 i 1.3 oraz rozjazd kryjówki).

### 8.1. Menu główne — „Ostatni komunikat” (`main_menu.gd` `_NOTES`)

| EN | PL |
|---|---|
| `Intercept #14/87, 87.1 MHz: 40 seconds of breathing. Then: “Don't shoot. He can't see. He hears.”` | `Nasłuch nr 14/87, 87,1 MHz: 40 sekund oddechu. Potem: „Nie strzelajcie. On nie widzi. On słyszy.”` |
| `Site 3003 / Facility 86 — fourteen days of dead air. On civilian maps, this grid is only forest.` | `Obiekt 3003 / Obiekt 86 — czternaście dni ciszy w eterze. Na mapach cywilnych to tylko las.` |
| `Patrol Seven, Unit 2187: last signal 4 Oct 1987. Do not answer voices from the trees.` | `Patrol Siedem, JW 2187: ostatni sygnał 4 X 1987. Nie odpowiadaj głosom spomiędzy drzew.` |
| `Extraction complete. Nobody went down. It heard us anyway.` | `Ewakuacja zakończona. Nikt nie padł. I tak nas usłyszało.` |
| `If you hear it breathing, it has already found you.` | `Jeśli słyszysz jego oddech, już cię znalazło.` |

### 8.2. Radio na start misji i w Kryjówce (`z1_m1`, `z1_m2`, `z1_m3`, `z1_b1`, `z1_hub`)

- **1.1 Prolog na planszy wczytywania (`z1_m1.gd` `PROLOGUE`, `load_curtain.gd`):**
  - EN:
    1. `INTERCEPT #14/87 · 87.1 MHz · 2 OCT 1987 · 40 SECONDS OF BREATHING`
    2. `“Don't shoot. He can't see. He hears.”`
    3. `Base to Silent Hour: fourteen days since Facility 86 went dark. Patrol Seven went in to find out why and never came back. Find their tags. Crouch and keep your fire short.`
  - PL:
    1. `NASŁUCH NR 14/87 · 87,1 MHz · 2 X 1987 · 40 SEKUND ODDECHU`
    2. `„Nie strzelajcie. On nie widzi. On słyszy.”`
    3. `Baza do Cichej Godziny: czternaście dni, odkąd Obiekt 86 zamilkł. Patrol Siedem poszedł sprawdzić, dlaczego, i nie wrócił. Znajdźcie ich nieśmiertelniki. Kucajcie i strzelajcie krótko.`

- **1.1 Zaginiony Patrol (`z1_m1.gd` `RADIO`):**
  - EN:
    1. `[INTERCEPT · 4 OCT] “…Patrol Seven. We went into the trees. Don't call our names — something is listening.”`
    2. `Base to Silent Hour: fourteen days since Facility 86 went dark. Find their tags. Crouch and keep your fire short.`
  - PL:
    1. `[NASŁUCH · 4 X] „…Patrol Siedem. Weszliśmy między drzewa. Nie wołajcie nas po imieniu — coś nasłuchuje.”`
    2. `Baza do Cichej Godziny: czternaście dni, odkąd Obiekt 86 zamilkł. Znajdźcie ich nieśmiertelniki. Kucajcie i strzelajcie krótko.`

- **1.1 Finał po 6. nieśmiertelniku (`mission.gd` `FINALE_RADIO` + `FINALE_RADIO_ABOVE` — nagłówek `BASE — RADIO` / `BAZA — RADIO`):**
  - `0.0 s`:
    - EN: `Silent Hour, do you copy? Six tags confirmed — Patrol Seven is gone.`
    - PL: `Cicha Godzino, słyszycie? Sześć nieśmiertelników potwierdzonych — Patrol Siedem nie żyje.`
  - `3.0 s`:
    - EN: `Seismics just spiked under the watchtower. Whatever the miners woke down there is moving.`
    - PL: `Sejsmika właśnie skoczyła pod strażnicą. Cokolwiek górnicy tam obudzili, ruszyło się.`
  - `6.0 s` *(pod ziemią)*:
    - EN: `The ramp is going! Don't go back that way — old ventilation shaft on the west side, climb.`
    - PL: `Rampa się sypie! Nie wracajcie tamtędy — po zachodniej stronie jest stary szyb, w górę.`
  - `6.0 s` *(na powierzchni, `FINALE_RADIO_ABOVE`)*:
    - EN: `The workings under the tower are caving in. Stay out of the pit — fall back west.`
    - PL: `Wyrobisko pod strażnicą się zawala. Nie schodźcie w dół — wycofajcie się na zachód.`
  - `9.0 s`:
    - EN: `Back through the woods to the entry point. The whole sector just woke up… run.`
    - PL: `Wracajcie lasem do punktu wejścia. Cały kwadrat się właśnie obudził… biegiem.`

- **1.2 Przerwa w Nadawaniu (`z1_m2.gd` `RADIO` — uzupełnienie pustej tablicy):**
  - EN:
    1. `Base to Silent Hour: the relay station went dead two weeks ago — and took the tunnel rail power with it.`
    2. `Start all four generators to power the handcar deeper into the zone. Watch the noise — the mast will wake the forest.`
  - PL:
    1. `Baza do Cichej Godziny: radiostacja zamilkła dwa tygodnie temu i odcięła zasilanie podziemnego toru.`
    2. `Odpalcie cztery generatory, żeby uruchomić drezynę w głąb strefy. Pilnujcie hałasu — maszt obudzi cały las.`

- **1.3 Gniazdo (`z1_m3.gd` `RADIO` — uzupełnienie pustej tablicy):**
  - EN:
    1. `The handcar tunnel ends below the timber depot. Something grew up from the old workings beneath the floor.`
    2. `Burn out every nest and clear the main shed — the pump hall to the river lies right beyond it.`
  - PL:
    1. `Tunel drezyny kończy się pod Składem przy tartaku. Spod starych chodników coś przerosło podłogę.`
    2. `Wypalcie wszystkie gniazda i oczyśćcie halę — tuż za nią jest przepompownia pod rzeką.`

- **B1 Pijawka (`z1_b1.gd` `RADIO` + poprawiony `BRIEF` PL):**
  - `RADIO` EN:
    1. `…the drainage hall under the river is flooded. The water moves on its own — don't wade in the dark.`
    2. `Flares show its shadow. Clear the hall so we can cross to the village on the far bank.`
  - `RADIO` PL:
    1. `…przepompownia pod rzeką jest zalana. Woda porusza się sama — nie brnijcie w ciemności.`
    2. `Flary pokazują cień pod powierzchnią. Oczyśćcie halę, żeby otworzyć przejście do wsi za rzeką.`
  - `BRIEF` PL *(poprawka rodzaju gramatycznego)*:
    - `W zalanej hali pod rzeką siedzi Pijawka. Światło pokazuje jej cień pod wodą, ale pełne obrażenia przyjmuje dopiero po wynurzeniu — zwab ją z zasadzki, potem uderz. Uważaj na przypływ.`
  - **Epilogi po misjach 1.1–B1 (`result_screen.gd`):**
    - *1.1:* EN `Patrol Seven is logged. The 3rd Brigade relay mast east of the ridge is still dead — move on it next.` / PL `Patrol Siedem odnotowany. Maszt przekaźnikowy 3. Brygady za grzbietem wciąż milczy — kierujecie się tam.`
    - *1.2:* EN `Carrier is back on the air, and the handcar rail is live. The tunnel leads straight under the timber depot.` / PL `Nośna wróciła w eter, a tor drezyny ma zasilanie. Tunel prowadzi prosto pod Skład przy tartaku.`
    - *1.3:* EN `The Vein offshoot is down, and the depot shaft is clear. Beyond the shed lies the flooded pump hall under the river.` / PL `Odnoga Żyły padła, szyb pod Składem czysty. Tuż za halą jest zalana przepompownia pod rzeką.`
    - *B1:* EN `The hall is quiet again — only the water drips. Faint carrier on 106.8 MHz from across the river: a church bell in the fog.` / PL `W hali znów cicho — tylko kapie woda. Zza rzeki przebija się słaba nośna 106,8 MHz: głuchy dzwon we mgle.`

- **Kryjówka (`z1_hub.gd` — progresywne radio zależne od postępu kampanii):**
  - *Start (przed 1.1):*
    - EN: `Old Facility 86 listening bunker, edge of the Kęszyca sector. Don't touch door D-7 in the engine room.` / `Restock. Swap guns at the armory. Check the board for the next job.`
    - PL: `Stary schron nasłuchowy Obiektu 86, skraj sektora Kęszyca. Nie ruszajcie drzwi D-7 w maszynowni.` / `Uzupełnijcie zapasy. Wymieńcie broń w zbrojowni. Sprawdźcie tablicę przed wyjściem.`
  - *Po 1.1:* EN `Patrol Seven is logged. The 3rd Brigade relay mast east of the ridge is still dead — move on it next.` / PL `Patrol Siedem odnotowany. Maszt przekaźnikowy 3. Brygady za grzbietem wciąż milczy — kierujecie się tam.`
  - *Po 1.2 (gdy uruchomiono generatory):*
    - EN: `…the relay mast is still humming. Whatever listens out there heard it too.`
    - PL: `…maszt radiostacji wciąż buczy. Cokolwiek tam nasłuchuje, też to słyszało.`
  - *Po 1.3:* EN `The Vein offshoot is down, and the depot shaft is clear. Beyond the shed lies the flooded pump hall under the river.` / PL `Odnoga Żyły padła, szyb pod Składem czysty. Tuż za halą jest zalana przepompownia pod rzeką.`
  - *Notatka ostrzegawcza przy drzwiach D-7 (`hub_prop.gd`, `hud.gd`, `Note.SCRAWL`):*
    - EN: `DOOR D-7` / `FACILITY 86 · SERVICE DUCT` — `Bolted shut from this side. Old service duct toward the pre-war MRU tunnels. If the knocking speeds up — do not answer, do not unbolt.`
    - PL: `DRZWI D-7` / `OBIEKT 86 · KANAŁ KABLOWY` — `Zabite deskami od tej strony. Stary kanał kablowy w stronę przedwojennych podziemi MRU. Jeśli stukanie przyspieszy — nie odpowiadać, nie otwierać.`
  - *Po B1 (ukończona Strefa I):*
    - EN: `The river crossing is open. 106.8 MHz carries a bell tolling in the dead village beyond the trees.`
    - PL: `Przejście pod rzeką otwarte. Na 106,8 MHz słychać bicie dzwonu z martwej wsi za lasem.`

### 8.3. Zredagowane taśmy (`tapes.gd`) i marki lampowe (`lamp_tokens.gd`)

#### Taśmy (6)
1. **`m1_dig` — SZURF NR 7 / SURVEY PIT No. 7** (`2 IX 1987`, Górnik W. Siemionow, brygada poszukiwawcza)
   - **PL:** *„Nagrywa? Dobra. Szurf siódmy, cztery metry poniżej starej sztolni z czterdziestego piątego. Przebiliśmy poniemiecki beton, a za nim żyła — nie ruda, nie woda, tylko coś ciepłego. Ciepłego, we wrześniu, pod ziemią. Kola uderzył kilofem i skała zadzwoniła jak dzwon. A potem coś odpowiedziało. Trzy uderzenia, trzy odpowiedzi, ten sam rytm, z głębi. Przestaliśmy. Ono też. Towarzysz inżynier mówi, że to echo od zasypanej komory. Echo nie czeka, aż skończysz. Zostawiam tu magnetofon i zasypujemy szurf. Jeśli ktoś to odkopie — nie stukajcie.”*
   - **EN:** *“Is it recording? Good. Pit seven, four metres below the old forty-five gallery. We broke through the German concrete and hit a vein — not ore, not water, something warm. Warm, in September, underground. Kolya swung the pick and the rock rang like a bell. Then something rang back. Three blows, three answers, the same rhythm, from deeper in. We stopped. So did it. The comrade engineer says it's an echo off a sealed chamber. An echo doesn't wait for you to finish. I'm leaving the recorder here and we're filling the pit in. If anyone digs this up — don't knock.”*

2. **`m1_box` — DZIENNIK PATROLU JW 2187 / PATROL LOG, UNIT 2187** (`4 X 1987`, Kpr. Łaskin, radiotelegrafista Patrolu Siedem)
   - **PL:** *„Patrol Siedem, dzień trzeci. Petrenko zaginął przy brodzie. Wołał nas spomiędzy drzew, a my odpowiedzieliśmy — to był błąd. Rozkaz porucznika: żadnych głosów, tylko znaki ręką. Kto padnie, temu zostawić nieśmiertelnik tam, gdzie leży, żeby następni trafili naszym śladem. Radio zostaje włączone. Żadnego znaku wywoławczego, tylko oddech, i zbliża się, ilekroć któryś z nas się odezwie. Zamykam tę taśmę i zapasową baterię w skrzyni. Jeśli przyszliście nas szukać — nie wołajcie nas po imieniu.”*
   - **EN:** *“Patrol Seven, day three. Petrenko went missing at the ford. He called to us from the trees and we answered — that was the mistake. Lieutenant's orders: no voices, hand signals only. Whoever falls, leave his tag where he lies, so the next ones can follow our trail. The radio stays on. No call sign, only breathing, and it comes closer whenever one of us speaks. I'm locking this tape and the spare battery in the box. If you came looking for us — don't call our names.”*

3. **`m2_dig` — LINIA GEOFONÓW B / GEOPHONE LINE B** (`19 IX 1987`, I. Orłowa, geofizyk)
   - **PL:** *„Linia geofonów B, odczyt o trzeciej w nocy. Las cichy, stacja nie nadaje, a wskazówka i tak chodzi. Kroki. Wolne, ciężkie, po każdym pauza, jakby nasłuchiwało. Podchodzą z głębi pod linię, stają pod masztem i tam zostają. Kiedy Grisza upuścił klucz, wszystkie zapisy skoczyły naraz — a potem wszystkie zamarły. Zakopałam szpule razem z czujnikami. Oficjalnie: osiadanie starych chodników. Nieoficjalnie — ono słyszy nas lepiej niż my jego.”*
   - **EN:** *“Geophone line B, three a.m. reading. The forest is quiet, the station is off the air, and the needle still moves. Steps. Slow, heavy, a pause after each one, as if listening. They come up under the line, stop under the mast and stay there. When Grisha dropped a wrench, every trace jumped at once — and then every trace went still. I've buried the reels with the sensors. Officially: settling old tunnels. Unofficially — it hears us better than we hear it.”*

4. **`m2_box` — ROZKAZ STACJI 86/14 / STATION ORDER 86/14** (`29 IX 1987`, Sierż. Dubin, kierownik radiostacji)
   - **PL:** *„Rozkaz z Obiektu 86, odczytany i nagrany zgodnie z instrukcją. Od dziś stacja nadaje wyłącznie ciągłą nośną, całą dobę, bez korespondencji głosowej. Generatory nie mogą stanąć, nawet do konserwacji. Nikt nam nie mówi dlaczego. Zeszłej nocy wszystkie cztery padły na jedenaście minut. W tej ciszy maszt buczał sam z siebie — niski ton, jak człowiek nucący z zamkniętymi ustami. Kiedy wróciło zasilanie, przestał. Nie sypiam już w budce przy maszcie.”*
   - **EN:** *“Order from Facility 86, read out and recorded as instructed. From today the station transmits continuous carrier only, round the clock, no voice traffic. The generators are not to stop, not even for maintenance. Nobody tells us why. Last night all four went down for eleven minutes. In that silence the mast hummed on its own — a low note, like a man humming with his mouth shut. When the power came back, it stopped. I don't sleep in the hut by the mast any more.”*

5. **`m3_dig` — KORZENIE W SKALE / ROOTS IN THE ROCK** (`24 IX 1987`, Brygadzista A. Riabow, brygada 3)
   - **PL:** *„Nad nami nie ma drzew, więc to nie są korzenie. Szare, grube jak ramię, idą przez glinę w stronę tartaku i Składu. Ciepłe w dotyku. Przecięliśmy jeden siekierą — krwawił, a cała ściana drgnęła, jakby coś daleko się wzdrygnęło. Od tamtej pory brygada co rano znajduje nowe, zawsze tam, gdzie poprzedniego dnia pracowaliśmy najgłośniej. Kierownictwo mówi: ciąć dalej. Ja mówię, że to karmimy.”*
   - **EN:** *“There are no trees above us, so these aren't roots. Grey, thick as an arm, running through the clay toward the sawmill and the store. Warm to the touch. We cut one with an axe — it bled, and the whole wall twitched, as if something far away had flinched. Since then the crew finds new ones every morning, always where we worked loudest the day before. Management says keep cutting. I say we're feeding it.”*

6. **`m3_stash` — DLA ANI / FOR ANYA** (`1 X 1987`, Górnik P. Gusiew)
   - **PL:** *„Aniu, to ja. Szepczę, wybacz. Siedzimy na antresoli nad Składem, ośmiu nas, bez światła. Na dole to chodzi między regałami i staje, kiedy ktoś za głośno odetchnie. Radio w biurze ciągle puszcza nasze głosy — śmiech Miszy, rozkazy brygadzisty z zeszłego tygodnia — a Misza siedzi tu obok mnie. Jeśli to do ciebie dotrze, nie przyjeżdżaj i nikogo nie przysyłaj. A jeśli usłyszysz mnie w radiu, to nie ja. Nie odpowiadaj.”*
   - **EN:** *“Anya, it's me. I'm whispering, forgive me. We're up on the loft above the store, eight of us, no light. Down below it walks between the shelves and stops whenever someone breathes too loud. The radio in the office keeps playing our voices — Misha's laugh, the foreman's orders from last week — but Misha is sitting right here next to me. If this reaches you, don't come for me and don't send anyone. And if you hear me on the radio, it isn't me. Don't answer.”*

#### Marki lampowe (4)
1. **`m1_214` (W. Siemionow):** *„Mosiężna marka lampowa nr 214 z wybitym napisem OBIEKT 86 — SZYB 2. Każdy górnik wieszał markę na tablicy w lampowni, kiedy zjeżdżał, i zabierał ją, kiedy wyjeżdżał. Na tablicy pod numerem 214 wciąż wisi pusty haczyk. Książka zjazdów, 2 września: zjazd 06:10. Wyjazd: kreska.”* *(EN: `OBJECT 86` na stemplu radzieckim lub `FACILITY 86 — SHAFT 2`)*
2. **`m1_227` (N. Kolesnikow):** *„Marka nr 227, z jednej strony wytarta do gładka kciukiem. W książce zjazdów Kolesnikow N. zjeżdża o 06:10, tej samej minuty co Siemionow. Ktoś dopisał później ołówkiem przy obu nazwiskach: szurf zasypany z polecenia. Szurf zasypano gruzem, a wlot zabetonowano. Marka wyszła ze skorupy czegoś, co kopie.”*
3. **`m2_3105` (G. Fiedin):** *„Marka nr 3105, stacja radiowa, obsługa geofonów. W książce Fiedin G. wypisuje się 19 września o 03:20 do sprawdzenia linii B. Następna linijka jest innym pismem: Fiedin nie wrócił. Linia B notuje kroki.”*
4. **`m2_3112` (P. Zajcew):** *„Marka nr 3112, z haczykiem wygiętym od zerwania w pośpiechu. Zajcew P., monter linii, zszedł 28 września spleść kabel pod masztem — tej nocy, gdy generatory stanęły na jedenaście minut. Dalej w książce nic nie ma. Jego lampę znaleziono po zewnętrznej stronie ogrodzenia masztu, wciąż zapaloną.”*

### 8.4. Dedykowane linijki akt Lab 3 dla broni specjalnych (`lab_view.gd`)
Zamiast jednej powtarzanej linijki dla każdej broni:
- **LR-7:** `Teczka LR-7 · przejęte z █ — nie kierować wiązki na █.` / `File LR-7 · recovered from █ — do not point beam at █.`
- **HKM-9:** `Teczka HKM-9 · próba wypalenia █ w sektorze █ — wynik niepełny.` / `File HKM-9 · burn trial on █ in sector █ — partial result.`
- **WRATH-4:** `Teczka WRATH-4 · próby burzenia w █ — uwaga na echo w stropie.` / `File WRATH-4 · breach trials in █ — watch roof resonance.`
- **FALCON-6:** `Teczka FALCON-6 · układ naprowadzania z █ — gubi cel w ciszy.` / `File FALCON-6 · seeker rig from █ — loses lock in silence.`
- **SPECTER-1:** `Teczka SPECTER-1 · prototyp z Lab 3 — jeden strzał budzi cały █.` / `File SPECTER-1 · Lab 3 prototype — one shot wakes the whole █.`
- **SINEW-6:** `Teczka SINEW-6 · cichy wyrzutnik dla zwiadu w █ — bełty wracają.` / `File SINEW-6 · silent launcher for recon in █ — recover bolts.`

### 8.5. Zaktualizowane pasma radia na stronę `da87-site` ([radio.ts](file:///C:/deadair87/da87-site/src/radio.ts))
- **87,1 MHz — Obiekt 86 · Ostatnia transmisja #14/87** *(ODZYSKANO · ENKLAWA KĘSZYCA)*: *Czterdzieści sekund oddechu przy otwartym mikrofonie. Potem: „Nie strzelajcie. On nie widzi. On słyszy.”*
- **91,4 MHz — Patrol Siedem · Bród w Borze Ciemnym (Misja 1.1)** *(PRZECHWYCONO · STREFA I)*: *„Patrol Siedem do Stacji. Woda po pas. Coś pod zerwanym mostem obudziło się po serii Petrenki—”* *(usunięta kolizja z `K-2`!)*
- **103,6 MHz — Anomalia Mimika · Zakłócone wezwanie** *(ANOMALIA · ECHO MIMIKA)*: *Kanał oddziału powtarza własne wołanie z opóźnieniem 0,5 s i o ton za nisko. Brak pulsu na telemetrii.*
- **106,8 MHz — Przekaźnik Martwej Wsi · Za rzeką** *(SŁABA NOŚNA · STREFA II)*: *Zanikająca nośna zza rzeki od strony wysiedlonej wsi przy poligonie: głuchy dzwon we mgle, drapanie za drzwiami piwnic — i martwa cisza.*

---

## 9. Zasady pisania kolejnych tekstów (Style Guide)

1. **Zimnowojenny konkret, zero patosu:** Pisz jak dziennik zjazdów, rozkaz stacji, raport z nasłuchu albo szept na kasecie. Zamiast „pradawne zło” — *„ciepła żyła, we wrześniu, cztery metry pod betonem z 1945”*.
2. **Nie tłumacz tajemnicy 1945 roku:** Każdy dokument pokazuje wyłącznie fragment (skutki, pomiary, strach ludzi), nigdy pełnej genezy zjawiska.
3. **Dźwięk jest osią każdej historii:** W każdej taśmie i odprawie kluczowy zwrot wiąże się ze słuchem, echem, ciszą, drganiem albo głosem w radiu.
4. **Dwujęzyczna dyscyplina:** Każda linia tekstu w grze (w tym dynamiczne linie radia z `mission.gd`) musi przechodzić przez `tr()` i mieć dokładny odpowiednik w `prototype/translations/ui.csv`.

---

## 10. Checklista wdrożenia kanonu w obu repozytoriach

### Repozytorium `gameon/` (na osobnej gałęzi → PR do `main`)
- [x] `GDD.md`: zaktualizować §1, §3, §7.1 (Kleszcz), §7.4 (Dzwonnik), §8.1 (`P-83`), §9 (Ziemia Lubuska, 6 stref, usunięcie starych nazw postaci), §20.
- [x] `ZONE2_PLAN.md`: zaktualizować opis strefy (wysiedlona wieś za rzeką przy Wędrzynie, boss **Dzwonnik**, Kapłan już w kodzie).
- [x] `prototype/scripts/mission.gd` & `hud.gd`: przetłumaczyć `FINALE_RADIO` / `FINALE_RADIO_ABOVE` przez `tr()`, zmienić nadawcę na `BASE — RADIO` i treść na wersję z §8.2.
- [x] `prototype/scripts/maps/z1_m1.gd`, `z1_m2.gd`, `z1_m3.gd`, `z1_b1.gd`, `z1_hub.gd`: uzupełnić `RADIO`, wdrożyć progresywne radio w kryjówce i poprawić `BRIEF` B1.
- [x] `prototype/scripts/main_menu.gd`: zaktualizować `_NOTES` (§8.1).
- [x] `prototype/scripts/tapes.gd` & `lamp_tokens.gd`: wgrać zredagowane teksty z §8.3.
- [x] `prototype/scripts/station_kit.gd`: zmienić `SQUAD “QUIET HOUR”` → `SQUAD “SILENT HOUR”`.
- [x] `prototype/scripts/stations/lab_view.gd`: podpiąć dedykowane linijki akt z §8.4.
- [x] `prototype/scripts/result_screen.gd`: dodać epilog B1 z §8.2.
- [x] `prototype/translations/ui.csv`: zsynchronizować wszystkie nowe/zmienione klucze EN/PL (w tym `Patrol Siedem`, `Obiekt 86` / `Facility 86`, `FINALE_RADIO`).

### Repozytorium `da87-site/` (osobny commit/PR)
- [x] `src/components/home/Transmission.astro`, `src/presskit.json`, `src/i18n.ts`: zmienić *Syberia / jezioro Bajkał / meteoryt tunguski / kopalnia uranu* na *zachodnią Polskę (Ziemia Lubuska), październik 1987, enklawę PGW AR (Kęszyca Leśna / MRU / Obiekt 3003) i tajny Obiekt 86*.
- [x] `src/components/home/CampaignMap.astro`, `src/components/home/Gameplay.astro`, `src/dossier.ts`: zaktualizować opisy stref I–VI (Podziemia MRU, Obiekt 3003 / schrony T-7, Dzwonnik zamiast B2 Kapłan, Kleszcze zamiast Pijawek w II), poprawić `P-64` → `P-83`, dopisać `1.2` do stref Ślepca, zaktualizować akta Stalkera (skupiony ogień spowalnia / rzuca na kolana) oraz zamienić angielskie `Trzosek`/`Trzoski` na `Cutpurse`/`Cutpurses`.
- [x] `src/radio.ts`: podmienić `K-2` na Petrenkę w `91.4 MHz` i doprecyzować opisy pasm (§8.5).
- [x] `src/scripts/mimicLogic.ts`: rozdzielić kryptonimy oddziału (`S-1`..`S-4`) od Patrolu Siedem i geofizyk Orłowej.
- [x] Mapa ekspedycji (`public/img/map-en-1280.webp`, `map-pl-1280.webp` i źródło w `gameon/art_src/maps_campaign/`): zweryfikowane i zaktualizowane pod Ziemię Lubuską (Kęszyca Leśna / MRU / Obiekt 3003 Templewo / schrony T-7 / Dzwonnik B2).
