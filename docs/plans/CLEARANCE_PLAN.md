# Plan: wrogowie mieszczą się w świecie — niskie stropy i ręce przy ścianach

Status: **wdrożony w 1.7.827** (9.12.2026) — wszystkie etapy E0–E6 w jednym PR-ze zamiast pięciu z §5 (prośba o wdrożenie kompleksowe);
odstępstwa od planu i znane ograniczenia w §8, wynik audytu w §1d. Decyzje D1–D5 zatwierdzone 9.12.2026 zgodnie z rekomendacjami (pogrubione w §3).
Ustalone 9.12.2026: **Stalker jako jedyny przenika przeszkody** (kładki, kraty, stropy, ściany) — jego model nie jest ograniczany ani schylany. Baza: **main 1.7.825 + PR #988** (1.7.826, Kapłan
nie wchodzi pod niskie kładki). Pomiary z 9.12.2026 na tej bazie. Po wdrożeniu wszystkich etapów → `docs/plans/`.

Kontynuacja PR #988, który zostawił dwa ograniczenia: (1) blokada objęła tylko Kapłana, (2) ręce wroga przy ścianie albo litej skale
wchodzą w nią u wszystkich wrogów. Zgodność z `GATE0_PLAN.md` R0: to naprawa błędów obrazu i spójności trafień — bez nowych wrogów, modeli,
map ani mechanik poza skutkiem szarży Rzeźnika pod kratą (D2). Przenikanie Stalkera dotyczy tylko obrazu: symulacja Stalkera zostaje bez
zmian (nawigacja, ciało ruchu, barykady nadal rozbija — GDD „Barykady kupują sekundy, nie azyl”).

## 1. Stan wyjściowy

### 1a. Wysokość modeli a prześwit

Pomiar skórowanej siatki (wierzch nad stopami i zasięg w przód od osi ciała, px świata; spoczynek 1 s, marsz 40 px/s, zapowiedź 0,8 s, cios).
Prześwit pod kładką 2 kafle nad podłogą: **29,2 px** (`-`), 28,2 px (`=`, krata); pod litą skałą 2 kafle wyżej: 32 px.

| Rodzaj | Model (`fit`) | Ciało (`size.y`) | `hurt_h` | Spoczynek | Zapowiedź (wierzch / przód) | Cios (przód) | Pół ciała | Pod kładką 29 px |
|---|---|---|---|---|---|---|---|---|
| Stalker | 54 | 30 | 54 | 51,3 | 50,2 / 23,8 | 20,7 | 7 | **przenika** (z założenia) |
| Rzeźnik | 44 | 36 | 44 | 43,8 | **57,9 / 38,3** (tasak) | 38,2 | 13 | **nie mieści się** (−15 px) |
| Kapłan | 44 | 32 | 44 | 43,5 | 56,2 / 20,9 (rytuał) | 21,6 | 6 | omija od 1.7.826 |
| Podsłuchacz | 34 | 24 | 34 | 33,9 | 33,2 / 13,3 | 13,2 | 6 | **nie mieści się** (−5 px) |
| Wołek | 32 | 26 | 32 | 31,9 | 37,1 / 23,2 | 23,3 | 10 | **nie mieści się** (−3 px) |
| Żerca | 30 | 22 | 30 | 30,2 | 25,7 / 15,8 | 11,4 | 7 | **nie mieści się** (−1 px) |
| Ślepiec | 27 | 17 | 27 | 24,1 | 25,5 / 16,9 | 16,9 | 6 | mieści się |
| Mimik, Trzosek, Skoczek, Łupacz | ≤ 22 | — | — | ≤ 21,9 | ≤ 21,7 | — | — | mieści się |

`hurt_h` = wysokość modelu u wszystkich (pilnuje tego `test_proportions.gd`), więc to ona może być miarą „ile miejsca potrzebuje”.

### 1b. Niskie miejsca na mapach

Kafle, na których da się stać (grunt + 2 wolne kafle nad nim, jak w `nav.gd`), z mniejszym prześwitem niż model:

| Mapa | Kafli do stania | < 30 px (Żerca, Wołek) | < 44 px (Kapłan, Rzeźnik) | < 54 px (Stalker) |
|---|---|---|---|---|
| 1.1 | 751 | 72 | 75 | 181 (24%) |
| 1.2 | 1066 | 156 | 177 | 262 (25%) |
| 1.3 | 803 | 184 | 188 | 273 (34%) |
| B1 | 228 | 38 | 38 | 38 |
| kryjówka | 108 | 6 | 6 | 12 |

