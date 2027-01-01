# HANDCAR_RIDE_PLAN: gracz i drezyna w jednym rytmie

Zgłoszenie z gry (2026-12-10, 1.2, build 1.7.831): podczas jazdy pompujący gracz nie wygląda, jakby napędzał drezynę.
Stoi w dowolnym miejscu pokładu z bronią w rękach, a dźwignia kiwa się obok we własnym tempie. Plan rozkłada problem
na mechanikę obrazu drezyny (dźwignia i koła), pozę pompującego, miejsce przy rączce, pasażerów i sieć.

Zakres R0: to poprawka jakości ruchu i póz, dozwolona mimo zamrożenia (decyzja 2026-12-09). Nie zmienia mocy pompowania,
prędkości, hałasu ani tego, kto może pompować. Nie dodaje modeli: dźwignia i koła to istniejące `art/items3d/handcar_lever.glb`
i `handcar_wheel.glb`. Jedyna nowa bryła to opcjonalne poprzeczne drążki rączek budowane w kodzie (D3).

**Stan:** decyzje przyjęte 2026-12-11 (§3). E0 + E1 w 1.7.834 (kąt z drogi, przegub wyżej, drążki rączek, pomiary w `--ridetest`),
E2 + E3 w 1.7.835 (dłonie na drążku, miejsce przy rączce, `tools/test_pump_pose.gd`), E5 w 1.7.836 (miejsce pasażera od właściciela,
drezyna klienta bez cofania), E4 w 1.7.837 (pochylenie pasażerów, szarpnięcie przy dojeździe, bot przy wolnej rączce). Zostaje E6.

Analiza na `main` ba04bb91 (1.7.830): `handcar.gd`, `player.gd`, `char3d.gd`, `view3d.gd`, test `--smoothnet=ride`.

## 1. Stan dziś

