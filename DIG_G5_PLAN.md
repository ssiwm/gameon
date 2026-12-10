# DIG_G5_PLAN — zawały na drodze i drugie miejsca stref (odłożona część G5)

Kontynuacja `DIG_FUN_PLAN.md` G5 (wyjątek R0, GDD §23.3). 1.7.829 wdrożyło z G5 tylko głęboką strefę 1.3 ze skały z żyłą. Odłożone były:
przekop-skrót na każdej mapie 1.1–1.3 oraz dwa miejsca głębokiej strefy (z komorą i taśmą z ziarna). Analiza 2026-12-10 na `feat/dig-fun`
(1.7.829), mapy `z1_m1`–`z1_m3`; wizualizacje: artefakty „Przekopy i miejsca stref” i „Zawały” (mapy z trasami, symulacja przebijania).

**Stan (2026-12-10, 1.7.830):** przekop-skrót zastąpił **zawał na drodze** — decyzje autora: wariant A (zawał z objazdem bez kopania),
zawał w chodniku 1.3 przyjęty, materiał ziemia. Wdrożone w 1.7.830 (`feat/dig-plugs`): opcja strefy `{"plug": true}`, zawał w chodniku 1.3,
zasypany szyb 1.3 i właz 1.2 (H1, H2, H5 bez pytania w `PLAYTEST.md`). Zostaje P4 — drugie miejsce głębokiej strefy (H3–H4) po E6.

**Wniosek analizy.** Założenie G5 „przekop skraca drogę” trzyma się tylko na 1.2: mapy kampanii to już pętle (na 1.1 szyb serwisowy leży
w połowie dolnej galerii, na 1.3 podziemia biegną bez przerwy przez całą mapę, z trzema szybami). Przekop w ślepym końcu nic nie zmienia.
Działa odwrotność: **zawał w uczęszczanym chodniku**. Trasa misji staje przed wyborem „kop i stempluj albo obchodź”. Hałas kopania kosztuje,
bo strefa leży między wrogami, a objazd bez kopania zostaje (reguła `--maptest`).

## 1. Pomiar

Model: przeszukanie wszerz po kaflach mapy. W dół wolno (spadanie, upadek nie rani — `player.gd` ma tylko drganie od 24 px),
w bok i w górę tylko na kafle z oparciem (bryła albo kładka do 4 kafli niżej). Przekopane kafle mają stopnie. Przegrody
(`%`, `q`, `+`) liczone jako rozbite. To długość z grubsza, bez fizyki skoku — do porównania wariantów, nie do czasu przejścia.

Przekopy (pierwsza wersja planu):

| Kandydat | Odcinek | Bez przekopu | Z przekopem | Zmiana |
|---|---|---|---|---|
| 1.1 A — głęboka strefa aż do podłogi sali | nieśmiertelnik 6 (242, 41) → szyb wentylacyjny | 55 | 55 | 0% |
| 1.1 B — komin przy wnęce z baterią | wnęka → wyjście E (po finale) | 136 | 136 | 0% (do powierzchni 70 → 18) |
| 1.2 — zapadnia w piwnicy | generator 2 → tunel drezyny (kol. 140) | 121 | 51 | **−58%** |
| 1.2 — zapadnia w piwnicy | generator 2 → wyjście E (tunelem) | 207 | 177 | −14% |
| 1.3 — komin z sali 1 | sala 1 (15, 38) → wyjście E | 72 | 26 | **−64%** |
| 1.3 — komin z sali 1 | korytarz przy szybie 1 → wyjście E | 55 | 55 | 0% |

Zawał w chodniku 1.3 (pomiar przy kol. 52–57; wdrożony w kol. 55–59, wiersze 36–39 — dotąd wolny chodnik między szybem 1 a salą 2):

| Odcinek | Dziś (chodnik wolny) | Z zawałem — objazd | Z zawałem — przekopany |
|---|---|---|---|
| start → sala 2 | 79 | 125 (powierzchnią i szybem 3, +58%) | 79 |
| szyb 1 → sala 2 | 28 | 104 | 28 |
| sala 1 → sala 2 | 59 | 131 | 59 |
| sala 2 → wyjście E | 83 | 129 | 83 |

`--digtest` (nawigacja bota): objazd 2032 px, przez przebity zawał 96 px. Przebicie kilofem: 9–17 ciosów i jeden stempel w połowie
(przęsło 80 px > 56 px dla ziemi), ok. 10–15 s; bez stempla strop siada (−1 serce). Symulacja z wizualizacji: żwir 50 ciosów / 31 s,
ziemia 24 ciosy i 2 stemple / 9 s — stąd ziemia.

Zasięg kilofa ogranicza miejsca: cios sięga ok. 24 px, więc strop da się kopać tylko z miejsca, gdzie jest najwyżej ok. 1 kafel nad głową.

## 2. Zawały (wdrożone w 1.7.830)

### Mechanika — `{"plug": true}` (`dig_zone.gd`)