Znaczniki wrogów **już dziś stojące w niskim miejscu** (1.3, pod kratami placu, prześwit 28 px): Wołek (kol. 60, rz. 25), Podsłuchacz (140, 25)
i dom Stalkera `X` (70, 25) — ten ostatni zostaje, Stalker przenika kratę. Rzeźnik w 1.2 (228, 25) ma 48 px, niskie miejsce 7 kafli dalej.
(Stan z tego przeglądu. Od 1.7.1150 pompownia 1.2 nie ma niskich miejsc na drodze Rzeźnika, a od 1.7.1152 żaden wysoki wróg nie śpi pod niskim
stropem — pilnuje tego `test_headroom.gd`.)

### 1c. Obserwacje

| # | Obserwacja | Dowód |
|---|---|---|
| O1 | Pod kładkę 29 px nie mieści się 5 rodzajów, a PR #988 objął tylko Kapłana. Bez Stalkera (przenika) do naprawy zostają cztery: Rzeźnik, Podsłuchacz, Wołek, Żerca | §1a; `enemy_defs.gd` `headroom` tylko u Kapłana |
| O2 | W 1.3 mapa stawia Wołka i Podsłuchacza pod kratą — ich modele przechodzą przez kraty od pierwszej klatki. Blokada jak u Kapłana uwięziłaby ich w miejscu startu | §1b |
| O3 | Stalkera nie można ani blokować, ani schylać bez strat: blokada odebrałaby mu 24–34% terenu i dała graczowi kryjówkę pod każdą kratą, a poza na pół wysokości (54 → 28 px) to największa praca animacyjna. Przenikanie usuwa oba problemy i pasuje do jego roli (wychodzi z ciemności, znika) | §1b; GDD §2 (filar 4), opis Stalkera |
| O4 | Gesty przekraczają wysokość modelu: Rzeźnik 58 px (tasak w górze), Kapłan 56, Wołek 37 | §1a |
| O5 | **Ręce w ścianach:** zasięg w przód poza przód ciała — Rzeźnik 25 px (tasak), Kapłan 15, Wołek 13 (Stalker 17 — przenika); w samym marszu Kapłan 9 px, Wołek 9. Wróg przyciśnięty do ściany (zablokowana droga, gracz na półce) wkłada w nią rękę. Bryła w 3D sięga od −2,4 m (w głąb) do +1,1 m (przed płaszczyznę) — całe ramię wroga (z ≈ 0,3 ± 0,5 m) jest w skale | §1a; `level3d.gd:10`, `level3d.gd:25` |
| O6 | Widok wroga nie pyta świata o nic poza stropem nad dłońmi Kapłana (`ceiling`). Sonda gruntu dla stóp jest tylko u graczy | `enemy3d.gd:4125` `_cap_hand`, `view3d.gd:1616`; `char3d.gd:2827` `terrain` |
| O7 | Strefa trafień może zmieniać rozmiar w biegu (B1: garb pod podłogą) — przykucnięty model może mieć niższą strefę | `hurtbox.gd:45` `set_area`, `boss.gd:243` |
| O8 | Szarża Wołka i Rzeźnika w ścianę kończy się ogłuszeniem (`crash_stun`) | `enemy_bruiser.gd:266` |
| O9 | Stalker ma własny ruch i nawigację (`stalker.gd`) i osobny węzeł widoku — wyłączenie go z poprawek nie dotyka symulacji | `stalker.gd:168`, `stalker.gd:573`, `view3d.gd:1777` |

### 1d. Po wdrożeniu (1.7.827) — audyt E0

`clip_audit.gd --check` na mapach 1.1–1.3, B1 i w kryjówce (S1 dom, S2 ściana i S3 strop, po ≤ 8 punktów na mapę; spoczynek, marsz,
zapowiedź, cios w obie strony). Największe wejście w przeszkodę, px świata (miara z §8):

| Rodzaj | Punkty | Ręce | Głowa | Tułów | Tasak | > próg |
|---|---|---|---|---|---|---|
| Rzeźnik | 78 | 0,9 | 1,4 | 1,5 | 0,2 | 0 |
| Kapłan | 68 | 0,7 | 0,3 | 0,2 | — | 0 |
| Wołek | 102 | 0,4 | 0,2 | — | — | 0 |
| Podsłuchacz | 98 | 0,6 | 0,6 | — | — | 0 |
| Żerca | 74 | 0,6 | 0,6 | — | — | 0 |
| Ślepiec | 90 | 0,5 | 0,3 | — | — | 0 |
| Stalker (przenika, bez progu) | 80 | 16,0 | 20,4 | 13,4 | — | 46 punktów |

