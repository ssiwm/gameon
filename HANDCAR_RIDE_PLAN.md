# HANDCAR_RIDE_PLAN: gracz i drezyna w jednym rytmie

Zgłoszenie z gry (2026-12-10, 1.2, build 1.7.831): podczas jazdy pompujący gracz nie wygląda, jakby napędzał drezynę.
Stoi w dowolnym miejscu pokładu z bronią w rękach, a dźwignia kiwa się obok we własnym tempie. Plan rozkłada problem
na mechanikę obrazu drezyny (dźwignia i koła), pozę pompującego, miejsce przy rączce, pasażerów i sieć.

Zakres R0: to poprawka jakości ruchu i póz, dozwolona mimo zamrożenia (decyzja 2026-12-09). Nie zmienia mocy pompowania,
prędkości, hałasu ani tego, kto może pompować. Nie dodaje modeli: dźwignia i koła to istniejące `art/items3d/handcar_lever.glb`
i `handcar_wheel.glb`. Jedyna nowa bryła to opcjonalne poprzeczne drążki rączek budowane w kodzie (D3).

**Stan:** decyzje przyjęte 2026-12-11 (§3), wdrożenie od E0.

Analiza na `main` ba04bb91 (1.7.830): `handcar.gd`, `player.gd`, `char3d.gd`, `view3d.gd`, test `--smoothnet=ride`.

## 1. Stan dziś

| Element | Jak działa | Skutek |
|---|---|---|
| Faza drezyny | `_phase += speed · dt · 0,09` w `_physics_process`, każdy peer całkuje ją sam z prędkości | faza nie wynika z przejechanej drogi; peery się rozjeżdżają |
| Dźwignia | `rotation = sin(1,6 · _phase) · 0,38` (jedzie) albo `· 0,05` (stoi) | częstotliwość 0,0229 · v Hz: **2,2 Hz** przy 95 px/s (jeden pompujący), **2,6 Hz** przy 115 px/s (sam bez bota albo z botem), **3,0 Hz** przy 130 px/s; człowiek pompuje ok. 1 Hz. Amplituda przeskakuje 0,05 → 0,38 od 5 px/s albo od pierwszej chwili pompowania |
| Koła | kąt = `_phase` (drugie koło + 0,7 rad), czyli 0,09 · v rad/s | koło 3D ma średnicę 4 px (`view3d.gd` `WHEEL_D`), więc toczenie bez poślizgu to v / 2 px. Przy 115 px/s powinno być 57,5 rad/s, jest 10,4: koła kręcą się **5,5× za wolno** i ślizgają się po szynie |
| Dźwignia w 3D | model 32,4 × 8,0 × 4,5 px na przegubie 13 px nad pokładem (1,06 m); kąt czytany ze sprite'a 2D obracanego w `_physics_process` | końce rączek leżą ±16 px od osi i przy 0,38 rad chodzą między 0,57 a 1,55 m nad pokładem. Obraz (45–60 FPS) widzi kąt z kroku fizyki — schodkami |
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
| D3 | Ile miejsc przy dźwigni | (a) 4: dwie rączki, przy każdej dwa miejsca w głąb (z osi toru ±0,3 m). Rączka modelu ma 0,37 m szerokości, więc dochodzą poprzeczne drążki na całą szerokość pokładu (walec ok. 1,0 m budowany w kodzie); (b) 2 miejsca, co ogranicza moc dla 3–4 graczy | **(a)**: bez zmiany rozgrywki |
| D4 | Koła | (a) uczciwe toczenie: 9 obr./s przy 115 px/s, przy 45 FPS możliwy efekt stroboskopu; (b) obraz ograniczony do ok. 3 obr./s | **(a)**, sprawdzić na filmie w E1. Przy stroboskopie: (b) z rozmyciem szprych |
| D5 | Broń przy pompowaniu | (a) schowana jak przy stanowiskach (`armed = false`), dobycie po puszczeniu [E] (`draw_time` broni, 0,3 s); (b) w jednej ręce | **(a)**: dwie dłonie na rączce, a strzelać i tak nie można (`pumping`) |
| D6 | Skok rączki | 0,38 rad (0,57–1,55 m) albo 0,30 rad (0,67–1,46 m) | ocena na filmie w E2; wartość w stałej `LEVER_AMP` |

## 4. Etapy

**E0 — pomiar i narzędzia (bez zmian w grze, bez numeru wersji).**
- Nowe sprawdzenia w `--ridetest` (headless, prawdziwa mapa 1.2):
  - stosunek obrotu kół do drogi;
  - częstotliwość suwu przy 95 / 115 / 130 px/s;
  - położenie rączki z `handcar.gd` wobec przegubu dźwigni w `view3d.gd`;
  - odległość kości dłoni modelu pompującego od rączki przez 3 suwy.
  Dziś sprawdzenia mają wypisać stan zastany (5,5×, 2,6 Hz, dłonie daleko). Progi włączy E1–E2.