- Bez znajdziek, budzenia i taśmy (`--maptest` to sprawdza). Strop jak w każdej strefie: `roof` materiału albo `{"roof": false}`.
- Czoło, urobek, kilof i znak przy każdym boku z powietrzem mapy (`entrances()`; bez boków — wierzch: szyb, właz).
- **Przebicie = przejście.** Serwer śledzi graczy w prostokącie strefy: wejście jednym bokiem i wyjście innym (do 40 px od strefy) to
  przebicie. Napis „Zawał przebity — Przejście wolne” raz u każdego. Znacznik ZAWAŁ na rzucie mapy gaśnie. Dziennik `dig_plug`
  (kto, skąd, dokąd, ciosy, stemple, zawały stropu, miejsce). `mission_end.dig`: pole `plug` i czas `plug_open`. Zawał nie ma wiersza
  w raporcie po akcji.
- **Nawigacja.** Każdy zamach zdejmuje jeden pas przejścia (`BITE_SIDE`), więc dno przekopu wchodzi stopniami 4–8 px w kafel. Dwa kafle
  całkiem wolne — tyle nawigacja chce na postać — zostają rzadkością. Po przebiciu zawał w chodniku (wejścia z obu boków na tym samym dnie)
  zgłasza pas dwóch kafli nad dnem jako wolny (`_plug_lane`). Fizyczny tunel jest przechodni, bo ktoś nim przeszedł; bot przy progu
  podskakuje (`_bot_check_stuck`). Szyb i właz otwierają nawigację zwykłą drogą (wykop w dół jest szerszy).
- Stan: bit 0 maski w stanie strefy niesie „przebity” (punkt kontrolny, dołączający). Wipe zasypuje zawał i zamyka go.
- HUD: znacznik ZAWAŁ zamiast KOP w środku strefy, widziany z każdego wejścia. Porada `dig_plug` przy pierwszym podejściu.

### Dane map

| Mapa | Strefa | Co | Uwagi |
|---|---|---|---|
| 1.3 | `[55, 36, 59, 39, "dirt", 1303, 0.0, {"plug": true}]` | ziemia w chodniku szyb 1 ↔ sala 2, u wejścia do sali 2 (5 × 4) | kafle `b` → `#`; kafel odstępu od wnęki-sztolni 51–53 (`test_niches`); przedmiot `u` z kol. 59 na 61; strop siada (80 px) — stempel w połowie |
| 1.3 | `[13, 26, 17, 30, "dirt", 1304, 0.0, {"plug": true, "roof": false}]` | zasypany szyb ze startu do sali 1 (P2) | w dół z powierzchni przy `E`; Podsłuchacz (13, 35) i ćma (10, 33) pod spodem |
| 1.2 | `[145, 40, 149, 40, "dirt", 1203, 0.0, {"plug": true, "roof": false}]` | właz w podłodze piwnicy za `q` do tunelu drezyny (P1) | 2–3 ciosy, spadek ok. 10 kafli; droga w jedną stronę |
| 1.1 | — | bez zawału (P3) | G4 dało 1.1 decyzję przy stemplu sztolni |

Nowe strefy dopisane na końcu `DIG_ZONES` — nazwy `DigZoneN` (klucze puli `Scrap`) starych stref bez zmian.

### Odrzucone (z analizy przekopów)

- 1.1 A (głęboka strefa do podłogi sali): 0% zysku; podłoga sali pod szybem wentylacyjnym stałaby się gruntem do kopania i mogłaby siąść.
- 1.1 B (komin przy wnęce z baterią): do wyjścia 0%, wychodzi się obok Wołka z finału.
- Wariant B (zawał bez objazdu): łamie regułę „droga do celu i wyjścia bez kopania” — odrzucony decyzją 1.A.

## 3. P4 — drugie miejsce głębokiej strefy (po E6)

Mechanizm: wpis strefy dostaje `"sites": [[c0, r0, c1, r1], …]`; aktywne miejsce = `round % sites.size()` puli tej strefy
(`Scrap.dig_round`, odnowienie po 3 misjach na innych mapach). Nieaktywne miejsce to zwykła skała mapy. Komora i taśma z ziarna w obrębie
aktywnego miejsca.

| Mapa | Miejsce A (dziś) | Miejsce B (propozycja) | Uwagi |
|---|---|---|---|
| 1.1 | `[192, 36, 201, 44]` za deskami na zachodnim końcu dolnej galerii, komora 3 × 2 | `[212, 43, 227, 46]` dno galerii pod szybem serwisowym, w dół, 16 × 4 | na drodze do nieśmiertelnika 6, obok 2 Trzosków; dno 4 kafle — wyjście stopniami; komora 3 × 2 w wierszach 44–45 z ziarna |
| 1.3 | `[187, 31, 190, 39]` wschodni koniec podziemi pod tartakiem | `[48, 40, 59, 42]` dno korytarza między salą 1 a salą 2, w dół, 12 × 3 | **leży tuż pod zawałem w chodniku (kol. 55–59, wiersze 36–39)** — strefy stykałyby się, miejsce B do nowego wyboru; bez komory (3 rzędy) |
| 1.2 | `[133, 36, 142, 39]` żwir w piwnicy | — (zostaje jedno miejsce) | kandydat: przepust pod dziedzińcem `[44, 30, 55, 33]` — kopanie 3–4 kafle pod śpiącą watahą; zbyt karzące na połowę odnowień |