Przed poprawkami (ta sama miara, bez sond): Rzeźnik pod kładką 29 px przebijał ją tasakiem do 28 px, a ciałem 5–8 px; Wołek ręką 8 px.
Nogi liczone tylko w raporcie (najwięcej Kapłan przy ścianie: 7 px).

## 2. Cel

1. **Żaden model wroga poza Stalkerem nie przechodzi przez kładkę, kratę, strop ani ścianę** w zwykłej grze. Miara: audyt E0 — 0 przypadków
   z wejściem > 2 px (ręce, głowa, tułów), tasak ≤ 4 px.
2. **Stalker jako jedyny przenika przeszkody** — model w pełnej wysokości i pełnym geście, bez ograniczeń, schylania i cofania rąk;
   przenikanie ma się czytać jako cecha Stalkera, nie błąd (D3). Symulacja Stalkera bez zmian (strefa trafień 54 px, prędkość, nawigacja, barykady).
3. **Rozmiar modeli bez zmian** (decyzja z PR #988 dla Kapłana obowiązuje wszystkich).
4. **Strefa trafień = to, co widać:** schylony wróg ma niższą strefę.
5. Poprawki obrazu nie zmieniają symulacji; zmiany symulacji rozstrzyga serwer, bez nowych pakietów (prześwit każdy peer liczy z tych samych kafli).

## 3. Decyzje (zatwierdzone 9.12.2026 zgodnie z rekomendacjami)

| # | Pytanie | Opcje | Decyzja |
|---|---|---|---|
| D1 | Jak wysoki wróg (poza Stalkerem) traktuje niskie miejsce? | (a) **omija** — jak Kapłan: kolumna działa jak ściana; (b) **przeciska się** — schyla się (obraz) i obniża strefę trafień (symulacja) | **Kapłan omija** (stoi i rzuca krzyk z dystansu, nie musi wchodzić pod kratę). **Rzeźnik, Wołek, Podsłuchacz i Żerca się przeciskają:** Rzeźnik walczy wręcz — blokada dawałaby graczowi bezpieczne miejsce pod kratą; Wołek, Podsłuchacz i Żerca są za wysocy o 1–5 px i stoją pod kratami od startu (O2). Odrzucone: omijanie z osobnym grafem nawigacji dla każdej wysokości — drogo, a dla Rzeźnika i tak tworzy kryjówki |
| D2 | Szarża Rzeźnika (i Wołka) w niskie miejsce | (a) **jak w ścianę: zatrzymanie + ogłuszenie (`crash_stun`)**; (b) zatrzymanie bez ogłuszenia; (c) szarża przechodzi schylona | **(a)** — spójne ze ścianą (O8) i czytelne: „uderzył w belkę”. Krata staje się narzędziem przeciw szarży, ale nie kryjówką, bo schylony wchodzi pod nią pieszo. Wpis w notatkach playtestu (§23.3) |
| D3 | Czy przenikanie Stalkera ma być widać jako zamierzone? | (a) bez efektu — model po prostu przechodzi przez kratę i ścianę; (b) **krawędź przenikania:** część ciała za płaszczyzną stropu albo ściany ciemnieje i rozpływa się w szumie (shader modelu, płaszczyzny z sond E1); (c) jak (b) + cichy dźwięk przy wejściu w przeszkodę | **(b)** — gdy wszyscy inni wrogowie się mieszczą (cel 1), goły model w kracie wyglądałby jak niepoprawiony błąd. Krawędź z tych samych sond co reszta planu, tylko obraz. (c) dopiero po playteście, jeśli przenikanie ginie w walce |
| D3 — zmiana | Stalker pod litą skałą (1.7.904, `STALKER_PLAN.md` D3 i ST4.1) | (a) schylenie najwyżej o 10 px tylko pod skałą; (b) bez zmian | **(a)** — głowa w litej skale nad korytarzem na 3 kafle wyglądała na błąd, nie na cechę. Kładki, kraty i ściany przenika jak dotąd, reszta ponad 10 px też. Strefa trafień schodzi do stropu, najniżej do 44 px (D4 a) |
| D4 | Strefa trafień schylonego (Rzeźnik, Wołek, Podsłuchacz, Żerca) | (a) **wysokość = prześwit** (`Hurtbox.set_area`); (b) bez zmian | **(a)** — inaczej kule trafiają w powietrze nad schylonym modelem (cel 4). Stalker: pełne 54 px, bo jego model się nie schyla (od 1.7.904 pod litą skałą 44–54 px, wiersz wyżej) |
| D5 | Ręka przy ścianie | (a) **cofnięcie w poziomie, wysokość gestu zostaje**; (b) opuszczenie | **(a)** — gest zostaje czytelny (uniesione ręce Kapłana, tasak w górze); opuszczenie dopiero, gdy cofnięcie nie wystarczy (przyciśnięty do ściany) |

## 4. Etapy

Kolejność: E0 → E1 → E2 (ręce i ściany, sam obraz) → E3+E4 dla małych przewyżek (Wołek, Podsłuchacz, Żerca) → Rzeźnik → E5 przenikanie
Stalkera. Każdy PR zmieniający grę podbija wersję i dopisuje wiersz do `CHANGELOG.md`; E0 to samo narzędzie (bez numeru).

### E0. Audyt kolizji modeli ze światem (narzędzie, bez zmian w grze)

`tools/clip_audit.gd` (headless): dla każdego rodzaju z modelem dwunożnym, pełzacza i czworonoga — scenariusze z prawdziwych map kampanii:

- **S1 dom:** każdy znacznik rodzaju (`Level.THREAT_CHARS`, `X`): spoczynek 2 s, sen, zapowiedź i cios w obie strony.
- **S2 ściana:** do 40 punktów nawigacji na mapę i rodzaj (stałe ziarno), przy których lita kolumna jest w zasięgu ręki na wysokości piersi:
  wróg przodem ciała przy ścianie — spoczynek, marsz w miejscu (pcha jak zablokowany), zapowiedź, cios.
- **S3 strop:** do 40 punktów z prześwitem mniejszym niż wierzch gestu: spoczynek, marsz, zapowiedź.

Miara: wejście skórowanej siatki (i tasaka `death_blade`) w lite kafle (z w zakresie bryły, `level3d.gd` `DEPTH_BACK`…`DEPTH_FRONT`)
i w płyty pomostów (`DECK_H`, głębia pomostu z `level3d.gd`). Wynik: rodzaj × scenariusz → udział przypadków > 2 px, największe wejście,
najgorsze miejsce (mapa, kolumna, rząd, faza); `--md=ŚCIEŻKA` zapisuje raport. **Stalker w osobnej sekcji „przenika” — bez progów**
(liczby służą E5: gdzie i jak głęboko wchodzi). Przed E1 wyniki trafiają do §1 jako punkt odniesienia; po E2–E4 `--check` z progami z §2
idzie do CI. Budżet: ≤ 3 min headless.

**Gotowe, gdy:** raport dla 1.1–1.3, B1 i kryjówki; liczby z §1a odtworzone (te same wierzchy ±0,5 px).

### E1. Sonda przestrzeni dla wszystkich wrogów (obraz)

- `level.gd`: `wall_dist(x, feet_y, h0, h1, dir, limit)` — px od `x` do pierwszej litej kolumny (`_is_solid`) w pasie wysokości `h0…h1`
  nad stopami, w stronę `dir`; pomosty pomijane (cienkie i poziome, liczy je `headroom`). Wersja statyczna na dowolną siatkę jak `room_above`.
- `enemy.gd` i `stalker.gd`: `wall_at(dir, h0, h1, limit)` obok `headroom_at` (Stalker dostaje oba — tylko dla efektu z E5).
- `enemy3d.gd`: znacznik SPEC `"phase": true` u Stalkera — wyłącza wszystkie ograniczenia modelu z tego planu (`_cap_hand`, `_clamp_reach`,
  `_squeeze_pose`); sondy Stalkera zasilają tylko krawędź przenikania (E5).
- `view3d.gd`: `ceiling` i nowe `wall` dla **każdego** wroga z modelem dwunożnym (dziś tylko rodzaje z `headroom`), także Stalkera (`view3d.gd:1777`).
- `enemy3d.gd`: `_cap_hand` dla wszystkich dwunożnych poza `phase` — reguła „strop wyższy niż bark” z PR #988 jest bezpieczna dla każdego.

**Gotowe, gdy:** `test_headroom.gd` rozszerzony o Rzeźnika (zapowiedź z tasakiem pod stropem 48 px — wierzch ≤ 48,5) i Wołka (≤ 32,5 pod 32)
oraz o Stalkera z sondą stropu 28 px — poza identyczna jak bez sondy (przenika); audyt S3: dłonie bez wejść > 2 px u wszystkich poza Stalkerem.

### E2. Ręce, głowa i tasak przy ścianie (obraz)

- `enemy3d.gd` `_clamp_reach(target, side)` po `_cap_hand` (poza `phase`): ściana w pasie wysokości dłoni (±`CEIL_HAND_R`) w stronę, w którą
  sięga ręka → dłoń cofnięta w poziomie do `ściana − CEIL_HAND_R`, wysokość zostaje (D5). Gdy wypadłaby za bark (przyciśnięty do ściany) —
  dłoń przy barku, zgięta ręka wzdłuż ściany.
- **Pochylenie:** głowa (kość `Head` + promień) przed ścianą — `p["lean"]` zmniejszone tak, by głowa została przed nią (ciosy z pochyleniem
  Rzeźnika i Kapłana do 26°).
- **Tasak Rzeźnika** (`death_blade`, `_aim_blade`): czubek = dłoń + kierunek × długość ostrza; gdy w skale — ostrze obrócone w górę / do tyłu
  wokół dłoni, aż czubek wyjdzie (najwyżej 90°), potem cofnięcie dłoni jak wyżej.
- Symulacja ciosu bez zmian (zasięg i linia wzroku w `enemy.gd`) — zmienia się tylko obraz.

**Gotowe, gdy:** audyt S2 — dłonie i głowa 0 przypadków > 2 px (poza Stalkerem), tasak ≤ 4 px; `test_enemy_motion`, `test_proportions`,
`test_enemy_springs` (chwyt tasaka) bez zmian.

### E3. Przeciskanie — symulacja (serwer)

- `enemy_defs.gd`: `"tall": "avoid" | "squeeze"` zamiast `"headroom"` (PR #988); potrzebna wysokość = `hurt_h` (§1a). Kapłan `avoid`,
  Rzeźnik, Wołek, Podsłuchacz, Żerca `squeeze`. `stalker.gd` bez zmian.
- Co tik (serwer): `room` = najmniejszy prześwit pod całą szerokością ciała (`headroom_at` na obu krawędziach); strefa trafień
  `Hurtbox.set_area(hurt_w, min(hurt_h, room))` (D4), powrót do pełnej wysokości po wyjściu. Ciało ruchu i prędkość bez zmian.
- Szarża Wołka i Rzeźnika: niska kolumna przed przodem ciała w trakcie szarży (`room < 0,8 × hurt_h`) → zderzenie jak ze ścianą,
  `crash_stun` (D2).
- `Director.room_ok` i `_headroom_guard` czytają `tall == "avoid"` (dziś `headroom`).
- Bez nowych pakietów: strefa trafień jest tylko na serwerze; obraz u klienta liczy prześwit z własnych kafli (stan przegród i stref
  wydobycia przychodzi już przez RPC `breakable.gd` i `dig_zone.gd`).

**Gotowe, gdy:** `--enemytest`: Wołek pod kratą 1.3 (60, 25) ma strefę 28 px, po wyjściu 32; Rzeźnik w szarży pod niską kładkę — ogłuszony;
Kapłan dalej omija (scenariusz z PR #988). `--stalkertest` bez zmian (Stalker pod kratą: strefa 54 px, prędkość łowów).

### E4. Przeciskanie — obraz

- `enemy3d.gd` `_squeeze_pose(p)` (poza `phase`): `k = room_ahead / wierzch_modelu`, gdzie `room_ahead` to najmniejszy `ceiling` od tyłu ciała
  do przodu + droga na 0,25 s (schyla się, zanim wejdzie); wygładzanie ok. 0,15 s, żeby krawędź kraty nie dawała drgań.
- **Małe przewyżki** (k ≥ 0,8: Wołek 0,88, Podsłuchacz 0,82, Żerca 0,93): ugięte kolana (`p["drop"]`) i garb (`p["lean"]`) dobrane tak, by
  wierzch ≤ prześwit — mechanizm profilu `hunch` / `crouch` (A6e, `enemy3d.gd:3941`), tylko wyliczany w biegu. Żerca (pełzacz) —
  niżej biodra w `_pose_crawler` (`enemy3d.gd:3159`).
- **Rzeźnik (k ≈ 0,64):** głęboki skłon z ugiętymi kolanami, tasak przy ciele. **Najpierw próba (spike):** czy ścieżka dwunożna (skłon do
  60–70°, kolana, ręce w przód) mieści go w 28 px z tasakiem. **Wynik próby (9.12.2026): mieści się** — przysiad (biodra do 42% wysokości)
  i skłon do 72° dają pod stropem 28 px wierzch skóry z tasakiem 27,9–28,3 px (spoczynek, marsz, zapowiedź, cios); tasak przy ciele
  pilnuje `_clamp_blade`, zapas przy wierzchu daje sprzężenie zwrotne z otoczki skóry (`_squeeze_feedback`).
- Krok pod kratą krótszy (tempo z `gait_speed.gd` przy mniejszym wymachu), stopy na ziemi.

**Gotowe, gdy:** `test_headroom.gd`: każdy rodzaj `squeeze` pod prześwitem 28 px — wierzch skórowanej siatki ≤ prześwit + 0,5 px w spoczynku,
marszu i zapowiedzi, stopy ≤ 1 px nad podłogą; audyt S1 (znaczniki 1.3 pod kratą) i S3 — 0 przypadków > 2 px poza Stalkerem;
`test_gait_speed`, `test_enemy_motion`, `test_idle_life` bez regresji; obraz z okna (override.cfg QA) Rzeźnika i Wołka pod kratą do oceny.

### E5. Przenikanie Stalkera (obraz, D3)

- `enemy3d.gd`: Stalker (`phase`) co klatkę bierze z sond E1 najbliższy strop nad sobą (`ceiling` w osi i na krawędziach ciała) i najbliższą
  ścianę w obie strony (`wall`), w px → płaszczyzny w układzie świata; przekazuje je do materiału modelu jako uniformy (najwyżej 1 strop
  + 2 ściany).
- Shader modelu Stalkera (`_prepare_materials`): fragmenty za płaszczyzną ciemnieją i rozpływają się w szumie w pasie ~0,15 m od niej
  (krawędź przenikania); za pasem — prawie niewidoczne, żeby kraty i deski zasłaniały ciało, a nie ucinały je ostrą linią. Bez płaszczyzny
  w zasięgu (`CEIL_PROBE`) — zwykły materiał, zero kosztu.
- Obraz z okna (override.cfg QA): Stalker idący pod kratą 1.3, wychodzący z domu `X` (70, 25) pod kratą, ręka w ścianie przy chwycie.
- Bez zmian w `stalker.gd` i sieci.

**Gotowe, gdy:** test headless — uniformy płaszczyzn zgodne z `headroom` / `wall_dist` dla Stalkera pod kratą 1.3 i przy ścianie, a bez
przeszkody efekt wyłączony; `test_enemy_motion`, `--stalkertest` bez regresji; ocena obrazu z okna przed scaleniem.

### E6. Dokumenty i CI

`GDD.md`: wiersz Stalkera („jako jedyny przenika kładki, kraty i ściany — model przechodzi przez nie z krawędzią przenikania; barykady
nadal rozbija”), wiersze Rzeźnika, Wołka, Podsłuchacza i Żercy („schyla się pod niską kratą”, szarża w kratę ogłusza); `TESTS.md`,
`CLAUDE.md`, CI: `clip_audit.gd --check`. Po wdrożeniu plan → `docs/plans/`.

## 5. Podział na PR-y

| PR | Zakres | Wersja |
|---|---|---|
| 1 | E0 audyt | — (narzędzie) |
| 2 | E1 + E2 (ręce, głowa, tasak przy stropie i ścianie; `phase` u Stalkera) | tak |
| 3 | E3 + E4 dla Wołka, Podsłuchacza, Żercy + `tall` zamiast `headroom` | tak |
| 4 | E3 + E4 dla Rzeźnika + szarża w kratę (D2) | tak |
| 5 | E5 przenikanie Stalkera (D3) | tak |

## 6. Ryzyka

| Ryzyko | Co robimy |
|---|---|
| Przenikanie Stalkera czytane jako błąd, skoro reszta się mieści | Krawędź przenikania (D3 b); w playteście pytanie „co robi Stalker pod kratą?” — jeśli odpowiedź to „bug”, wzmocnić efekt albo dodać dźwięk (D3 c) |
| Rzeźnik schylony do 64% wysokości z tasakiem nie wyjdzie z ścieżki dwunożnej | Próba w E4 przed PR 4; zapas: tasak opuszczony wzdłuż nogi, głębszy przysiad (poza snu `crouch` już istnieje, `enemy3d.gd:3447`) |
| Drgania na krawędzi kraty (prześwit skacze co kafel) | Prześwit z wyprzedzeniem drogi i wygładzanie (E4); audyt nagrywa przejścia |
| Strefa trafień skacze przy krawędzi | Minimum z obu krawędzi ciała (E3) — schyla się, zanim wejdzie środkiem |
| Szarża w kratę jako sztuczka graczy | Zamierzone (D2), ale tylko przeciw szarży; pieszo Rzeźnik wchodzi schylony. Obserwacja w playteście |
| Koszt sond co klatkę | 6–10 odczytów kafli na wroga na klatkę — pomijalne; audyt mierzy też czas `_pose_biped` |
| Klient widzi inny prześwit niż serwer (zawał, przegroda w trakcie) | Tylko obraz, przez czas dojścia RPC przegrody / strefy wydobycia. Strefa trafień liczona tylko na serwerze |

## 7. Poza zakresem

Symulacja Stalkera (nawigacja, ciało ruchu, strefa trafień, rozbijanie barykad) — przenikanie dotyczy tylko modelu. Przenikanie Stalkera
w ruchu (przez ściany i barykady) byłoby nową mechaniką i wymaga zawieszenia R0. Modele graczy (22 px — mieszczą się wszędzie), bossowie B1
(Pijawka, Żyła — własne bryły i strefy), Ćma, czworonogi (Trzosek 15 px, Łupacz 10 px), Skoczek (wisi pod stropem z założenia). Dekoracje
i rekwizyty 3D (słupy, beczki) — audyt E0 może je zgłosić, ale poprawki to osobny plan.

## 8. Wdrożenie (1.7.827) — odstępstwa od planu i ograniczenia

**Odstępstwa:**

- **E0, miara audytu.** Zamiast „z w zakresie bryły” (bryła w 3D sięga od −2,4 do +1,1 m, więc całe ramię i tak jest w jej głębi) audyt
  mierzy w płaszczyźnie gry: punkt otoczki skóry w litym kaflu albo płycie pomostu — do najbliższego boku od strony powietrza; w powietrzu —
  **przebicie**: łamana ciała od bioder przez stawy do punktu wchodzi w przeszkodę jednym bokiem i wychodzi przeciwległym (głowa nad kratą,
  pod którą stoi; dłoń przez cienką ścianę) → o ile punkt jest za bokiem wejścia. Ręka nad kratą z sąsiedniej, otwartej kolumny albo
  zahaczająca o narożnik płyty to nie przebicie (prostsze miary — „kolumnami” i promień z bioder — liczyły je jako wejścia 9–16 px).
  Po ≤ 8 punktów S2 i S3 na mapę i rodzaj (nie 40) i pomiar od 18. klatki (wróg postawiony od razu pod kratą schyla się do pozy ~0,2 s),
  żeby zmieścić się w budżecie czasu CI.
- **E1/E5, sondy Stalkera.** Zamiast płaszczyzn (1 strop + 2 ściany z `ceiling` / `wall`) Stalker dostaje `cells` (`level.gd`
  `cell_shape`: bryła / grubość pomostu / pusto): tekstura zajętości 9 × 7 kafli wokół stóp, a shader liczy głębokość promieniem z bioder
  (`PHASE_FN`) — kraty, narożniki i ściany jednym mechanizmem, bez limitu przeszkód. `stalker.gd` bez zmian (nie potrzebuje `wall_at`).
- **E2, ręce, głowa i tasak.** Zamiast stałych promieni (`CEIL_HAND_R`) — zestawy skrajnych punktów otoczki skóry (`_prepare_clip_sets`:
  przedramię z dłonią i pazurami, głowa z szyją i barkami, u pełzacza całe ciało): pięść Wołka sięga ~9 px przed kość dłoni, głowa ~7 px
  przed kość głowy. Dłoń cofana po IK (`_arm_off_wall`, dwa przebiegi) najdalej do osi ciała, nie do barku; głowa — obrót całości wokół bioder
  do 45° (`_clamp_head`) zamiast zmniejszania `p["lean"]`; tasak — przegląd obrotów co 15° w obie strony (`_clamp_blade`); Żerca przesuwa biodra.
- **E1, ręce pod stropem po IK** (`_arm_under_ceiling`, dodane): `_cap_hand` przycina sam cel dłoni, a pięść i przedramię wystają nad kość
  dłoni różnie zależnie od gestu (zapowiedź Wołka i Rzeźnika pod kratą obok wchodziła w nią 6–7 px). Także niska krata przed nim poniżej
  barku: dłoń nie schodzi przez płytę z góry — cofnięta w poziomie do krawędzi kolumny (cios Kapłana przy kracie 2 kafle nad podłogą).
- **E3.** Strefa trafień przez nowe `Hurtbox.set_height` (wysokość bez ruszania szerokości i włączenia) zamiast `set_area`.
- **E4.** Przy ścianie przed nim schyla się najpierw kolanami (`SQUEEZE_DROP_WALL`), bo skłon wkładał głowę w ścianę; zapas pod stropem
  `SQUEEZE_GAP` 1,1 px (otoczka zaniża wierzch mocno pochylonego o ~1 px). Krok pod kratą bez zmian tempa (`gait_speed.gd` nietknięty).
- **Ocena obrazu z okna** (E4, E5) nie weszła do PR-a — tylko testy headless; do zrobienia przed scaleniem albo w playteście
  (override.cfg QA): Rzeźnik i Wołek pod kratą 1.3, Stalker pod kratą przy domu `X` (70, 25) i z ręką w ścianie.

**Znane ograniczenia:**

- Narożnik — strop 28 px i ściana 14 px przed nim jednocześnie: kolana dochodzą do granicy, Rzeźnik zostaje ~1 px nad stropem (29,2 px),
  a szata Kapłana schodzi 2–4 px w podłogę. Rzadkie (Kapłan omija niskie miejsca, Rzeźnik ma 26 px szerokości ciała).
- Wróg postawiony od razu pod kratą (spawn, upadek) przez ~0,2 s wystaje nad nią, zanim sprzężenie zwrotne schylania dojdzie do pozy;
  wchodząc pieszo schyla się z wyprzedzeniem drogi.
- Pazury Żercy w zapowiedzi wchodzą ~3 px w podłogę — także bez stropu (sprzed planu); Rzeźnik w głębokim przysiadzie marszu ~1,3 px.

### Poprawka po zamknięciu (1.7.828)

CI PR-a #991 (zawały 1.2 i 1.3) stanęło na `clip_audit`: jedno ziarno dla wszystkich map po kolei przesuwało próbki dalszych map po każdej
zmianie wcześniejszej. Audyt z 40 punktami na mapę (zamiast 8) znalazł na main 7 przypadków ponad próg w 4 miejscach:

| Miejsce | Przypadek | Przyczyna | Poprawka |
|---|---|---|---|
| 1.3 (30, 39), Rzeźnik | głowa 5,2 px w kracie (strop 28 px) | deski `%` 16 px przed nim poniżej pasu sondy ściany w `_squeeze_pose` (od bioder): skłon 72°, który `_clamp_head` odkręcał do 45° | sonda od bioder w najgłębszym przysiadzie (`SQUEEZE_DROP_WALL`) — kuca; 1,4 px |
| 1.3 przy ścianach, Rzeźnik | tułów 2,0 px w ciosie | dwunożny nie miał zestawu tułowia, fartuch ze sprężyn wychodził w wypadzie przed ścianę przy ziemi | zestaw „body” u dwunożnych, `_clamp_body` przed IK nóg i po łańcuchach sprężyn; 0,3 px |
| 1.2 (158, 28), Podsłuchacz | głowa 4,4 px | koniec kładki na wysokości piersi — `wall_dist` pomijał pomosty | krawędź pomostu zwrócona do ciała w pasie = lico (`wall_scan` z `deck`); 0,6 px |
| kryjówka (24, 11), Wołek, Podsłuchacz | tułów 10,8 px, głowa 6,7 / 3,9 px | następny stopień schodów przed piersią — jak wyżej | jak wyżej; tułów i głowa ≤ 0,2 px, ręce Wołka 1,9 px |

Audyt: ziarno na mapę i rodzaj, płyta pomostu mierzona też bokiem na końcu kładki, `--at` / `--trace`. Po poprawce 40 punktów na mapę: 0 ponad próg.