- Film przed zmianami: `--shotride` w oknie z `override.cfg` QA, ujęcie z boku i z bliska.

**E1 — drezyna: kąt z drogi.** Zmiany w `handcar.gd`:
- `ride_x = start_x − position.x`; u klienta liczone z wygładzonego położenia, które i tak rysujemy;
- `wheel_angle() = ride_x / R_WHEEL` (promień koła 3D);
- `lever_angle() = sin(TAU · ride_x / STROKE_PX) · amp(speed)`: `STROKE_PX` ≈ 105 px daje 0,9 Hz przy 95 px/s, 1,1 Hz przy 115 i 1,24 Hz przy 130;
  amplituda rośnie płynnie od 0 do `LEVER_AMP` przy 0–20 px/s zamiast skoku 0,05 → 0,38;
- API `handle_point(side)` (px świata, koniec rączki) i `pump_spot(side, k)` (miejsce stóp, k = 0/1 w głąb).
`view3d.gd` ustawia koła i dźwignię z tych funkcji w `_process`, w tej samej klatce, w której dłonie czytają rączkę (bez schodków fizyki).
Sprite'y 2D biorą te same kąty. `_phase` znika.

**E2 — poza pompowania (`char3d.gd`).**
- Nowy stan `pump` w `AW_STATES`, bez klipu, poza z kodu. Wejścia:
  - `pump_handle` (m, punkt rączki względem stóp, w osiach świata);
  - `pump_w` (przejście 0,15 s).
- Obie dłonie dostają IK na drążek: rozstaw ±0,2 m w głąb, chwyt nachwytem. Infrastruktura jest już w `_pose_work_hands`.
- Biodra i tułów idą za wysokością rączki: w dolnym położeniu pochylenie do ok. 25° i ugięcie kolan, w górnym wyprost.
  Łokcie i ramiona rozwiązuje IK.
- Stopy w wykroku (przednia pod przegubem), przypięte do pokładu: kotwica stopy względem drezyny, bez poślizgu.
- Głowa patrzy wzdłuż toru w stronę jazdy albo na drugiego pompującego.
- `player.gd` `_char_anim`: `work_pose == STAND` i gracz na drezynie (`_net_carrier()`) dają `pump` zamiast `work`.
  `work_pose` jest już replikowane, więc zdalny gracz pompuje u nas w rytm naszej dźwigni.

**E3 — miejsce przy rączce (`player.gd`, `handcar.gd`).**
- Gdy gracz zacznie trzymać [E], jego ciało (autorytet: właściciel) podjeżdża do najbliższego `pump_spot` w ≤ 0,25 s,
  przodem do przegubu. Rączka wschodnia patrzy na zachód (w stronę jazdy), zachodnia na wschód.
- Kolejność miejsc liczy każdy peer tak samo: pompujący przy danej rączce posortowani po nazwie gracza. Pierwszy stoi na osi toru,
  drugi 0,3 m bliżej kamery.
- Po puszczeniu [E] gracz zostaje, gdzie stał, i dobywa broń.
- Moc, hałas i oferta [E] bez zmian.

**E4 — pasażerowie i boty.**
- (a) Pasażer, który nie pompuje: przyspieszenie z pochodnej `speed` (replikowana, więc dostępna na każdym peerze) i wygładzenie 0,2 s
  dają pochylenie w tył przy ruszaniu i w przód przy hamowaniu, do ok. 5°. Przy hamowaniu krok wyrównujący, gdy przekroczy próg.
- (b) Boty: sloty poza przegubem (np. ±30 px zamiast −26 / 0 / +26). Gdy człowiek pompuje, bot na pokładzie zajmuje wolne miejsce przy rączce
  i pompuje w pozie `pump`. Jego 0,5 mocy dostaje wtedy obraz; decyzja w `player.gd` po stronie serwera, poza bota idzie przez `work_pose`.

**E5 — sieć.**
- Klient: kąt dźwigni z wygładzonego położenia drezyny. Korekta 8/s do położenia serwera przesuwa fazę płynnie, a 5 px korekty to ok. 17° fazy.
- Naprawa czerwonego `smooth_ride`: pasażer z bufora trzyma drezynę z histerezą. Ostatni stan z `car_x` przypina go do pokładu,
  dopóki stan z paczki leży w obrysie poszerzonym o zapas (np. `HALF_W + 8`), a nie według `aboard()` liczonego z wyprzedzającego położenia drezyny.
- Nowe sprawdzenie w `--smoothnet=ride`: u klienta odległość dłoni zdalnego pompującego od rączki poniżej 3 cm i `rel_step` poniżej 2 px.
  Cel: 10 przebiegów z rzędu bez FAIL lokalnie.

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