Zmiany w kodzie dla P4:
1. `level.gd _carve_dig_zones` wycina tylko aktywne miejsce.
2. Komora powstaje w strefie przy wczytaniu (gęstość 0 w prostokącie z ziarna, kafle powietrza dla nawigacji i dźwięku), a nie jako `.`
   w danych mapy — inaczej nieaktywne miejsce miałoby pustą jamę w skale.
3. Numer odnowienia każdej strefy musi być znany przed budową mapy u klienta i dołączającego: idzie w RPC wczytania mapy (jak ziarno
   Mimika-zwłok), a nie dopiero z synchronizacją `Scrap`.
4. Zapis: `Scrap.DIG_VER` 3 — zmiana miejsca przestawia znajdźki; starsza pula dostaje `round + 1`, jak w 1.7.829.
5. Testy: `--maptest` przechodzi oba miejsca (wymuszony `round` 0 i 1). `--digtest` na `t_dig` ze strefą o dwóch miejscach sprawdza
   zmianę miejsca po odnowieniu, nieaktywne miejsce jako zwykłą skałę (nawigacja, siatka dźwięku), stan u dołączającego i wipe.
   `test_dig_face`, `test_niches` i `test_front` iterują po wszystkich miejscach.

## 4. Etapy

| Etap | Zakres | Wielkość | Stan |
|---|---|---|---|
| H0 | Rekonesans: pomiar tras, wizualizacje, decyzje D1–D4 | S | zrobione 2026-12-10 |
| H1 | Zawał w kodzie (`{"plug": true}`) + `--maptest` + `--digtest` (przebicie, bot przez przekop, `dig_plug`) | S | 1.7.830 |
| H2 | Dane: chodnik i szyb 1.3, właz 1.2; porada, znacznik ZAWAŁ, znaki przy obu czołach | S | 1.7.830; zrzuty w oknie — do zrobienia |
| H3 | Wiele miejsc: `"sites"`, komora z ziarna, RPC numeru odnowienia, `DIG_VER` 3, testy | M | po E6 |
| H4 | Dane P4 (1.1, 1.3 — nowe miejsce B), zrzuty obu miejsc, `--maptest` dla obu | M | po E6 |
| H5 | Pomiar: `dig_plug`, `plug` w `mission_end.dig`, sekcja „Zawały na drodze” w `session_progress.py`; pytanie w `PLAYTEST.md`; `site` w `dig_enter` (z H3) | S | 1.7.830 bez pytania i `site` |

## 5. Weryfikacja w oknie

Tylko z `override.cfg` QA (osobny katalog użytkownika), nigdy na prawdziwym profilu:
- `prototype/tools/shot_dig_entrances.sh KATALOG g5` — czoło i znak przy obu bokach zawału w chodniku 1.3, wierzch szybu 1.3 i włazu 1.2;
- 1.3 chodnik: przebicie ze stemplem, napis, znacznik ZAWAŁ na rzucie mapy; bot idzie za graczem przez przekop;
- 1.2: rozbicie `q`, przebicie podłogi, spadek do tunelu z drezyną stojącą na torze; czy żwir obok nie wysypuje się do włazu;
- 1.3 szyb: wyjście na powierzchnię obok `E`; wygląd strefy w miejscu błota.

## 6. Decyzje

- **D1.** 1.1 bez zawału — **przyjęte** (zalecenie).
- **D2.** Drugie miejsce strefy po E6 — **przyjęte** (zalecenie).
- **D3.** Zawał bez znajdziek — **przyjęte** (nagrodą jest droga).
- **D4.** 1.2 z jednym miejscem głębokiej strefy — **przyjęte** (zalecenie).
- **D5 (2026-12-10).** Wariant A — zawał z objazdem bez kopania; zawał w chodniku 1.3 przyjęty; materiał: ziemia.

## 7. Ryzyka

- Właz 1.2 to droga w jedną stronę — bot zeskakuje za graczem (`--digtest`: nawigacja piwnica → tunel po przebiciu).
- Szyb 1.3 przy starcie: gracz może zacząć misję od kopania i spaść między Podsłuchacza a ćmy — zamierzone, ocenić w E6.
- Zawał w chodniku 1.3 wydłuża trasę start → sala 2 o 58% dla tych, którzy nie kopią. Bezpiecznik w GDD §23.3: przebija < 30% prób,
  które doszły, albo zawał stropu w nim zabiera > 0,2 serca → zawał krótszy albo żwir.
- Przebity zawał prowadzi nawigację prostym pasem przy dnie chodnika. Krzywy przekop (gracz kopał po skosie) może zatrzymać bota — on
  wtedy podskakuje, a w najgorszym razie idzie objazdem po przeplanowaniu.
- Drugie miejsce strefy zmienia znajdźki w zapisach (`DIG_VER` 3); bez numeru odnowienia w RPC klient zbuduje inną mapę niż host.
