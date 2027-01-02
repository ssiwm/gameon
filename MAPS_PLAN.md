# Plan: mapy misji Strefy I

Status: plan z 2026-10-17. **M1a–M1d (misja 1.1) w main**: obóz patrolu 1.7.278 (#350), przechodzący Stalker 1.7.279 (#351), gęstsza kopalnia i porządki 1.7.280 (#352).
**P1–P3 (pomiar)** w main (#348, #349). **Playtest 1.1 (2026-10-18, 9 podejść)** → poprawki 1.7.281 (§1.3), drugi playtest potwierdził cichą drogę.
**Wydłużenie 1.1 (§1.4):** W2 strażnica (1.7.282), W1 powrót przez obudzony las (1.7.283) i W3 bród (1.7.284) w grze; playtest 1.7.283 w §1.5.
**Do decyzji:** B1 (§3); wejście do kopalni na HARD (§1.5).
**1.2 „Drabina” (§4):** analiza i plan 2026-11-10, etapy D0–D4; D1 (przepust, studnia, zawał, odrodzenie) w 1.7.543; D2 (magazyn za kratką) w 1.7.544.
**1.3 (§5):** analiza 2026-11-11; P0 (odrodzenie przy gnieździe, dalekie plucie Żyły, wylot szybu 3, bez martwego `E`) i P1 (dwie skrytki) w 1.7.551.
Podstawa: analiza map (lokalnie, poza repo: rzuty map z upadkami, `stats.json`) i logi sesji 1.7.211–1.7.277 (63 podejścia, 1 człowiek + bot).

**Decyzje użytkownika:**
- **1.3 The Nest zostaje bez zmian** („najlepsza mapa”). Nie ruszamy areny Żyły, kolejności gniazd ani domu Stalkera.
  (2026-11-11: po analizie §5 użytkownik zlecił poprawki P0 + skrytki — arena, kolejność gniazd i dom Stalkera nadal bez zmian.)
  (2027-01-01: użytkownik przyjął podniesienie ciepłociągu na placu i odsunięcie trzech wrogów od niskich kładek, 1.7.1152 — `STEPS_PLAN.md` S2.)
- B1: na razie tylko diagnoza HP (§3), bez zmian.
- Do zrobienia: **1.1** (wielkość, konsekwencja hałasu, zadanie skradania) i **pomiar tras** (§2).

## 1. Misja 1.1 Missing Patrol: dłuższa i z konsekwencją hałasu

### 1.1 Diagnoza wielkości

Odcinki trasy na grafie `nav.gd` (marsz 95 px/s, bez walki):

| Odcinek | Kolumny | Długość | Marsz | Różnica wysokości | Wrogów przy trasie |
|---|---|---|---|---|---|
| start → nieśmiertelnik 1 (polana) | 6 → 62 | 896 px | 9,4 s | 0 | 2 |
| → nieśmiertelnik 2 (jaskinia) | 62 → 125 | 1008 px | 10,6 s | 0 | 2 |
| → nieśmiertelnik 3 (sala kopalni) | 125 → 148 | 1199 px | 12,6 s | 320 px | 3 |
| → nieśmiertelnik 4 (dolna galeria) | 148 → 185 | 671 px | 7,1 s | 144 px | 3 |
| → wyjście `e` (szyb) | 185 → 189 | 334 px | 3,5 s | 176 px | 1 |
| **razem** | | **4109 px** | **43 s** | | **11 z 23** |

Dla porównania 1.3 ma 4376 px i 46 s marszu, czyli prawie tyle samo, a gra się ją 6–8 min. 1.2 ma 5039 px i 53 s marszu do ostatniego generatora (plus drezyna), a gra się ją 5–11 min.
**1.1 nie jest więc krótka przez długość trasy, tylko przez gęstość.** Za odstęp między długością marszu a czasem gry odpowiadają walka, skradanie i pion. Tymczasem:
- pierwsze dwa odcinki (połowa trasy, 20 s marszu) są płaskie (0 px w pionie) i mają razem 4 wrogów na trasie;
- 12 z 23 wrogów nie stoi przy trasie (Skoczki i Ćmy pod sufitem, boczne końce galerii);
- w mapie nie ma Stalkera, więc hałas nie kosztuje czasu: 6 z 19 podejść doszło do Uwagi 100 bez skutku;
- rzędy 0–17 (18 z 56) to puste niebo nad mapą.

Mnożnik „czas gry / czas marszu” wynosi: 1.1 ≈ 3,4 (145 s / 43 s), 1.2 ≈ 8 (bez drezyny), 1.3 ≈ 8.
Cel 5–6 min (300–360 s) wymaga obu rzeczy naraz: **dłuższej trasy (+25–35 s marszu, ok. 2500–3300 px)** i **gęstszej trasy (mnożnik z 3,4 do ok. 5)**.
Samo dosztukowanie kolumn przy obecnej gęstości dałoby ok. 290 dodatkowych kolumn, a to nierealne.

### 1.2 Zmiany (etapy, każdy osobny PR, `--maptest` + `--tagtest` + `--sneaktest` + `--finaletest`)

**M1a: nowy odcinek powierzchni z zadaniem skradania (+60–80 kolumn).**
Wstawić go między polaną (nieśmiertelnik 1, kol. 62) a jaskinią (kol. 84). Mapa urośnie z 200 do ok. 270 kolumn, a wszystko na wschód od wstawki przesunie się w prawo.
Trzeba więc przesunąć `COLLAPSE`, `ACCENTS` i wpisy sprawdzane w testach (`sneaktest` używa półki z Trzoskiem).
- Teren z pionem: zbocze, powalone pnie, 2–3 poziomy podestów (jak schodki do skrytki A). Dziś pierwsze 125 kolumn ma 0 px różnicy wysokości.
- **Zadanie skradania: obóz posterunku patrolu.** Nowy nieśmiertelnik albo przeniesiony nr 2 leży w środku śpiącej watahy (4–5 Trzosków, w tym przewodnik) na otwartej polanie bez półek.
  Przejście kucając (45 px/s) ok. 30 kolumn to ok. 11 s zamiast 5 s. Wataha ma łatwe obejście górą po podestach albo szybkie, ale głośne przejście dołem.
  Obudzona wataha to walka z 4–5 Trzoskami, która kosztuje 20–40 s i hałas, a więc konsekwencję z M1b.
- Latarka: odcinek w głębokim lesie (`AMBIENT` lokalnie ciemniejszy nie istnieje, więc ciemność daje sama noc). Do sprawdzenia, czy wystarcza bez latarki.
- Szacunek: +1100–1300 px trasy (+12–14 s marszu), przy mnożniku 5–6 daje to ok. +60–80 s gry.

**M1b: konsekwencja hałasu (scenariuszowy Stalker).**
1.1 dalej nie ma pełnego Stalkera (samouczek), ale Uwaga 100 musi coś kosztować. Warianty do wyboru:
1. **„Przechodzący” Stalker** (zalecany): gdy Uwaga pierwszy raz przekroczy próg (np. 80), Stalker wychodzi z ciemności poza kadrem po stronie, z której drużyna przyszła.
   Idzie na źródło hałasu przez 25–30 s i znika. Jeśli kogoś dopadnie, kładzie go (down, nie śmierć).
   Gracz uczy się, że hałas ściąga Istotę i że ucieczka albo cisza działają. W kodzie to `X` dodane dynamicznie albo tryb „patrol” Stalkera z czasem życia.
2. **Pościg w kopalni**: po trzecim nieśmiertelniku (zawał) Stalker rusza za drużyną rampą przez salę do szybu.
   Jest to scenariusz niezależny od hałasu: daje napięcie, ale nie uczy kosztu hałasu.
3. Oba: 1 jako lekcja, 2 jako finał.
- Czas: wariant 1 dodaje 20–40 s tylko graczom, którzy hałasują; wariant 2 dodaje 15–25 s wszystkim.

**M1c: gęstość trasy w kopalni.**
Przesunąć 2–3 wrogów z bocznych końców galerii na trasę (np. Wołek przy rampie, Trzoski na dojściu do szybu).
Skoczki i Ćmy zostają pod sufitem, ale co najmniej jeden Skoczek ma wisieć nad trasą przed nieśmiertelnikiem 3.

**M1d: porządki.**
- Wyjście `E` (kol. 14) nie działa jako wyjście, bo finał zawsze przestawia ekstrakcję na `e`. Sprawdzić, czy pasek kierunku HUD pokazuje je przed finałem; jeśli tak, wyjście usunąć albo ukryć do finału.
- Rozważyć obcięcie 10–12 z 18 pustych rzędów nieba (kamera i `bounds`), o ile widok 3D nie potrzebuje ich na tło.

**Oczekiwany wynik:** ok. 5000–5400 px trasy (55–58 s marszu) przy mnożniku ok. 5–6 daje 280–350 s. Do sprawdzenia playtestem (pomiar z §2).

### 1.3 Playtest 2026-10-18 (1.7.280, 9 podejść: 4 sukcesy na EASY/NORMAL, 5 wipe'ów na HARD)

- Czas udanej misji 147–208 s (mediana 161 s), wcześniej ok. 145 s. Wydłużenie o ok. 15 s, do celu 5–6 min wciąż daleko.
- Odcinki (mediana od poprzedniego celu): nieśmiertelnik 1 po 23 s, obóz (nr 2) +34 s, jaskinia (nr 3) +30 s, sala (nr 4) +46 s, galeria (nr 5) +28 s.
- Obóz: próbki pozycji prawie wyłącznie na dnie niecki i na moście, na konarach najwyżej jedna próbka na podejście, kucanie prawie wcale. Cichej drogi nikt nie znalazł.
- Przechodzący Stalker wyszedł w każdym podejściu (Uwaga 100 w 8 z 9). Na HARD już po 12–27 s, przy polanie, zanim gracz zebrał pierwszy nieśmiertelnik.
- **Zmiany 1.7.281:** latarnia patrolu i wstążki na konarach, porada `camp` na podejściu, Stalker dopiero po pierwszym nieśmiertelniku, na HARD od Uwagi 95.

### 1.3b Playtest 2 (1.7.281, 4 podejścia)

- Cicha droga działa: trasy idą łukiem po konarach, w niecce jest najwyżej jedna próbka na podejście, obóz zajmuje 15–24 s (wcześniej 24–63 s).
- Stalker wychodzi dopiero po pierwszym nieśmiertelniku, zwykle przy obozie (na zachodnim płaskowyżu, za plecami gracza na konarach).
- **Misja zrobiła się krótsza:** EASY 168 s, NORMAL 140 s (wcześniej mediana 161 s). Cichy obóz jest szybszy od walki w niecce.
- Odcinki między nieśmiertelnikami (EASY / NORMAL): start → 1: 29 / 16 s, obóz → 2: 35 / 20 s, jaskinia → 3: 34 / 34 s, sala → 4: 46 / 42 s, galeria → 5: 20 / 20 s, potem wyjście 4–8 s.
- HARD: 1 wipe i 1 sukces po 374 s z 6 upadkami, z tego 208 s na ostatnim odcinku (Skoczki i Ćma w kopalni).

### 1.4 Wydłużenie 1.1 do 5–6 min (propozycja, do decyzji, bez kodu)

**Ile brakuje:** udana misja trwa 140–170 s, cel to 300–360 s, więc brakuje 130–200 s.
Czas gry na sekundę marszu w 1.1 wynosi ok. 3 (EASY / NORMAL; HARD dużo więcej), więc samo wydłużenie trasy musiałoby dać +45–65 s marszu (+4300–6200 px).
Tak dużo nie da się dodać jednym odcinkiem bez rozwlekania samouczka. Stąd propozycja dwóch zmian: nowego odcinka z nową lekcją i innego zakończenia.

**W1. Powrót przez obudzony las (zakończenie, zalecane).** Najwięcej czasu za najmniej nowej treści.
- Po ostatnim nieśmiertelniku zawał zostaje, ale wyjściem jest `E` przy starcie, a nie „e” za szybem: szybem na powierzchnię i powierzchnią na zachód, przez jaskinię, obóz i polanę.
  Tak brzmiał pierwotny opis misji („ekstrakcja na początku mapy”) i tak działa `_open_extraction` (najdalsze wyjście = powrót przez obudzony teren, GDD §4).
  Martwe dziś `E` (M1d) znów ma sens.
- Żeby powrót nie był nudny, las się zmienia. Finał budzi grupy oznaczone nowym znacznikiem „śpi do finału”: 2–3 Trzoski na polanie, Wołek przy wylocie jaskini, wataha przechodzi z niecki na płaskowyż.
  Przechodzący Stalker w 1.1 działa też w fazie EXTRACT (dziś tylko w fazie celu).
- Obóz od wschodu: dziś cicha droga działa tylko na wschód (zeskok z konaru D). Na powrót trzeba dołożyć wejście na konary od wschodu (podesty z płaskowyżu co 2 kafle) albo pogodzić się z tym, że powrót przez obóz jest głośny.
- Szacunek: ok. 240 kolumn, ok. 3900 px, ok. 41 s marszu; z walką i Stalkerem **+80–120 s**.
- Koszt: dane mapy (zamiana „e” → `E`, nowy znacznik i rekwizyty, podesty w obozie), `mission._start_finale` (wybór wyjścia), `level.gd` (wrogowie budzeni finałem), `stalker.gd` (faza EXTRACT dla trybu przechodzącego), testy `--finaletest` i `--tagtest` (wyjście po zachodniej stronie).
- Ryzyko: powrót tą samą drogą bywa nudny. Ograniczają to nowe grupy, Stalker i inna kolejność przejścia obozu.

**W2. Strażnica nad wylotem jaskini (nowy odcinek, lekcja flary).** ok. 40–50 kolumn wstawionych między jaskinię (nieśmiertelnik 3, kol. 189) a rampę kopalni (kol. ok. 200).
- Drewniana wieża obserwacyjna na 4–5 kondygnacji (podesty co 2 kafle jak szyby kryjówki). Szósty nieśmiertelnik leży na szczycie, w ciemności.
- Wokół szczytu krążą 2–3 Ćmy, które ciągnie światło. Latarka ściąga je na gracza, a rzucona w bok flara (F) je odciąga. To pierwsza lekcja flary: dziś porada „flare” pojawia się dopiero po 150 s gry, bez kontekstu.
- Pod daszkiem półpiętra wisi Skoczek: wejście po ciemku jest groźne, ale da się je przeczytać.
- Szacunek: ok. 700 px trasy, w tym dużo w pionie, ok. 10 s marszu; ze wspinaczką i ćmami **+40–60 s**.
- Koszt: wstawka w siatce jak przy obozie (przesunięcie kopalni, zawału i testów o ok. 45 kolumn), 6 nieśmiertelników (teksty, odprawa, testy), porada flary w strefie strażnicy (`HINT_ZONES`).

**W3. Bród na rzece przed polaną (nowy odcinek, lekcja powierzchni).** ok. 30 kolumn płycizny i błota między startem a polaną (dziś 44 puste kolumny na rozbieg).
- Woda spowalnia (×0,72) i chlapie (hałas biegu ×1,3), błoto tłumi kroki (×0,6), ale bardzo spowalnia. Na drugim brzegu śpi Wołek.
- Szacunek: **+20–35 s**. Koszt: mały (sama siatka, bez nowej logiki).

**W4. Radio patrolu (dodatkowy cel w obozie).** Za drugim nieśmiertelnikiem trzeba przytrzymać [E] przy radiu patrolu przez ok. 6 s, a to podnosi Uwagę. To zapowiedź generatorów z 1.2.
- Szacunek: **+15–25 s**. Sam nie wystarczy, ale dobrze łączy się z W1, bo wezwanie przez radio może być pretekstem, czemu las się budzi.

**Zestawy:**

| Zestaw | Szacowany czas udanej misji (EASY / NORMAL) | Nowe lekcje | Koszt |
|---|---|---|---|
| W1 + W2 (zalecany) | ok. 260–350 s | powrót przez obudzony teren, flara i ćmy | średni |
| W1 + W2 + W3 | ok. 280–385 s | jw. + powierzchnie | średni+ |
| W2 + W3 + W4 (bez powrotu) | ok. 215–290 s | flara, powierzchnie, przytrzymanie [E] | średni, ale wciąż poniżej 5 min |
| tylko W1 | ok. 220–290 s | powrót | najmniejszy |

**Kolejność (jeśli zestaw zalecany):** najpierw W2 (sama treść mapy, mierzalna w heatmapie), potem W1 (logika finału).
Po każdym etapie playtest i `tools/session_heatmap.py --map z1_m1 --build <wersja>`.
Wątek poboczny: HARD w kopalni (6 upadków, 208 s na ostatnim odcinku) warto stroić osobno, po W1/W2.

### 1.5 Playtest 3 (1.7.283, 5 podejść: 2 sukcesy EASY/NORMAL, 2 wipe'y HARD, 1 przerwane)

- Udana misja: **268–270 s** (było 140–168 s). Do celu 300–360 s brakuje 30–90 s; bród (W3, 1.7.284) ma dołożyć 20–35 s.
- Powrót (EXTRACT): 69–111 s, najdłużej przy polanie i wyjściu (EASY 42 s). Obóz na powrocie przechodzony dnem niecki (konar E dla drogi na zachód doszedł w tym samym wydaniu, niesprawdzony w grze).
- Strażnica: tylko ok. 15 s między nieśmiertelnikami 3 i 4 (szacunek był 40–60 s) — wspinaczka jest szybka, ćmy nie zatrzymują.
- **Błąd:** w ewakuacji przechodzący Stalker wychodził „za plecami” liczonymi z zachodu, czyli przed drużyną, przy wyjściu (x = 120). Poprawione w 1.7.284 (`stalker.behind_side`).
- HARD: oba wipe'y przy wejściu do sali kopalni (Wołek pod rampą z M1c, Skoczek nad wejściem, Trzoski w sali). Do strojenia osobno, np. Wołek pod rampą tylko na EASY/NORMAL albo dalej w sali.

### 1.6 Układ „Pętla” (analiza 2026-11-10 na 1.7.535; L1 w 1.7.536, L2 w 1.7.537, L3 w 1.7.538)

**Diagnoza** (siatka 308 × 48, graf `nav.gd` przy marszu 95 px/s, 42 pełne przejścia od 1.7.404 bez bota, 33 udane; wszystkie autora, solo, głównie NORMAL):

| Miara | Wartość |
|---|---|
| Udana misja, mediana | 323 s (faza celu 234 s, powrót 87 s) |
| Powrót, marsz | 5775 px, 61 s; ok. 81% po drodze już przebytej; 0 upadków w 33 powrotach |
| Wrogowie | 35, z czego 16 w kolumnach 260–299 (kopalnia na wschodnim końcu) |
| Lita skała pod powierzchnią | kol. 0–239, wiersze 23–47: 41% siatki poza grą (1.3: 26%) |
| Połączenia powierzchni z podziemiem | 2 (pochylnia, szyb wyjściowy), oba na wschodnim końcu |

Wnioski: powrót jest biegiem po własnych śladach (jedna piąta misji bez decyzji i zagrożenia); mapa jest linią bez pętli;
wrogowie i pion skupione na wschodnim końcu. Zostaje kolejność lekcji na powierzchni, czas misji (300–360 s osiągnięty), trudne wejście do sali, skrytki.

**Układ:** powierzchnia od startu do strażnicy (kol. 0–243) bez zmian, szerokość 262 kolumny.
1. **Kopalnia w lustrze pod strażnicą.** Blok kopalni (stare kol. 238–305, wiersze 23–47) odbity wzorem `nowa = 497 − stara`.
   Pochylnia zostaje w kol. 244–253, ale schodzi na zachód (wejście nawrotem: otwarty wykop w kol. 244–253 — pomost z desek `-`
   nad nim zdjęty po grze 2026-11-10, wyglądał źle nad schodami; wchodzi się zeskokiem do wykopu);
   sala 193–241 (wiersze 29–33), dolna galeria 202–256 (38–42), szyb serwisowy 218–221, strefa wydobycia 192–201.
2. **Szyb wentylacyjny** (dawny wyjściowy) wychodzi w kol. 193–197 przy wylocie jaskini, pod włazem z desek `-` w wierszu 23
   (bez włazu otwór przecina główną ścieżkę i graf nie przechodzi go na zachód).
3. **Sztolnia odwadniająca** (L2/L3, wiersze 31–33) od zachodniej ściany sali do szybu przy brodzie: otwór `:` do zabicia deskami (kol. 189),
   zalany odcinek z gniazdem ciem (150–175), wnęka z baterią (137–141), komora pod niecką obozu z lejem i włazem (100–125), mijanka ze Skoczkiem (76–84), szyb przy brodzie (40–43).
4. **Finał:** ostatni nieśmiertelnik na wschodnim końcu dolnej galerii (kol. 241), zawał `[[232, 25, 239, 33], [240, 23, 253, 30]]`
   (od 1.7.550 zasypuje też wykop pochylni do gruntu), wyjście przy starcie.
   **Kieszeń po zawale (1.7.546, poprawione w 1.7.550).** Po zdjęciu pomostu zachodnia ściana wykopu (nawis nad pochylnią) nie miała wyjścia:
   po zawale samej rampy dno wykopu, pochylnia nad zawałem i pas powierzchni w kol. 254–259 (20 punktów grafu) nie miały drogi do wyjścia.
   Playtest 2026-11-11: ostatni nieśmiertelnik na strażnicy, radio kazało szukać szybu „na wschodzie”, gracz zszedł do wykopu, utknął
   i wyszedł z misji. W co-op jeden uwięziony blokuje ewakuację (przy `E` muszą stać wszyscy żywi ludzie). Poprawka: zawał zasypuje wykop,
   `level._escape_point` stawia wypychanych (gracze, wrogowie, którzy przeżyli) w miejscu z drogą do wyjścia, wrogowie pod zawałem giną jak w D3,
   radio mówi o szybie na zachodzie, a słuchającemu na powierzchni — żeby nie schodził. `--maptest` sprawdza każdą mapę z `COLLAPSE`:
   punkt, z którego przed zawałem było wyjście, ma je też po zawale.

Kontrola na grafie nawigacji (narzędzia poza repozytorium: `map_analysis/tools/m1_loop.py`, `m1_loop_route.gd`):

| Miara | 1.7.535 | Pętla |
|---|---|---|
| Faza celu | 5865 px, 62 s | 5280 px, 56 s |
| Powrót najkrótszy | 5775 px, 61 s | 3853 px, 41 s (88% pod ziemią, po L2) |
| Powrót powierzchnią | 5775 px, 61 s | 4150 px, 44 s |
| Odwrót pochylnią przed zawałem | 963 px | 872 px (przez nawrót) |

**Etapy** (każdy osobny PR z numerem wersji; po L1 i L2 pomiar `session_heatmap.py --map z1_m1 --build <wersja>`):
- **L1 — złożenie kopalni (1.7.536, zrobione).** Siatka i stałe jak wyżej (`FINALE_SPAWNS`, `COLLAPSE`, `DIG_ZONES`, `NICHES`, `FRONT`);
  `level._push_players_out` wypycha spod zawału na stronę z wolnym miejscem (sala leży teraz na zachód od zawału, wschód to skała).
  Testy przepisane: `--finaletest` (sala 223,34; zawał 232–239; ucieczka szybem przy kol. 193–197), `--tagtest` (galeria 244,43), `--sneaktest` (podpowiedź światła 223,33).
  Kryterium do playtestu: czas do piątego nieśmiertelnika ±15 s; wejście nawrotem zrozumiałe bez podpowiedzi w 3 przejściach.
- **L2 — sztolnia wschodnia (sala → komora → lej; 1.7.537, zrobione).** Otwór `:` w kol. 189 zostaje: decyzja 3 BARRIER_FIX_PLAN dopuszcza otwór tam,
  gdzie zabicie go zatrzymuje pościg na drodze ucieczki (Stalker musi barykadę rozbić) — `--destructiontest` sprawdza teraz brak `+` i jedyny `:` w (189, 33).
  Porada `adit` przy otworze, póki nie jest zabity; dwa Trzoski finału w komorze; w komorze boczny chodnik z lampą (`NICHES` drift 117–119).
  `--passtest`: w ewakuacji sztolnią przechodzący Stalker wychodzi za drużyną w tunelu (dx 487 px). Graf przechodzi lej w obie strony (`--maptest`, `m1_loop_route.gd`).
  Do playtestu: wataha w niecce nad włazem przy walce, czytelność porady; kryterium: powrót sztolnią ≥ 70 s i zdarzenie (walka, Stalker, zabicie otworu) w 2 z 3 przejść.
- **L3 — sztolnia zachodnia (komora → szyb przy brodzie; 1.7.538, zrobione bez pomiaru po L2 — na prośbę, przed playtestem).** Stary chodnik z dwoma Trzoskami finału,
  mijanka ze Skoczkiem, skrzynią, złomem i bocznym chodnikiem z lampą (`NICHES` drift 80–82), deski `%` w kol. 50 (skrót przez deski na drodze ewakuacji,
  BARRIER_FIX_PLAN B4) i szyb z podestami do włazu `-` między błotem brodu a polaną (kol. 40–43). Do playtestu: czy sztolnia jest wybierana
  (`session_heatmap.py --build 1.7.538`), czy drużyna rozbija deski, czy powrót nie jest za krótki (cel misji 300–360 s).
- **L4 — po playteście:** pościg po zawale bez progu Uwagi (§1.2 M1b wariant 2); GDD §9 wiersz 1.1, `BRIEF`, szczelina tunelu Elite (wschodnia ściana galerii, kol. 249–251).

Ryzyka: wejście nawrotem może być nieczytelne (zamiennik: krótszy pomost i latarnia na wschodnim końcu); kolejność celów przestaje być wymuszona po L2;
dane z jednego gracza.

## 2. Pomiar tras: pozycje graczy w logu sesji

Dziś `SessionLog` zapisuje upadki (`down` z `pos`), ale nie wiadomo, gdzie drużyna spędza czas ani którędy idzie.

**P1: zdarzenie `pos` (zrobione).**
Host co 3 s (`SessionLog.POS_EVERY`) zapisuje jeden wiersz: `phase`, `noise` i listę `p` z każdym graczem (ludzie i boty): `who`, `bot`, `pos`, `hp`, `crouch`, `dead`.
Pierwsza próbka idzie zaraz po starcie próby. Rozmiar: ok. 120 B na gracza, 2 graczy przez 10 min daje ok. 50 KB na misję.
- Tylko w fazach misji (kryjówka i ekran wyniku nie piszą); headless pisze tylko z `--sessionlog=` (jak dotąd).

**P2: zdarzenia celów (zrobione).**
`objective`: `what` (`tag` / `stash` / `generator` / `nest` / `boss`), `n` z `of`, `pos`, a przy nieśmiertelniku i skrytce `who` i `bot`. Pozwolą mierzyć czas każdego odcinka trasy z §1.1.
CI (`--missiontest --sessionlog`) sprawdza, że w pliku są `pos` i `objective` gniazd oraz bossa.

**P3: narzędzie `tools/session_heatmap.py` (zrobione).**
Czyta `sessions/*.jsonl` i renderuje rzut mapy z danych `scripts/maps/<id>.gd` z trzema warstwami: mapą cieplną czasu (`pos`), trasami (linie) i upadkami (krzyżyki wg sprawcy).
Liczy też czas odcinków między celami (mediana od startu i od poprzedniego celu) i udział czasu w pasach po 20 kolumn; filtry: `--map`, `--build`, `--difficulty`, `--mode`, `--bots`.
Działa też na starych logach (same upadki i wyniki). Wymaga Pillow tylko do obrazów, raport tekstowy działa bez niego.

**Kolejność:** P1 + P2 w jednym PR (bez zmiany gry, bez numeru wersji), potem P3, a na końcu zmiany 1.1 (M1a–M1d),
żeby czas odcinków „przed” był zmierzony na obecnej mapie.

## 3. B1 The Leech: stan HP (do decyzji, bez zmian)

- `leech.gd`: `BASE_HP` 5000, +1500 za każdego dodatkowego człowieka (od 1.7.398: 2000 i +600 — strojenie po 13 wipe'ach z 13 podejść; od 1.7.423: 1300 i +390 — wciąż 0 zwycięstw, 6 prób EASY solo na 1.7.421–422; `mission_end.boss` zapisuje HP przy wipe'ie) (boty się nie liczą), razy `boss_hp` z trudności: EASY ×0,7, NORMAL ×1,0, HARD ×1,4.
  Solo + bot: EASY **3500**, NORMAL **5000**, HARD **7000**. Dwóch ludzi na NORMAL: 6500. Dla porównania Żyła ma 750 (+250 za człowieka).
- Mnożniki obrażeń: zanurzona 5%, zanurzona w świetle flary lub latarki 40%, wynurzona 100%; w ciemności regeneruje 0,5% maks. HP/s (EASY ×0,5).
- Komentarz przy stałej zakłada dla duetu ok. 77 efektywnych DPS, czyli ok. 130 s walki. W logach (11 podejść, wszystkie EASY) drużyna zadała łącznie 700–2600 obrażeń w 42–120 s,
  czyli ok. 15–25 DPS. Liczby obejmują też Trzoski z brzegów i nie mówią, ile z tego dostała sama Pijawka. Nikt nie zbił 3500 HP z EASY.
- Do decyzji: czy skalować HP pod rzeczywisty DPS (ok. 20), czy zmienić okna obrażeń (dłużej wynurzona, 40% → 60% w świetle). Najpierw pomiar z §2.

## 4. Misja 1.2 Przerwa w Nadawaniu: układ „Drabina” (analiza 2026-11-10 na 1.7.539; D1 w 1.7.543, D2 w 1.7.544)

**Diagnoza** (siatka 288 × 56, graf `nav.gd` przy marszu 95 px/s, 31 przejść od 1.7.423 bez bota, 29.10–09.11.2026, 8 udanych; wszystkie autora, solo, głównie NORMAL):

| Miara | Wartość |
|---|---|
| Udana misja, mediana | 536 s (cel GDD: 10 min) |
| Odcinki do generatorów (mediana) | 119 s, 167 s, 96 s, 32 s przy marszu 15, 16, 11, 10,5 s |
| Cel poboczny „Uwaga < 40” | zaliczony 1 raz na 31 (EASY); Uwaga > 40 po 25 s, przy kol. 42 — wataha z Wołkiem w poprzek jedynej drogi |
| Stalker | budzi się w każdym przejściu, zwykle w 34. s |
| Wykrwawienie | 12 razy; odrodzenie w kol. 5, powrót na miejsce 38–105 s (mediana 60 s), 4 razy wyjście z gry; w ewakuacji ok. 8200 px do drezyny |
| Tunel drezyny | 250 kolumn, 23 z 57 wrogów, jedno wejście (szyb masztu); w fazie celu < 1% czasu, w ewakuacji ok. 120 s, z tego blisko połowa na postojach |
| Hala podziemna | 105 s (mediana) i 10 z 21 upadków; jej dwa szyby to jedyna pętla na mapie |

Zostaje: długość misji, kolejność miejsc, drezyna jako finał, budynki 3D hali stacji i pompowni, szerokość mapy.

**Układ:** trzy wysokie komory tunelu (kol. 60–78, 130–150, 200–216, wiersze 41–43) leżą kafel pod studnią stacji, skrytką i magazynem hali.
Każda dostaje zejście za inną przegrodą, która już jest na tej mapie. Same wykopy w litej skale i kilka przestawionych znaczników.

| Zejście | Gdzie | Przegroda | Kafle |
|---|---|---|---|
| A — przepust i studnia stacji | właz `-` przed watahą (kol. 39–42), przepust w wierszach 28–29 pod dziedzińcem, studnia kol. 60–65 przy drzwiach hali stacji, deski (66, 38), podest kol. 67–70 nad komorą 1 | `%` maczeta / śrut | 176 |
| C — magazyn | właz w podłodze magazynu za kratką (kol. 215–216, w. 40), stopnie do toru przy kol. 206 | `+` kilof | 27 |
| B — zsyp w skrytce | właz w skrytce za murem (kol. 145–146, w. 40) do komory 2 | `q` kilof | 22 |

Zasady, których układ potrzebuje:
1. **Zawał przy nadawaniu** (decyzja 2026-11-10). Ewakuacja liczy tylko ludzi przy E, nie drezynę, a studnia pozwalałaby po ostatnim generatorze dojść do E pieszo
   wyczyszczoną powierzchnią (4545 px, ok. 48 s, wobec ok. 120 s w tunelu). Dlatego `COLLAPSE [[67, 36, 70, 40]]`: podest między studnią a tunelem zasypuje się
   2,5 s po ostatnim generatorze, potem do E prowadzi tylko tor. Bez flagi `mission.finale` (radio patrolu, pył ze stropów i flara wyjścia zostają w 1.1).
2. **Cicha droga tylko na kucaka.** `wake_near` liczy odległość w linii prostej, także przez skałę; przepust leży 64 px pod watahą (Trzosek 90 px, kucając 45; HARD × 1,25).
   Wołek przechodzi z kol. 58 (2 kolumny od włazu studni) na środek watahy (kol. 49). Porada `culvert` przy włazie mówi, że trzeba kucnąć.
3. **Odrodzenie przy ostatnim generatorze**, w ewakuacji przy drezynie (nie przy G4 — drezyna już odjechała, a studnia jest zasypana).
4. **Drezyna nie wozi stojących na stopniach.** Najniższy stopień zejścia wisi 32 px nad torem (wyżej graf nie wchodzi z toru na schody), a `handcar.aboard()` brał każdego do 40 px nad pokładem.

Narzędzia w `prototype/tools/`: `m2_ladder.py` (siatka z `z1_m2.gd` sprzed układu, `--parts=A|C|B`), `m2_legs.py` (odcinki), `m2_route.gd` (kontrola trasy na grafie gry:
`godot --headless --path prototype -s res://tools/m2_route.gd -- <json>`), `m2_sess.py`, `m2_stats.py`, `m2_stats2.py` (dziennik sesji), `m2_dump.py` (znaczniki siatki).

| Miara (graf, 95 px/s) | 1.7.539 | po A | po A + C + B |
|---|---|---|---|
| Wejścia do tunelu | 1 | 2 | 4 |
| Start → G1 | 1451 px, 15 s | przepustem 1510 px, 16 s | — |
| Studnia ↔ tor | — | 441 / 470 px | — |
| Start → tor przy kol. 56 (odrodzenie w ewakuacji przed zawałem) | ok. 8200 px | 1475 px | — |
| G4 → E pieszo bez szybu masztu | brak | 4545 px przed zawałem, brak po zawale | — |
| G1 → G2 tunelem (przegrody rozbite) | — | — | 2695 px (A+B), 3878 px (A+C) |
| Hala → tor | 3039 px szybem masztu | — | 842 px przez magazyn |

**Etapy** (każdy osobny PR z wersją; po D1 i D2 pomiar `m2_sess.py` + `m2_stats*.py`):
- **D0 — plan i narzędzia** (ten rozdział, bez zmian w grze).
- **D1 — przepust, studnia, zawał, odrodzenie (1.7.543, zrobione).** Siatka `--parts=A`, zasady 1–4, porada przy włazie, rekwizyty `ACCENTS` z włazów.
  Kryterium do playtestu: testy zielone; w 3 z 5 przejść Uwaga < 40 przy pierwszym generatorze; czas do G1 119 s ± 20 s; po wykrwawieniu powrót do walki < 20 s.
- **D2 — magazyn za kratką** (`--parts=C`, 1.7.544, zrobione; scalać po pomiarze D1): przed nadawaniem samo zejście niewiele daje (G4 i drezyna stoją przy maszcie).
  Właz `=` w podłodze magazynu (kol. 215–216, w. 40) za kratką `+`, stopnie w. 42–49 do toru przy kol. 206; amunicja kol. 217, Skoczek tunelu kol. 202, Ćma kol. 207.
- **D3 — zsyp w skrytce** (`--parts=B`), gdy pomiar pokaże, że tunel jest używany w fazie celu. Inaczej D1–D2 to stan docelowy.
- **D4 — strojenie po playteście:** grupy finału przy zejściach (`FINALE_SPAWNS`), rozstaw śpiących w tunelu, próg celu pobocznego (generatory i alarm to 24% hałasu misji, strzały 44%), tempo G3 → G4 (28 kolumn).

Ryzyka: po rozbiciu przegród 23 śpiących z tunelu ma drogę na górę (kratka przepuszcza dźwięk także cała); kto wyczyści tunel pieszo, pojedzie pustym korytarzem;
cicha droga może skrócić misję poniżej 8 minut; żwir strefy wydobycia (kol. 133–142) kończy się dwie kolumny od zsypu; dane z jednego gracza.

## 5. Misja 1.3 The Nest: trasa, Żyła, cel poboczny (analiza 2026-11-11 na 1.7.550; P0 + P1 w 1.7.551)

**Diagnoza** (graf `nav.gd` przy marszu 95 px/s, 131 startów 1.3 w dziennikach, 23 podejścia z pozycjami 1.7.321–1.7.469; wszystkie autora, solo z botem albo bez):

| Miara | Wartość |
|---|---|
| Trasa | jedna w 100% podejść: posterunek N1 → szyb 1 (kol. 38–43) → tunele N2, N3 → szyb 3 (kol. 152–157) → tartak N4 → Żyła (kol. 183) → bieg powierzchnią do `E` kol. 3 |
| Środek powierzchni (arena kładek, Skład) | ok. 1% czasu celu; szyb 2 nieużywany |
| NORMAL od 1.7.341 | 0 sukcesów na 15 podejść, 10 wipe'ów: 5 przy Żyle, 2 na wylocie szybu 3 (Podsłuchacz P147 cztery kafle od krawędzi, wyjście prosto do wody), 1 w ślepej sali pod tartakiem, 1 w sali środkowej, 1 w tunelu wschodnim |
| Walka z Żyłą | 163–174 s; ludzie stoją ≤ 300 px od niej przez 55% czasu, 300–460 px przez 38%, dalej przez 7% |
| Poza 300 px | Żyła nie atakuje, więc paszcza się nie otwiera (5% obrażeń) — walka stoi |
| Cel poboczny | brak (`side_done()` false dla `nests`): bez premii, XP i próbki za cel |
| Wykrwawienie | powrót na start mapy, na zachodnim skraju (w 1.2 — przy ostatnim generatorze) |
| Drugie `E` (kol. 188, przy tartaku) | martwe: ekstrakcja bierze wyjście najdalsze od drużyny, a ta stoi wtedy przy Żyle |

**Zmiany 1.7.551:**
1. **Odrodzenie przy ostatnim zniszczonym gnieździe** (`mission._on_nest_destroyed` → `deliver_spawn`, jak generator w 1.2); w walce nadal przy arenie (punkt kontrolny), wipe w fazie celu — od startu.
2. **Dalekie plucie Żyły:** gdy przez `IDLE_FAR` = 3 s nikt nie stoi w zasięgu macki, ogona ani zwykłego plucia (300 px), cel plucia szuka do `SPIT_RANGE_FAR` = 460 px. Po każdym pluciu paszcza otwiera się jak zwykle, więc strzelający z daleka mają okno. Ryk z otwartą paszczą (wariant z analizy) odrzucony: dawałby obrażenia za darmo.
3. **Wylot szybu 3:** sucha półka z betonu w kol. 158–159 (w. 26–29) zamiast wody tuż przy krawędzi; Podsłuchacz z kol. 147 przeniesiony na wschodni koniec Składu (kol. 140, od 1.7.1152 kol. 137: spod kładki przy bramie) — słuch 170 px kończy się przed krawędzią szybu (176 px), wzrok 240 px przed wschodnim wyjściem z wody (288 px).
4. **Bez martwego `E` kol. 188** — jedyne wyjście na zachodnim skraju.
5. **Cel poboczny: dwie skrytki `H`** (jak 1.1) — antresola Składu (kol. 127, w. 21; objazd z N2 do N3 +1247 px, ok. 13 s marszu, obok Podsłuchacza) i ślepa wschodnia sala podziemi pod tartakiem (kol. 184, w. 33; objazd z N3 do N4 +1045 px, ok. 11 s). Obie dają premię, XP i próbkę za cel poboczny; pieczątka na ekranie wyniku po pieczątce Żyły. Restart od punktu kontrolnego bossa nie przywraca znalezionych skrytek (`level.clear_pickups(true)`).

Test: `--funtest` (punkty 13–15). **Do playtestu:** czas walki z Żyłą (cel < 120 s), ile podejść bierze skrytki i czy objazd przez Skład budzi Podsłuchacza, wipe'y na wylocie szybu 3.
Odrzucone: mur w tunelu (cegła to 3 ciosy kilofem, więc nie daje wyboru trasy) i zmiana ucieczki przed playtestem.
Narzędzia analizy lokalnie, poza repo (`map_analysis/tools/m3_*.py`, `m3_route.gd`).