| Element | Jak działa | Skutek |
|---|---|---|
| Faza drezyny | `_phase += speed · dt · 0,09` w `_physics_process`, każdy peer całkuje ją sam z prędkości | faza nie wynika z przejechanej drogi; peery się rozjeżdżają |
| Dźwignia | `rotation = sin(1,6 · _phase) · 0,38` (jedzie) albo `· 0,05` (stoi) | częstotliwość 0,0229 · v Hz: **2,2 Hz** przy 95 px/s (jeden pompujący), **2,6 Hz** przy 115 px/s (sam bez bota albo z botem), **3,0 Hz** przy 130 px/s; człowiek pompuje ok. 1 Hz. Amplituda przeskakuje 0,05 → 0,38 od 5 px/s albo od pierwszej chwili pompowania |
| Koła | kąt = `_phase` (drugie koło + 0,7 rad), czyli 0,09 · v rad/s | koło 3D ma średnicę 4 px (`view3d.gd` `WHEEL_D`), więc toczenie bez poślizgu to v / 2 px. Przy 115 px/s powinno być 57,5 rad/s, jest 10,4: koła kręcą się **5,5× za wolno** i ślizgają się po szynie |
| Dźwignia w 3D | model 32,4 × 8,0 × 4,5 px: gruba belka (0,3 m) ze słupkami uchwytów na końcach (wierzch słupka 3,7 px nad osią, 15 px od niej). Przegub 13 px nad torem, a drezyna stoi w korycie (`DECK_TOP` 5,35 px niżej), więc oś leży 7,65 px (0,63 m) nad pokładem — **pomiar z 2026-12-11; wcześniej plan liczył 1,06 m bez koryta** | uchwyty chodzą między ok. 0,1 a 1,0 m nad pokładem (kolano), a przy 0,38 rad spód końca belki schodzi 2 px **pod pokład** |
| Pompowanie | `player.pumping` (lokalnie) i `work_pose = STAND` (replikowane) dają stan `work`: ogólny klip pracy rąk na wysokości piersi. Postęp klipu to czas od wejścia w stan (`_work_t`), zwrot do środka obrysu drezyny (`work_dir`) | dłonie nie dotykają rączki, rytm klipu nie ma związku z dźwignią. Broń zostaje w rękach (`armed = false` dostają tylko stanowiska warsztatu) |
| Miejsce | oferta [E] obejmuje cały pokład (88 px), pompuje się z każdego miejsca | pompujący stoi gdziekolwiek, także na końcu pokładu daleko od rączki (zrzut z gry) |
| Pasażerowie | lokalny: `_carry_riders` (krok drezyny przez `move_and_collide`); zdalny: obraz z bufora stanów względem drezyny (`_net_p`, 1.7.817); `velocity.x` = 0, więc stan `idle`, bez tupania (1.7.437) | ciało nie reaguje na ruszanie (80 px/s²) ani hamowanie (70 px/s²) |
| Boty | stoją w slotach `slot_x` −26 / 0 / +26 px; nie pompują, dokładają 0,5 mocy, gdy pompuje człowiek | środkowy slot wypada pod przegubem dźwigni (bot w słupku); moc bota nie ma obrazu |
| Sieć | `test_net_session.sh` `smooth_ride` bywa czerwony (`rel_step` 148 px: CI 2026-12-09 na fix/enemy-death-side i na #991) | po przycięciu u hosta albo klienta drezyna u klienta odjeżdża od pasażera z paczek. Wtedy `aboard()` zwraca false, `_net_carrier()` daje null, poprawka względem drezyny wyłącza się i obraz skacze |

## 2. Cel

- Dźwignia i koła są funkcjami **drogi przejechanej przez drezynę**, a nie całkowanej fazy. Ta sama droga daje ten sam kąt na każdym peerze.
  Koła toczą się bez poślizgu, dźwignia robi ok. 1 suw na sekundę przy prędkości przelotowej.
- Pompujący stoi przy rączce, przodem do przegubu, i trzyma rączkę obiema dłońmi. Ciało pracuje z rączką: w dół pochylenie tułowia
  i ugięte kolana, w górę wyprost. Stopy stoją na pokładzie bez poślizgu, broń jest schowana na czas pompowania.
- Pompować może naraz do 4 osób (dwie rączki, po dwa miejsca w głąb), czyli tyle, ile dziś. Moc się nie zmienia.
- Pasażer, który nie pompuje, odchyla się przy ruszaniu i hamowaniu.
- Kolega widziany przez sieć pompuje w rytm dźwigni, którą widzimy u siebie. Nie wymaga to nowych danych w sieci.
- Pomiar: odległość dłoni od rączki poniżej 3 cm przez cały suw, u hosta i u klienta.

## 3. Decyzje

**Przyjęte 2026-12-11:** rekomendacje — D1 (a), D2 (a), D3 (a), D4 (a), D5 (a); D6 rozstrzyga film z E2.

| | Pytanie | Warianty | Rekomendacja |
|---|---|---|---|
| D1 | Co napędza dźwignię | (a) sprzężona z kołami jak w prawdziwej drezynie: faza z drogi, dźwignia chodzi zawsze, gdy drezyna jedzie; (b) chodzi tylko przy pompowaniu (wolne koło) | **(a)**: jedno źródło prawdy, deterministyczne u wszystkich. Gracz, który puszcza [E], zdejmuje ręce z rączki (przejście 0,15 s) |
| D2 | Gdzie stoi pompujący | (a) ciało 2D podjeżdża do rączki w ≤ 0,25 s, więc hitbox jest tam, gdzie model; (b) przesuwa się tylko model 3D; (c) oferta [E] tylko przy rączkach | **(a)**: przy (b) wrogowie trafialiby gracza w miejscu, gdzie go nie widać; (c) zmienia sterowanie |
| D3 | Ile miejsc przy dźwigni | (a) 4: dwie rączki, przy każdej dwa miejsca w głąb (z osi toru ±0,18 m, `PUMP_DZ`). Rączka modelu ma 0,37 m szerokości, więc dochodzą poprzeczne drążki na całą szerokość pokładu (walec ok. 1,0 m budowany w kodzie); (b) 2 miejsca, co ogranicza moc dla 3–4 graczy | **(a)**: bez zmiany rozgrywki |
| D4 | Koła | (a) uczciwe toczenie: 9 obr./s przy 115 px/s, przy 45 FPS możliwy efekt stroboskopu; (b) obraz ograniczony do ok. 3 obr./s | **(a)**, sprawdzić na filmie w E1. Przy stroboskopie: (b) z rozmyciem szprych. **E1: (b) z rachunku** (patrz E1), limit 16 rad/s |
| D5 | Broń przy pompowaniu | (a) schowana jak przy stanowiskach (`armed = false`), dobycie po puszczeniu [E] (`draw_time` broni, 0,3 s); (b) w jednej ręce | **(a)**: dwie dłonie na rączce, a strzelać i tak nie można (`pumping`) |
| D6 | Skok rączki | 0,38 rad albo 0,30 rad | **E1: 0,30 rad z geometrii** — przy 0,38 koniec belki wchodzi w pokład nawet po podniesieniu przegubu; film w E2 może jeszcze zmniejszyć |

## 4. Etapy

**E0 — pomiar i narzędzia (w PR razem z E1, 1.7.834).**
- `--ridetest` (headless, prawdziwa mapa 1.2, `main.gd` `_ride_test_rhythm`), przez pierwsze 5 s pompowania klatka po klatce:
  - koła toczą się bez poślizgu do limitu obrotów, nie szybciej niż limit i w dobrą stronę (obroty z drogi i prędkości, nie z kroku
    fizyki — stop-klatka trafienia, `feel.gd`, skraca krok gry);
  - dźwignia: liczba suwów na sekundę przy prędkości przelotowej (z przejść przez zero) zgodna z `speed / STROKE_PX` i w 0,8–1,35 Hz;
  - sprite dźwigni ma kąt z drogi (tylko ze sprite'ami HD, czyli nie w headless);
  - spód końca belki nad pokładem w skrajnym położeniu, drążek rączki 0,65–1,5 m nad pokładem.
  Odległość dłoni od rączki dojdzie w E2 (osobny test narzędziowy z modelem postaci — headless nie ma widoku 3D).
- Stan zastany zmierzony z kodu przed E1 (§1): koła 5,5× za wolno i w złą stronę, dźwignia 2,2–3,0 Hz, koniec belki 2 px pod pokładem.
- Filmy (`--shotride`, okno z `override.cfg` QA) czekają na chwilę, kiedy okno gry nie przeszkodzi graczowi; kadr drezyny z postacią
  sprawdzony renderem w Blenderze (korpus, dźwignia i postać z GLB w pozycjach z gry).

**E1 — drezyna: kąt z drogi (1.7.834).** Zmiany w `handcar.gd`:
- `ride_x() = start_x − position.x`; u klienta to wygładzone położenie, które i tak rysujemy;
- `lever_angle() = sin(TAU · ride_x / STROKE_PX) · LEVER_AMP`: `STROKE_PX` 105 px daje 0,9 Hz przy 95 px/s, 1,1 Hz przy 115 i 1,24 Hz przy 130.
  Amplituda stała: kąt jest funkcją drogi, więc ciągły (sprzężenie z kołami, D1), bez skoku 0,05 → 0,38 i bez kiwania na postoju;
- koła: toczenie z drogi (`WHEEL_R` 2 px, promień koła 3D; od 1.7.888 2,75 px — koło 0,45 m z `tools/handcar3d.py`, po dwa na każdej szynie, przy 115 px/s 42 rad/s, limit bez zmian) do limitu `WHEEL_W_MAX` 16 rad/s. D4: wariant (b) bez filmu, z rachunku —
  przy 115 px/s koło robi 57,5 rad/s, czyli 55° na klatkę przy 60 FPS i 73° przy 45 FPS, a szprychy są co 60°, więc obraz kręciłby się
  wstecz albo stał. 16 rad/s to do 30° na klatkę przy 30 FPS. Do 32 px/s (ruszanie, hamowanie) koła toczą się dokładnie, wyżej obraz
  nie nadąża za drogą. Kąt kół wynika z drogi klatki, nie musi być wspólny między peerami. Przy okazji: kierunek był odwrotny, koła jadącej
  na zachód drezyny kręciły się jak przy jeździe na wschód;
- przegub dźwigni wyżej: `LEVER_PIVOT` (0, −15) zamiast (0, −13), czyli oś 9,65 px (0,79 m) nad pokładem, belka na wierzchołku słupa pompy
  (render w Blenderze, `--ridetest`). Drążek rączki chodzi między 0,72 a 1,44 m (biodro–pierś postaci 1,8 m), spód końca belki zostaje 1 px
  nad pokładem;
- API: `handle_point(side)` (środek drążka, px świata 2D), `handle_rel(side, feet)` (drążek względem stóp tak, jak stoi w 3D),
  `pump_spot(side)` (x stóp pompującego, `PUMP_DX` 20 px, w E2 19 px); `PUMP_DZ` 0,18 m na dwa miejsca w głąb (pokład ma ±0,41 m, nie ±0,3 + stopa);
- `view3d.gd` `_add_pump_bars`: poprzeczne drążki (walec 0,76 m, Ø 7 cm) jako dzieci przegubu dźwigni, środek w `GRIP`.
Kąty liczy `_update_hd` w `_physics_process` po ruchu drezyny (wcześniej przed ruchem, klatkę za nim). Obraz 3D czyta kąt ze sprite'a 2D,
a cała drezyna i tak przesuwa się krokiem fizyki, więc nie ma osobnych schodków. `_phase` usunięty.

**E2 — poza pompowania (`char3d.gd`, 1.7.835).**
- Zamiast nowego stanu w `AW_STATES` nakładka na postój, tak jak praca przy stole (`work`): `player.gd` podaje stan `idle`, a
  `char3d.gd` dostaje `pump` (cel 0/1, przejście `PUMP_TIME` 0,15 s), `pump_hand` (środek drążka względem stóp, m, z
  `handcar.gd` `handle_rel`) i `pump_z` (miejsce w głąb). Nogi i postawa zostają z klipu postoju: stopy stoją, a ugięcie bioder zgina kolana.
- `_pose_pump_hands`: obie dłonie IK-iem na drążek, nachwyt. Wnętrze dłoni leży na wierzchu drążka, palce schodzą nad nim w dół
  (`PUMP_FINGERS` 35°) i obejmują go (zgięcie 1,0). Dłonie stoją na szerokość barków (±0,19 m), przycięte do długości drążka.
  Bliższa barkowi dłoń bierze bliższy punkt, więc ręce się nie krzyżują.
- Tułów i biodra idą za wysokością drążka: od 14° pochylenia w górnym położeniu (drążek 0,47 m przed stopami na wysokości barku) do 34°
  i 0,16 m ugięcia w dolnym. Tułów przodem do drążka (bez skrętu ku kamerze), głowa bez rozglądania się i bez celowania.
- `player.gd`: pompuje, kto stoi na pokładzie w pozie STAND (`work_pose` replikowane), więc zdalny gracz pompuje u nas w rytm naszej
  dźwigni. Broń schowana (`armed = false`) od chwycenia [E], także w drodze do rączki. Od 1.7.1149 broń z rąk wisi wtedy na plecach
  albo tkwi w kaburze (`gun_slung`), wcześniej znikała.
- Pomiar (`tools/test_pump_pose.gd`, mężczyzna i kobieta, obie rączki, sam i drugi w głąb, 3 suwy przy 115 px/s): nadgarstki 1,4–2,0 cm
  od celu, wnętrze dłoni 1,2–1,5 cm od wierzchu drążka, biodra 0,15 m niżej i tułów 17–18° bardziej pochylony w dolnym położeniu.
  Pierwsza wersja (stopy 0,4 m za drążkiem, pochylenie 0–24°) nie sięgała: ramię ma 0,53 m, a drążek w górze leżał 0,64 m przed barkiem.
- Bez wykroku i kotwicy stóp: postać stoi w miejscu na pokładzie (drezyna wozi ciało), stopy z postoju nie suną.

**E3 — miejsce przy rączce (`player.gd`, `handcar.gd`, 1.7.835).**
- `handcar.gd` `pump_slots()`: każdy peer liczy miejsca tak samo z replikowanych danych. Rączka po stronie, na której gracz stoi;
  przy jednej rączce najwyżej dwóch (nadmiar przechodzi na drugą), kolejność po nazwie gracza. Sam stoi na osi toru, dwóch rozchodzi się
  o `PUMP_DZ` (0,18 m) od osi: pierwszy dalej od kamery, drugi bliżej.
- Trzymając [E], właściciel idzie do `pump_spot` (19 px od środka, `PUMP_GLIDE_V` 80 px/s, hamuje przy miejscu), z animacją kroku,
  potem staje przodem do przegubu. Rączka wschodnia patrzy na zachód (w stronę jazdy), zachodnia na wschód.
- Po puszczeniu [E] gracz zostaje, gdzie stał, i dobywa broń. Moc, hałas i oferta [E] bez zmian.
- `--ridetest`: pompujący stoi 0,4 px od miejsca, przy rączce wschodniej, przodem na zachód, w postoju.

**E4 — pasażerowie i boty.** Wdrożone w 1.7.837.
- (a) Pasażer, który nie pompuje: `handcar.gd` `accel` to przyspieszenie z `speed` (replikowana, więc każdy peer liczy to samo),
  filtr pierwszego rzędu 0,2 s; krok prędkości z paczki wchodzi jako Δv / 0,2 s niezależnie od długości klatki (hitstop go nie wzmacnia).
  `player.gd` `_ride_inertia` daje pochylenie 5° na 80 px/s² (`ACCEL`), najwyżej 5°: w tył przy ruszaniu, w przód przy hamowaniu.
  `char3d.gd` `ride_lean` goni je najwyżej 40°/s, więc zwrot postaci go nie przerzuca. Pompujący się nie pochyla, bo trzyma dźwignię.
- Krok wyrównujący: zwykła jazda hamuje najwyżej 70 px/s², więc próg nie dotyczy hamowania. Dotyczy nagłego zatrzymania: spadek prędkości
  o ponad 30 px/s w jednej klatce (dojazd do końca toru, 115 → 0) zwiększa `jolt`. Każdy pasażer na pokładzie, także dotychczasowy
  pompujący, dostaje `char3d.gd` `lurch`: tułów 14° do przodu, przednia stopa 0,14 m naprzód. To ta sama sprężyna i krok co reakcja
  na trafienie z tyłu, bez licznika trafień.
- (b) Boty: miejsca na pokładzie `RIDE_SLOTS` −30 / +30 / +37 px (było −26 / 0 / +26 — środkowy stał w słupie pompy). Gdy człowiek
  pompuje, a bot nie ma wroga w `BOT_ENGAGE_RANGE`, nie podnosi kolegi ani nikt nie leży na pokładzie, serwer daje mu rączkę
  (`bot_pump_side`): boty po nazwie zajmują rączkę z większą liczbą wolnych miejsc (dwa przy każdej). Bot dosuwa się jak człowiek
  (`PUMP_GLIDE`), przy miejscu dostaje `work_pose` STAND. Poza jest replikowana, więc każdy peer liczy jego rączkę w `pump_slots`.
  Moc bez zmian: bot dalej dodaje 0,5, gdy pompuje człowiek.
- `--ridetest`: miejsca pasażerów, bot przy rączce zachodniej (0,5 px od miejsca po 0,3 s), szarpnięcie przy dojeździe (115 px/s),
  po dojeździe bot puszcza rączkę. `tools/test_pump_pose.gd`: pochylenie ±5° (tułów 3,6–4,5°) i szarpnięcie (szyja 5,2–6,3°, stopa 0,14 m).

**E5 — sieć.** Wdrożone w 1.7.836.
- Przyczyna czerwonego `smooth_ride` (`rel_step` 14,6 i 2,07 px w CI): po przycięciu hosta drezyna u klienta jedzie dalej z ostatniej
  prędkości i wyprzedza serwerową o prędkość × przestój. Paczka pasażera, która przyszła w tym czasie, liczyła miejsce na pokładzie względem
  wysuniętej drezyny, a `aboard()` z paczki potrafiło na chwilę zrzucić pasażera z pokładu. Odtworzone lokalnie: trzy przycięcia hosta
  (0,12, 0,25 i 0,4 s) w `--smoothnet=ride` dawały `rel_step` 16,4–17,1 px.
- Zamiast histerezy: właściciel postaci wysyła miejsce na pokładzie liczone u siebie (`player.gd` `ride_dx`, getter czytany przez
  synchronizator razem z `position`, NAN poza drezyną). Odbiorca stawia pasażera w `ride_dx` + swoje położenie drezyny (`_net_p`) i według
  tej wartości rozstrzyga, czy kolega stoi na pokładzie (`deck_dx`: `pump_slots`, `_pump_slot`, postać na osi toru w widoku 3D). Rączka
  i strona są więc u każdego peera takie same jak u właściciela, bez progów i zapasów obrysu.
- Drezyna u klienta (`handcar.gd` `_client_tick`): bez stanu z serwera dłużej niż `SYNC_EXTRAP` (0,25 s) staje, a jadąca nie cofa się przy
  korekcie — czeka, aż serwerowa ją dogoni. Wcześniej korekta 8/s po przestoju cofała drezynę, dźwignię i pasażerów.
- Kąt dźwigni u klienta jest już funkcją wygładzonego położenia (E1), a dłonie biorą rączkę z tego samego położenia co klatka obrazu, więc
  korekta nie odrywa ich od drążka. Odległości dłoni od rączki w sieci nie mierzymy: w trybie headless nie ma modeli 3D, a pozę z danych
  wejściowych sprawdza `tools/test_pump_pose.gd`.
- `--smoothnet=ride`: host ma trzy przycięcia, klient sprawdza `rel` z `ride_dx` (≤ 3 px), `rel_step` < 2 px, miejsce przy rączce
  (|`rel` − `PUMP_DX`| < 2,5 px), kolegę w `_pump_slot` po stronie wschodniej w ≥ 98% klatek jazdy i brak kroku drezyny wstecz.
  Host włącza drezynę przez `activate()` (wcześniej `enabled = true` nie docierało do klienta).

**E6 — domknięcie.**
- Film po zmianach (`--shotride`, okno, `override.cfg` QA): bok, zbliżenie na dłonie, dwóch pompujących (host i klient).
- GDD §9 (drezyna), `prototype/README.md`, `TESTS.md` i lista testów w `CLAUDE.md`, jeśli dojdzie test.
- Pytanie do `PLAYTEST.md`: „Czy pompowanie drezyny wygląda, jakbyś ją napędzał?”.

E1–E5 zmieniają grę: każdy PR podbija `config/version` i dodaje wiersz w `CHANGELOG.md`. Kolejność E1 → E2 → E3 jest wiązana (poza
potrzebuje kąta z E1, miejsce — pozy z E2). E4 i E5 mogą iść równolegle po E1.

## 5. Ryzyka

- **D1 (a) przy hamowaniu bez pompujących:** dźwignia dalej chodzi. Gracz, który puścił [E], musi zdjąć dłonie, zanim rączka je pociągnie.
  Przejście 0,15 s i ręce schodzą do broni.
- **Korekta położenia u klienta:** każdy skok położenia (snap powyżej 48 px) przeskakuje fazę. Rzadki (teleport, reset); wtedy dłonie
  przechodzą do nowej rączki przez 0,15 s zamiast skakać.
- **Stroboskop kół (D4):** ocena na filmie, wariant zapasowy opisany w D4.
- **Przesunięcie ciała do rączki (D2):** 0,25 s ruchu bez kroków mogłoby wyglądać jak ślizg. Poza `pump` dostaje krok dostawny z prędkości
  tego przesunięcia (ten sam mechanizm co krok z prędkości, `_char_anim` `vx`).
- **Koszt:** IK dłoni i poza z kodu to ten sam rząd kosztu co praca przy stole. Do 4 pompujących, tylko na drezynie.

## 6. Pliki

`scripts/handcar.gd` (kąty, rączki, miejsca), `scripts/view3d.gd` (koła i dźwignia z kątów, drążki rączek), `scripts/char3d.gd` (stan `pump`),
`scripts/player.gd` (`_char_anim`, przesunięcie do rączki, histereza pasażera, boty), `scripts/main.gd` (`--ridetest`, `--smoothnet=ride`),
`tools/test_net_session.sh`, dokumenty z E6.
