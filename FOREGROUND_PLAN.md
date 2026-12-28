# Plan: pierwszy plan przed płaszczyzną gry

Status: **plan z 2026-11-07; F0 zrobione 2026-11-08 (wariant A); F1 + F2 (pilot: hala stacji i tunel 1.2) w 1.7.519; po pierwszej
ocenie w grze poprawki rur w 1.7.520 (rury z Poly Haven, półprzezroczyste wygaszanie, lampy w tunelu) — czeka na bramkę F2 (wyniki
niżej). Po drugiej uwadze („nie ma tam świata”) F2b: przekrój budynku przesunięty do warstwy pierwszego planu — mechanizm w 1.7.521 (hala i tunel 1.2), luki pilota (drezyna, górny pomost, wstrząs) i uwagi po grze (rury przez dach, oczep wiaty, plama oleju z beczkami, latarnia drezyny) poprawione w tym samym PR — czeka na ocenę w grze.** Punkt 2 raportu o głębi świata
(`C:\deadair87\reports\world-depth-recommendations-2026-11-04.md`); punkty 1 i 3 (wnętrza) zamknął `DEPTH_PLAN.md` (1.7.507–1.7.518).
Stan odniesienia: `main` 1.7.518 (473eee6).

## Werdykt

Przed płaszczyzną gry (z > `Level3D.DEPTH_FRONT` = 1,1 m) stoją dziś tylko trawa i korzenie na krawędzi bryły gruntu
(`Level3D.build_front_edge`, najdalej 0,5 m przed przekrojem) i deszcz. Wszystko inne leży za płaszczyzną, więc w ruchu cały obraz
przesuwa się prawie jak jedna płaska warstwa. Pierwszy plan daje najwięcej paralaksy na metr. Przy kamerze NORMAL oko stoi 20,2 m
od płaszczyzny gry, a kadr ma 14,7 m wysokości. Względem płaszczyzny gry przesuwają się:

| Co | z [m] | Przesuw |
|---|---|---|
| tylna ściana wnętrza | −2,4 | ×0,89 |
| korytarz we wnęce | −8 | ×0,72 |
| **pierwszy plan** | **+3 / +4 / +5** | **×1,17 / ×1,25 / ×1,33** (kadr 12,5 / 11,8 / 11,0 m) |

Trzy rzeczy, przez które to nie jest „dorzucić pnie przed kamerę”:

1. **Kanapka warstw.** Obraz graczy (`VpActors`, `Z_FG` = 1) leży na obrazie świata (`VpWorld`, `Z_BG` = −60) bez testu głębi.
   Pień postawiony w warstwie świata wypadnie *pod* graczami, ale *nad* wrogami (wrogowie są w warstwie świata).
2. **Lekcja z `ATMOSPHERE_PLAN.md` F4.** Plan pierwszy z ciemnych sylwetek mebli (jeszcze w 2D) wycofano po uwagach z gry, bo
   przy brzegach kadru zostawały prostokątne, ciemne bryły. Tym razem kształty są nieregularne (igliwie, kable, gałęzie), a decyzję
   podejmujemy po obejrzeniu w ruchu, nie na zrzutach.
3. **Czytelność.** Kamera trzyma drużynę w środku kadru, a pierwszy plan przesuwa się szybciej od niej, więc prędzej czy później
   przejdzie przez środek. Nie wystarczy stawiać go przy brzegach kadru — trzeba go wygaszać tam, gdzie toczy się gra.

## Zasady (obowiązują każdy element)

1. **Nie zasłania rozgrywki.** Shader wygasza element w kole wokół każdej postaci gracza, celownika lokalnego gracza i wrogów
   w kadrze (do 16 punktów w przestrzeni ekranu, `uniform vec4[16]`), do krycia ≤ 0,15. Poza tym krycie ≤ 0,9. Wygaszanie
   jest ditheringiem w przebiegu nieprzezroczystym (alpha scissor + szum), a nie przezroczystością z mieszaniem — bez nadrysowania
   w 4K i bez sortowania.
2. **Bez wpływu na symulację.** Bez kolizji, wzroku wrogów, hałasu, nawigacji i wpływu na celowanie (celownik liczy Camera2D).
   Mapa ASCII się nie zmienia.
3. **Warstwa graczy, nie świata.** Element leży na nowej warstwie `LAYER_FRONT` (256), którą widzi tylko kamera graczy (`_cam_b`).
   W `VpActors` ma test głębi z graczami (gracz przy z ≈ 0 jest zawsze za nim) i razem z graczami ląduje nad światem i wrogami.
   Trzeci SubViewport nad graczami odpadł w F0 (+0,4–0,7 ms za ten sam obraz).
4. **Kształt nieregularny.** Igliwie, liście, kable, łańcuchy i pręty z miękką krawędzią alfa. Żadnych prostych bloków ani
   gołych prostokątnych brzegów, żadnych mebli. Duży element (pień, słup) jest zawsze ucięty brzegiem kadru u góry i u dołu —
   nie widać jego podstawy ani końca.
5. **Ciemniejszy od planu gry.** Sylwetka prawie czarna, z cienką kontrą: w lesie od księżyca, we wnętrzach od poświaty otoczenia
   (oba liczone w shaderze, bez nowych świateł). Światła gry (latarka, lampy, ogień, flary) go nie oświetlają: ich `light_cull_mask`
   nie obejmuje `LAYER_FRONT`. Jedyny wyjątek to błysk wybuchu i burzy jako jeden uniform jasności. Element nie rzuca cienia.
6. **Gęstość.** Najwyżej jeden duży element naraz w kadrze NORMAL. Pokrycie liczone na zrzucie: średnio ≤ 8% kadru,
   w żadnym kadrze ≤ 15%. Bez pierwszego planu w strefach wpisanych w dane mapy (`FRONT_SKIP`): arena bossa, pościg Stalkera,
   strefa startu i wyjścia.
7. **Koszt < 0,4 ms GPU** na kadr przy HIGH 4K. LOW: połowa elementów, bez wygaszania ditheringiem (twarde koło).
8. **Ustawienie dostępności:** „Foreground” ON / REDUCED / OFF w menu pauzy (DISPLAY), domyślnie ON; REDUCED = tylko górny
   i dolny brzeg kadru. Do testów flaga `--nofront`.
9. Tylko 3D (CLAUDE.md): modele i shader w scenie, nic rysowanego w 2D.

## Etapy

### F0 — punkt wyjścia (pomiar, zrzuty i spike, bez zmian w grze)

- Zrzuty i nagranie przejścia (Movie Maker, `--shotrun`) w czterech miejscach: las na powierzchni 1.2 (start, przed stacją),
  powierzchnia 1.1, hala stacji 1.2, kryjówka. Pomiar GPU tych kadrów na HIGH 4K (`--perf=15 --perfreport`).
- Spike A: jeden pień i jedna gałąź na `LAYER_FRONT` w `VpActors`. Sprawdzić:
  - **światło:** środowisko graczy (`env_b`) ma jaśniejsze otoczenie (0,50 / 0,56 / 0,70) niż świat — shader liczy więc własne
    światło i nie bierze otoczenia ze środowiska;
  - **skalę renderu:** na LOW warstwa graczy ma 50%, na MEDIUM 75% rozdzielczości, rozciągana dwuliniowo — sprawdzić krawędzie;
  - **głębię z graczami** i drezyną (wysuwa graczy ku kamerze).
- Spike B: trzeci SubViewport `VpFront` nad graczami (przezroczysty, własna kamera z maską `LAYER_FRONT`). Porównać koszt z A —
  osobny viewport ma stały narzut przebiegu.
- Wynik: wybór A albo B, zrzuty w `shots_front/f0/` i liczby w tym pliku.

### Wyniki F0 (2026-11-08, spike lokalnie na `spike/front-f0`, poza `main`)

- **Spike:** `scripts/front3d.gd` i flaga `--frontspike=A|B` (`--frontbright` rozjaśnia elementy, żeby było je widać na zrzucie).
  Co ok. 24 m stoi jeden element, 3,5–5 m przed płaszczyzną gry: pod gołym niebem pień sosny z gałęziami, we wnętrzu rura z trzema
  kablami. Shader bez oświetlenia sceny (`unshaded`): ciemny odcień, cienka kontra, wygaszanie ditheringiem Bayera 4 × 4 wokół
  punktów rzutowanych na płaszczyznę gry (z = 0) promieniem z kamery. Przy `--shotat` pierwszy element stoi 2 m na prawo od gracza.
- **Kadry** (4K, HIGH, debug): las na powierzchni 1.2 (kolumna 44, `--shotrow=20`), powierzchnia 1.1 (46, 18), hala stacji 1.2
  (89, 19), środek kryjówki (40, 15).
- **Wydajność** (GPU, trzy rundy naprzemiennie; mediana):

| Kadr | bez | A (warstwa graczy) | B (trzeci SubViewport) |
|---|---|---|---|
| las 1.2 | 9,14 ms | 9,23 ms (+0,09) | 9,56 ms (+0,42) |
| powierzchnia 1.1 | 9,83 ms | 10,11 ms (+0,28) | 10,37 ms (+0,54) |
| hala stacji 1.2 | 7,63 ms | 7,48 ms (−0,15) | 8,37 ms (+0,74) |
| kryjówka | 10,07 ms | 10,08 ms (0,00) | 10,47 ms (+0,40) |

  A kosztuje tyle co szum (średnio +0,06 ms), +1–5 wywołań rysowania. B dokłada stały narzut osobnego przebiegu (+0,4–0,7 ms),
  a obraz ma ten sam. **Wybór: wariant A** — `LAYER_FRONT` w `VpActors`; B odpada.
- **Skala renderu:** na MEDIUM (75%) i LOW (50%, dwuliniowo) krawędzie pnia są czyste, bez schodków ani obwódki na przezroczystym
  tle warstwy graczy.
- **Światło:** materiał `unshaded` nie bierze jaśniejszego otoczenia środowiska graczy (`env_b`) — własne światło w shaderze działa.
- **Najważniejsze: ciemna sylwetka znika w nocnym lesie.** Na 1.2 i 1.1 pień widać tylko na tle nieba i plam światła (ognisko,
  latarka), a gałęzi prawie wcale — tło lasu jest równie ciemne. We wnętrzach jest odwrotnie: rura z kablami na tle oświetlonego
  muru kryjówki czyta się wyraźnie, w hali stacji na tle okna i zaplecza. Paralaksa w lesie wymaga więc mocniejszej kontry
  od księżyca (kierunek `Level3D.MOON_DIR`, tylko krawędź zwrócona ku niebu) albo sylwetki odrobinę jaśniejszej od czerni
  i chłodnej — do sprawdzenia w F1. Wnętrza działają już z samą sylwetką.
- **Wygaszanie:** na zrzucie z `--frontbright` pień przechodzący przez gracza jest wokół niego przerzedzony do 15%; wzór ditheringu
  widać jako drobną siatkę. Czy migocze w ruchu, okaże się dopiero na nagraniu (F2).
- **Nie sprawdzone:** drezyna (gracze wysunięci ku kamerze), nagranie w ruchu, WIDE i CLOSE.
- Zrzuty i pomiary: `shots_front/f0/` (`f0_sheet.jpg`: bez / A / B / A rozjaśnione dla czterech kadrów; `f0_zoom.jpg`,
  `f0_lowzoom.jpg`; skrypt serii `f0.sh`).
- **Wniosek dla decyzji 1 (pilot):** w lesie pierwszy plan zadziała dopiero po dodaniu kontry. Pilot we wnętrzu (hala stacji 1.2
  albo kryjówka) pokaże efekt od razu, ale bez biegu przez długi odcinek. Rekomendacja zmienia się na: **pilot w hali stacji 1.2
  i jej tunelu** (wnętrze, walka, bieg w poziomie), las jako drugi krok F2 z kontrą księżyca.

### F1 — mechanizm (`scripts/front3d.gd`)

- Dane: rozmieszczenie proceduralne z kafli mapy (las pod gołym niebem, wnętrze pod `C`/`b`, jak `build_forest` i
  `build_front_edge`), stałe ziarno per mapa, odcinki po 96 m jak `FOREST_CHUNK` (silnik rysuje tylko te w kadrze). W danych mapy
  `FRONT_SKIP` (zakresy kolumn bez pierwszego planu) i opcjonalnie `FRONT` (ręczne wpisy w miejscach, gdzie reguła nie wystarcza).
- Shader: sylwetka, kontra, miękka krawędź, wygaszanie wokół punktów z zasady 1, uniform błysku. Punkty co klatkę z `view3d.gd`:
  gracze (wszyscy, także w co-op), celownik lokalnego gracza, najbliżsi wrogowie w kadrze i znaczniki ataków (znacznik plucia Żyły).
- MultiMesh na rodzaj; LOW i REDUCED wg zasady 7 i 8; `--nofront`.
- Test `tools/test_front.gd`: warstwy i maski (kamera świata nie widzi `LAYER_FRONT`, żadne światło gry go nie oświetla), brak
  kolizji, brak cienia, `FRONT_SKIP` szanowany, gęstość (≤ 1 duży element na okno kadru NORMAL), funkcja wygaszania (krycie ≤ 0,15
  w punkcie i promieniu, liczona tą samą funkcją co w shaderze).

### F2 — pilot (po F0: hala stacji 1.2 z tunelem, potem las 1.2 z kontrą — decyzja 1)

- Pnie sosen i świerków (proste, ciemne, ucięte brzegiem kadru) i zwisające gałęzie z igliwiem przy górnej krawędzi, z modeli lasu
  (`prep_items3d.py: build_pine`, `world_forest_gen.py`) — w pierwszym planie bez szczegółu kory, sylwetka wystarcza.
- A/B: zrzuty, nagranie w ruchu (bieg w obie strony, walka z kilkoma wrogami, co-op na dwóch klientach), pomiar GPU, pokrycie kadru.
- **Bramka F2:** użytkownik ogląda nagranie i gra (nie tylko zrzuty — lekcja F4) i decyduje: dalej, poprawki albo wycofanie.

### Wyniki F1 + F2 (2026-11-08, 1.7.519)

Decyzje przed F1 (użytkownik, 2026-11-08): pilot w hali stacji 1.2 z tunelem; element może przejść przez środek kadru
(wygaszanie przy postaciach); „Foreground” domyślnie ON. Rozmycie (decyzja 4) — po bramce F2.

- **Mechanizm** (`scripts/front3d.gd`, wariant A z F0):
  - Dane: ręczne wpisy `FRONT` w mapie (`{"set", "c0", "c1", "r0", "r1"}` — zestaw i pas wejścia w kaflach) i `FRONT_SKIP`
    (zakresy kolumn bez pierwszego planu). Reguła z kafli (las, wnętrza z `C`/`b`) zostaje na F3, po bramce — pilot obejmuje
    dwa wpisy w `z1_m2.gd`: hala stacji (kolumny 66–100, wiersze 18–26) i tunel drezyny (8–282, 44–51).
  - Rozmieszczenie stałym ziarnem z wpisu: duży element (rura, para rur z obejmami) co 21–28 m, mały (wiązka kabli, łańcuch na haku)
    w połowie odstępu z prawdopodobieństwem 0,6; z 3,5–5 m przed płaszczyzną gry; 2 m zapasu od brzegów wpisu.
  - Bryły scalone z części (`SurfaceTool`), jeden `MeshInstance3D` na element zamiast MultiMesh na rodzaj: elementów jest kilka
    na wpis, a każdy ma własny pas przycięcia w parametrze instancji.
  - **Przycięcie do pasa wejścia:** shader rzutuje fragment na płaszczyznę gry promieniem z kamery i odrzuca wszystko poza pasem
    wpisu. Rura kończy się więc dokładnie na linii stropu i podłogi korytarza (w rzucie), także przy zmianie zoomu, i nie wystaje
    w niebo ani do sąsiedniej kondygnacji. Brzeg kadru tnie ją tylko wtedy, gdy pas jest wyższy od kadru.
  - Shader `unshaded`: odcień zestawu, kontra od kierunku klucza, **poświata od graczy** (strona zwrócona do graczy rozjaśnia się
    ciepło, słabnąc z odległością w skali 7 m — bez tego w tunelu elementów prawie nie widać). Światła gry go nie oświetlają (materiał
    bez oświetlenia), cienia nie rzuca.
  - Wygaszanie: ditheringiem Bayera 4 × 4 do 0,15 w kołach wokół graczy (1,8 m), celownika (1,0 m) i wrogów w kadrze (1,6 m,
    od najbliższego środka kadru), pełne krycie od promienia × 1,7; najwyżej 16 punktów. `Front3D.fade` liczy to samo co shader.
  - LOW: bez małych elementów i twarde koło zamiast ditheringu. REDUCED: bez pasa ±30% wysokości kadru wokół jego środka —
    zostają tylko końce przy górnym i dolnym brzegu. OFF chowa węzeł. `--nofront` nie buduje nic.
- **Ustawienie** „Foreground” / „Pierwszy plan” ON / REDUCED / OFF w DISPLAY menu pauzy, zapis `foreground` w `[game]`.
- **Test** `tools/test_front.gd` (w CI): dane wszystkich map, rozmieszczenie (z, zapas, odstępy dużych ≥ 21 m także między wpisami
  w jednym kadrze NORMAL, mały ≥ 6 m od dużego, LOW bez małych, determinizm), `FRONT_SKIP`, warstwy rozłączne ze światem, lasem,
  dnem lasu i wnękami, bryły (tylko `LAYER_FRONT`, bez cienia, bez kolizji, `unshaded`, pas przycięcia), ON/OFF, funkcja wygaszania.
- **Wydajność** (GPU, 4K HIGH, debug, trzy rundy naprzemiennie, mediana): hala stacji (89, 19) bez 7,90 ms / z 7,79 ms — szum;
  tunel (120, 45) 6,96 ms / 7,19 ms (+0,23 ms). +2 wywołania rysowania. Oba w budżecie 0,4 ms (zasada 7).
- **Pokrycie** (różnica zrzutów z / bez, górna granica — wlicza też ruchomy pył i cząsteczki): hala 4,8% i 0,9%, tunel 0,4% i 3,6%
  kadru — w limicie 8% (zasada 6).
- **Obraz:**
  - hala: para rur przed oświetlonym murem to wyraźna ciemna sylwetka, a przy wolnym biegu widać, że przesuwa się szybciej niż
    plan gry; rura przechodząca przez wroga przerzedza się wokół niego (na zrzucie wygląda jak ucięta nad podłogą — to wygaszanie);
  - tunel: elementy są ciemnymi, cienkimi pionami, widać je głównie przy latarce gracza, lampach i poświacie. Na tle ciemnego
    tunelu sylwetka czyta się słabo — jeśli bramka zażąda mocniejszego efektu, w tunelu lepiej sprawdzi się jaśniejszy odcień
    albo element z własnym źródłem (lampa na kablu) niż ciemny pion;
  - LOW: twarde koło przy postaciach, krawędzie bez schodków; REDUCED: rury tylko przy brzegach kadru.
- **Nie sprawdzone:** drezyna (gracze wysunięci ku kamerze), co-op na dwóch klientach, WIDE i CLOSE, wstrząs kamery przy wybuchu,
  uniform błysku (nie zrobiony — pilot nie ma wybuchów przed rurą), znaczniki ataków jako punkty wygaszania.
- Zrzuty, nagrania i pomiary: `shots_front/f2/` — `f2_sheet.jpg` (hala, hala w lewo, REDUCED, LOW, tunel, tunel LOW),
  `cmp_hall.mp4` i `cmp_tun.mp4` (z | bez, 22 s biegu z `--shotrun`), pełne `run_*_on/off.mp4`, `perf_*.txt`, skrypt `f2.sh`.

### Poprawki po pierwszej ocenie F2 (2026-11-08, 1.7.520)

Uwaga użytkownika po grze na 1.7.519: „rury wyglądają źle, zanikają, mają niską jakość”. Przyczyny (zrzuty z wygaszaniem i bez,
zbliżenie 4K — `shots_front/f3/cmp.jpg`):

- **Zanikanie:** wygaszanie w kołach 2,7–3 m wokół gracza, celownika i każdego wroga. Rura nad wrogiem urywała się metr nad podłogą,
  a celownik w ruchu wycinał dziury tam, gdzie gracz celował. Dithering zostawiał 15% pikseli, a na ciemnym tle tego nie widać —
  rura wyglądała na uciętą, nie na przezroczystą, a w ruchu wzór migotał.
- **Niska jakość:** materiał bez oświetlenia sceny i prawie czarny (płaski pas bez bryły i odblasku), proste walce z 12–14 ścianek,
  obejmy z prostopadłościanów. To najbliższy obiekt w kadrze (ok. 60 px szerokości w 4K), więc braki widać najbardziej.
- **Tunel:** ciemny pion na ciemnym tle prawie niewidoczny.

Zmiany (decyzja użytkownika: kroki 1 i 2 naraz):

- **Wygaszanie:** celownik niczego nie wygasza. Wygaszany jest prostokąt sylwetki (gracz 1,1 × 1,9 m; wróg — prostokąt trafień z `_def`
  z zapasem 0,15 m) z miękkim brzegiem 0,6 m, tylko dla wrogów w kadrze. Zamiast ditheringu prawdziwa półprzezroczystość (krycie 0,3,
  przebieg przezroczysty z zapisem głębi). Waga każdej sylwetki narasta i gaśnie przez 0,25 s, a zniknięty wróg gaśnie w miejscu —
  rura nie mruga. Zasada 1 (dithering bez mieszania) przestaje obowiązywać: elementów jest kilka i są wąskie, więc nadrysowanie jest znikome.
- **Rury z modeli:** części zestawu Poly Haven `modular_industrial_pipes_01` (CC0) — odcinek z kołnierzami na śruby, cienka rura,
  zawór z czerwonym kołem i manometrem (ku kamerze), trójnik — wycięte skryptem Blendera `tools/front_parts.py` do
  `art/world3d/front/pipe_parts.glb` (sama geometria; tekstury kolor / ARM / normalne te same co dekoracji `pipes`). Rura to stos odcinków
  w skali ×2 (kołnierz 0,42 m) z zaworem nad głowami i czasem trójnikiem nisko; para rur to cienka rura ×1,5 i odcinki ×1,2 z obejmami
  z malowanej stali. Kable (10 ścianek, opaski) i łańcuch (gęstsze ogniwa) zostają proceduralne, w ciemnym metalu.
- **Światło:** materiał PBR oświetlany sceną. Latarka (reflektor bez maski) świeci na pierwszy plan od zawsze; kontra postaci
  (trzy światła kierunkowe) i lampy dla warstwy graczy dostały `LAYER_FRONT` w masce. Otoczenie środowiska graczy jest jaśniejsze niż
  świata, więc shader zostawia z niego 35% (`ambient_k` przez AO). Zasada 5 (światła gry nie oświetlają pierwszego planu) przestaje
  obowiązywać — dopiero odblask latarki i lamp sprzedaje rurę jako bryłę blisko kamery.
- **Tunel:** zestaw `tunnel` ma lampy na przewodzie (klosz `lamp` z emisją żarówki, 0,75 m, 1,6–2,4 m pod linią stropu pasa) z własnym
  światłem omni tylko na `LAYER_FRONT` (klosz od środka, przewód, sąsiednia rura) — ciemność przy graczach się nie zmienia (GDD §8.3).
- **Rozmycie (F4) sprawdzone i odrzucone:** `CameraAttributesPractical.dof_blur_near_*` na kamerze graczy nie rozmywa niczego — także
  przy odległości 40 m, przy której rozmyta powinna być cała postać. Natywne rozmycie Godota nie działa w warstwie graczy
  (przezroczyste tło SubViewportu); zostałby własny przebieg rozmycia, a rury z modeli wyglądają dobrze ostre. Kod próby usunięty.
- **Wydajność** (GPU, 4K HIGH, debug, trzy rundy naprzemiennie, mediana): hala stacji bez 7,39 ms / z 7,59 ms (+0,20), tunel 6,47 /
  6,64 ms (+0,17) — w budżecie 0,4 ms.
- **Obraz:** w hali para rur z kołnierzami i zaworem odcina się od muru, ma połysk od lampy i latarki; przechodzący za nią wróg jest
  widoczny przez przyciemnioną rurę. W tunelu rury łapią kontrę i latarkę (kołnierze i koło zaworu czytelne), lampy na przewodach świecą.
- Zrzuty, nagrania i pomiary: `shots_front/f3/` — `sheet.jpg` (stare / nowe / próba rozmycia), `z_hall.png` (zbliżenie), `parts_sheet.jpg`
  (części zestawu), `cmp_hall.mp4` i `cmp_tun.mp4` (z | bez, 22 s biegu), `hall_strip.jpg` i `tun_strip.jpg` (klatki co 2,5 s), `perf_*.txt`,
  skrypty `f3full.sh`, `f3.sh`.
- **Nie sprawdzone:** drezyna, co-op, WIDE i CLOSE, wstrząs kamery.

### F2b — przekrój budynku: świat sięga do pierwszego planu (plan 2026-11-08, przed F3)

> **Zmiana 2026-11-21 (1.7.648): płytki przekrój podziemi.** W tunelach i kopalniach (`tunnel`, `mine` bez budynku 3D) przed płaszczyzną gry
> zostaje tylko płyta podłogi z fundamentem. Strop, ściany przekroju, nadproża i przedłużenie strefy wydobycia do `SHELL_Z` w rzucie (×1,38)
> nachodziły na sąsiednie otwory: kopanie 1.1 i 1.3 było niewidoczne, a ściany w warstwie `LAYER_WALL` miały inne światło niż skała świata.
> Porównanie trzech wariantów (obecny, bez wysunięcia, hybryda) na zrzutach w 17 miejscach: hybryda daje widok na czoło kopania i sale bez
> czarnego pasa pod podłogą. Fundament omija strefę wydobycia o `SHELL_DIG_CUT` = 3 kolumny. Budynki 3D bez zmian; `--deepshell` — stary przekrój (flaga usunięta w 1.7.839).
>
> **Zmiana 2026-11-22 (1.7.652): pierwszy plan pod ziemią wyłączony.** W tych samych pasach nie ma też płyty podłogi z fundamentem ani elementów
> `Front3D` (stojaki obudowy, rury, lampy, kable): stojak ze stropnicą bez stropu przekroju niczego nie podtrzymywał, a brzeg płyty przy strefie
> wydobycia świecił w snopie latarki. Zrzuty przed/po: bez czarnego pasa pod podłogą. Dev `--ugfront`, `--ugslab` — porównanie A/B (flagi usunięte w 1.7.839).

Druga uwaga użytkownika po 1.7.520: „rury są teraz na pierwszym planie, ale nie mamy tam świata, dlatego wyglądają nienaturalnie”.

**Przyczyna.** Świat kończy się przekrojem na z = `DEPTH_FRONT` = 1,1 m. Rura stoi na z = 3,5–5 m, więc między nią a światem
jest 2,4–3,9 m pustki. Shader ucina rurę w rzucie na linii podłogi, dlatego na nieruchomym kadrze wygląda, jakby na niej stała.
Fizycznie wisi jednak w powietrzu, a w ruchu to widać: paralaksa rury (×1,25) i podłogi (×1,0) się różni i podstawa
ślizga się po podłodze jak naklejka. Tego oko nie wybacza.

Rachunek dla NORMAL. Oko stoi `EYE_UP_M` = 2,2 m nad środkiem kadru, a środek kadru leży mniej więcej na stopach gracza.
- **Podłoga:** dziś jej wierzch widać tylko jako pasek 0,13 m (z od 0 do 1,1). Niżej, do dolnej krawędzi kadru, jest przekrój bryły
  na z = 1,1, czyli prawie połowa dolnej części kadru.
- **Strop:** hala ma go 8,3 m nad okiem, tunel 5,7 m, a górna krawędź kadru wypada 5,2 m nad okiem. Gdy gracz stoi na podłodze,
  stropu nie widać w ogóle.
- **Wniosek:** problem leży prawie wyłącznie u dołu rury, przy styku z podłogą. Strop wchodzi w kadr tylko z górnych pomostów hali.

**Rozwiązanie: przesunąć przekrój do przodu.** W strefie wpisu `FRONT` lite kafle świata (`#`, `C`, `M`, …) stropu i podłogi
z fundamentem sięgają do z = `SHELL_Z` = 5,6 m zamiast 1,1 m (ściany w pasie gry zostają na 1,1 m — wynik spike'a niżej). Przekrój staje się jedną płaszczyzną cięcia na 5,6 m. Wnętrza zostają otwarte, a kamera
zagląda do nich przez brakującą przednią ścianę, jak w domku dla lalek. Elementy pierwszego planu (z 3,5–5 m, kołnierz
z ≤ 5,42 m) stoją wtedy fizycznie na płycie podłogi i dochodzą do stropu.

- **Zostaje w warstwie świata:** podłoga, strop i przekrój leżą w `LAYER_WORLD`, z jego światłem (lampy, latarka), mgłą i cieniami.
  Nie zasłaniają gry, bo poziomy wierzch podłogi przed płaszczyzną gry rzutuje się zawsze *poniżej* linii podłogi, a spód stropu
  zawsze *powyżej* linii stropu. Pas gry jest bezpieczny geometrycznie, nie dzięki wygaszaniu.
- **Pas podłogi w kadrze** (gracz na podłodze, wierzch płyty od z 1,1 do 5,6 m):
  - WIDE: 0,53 m, 2,9% wysokości kadru;
  - NORMAL: 0,72 m, 4,9%;
  - CLOSE: 0,94 m, 7,7%.

  Niżej leży przekrój na z = 5,6 m zamiast na 1,1 m, tej samej wielkości co dziś.
- **Pas stropu** pojawia się tylko z górnych pomostów hali: około 0,6 m, 4% kadru NORMAL.
- **Rura dostaje fizyczne końce.** Podstawa (kołnierz) stoi na wierzchu płyty, a górny kołnierz dochodzi do spodu stropu.
  Przycięcie w rzucie do pasa wpisu zostaje tylko dla wpisów bez przekroju. REDUCED tnie dalej względem środka kadru.
- **Kontakt z płytą:** pod kołnierzem leży ciemna plama okluzji (kalka w warstwie świata), a w miejscu wejścia rury w strop płytka
  mocująca. Pierwszy plan nie rzuca cienia, więc plama zastępuje cień kontaktowy.
- **Hala:** płyta peronu z kątownikiem na przedniej krawędzi; materiał wierzchu ten sam co podłoga hali (beton). Belki pod stropem
  (`_build_ribs`, dziś do z 1,1) przedłużone do `SHELL_Z`, a elementy pierwszego planu trzymają się co najmniej 1 m od belek w osi x.
  Belki są w warstwie świata, więc rura za belką rysowałaby się na niej. Okap dachu hali (`roof_runs`, `ROOF_EAVE`) przesuwa się
  razem z przodem bryły.
- **Tunel:** przekrój skały na 5,6 m i podsypka z betonem na wierzchu. Strop poza kadrem nie wymaga dziś niczego.
- **Bez zmian w symulacji:** mapa ASCII, kolizje i nawigacja to nadal 2D. Głębokość brył to tylko obraz (zasada 2).

**Prostokąt strefy i jej końce.** Strefa to pas wpisu z zapasem kafli w pionie i poziomie, w danych jako opcjonalne pole
`"shell": [c0, c1, r0, r1]` we wpisie `FRONT`, domyślnie wyliczane. Przy granicy strefy przekrój ma uskok 4,5 m w głąb, który
zamyka boczna ściana przekroju (ten sam materiał co przekrój).
- **Pod ziemią** (tunel): zapas 12 kolumn i 8 wierszy wystarcza, żeby uskok nie trafiał do kadru, gdy środek kadru jest we wpisie.
- **Na powierzchni** (hala to budynek stacji na gruncie): grunt obok ma krawędź z trawą na 1,1 m (`build_front_edge`), a przed
  gruntem jest las i niebo. Polecam wysunąć tylko bryłę budynku i grunt pod nią, z boczną ścianą fundamentu z betonu. Z zewnątrz
  stacja stoi wtedy na wysuniętym cokole, który jest głębszy niż sąsiedni grunt. Do decyzji 5.

**Co jeszcze używa `DEPTH_FRONT`.** Każde z tych miejsc musi znać przód strefy albo ją omijać:
- skrzynki brył niszczalnych (`view3d.gd` ok. 2511);
- bryły stref wydobycia (`chunk_mesh`, `view3d.gd` ok. 7436);
- kalki trafień (`level3d.gd` ok. 1315, `view3d.gd` ok. 7521);
- wnęki (`niches3d.gd` ok. 131);
- przekrój (`_build_caps`).

Zasada: **strefa nie obejmuje kafli, które mogą się zmienić** (`DIG_ZONES`, okna `|`, deski `%`, kratki `+`, podpory i cała reszta
z `DESTRUCTION_PLAN.md`). Te kafle zostają na 1,1 m, a przekrój wokół nich zamyka się bocznymi ścianami. Na 1.2 strefa wydobycia
(kolumny 133–142, wiersze 36–39) leży w zapasie tunelu, więc wypada ze strefy.

**Zmiana zasad.** Zasada 4 („duży element ucięty brzegiem kadru u góry i u dołu, nie widać podstawy”) przestaje obowiązywać
w strefach z przekrojem: podstawa jest widoczna i właśnie ona sprzedaje głębię. Poza strefami (las w F3) zasada zostaje.

**Etapy F2b:**

1. **Spike** (lokalnie, bez PR; 0,5 d): tylko hala 1.2, prostokąt na sztywno, głębsze bryły i przekrój, rury z fizycznymi końcami,
   plama pod kołnierzem. Do obejrzenia:
   - zrzuty z | bez przekroju (gracz na podłodze, na górnym pomoście, przy ścianie bocznej hali od zewnątrz);
   - nagranie biegu w obie strony (`cmp_hall.mp4` jak w F2);
   - WIDE i CLOSE, pomiar GPU.

   Oczekiwany koszt: kilkaset głębszych skrzynek MultiMesh i jeden czworokąt przekroju na ciąg, około +0,05–0,1 ms.
   **Bramka:** użytkownik ogląda nagranie i decyduje, czy dalej.
2. **Mechanizm** (1 d):
   - `level3d.gd`: głębokość przodu per kafel (`front_z(c, r)`), boczne ściany uskoku, przekrój, belki, okap, kalki;
   - dane `shell` we wpisie `FRONT`;
   - `front3d.gd`: końce fizyczne, plama i płytka;
   - `test_front.gd`:
     - strefa bez kafli niszczalnych i stref wydobycia;
     - podstawa każdego elementu na wierzchu płyty i z < `SHELL_Z`;
     - element ≥ 1 m od belki;
     - rzut wierzchu płyty i spodu stropu poza pasem gry przy WIDE, NORMAL i CLOSE.
3. **Hala i tunel 1.2** (0,5 d): zrzuty, nagrania, pomiar, `--maptest` całe i rozbite, test sieci. Bramka F2 obejmuje wtedy
   rury razem z przekrojem.

**Wyniki spike'a F2b** (2026-11-08, decyzje 5–7 zgodnie z rekomendacją; kod lokalnie na `spike/front-shell` 47396c9, poza `main`):

- **Zakres:** hala stacji 1.2 (`"shell": true` we wpisie). Strop (wiersz 18) i podłoga z fundamentem (wiersze 26–34) sięgają
  do z = 5,6 m; grunt pod halą jako beton fundamentu. Rury stoją kołnierzem na płycie, przycięte fizycznie (okno y w shaderze)
  zamiast w rzucie, z plamą okluzji pod rurą i płytką pod stropem. Flagi dev: `--noshell` (A/B), `--camidx=N` (WIDE / NORMAL / CLOSE).
- **Zmiana względem planu — ściany w pasie gry zostają na 1,1 m.** Pierwsza wersja wysuwała wszystkie lite kafle w prostokącie,
  także ściany boczne hali w pasie gry. Ściana wysunięta ku kamerze rozrasta się w rzucie (×1,38 przy z = 5,6 m) i zasłoniła
  pierścień Stalkera obok siebie, czyli wrogów i znaczniki z warstwy świata. Przekrój obejmuje więc tylko wiersz stropu i podłogę
  z fundamentem. Dopiero wtedy pas gry jest bezpieczny geometrycznie, jak zakładał plan.
- **Obraz:**
  - przed graczami leży płyta peronu oświetlona latarką i lampą hali, a rura stoi na niej kołnierzem bliżej kamery niż gracz;
  - podstawa nie wisi już na linii podłogi, a na nagraniu biegu (`cmp_hall.mp4`, z | bez) przesuwa się razem z płytą;
  - przy WIDE pas płyty jest wąski, przy CLOSE wyraźny;
  - z zewnątrz (kolumny 63 i 103) budynek stoi na wysuniętym cokole, a pierścień Stalkera przy ścianie jest cały.
- **Wydajność** (GPU, 4K HIGH, debug, trzy rundy naprzemiennie): bez przekroju 7,58 / 7,84 / 7,80 ms, z przekrojem 7,38 / 7,59 /
  7,63 ms — w szumie.
- **Braki do mechanizmu:**
  - kałuża oleju (`O`, kolumny 84–87) kończy się na 1,1 m, a przed nią leży beton: ciemny prostokąt na płycie. Tafla cieczy powinna
    sięgać przodu przekroju;
  - kalki przedniej krawędzi starej bryły zostały na płycie jako przerywana linia na z = 1,1;
  - plama okluzji pod rurą jest prawie niewidoczna (jasny kołnierz robi więcej);
  - okap blachy dachu nie przesunięty — z podłogi strop jest poza kadrem;
  - nie sprawdzone: górny pomost (zrzut z `--shotrow=21` stawia gracza na podłodze), tunel, co-op, drezyna.
- Zrzuty, nagrania i pomiary: `shots_front/f2b/`:
  - `sheet.jpg` i `sheet2.jpg` (bez | z: hala, hala w lewo, WIDE, CLOSE, z zewnątrz), `cmp.jpg` (zbliżenia), `out2.jpg`;
  - `cmp_hall.mp4`, `run_hall_on/off.mp4`, `strip.jpg`;
  - `perf_*.txt`, skrypty `f2b.sh` i `f2b_run.sh`.

**Mechanizm F2b + hala i tunel 1.2** (2026-11-08, 1.7.521; po bramce spike'a — użytkownik: „kierunek jest dobry, kontynuuj”):

- **Kafle przekroju** (`Level3D.set_shells(front, rows)`, `shell_cells`, `front_z`):
  - wiersz stropu r0;
  - podłoga r1 i ciągły lity grunt pod nią w każdej kolumnie, najwyżej `SHELL_DOWN` = 8 wierszy (nie wchodzi w głąb sąsiedniego wnętrza);
  - tylko znaki `#CMmO~`, więc kafle niszczalne zostają;
  - w hali fundament z betonu, w tunelu przekrój skały.
- **Bryły:** skrzynki scalone w ciągi w wierszu (kilkadziesiąt zamiast kilku tysięcy w tunelu), bez cienia.
- **Ciecze:** niecka i tafla cieczy sięgają przodu strefy, więc kałuża oleju w hali leży na płycie aż do jej krawędzi. Przy okazji
  zniknęła przerywana linia na płycie: była krawędzią niecki na 1,1 m.
- **Dach:** blacha dachu (okap), pas dolny wiązarów i dodatkowe płatwie co 1,45 m sięgają przodu strefy. Belki pod stropem
  (`_build_ribs`) też.
- **Rozmieszczenie:** `Front3D.blocked_x` omija kałuże na płycie i belki stropu ±1 m.
  - Test z rozmieszczeniem od razu znalazł oba przypadki: rura stała w oleju (x 114) i 0,43 m od belki w tunelu (x 233).
  - Elementy z przekrojem zaczynają się kołnierzem na płycie, przycięte fizycznie (okno `ywin` w shaderze).
  - Duży element ma plamę okluzji na płycie (warstwa świata, krycie 0,75) i płytkę pod stropem.
- **Test** `test_front.gd`:
  - kafle przekroju tylko lite i tylko w stropie i podłodze, nigdy w pasie gry ani w strefie wydobycia;
  - element na płycie, nie w cieczy;
  - kołnierz przed przodem przekroju;
  - duży element ≥ 1 m od belki;
  - dzieci elementu: światło, plama, płytka.
- **Wydajność** (GPU, 4K HIGH, debug, trzy rundy naprzemiennie, po scaleniu w ciągi):

  | Kadr | bez przekroju [ms] | z przekrojem [ms] |
  |---|---|---|
  | hala | 7,96 / 7,78 / 7,88 | 8,00 / 7,91 / 7,92 |
  | tunel | 6,89 / 6,77 / 7,28 | 6,74 / 7,17 / 7,16 |

  Różnica median w hali +0,04 ms, w tunelu +0,27 ms, ale przedziały się pokrywają (średnie +0,04 ms). Przed scaleniem w ciągi
  tunel kosztował +0,31 ms. Mieści się w budżecie 0,4 ms (zasada 7).
- **Obraz:**
  - **hala:** jak w spike'u, a kałuża oleju jest ciemną taflą do przodu płyty;
  - **tunel:** płyta jest słabo widoczna (tunel jest ciemny z założenia, GDD §8.3), a rury i lampy stoją na niej i dochodzą do
    spodu stropu; ślepy koniec tunelu (kolumna 8) ma płytę z boczną ścianą skały.
- **Nie sprawdzone:** górny pomost hali (`--shotrow` nie stawia gracza na kładce), drezyna, co-op, wstrząs kamery.
- Zrzuty, nagrania i pomiary: `shots_front/f2b2/`:
  - `sheet.jpg` (bez | z: hala, olej, z zewnątrz, tunel ×3, koniec tunelu), `z_oil.jpg`, `z_left.jpg`;
  - `cmp_hall.mp4`, `cmp_tun.mp4`, `strip_tun.jpg`;
  - `perf_*.txt` (przed scaleniem), `perf2_*.txt`, skrypty `run.sh`, `perf2.sh`.

**Luki pilota sprawdzone** (2026-11-08, 1.7.521, ten sam PR #627):

- **Drezyna (błąd, poprawiony).** Tunel drezyny to cały wpis `tunnel`, a tor leży w korycie przed peronem (`Level3D.TRENCH_Z0`–
  `DEPTH_FRONT`, szyny na z 0,38 i 0,98 m, dno o `TRENCH_D` niżej). Pełna płyta przekroju od z = 1,1 m zasłaniała szyny, podkłady
  i koła — drezyna sunęła po betonie. Z rachunku: przy oku 2,2 m nad stopami i 20,2 m od płaszczyzny gry szynę na dnie koryta
  zasłoni każda pełna płyta zaczynająca się bliżej niż ok. 4,5 m, więc nie wystarczy ją cofnąć. Poprawka: w wierszu torowiska
  (`Level3D.in_trench`, pas z `_rail_span`) płyta przekroju leży na wysokości dna koryta aż do `SHELL_Z` — torowisko z podsypką
  biegnie do przodu przekroju, a element nad nim stoi kołnierzem na podsypce (dolna granica `ywin` o `TRENCH_D` niżej).
  Na nagraniu jazdy (`cmp_ride.mp4`) szyny przed drezyną widać tak samo jak bez przekroju.
- **Górny pomost hali (błąd, poprawiony).** Z kładki (wiersz 22) widać górę elementu. Hala nie ma stropu z płyty, tylko blachę
  na płatwiach i wiązarach, więc płytka pod „spodem stropu” (spód kafla dachu) wisiała w powietrzu pod wiązarami. Poprawka: pod
  dachem (`Level3D.roof_purlins`) element stoi na głębokości płatwi (z = 3,7 m — jedyna w `Z_RANGE` z kołnierzem przed przodem
  przekroju; ×1,22) i kończy się na jej spodzie, płytka to obejma pod płatwią. Płatew bliżej kamery (z 5,15) rzutuje się wyżej, więc
  rury nie przecina. Z podłogi hali dach jest poza kadrem, obraz bez zmian.
- **Wstrząs kamery:** wybuch tuż przed graczem (`Feel.shake(5)`) przesuwa kamerę o ok. 30 px w 4K, a rura na z 3,7–5 m przesuwa
  się o ok. 7 px więcej niż plan gry — na nagraniu (`cmp_boom.mp4`, `cmp_boomtun.mp4`) niezauważalne. Słabszy wstrząs dla pierwszego
  planu niepotrzebny (ryzyko z planu zamknięte). Uniform błysku nadal nie zrobiony: rura kilka metrów od wybuchu nie zmienia jasności,
  na nagraniu tego nie widać.
- **Nie sprawdzone:** co-op na dwóch klientach (punkty wygaszania), wydajność po poprawkach (ta sama liczba brył, inne wymiary).
- **Test** `test_front.gd`: element nad torowiskiem stoi na podsypce, obok torowiska na płycie; w hali 1.2 każdy element pod dachem
  ma górę na spodzie płatwi i z płatwi. `--maptest`, `test_structures.gd`, `test_niches.gd` przechodzą.
- **Flagi dev** (`main.gd`): `--shotride` (drezyna zasilona, gracz 1 pompuje), `--shotplat` (z `--shotrow`: kładka jest podłogą),
  `--shotboom=S` (wybuch bez obrażeń przed graczem co S s).
- Zrzuty i nagrania: `shots_front/f2b3/` — `z_ride.jpg` (błąd: z | bez), `z_ride_fix.jpg` (po poprawce: z | bez), `z_plat3.jpg`
  i `z_roof.jpg` (płytka w powietrzu | pod płatwią), `sheet2.jpg` (hala, drezyna, kładka po poprawkach), `cmp_ride.mp4`,
  `cmp_run_hall.mp4`, `cmp_run_plat.mp4` (pierwsze 6 s), `cmp_boom.mp4`, `cmp_boomtun.mp4`; skrypty w `f2b3_*.sh`.

**Uwagi po grze na 505a50d** (2026-11-08): „rury wychodzą nad dach lub nie łączą się z niczym — powinny mieć logiczne zakończenie
w dachu lub suficie; filary i dach są niepołączone”. Trzy przyczyny:

- **Rura widoczna przez dach i strop.** Pierwszy plan leży w warstwie graczy, nad całym światem. Gdy kamera jest nad stropem
  przekroju (gracz na dachu hali, w szybie nad tunelem drezyny), rura pod spodem rysowała się na blasze i na skale razem z płytką
  na górze. Poprawka: shader odrzuca analitycznie piksel, do którego promień z kamery przechodzi przez płytę stropu (dachu) przed
  jej przodem (`occ`: spód stropu, wierzch podłogi, przód stropu — `SHELL_Z`, pod dachem `SHELL_Z + ROOF_EAVE` — i przód podłogi);
  to samo dla kamery pod podłogą. Z dachu hali rurę widać już tylko pod okapem, przez otwarty przód hali.
- **Rura pod otworem.** `Front3D.blocked_x` omija też kolumny, w których strop albo podłoga wpisu nie są litym kaflem przekroju
  (kratka szybu nad tunelem, kolumny 273–276) — rura nie kończy się w otworze.
- **Wiata bez oczepu (stare, od 1.7.299, poza pierwszym planem).** Słupy wiaty (1.2, kolumny 112–132) stoją co ≤ 5 kafli, a wiązary
  co 2 kafle i obok nich, więc słup kończył się w powietrzu pod dachem. Poprawka: oczep — belka wzdłuż wiaty na przednich
  i tylnych słupach (`_build_roofs`), na której opierają się słupy, zastrzały i pasy dolne wiązarów.
- Test `test_front.gd`: `occ` na każdym elemencie z przekrojem i na jego płytce, żaden element tunelu pod otworem w stropie.
- Zrzuty: `shots_front/f2b4/` — `repro.jpg` (wiata, dach hali, szyb przed poprawką), `fix_sheet.jpg` (wiata po | przed, dach hali
  po | przed, dach CLOSE, kładka), `fix_sheet2.jpg` (hala z podłogi, szyb).

**Uwagi po grze na 133ea7e** (2026-11-08): „plama oleju niech wygląda jak duża plama oleju, przy niej powinny stać uszkodzone beczki,
z których olej wyciekł; źródło światła drezyny jest w złym miejscu”.

- **Olej.** Niecka oleju sięgała w przekroju prostokątną taflą aż do 5,6 m — na płycie hali ciemny prostokąt. Teraz niecka zostaje
  w pasie gry (do 1,1 m, rozgrywka bez zmian), przed nią leży lita płyta, a na betonie nieregularna plama (`Level3D.oil_spills`,
  `build_oil_stains`): pole 14 metakul z poszarpanym brzegiem w shaderze, czarne lustro świeżego oleju z lekkim tęczowym nalotem
  i matowa obwódka wsiąkniętego w beton; przez przednią krawędź niecki plama wchodzi na taflę, więc niecka i plama są jedną kałużą
  (pas przy bokach i z tyłu niecki rysował ciemną ramkę — odrzucony). Przy plamie beczki `barrel_n` z wgnieceniami w siatce
  (`view3d._dent_mesh`) i zaciekiem oleju w nakładce: przewrócona na płycie przed płaszczyzną gry, wylotem ku niecce, ze smugą
  oleju do niecki (leży niżej niż linia podłogi w rzucie), i trzy stojące za płaszczyzną gry przy tylnej ścianie (dwie z wyciekiem,
  jedna przechylona). Rura pierwszego planu nie stoi w plamie (`Front3D.blocked_x`).
- **Latarnia drezyny.** Poświata wisiała 0,8 m pod szkłem latarni (stała z rysunku 2D, model 3D ma latarnię na słupku 26 px nad
  podstawą) i za modelem (z 0,45 zamiast przed szkłem), a światło omni nie schodziło z drezyną do koryta toru. Jedna stała
  `Handcar.LANTERN` (pomiar szkła w `handcar.glb`) dla światła gry, poświaty (przed szkłem, w korycie, mniejsza niż obudowa)
  i światła 3D (`_sync_lights`: −`TRENCH_D` dla latarni drezyny).
- Test `test_front.gd`: jeden wyciek w hali 1.2, plama w zasięgu płyty, przewrócona beczka na płycie poza niecką i pod linią podłogi
  w rzucie, stojące za płaszczyzną gry poza niecką, rura poza plamą.
- Zrzuty: `shots_front/f2b6/` — `oil5_c.jpg` (CLOSE, rozjaśniony), `oil5_n_s.jpg` (NORMAL), `hc2_c.jpg` (drezyna), `oil3_c.jpg`
  (odrzucona ramka w niecce).

**Odrzucone warianty:**
- **Same płyty podłogi i stropu bez przekroju pod nimi:** wyglądałyby jak balkony wysunięte nad cofniętą skałą, bo dolny przekrój
  zostałby na 1,1 m.
- **Nadproże (belka) z przodu nad pasem gry w warstwie świata:** rura za nim rysowałaby się na nim (kanapka warstw). Nadproże tylko
  w `LAYER_FRONT`, a i tak niewidoczne, bo strop wypada poza kadrem.
- **Przekrój na 5,6 m w całej mapie:** zmienia krawędź gruntu z trawą, las, wody i niszczenie na każdej mapie. Za duży zakres
  jak na pilota. Wrócić do tego, jeśli strefy się sprawdzą.

### F3 — katalog i mapy (po bramce)

- Las: pień sosny, pień brzozy, martwy pień, zwisająca gałąź, wysoka paproć i trawa przy dolnej krawędzi.
- Wnętrza: rura pionowa, wiązka kabli ze stropu, dźwigar stalowy, łańcuch, krata. W kryjówce i hali stacji to „ucięty przód
  budynku”, jak w grach z przekrojem.
- Zabudowania i stacja: słup energetyczny z przewodami, płot, siatka.
- Po jednym PR na mapę: 1.2, 1.1, 1.3, B1, kryjówka. Każda mapa: zrzuty, nagranie, pokrycie, GPU, `test_front.gd`.
- Wnętrza i podziemia dostają przekrój z F2b (strefa `shell` przy każdym wpisie). W katalogu dochodzą elementy, które opierają się
  o płytę: filar hali, pierścień tubingu w tunelu, pion rur z kołnierzem w podłodze.

### Wyniki F3 — kryjówka (2026-11-08, 1.7.522)

**Sprawdzenia po F2b** (przed kryjówką):
- **Co-op.** Klient widzi przekrój, rury i plamę oleju jak host; przejazd drezyną w czasie rzeczywistym bez zarzutu
  (`shots_front/f3_coop/w_14_s.jpg`). Nagranie `--write-movie` po stronie klienta zatrzymuje drezynę po ~130 px — klient renderuje
  wtedy wolniej niż czas rzeczywisty i nie nadąża z siecią; to artefakt nagrywania, nie błąd gry (headless i okno bez nagrania przechodzą).
- **GPU** (RTX 3080, 4K, `shots_front/f3_perf/`): hala stacji z przekrojem i bez — w szumie (8,4–9,3 ms obie wersje); tunel +1,1 ms
  całości, ale równolegle GPU używała inna sesja. Rozbicie na viewporty: `VpWorld` bez zmian, `VpActors` +0,2 ms (jak w F2). Czysty
  pomiar tunelu do powtórzenia przy wolnym GPU.

**Kryjówka:**
- Trzy wpisy `FRONT` z `"shell": true` i nowym zestawem `bunker` (rury, podwójne rury, kable, lampy; ciepły odcień betonu): sterownia
  nadajnika (wiersze 6–14), świetlica z warsztatem (14–22), maszynownia z magazynem (22–30).
- **Odstęp między piętrami.** Reguła „jeden duży element w kadrze” liczona także między wpisami zagłodziła środkowe i dolne piętro
  (rury z górnego zajmowały ich x). Wpisy, których pasy dzieli przekrój (jeden leży cały nad drugim), liczą odstęp osobno
  (`Front3D.apart`): z kamery na jednym piętrze płyta stropu i podłogi chowa pierwszy plan pozostałych (`occ`). Wpisy bez przekroju
  albo dalej niż kadr — jak dotąd.
- **Fundament nie wchodzi w sąsiednie piętro.** Ciągły lity grunt pod podłogą (`SHELL_DOWN`) schodził w pas piętra niżej i wysuwał tam
  ściany do 5,6 m (`test_front` łapał kolumny 3, 68 i 71) — `set_shells` przerywa fundament na pasie innego wpisu.
- **Stanowiska.** Wygaszanie obejmuje tylko postacie, więc rura przed tablicą wyników, szafką czy tokarką zasłaniałaby je na stałe.
  `Front3D.blocked_x` omija znaki stanowisk (`STATION_CH` = tablice, warsztat, szafki, skrzynka, tokarka, stoły, radio, gabloty) ±1 m.
  Na 1.2 przesuwa to rurę przy gablocie w hali o 3 m (104 → 107 m) — reszta 1.2 bez zmian.
- Wynik: góra — rura 31 m, podwójna 54 m, kable 70 m, rura 82 m; środek — rura 6 m, podwójna 51 m, lampa 65 m, rura 82 m;
  dół — rura 24 m, podwójna 51 m, kable 70 m, rura 82 m. Rury na 51 i 82 m wypadają na kilku piętrach w tym samym miejscu, więc
  czytają się jak piony przechodzące przez stropy.
- Widoki gablot i oględzin mają własne światy, a `LAYER_FRONT` widzi tylko kamera graczy — pierwszy plan tam nie wchodzi.
- Zrzuty: `shots_front/f3_hub/` — `sheet1.jpg` (przed regułą stanowisk), `sheet2.jpg` (po: środek przy szafce, przy schodach,
  przy tablicy wyników, góra przy oknach sterowni, dół przy generatorze, WIDE), `sheet_wc.jpg` (WIDE | CLOSE), `sheet_bot.jpg`
  (dół z przekrojem | bez przekroju | bez pierwszego planu — lewa połowa ciemna także bez przekroju, to światło mapy).
- Zostaje: rura przed oknem sterowni (góra, 54 m) — świadomie, warstwa przed wnęką dodaje głębi; ocena w grze.

### Wyniki F3 — 1.3 (2026-11-08, 1.7.523)

- Dziesięć wpisów `FRONT`, wszystkie z przekrojem: posterunek (18–36, wiersze 21–26) i piwniczka pod nim (32–37, 26–30), Skład
  (112–142, 18–26, z antresolą i niecką oleju) — zestaw `station`; w podziemiach zestaw `tunnel`: cztery sale ze stropem w wierszu 30
  (zachodnia 6–30, środkowa 63–90, wschodnia 109–143, sala ewakuacji 171–186) i trzy niskie tunele ze stropem w wierszu 35 (31–62,
  91–108, 144–170), razem z szybami — pod otworem szybu nie ma płyty stropu i nie staje element (`blocked_x`).
- **Dlaczego osobne wpisy w podziemiach:** jeden wpis na cały poziom ze stropem w wierszu 30 wysunąłby strop sal nad tunelami, w których
  pod nim stoi skała w pasie gry na 1,1 m — odrzucony już w F2b „balkon”. Strop tunelu na 5,6 m łączy się z salami bez progu.
- **Fundament przed niecką.** W zestawie `tunnel` płyta przed niecką cieczy dostawała materiał `#` (ziemia z trawą na krawędzi), a sala
  środkowa ma betonową podłogę — w przekroju wyrastał pas ziemi. `Level3D._shell_liquid_base`: materiał litego kafla pod niecką.
- Wyciek oleju (plama i beczki z F2b) pojawia się w Składzie i w obu salach z niecką; w pełnym świetle (`--view3dlit`) plama wychodzi
  jasna — to artefakt trybu podglądu, w grze jest czarnym lustrem jak w hali 1.2.
- Rozkład: posterunek — rura 35 m; Skład — rura 164 m, kable; sale i tunele co 21–28 m (rura 14, 58, 87, 112, 133, 164, 193, 217,
  239 m); rura na 164 m stoi w Składzie i w sali pod nim w tym samym miejscu (pion przez strop).
- Mapa jest nocą prawie czarna (bez lamp we wnętrzach), więc pierwszy plan widać głównie w latarce i przy flarach.
- Zrzuty: `shots_front/f3_m3/` — `sheet1.jpg` (gra), `sheetL.jpg` (`--view3dlit`), `sheet3.jpg` (niecki po poprawce),
  `s_N_mid80_c.jpg` (plama w normalnym świetle, rozjaśniony).

### Poprawki po playteście 1.3 (2026-11-08, 1.7.525)

Uwagi użytkownika po zagraniu 1.3: kierunek dobry („gra zyskała głębię, poczucie przestrzeni”), ale (1) ściany i stropy czasem stoją na
innym planie niż podłoga — w wielu miejscach, (2) błoto powinno mieć kształt jak plamy oleju, (3) początek misji nie jest spójny:
dwie struktury podłoża, przeszkody bez sensu.

- **Ściany na planie podłogi.** Przyczyna: przekrój F2b wysuwał tylko płyty stropu i podłogi; ściany w pasie wpisu zostawały na 1,1 m,
  bo wysunięte w warstwie świata zasłaniały wrogów i pierścień Stalkera (rzut ×1,38). Teraz `Level3D.set_shells` zbiera
  `shell_walls`: lite kafle ścian (`WALL_CH` = `#C`) w pasie wpisu z przekrojem (bez kafli płyt i stref wydobycia) oraz nadproża —
  kafle między stropem wyższego wpisu a stropem sąsiedniego niższego (sala → niski tunel). `Front3D.build_walls` stawia je jako
  bryły od 1,1 do 5,6 m (scalone poziome ciągi, MultiMesh na klucz materiału) na nowej warstwie `LAYER_WALL` = 512, którą widzi
  kamera graczy: shader pierwszego planu z wygaszaniem nad sylwetkami, tekstura w układzie świata (`world_uv`: beton albo skała,
  z brudem), `occ` odcina część za płytą stropu i podłogi (z kamery nad stropem). Kontra postaci (`LAYER_ACTORS|LAYER_FRONT`)
  ich nie oświetla — na pierwszej próbie boki ścian świeciły na niebiesko; lampy `l3a` dostały `LAYER_WALL` w maskę. Ściany są poza
  węzłem `Front`, więc „Foreground” OFF i REDUCED ich nie ruszają (to geometria świata, nie dekoracja).
- **Strefa wydobycia.** Kopana ściana przy zachodniej sali stała na 1,1 m przed płytą 5,6 m. `Level3D.zone_front_z` daje strefie
  dotykającej pasa przekroju przód na `SHELL_Z` (`view3d._sync_dig_zones` → `chunk_mesh`). Wpisy 1.3: zachodnia sala od kolumny 0,
  sala ewakuacji do 191 — końcowe ściany mapy też w płaszczyźnie podłogi.
- **Kształt błota.** `OIL_STAIN_SHADER` ma tryb błota (`mode` 1): metakule w kolorach tafli nad brzegami niecki (wsunięte 0,4 m,
  `MUD_INSET`), rozbryzgi obok i — w przekroju — plamy na płycie przed niecką. `Level3D.mud_spills` dla każdej niecki błota;
  `Front3D.blocked_x` nie stawia rury w plamie na płycie.
- **Start 1.3.** Usunięte pnie `w` i kładki w lesie przy starcie, płot i zapora betonowa (`ACCENTS`) — stały bez związku z drogą;
  posterunek dostał lewą ścianę `C` z drzwiami, skrzynie przeniesione do środka, błoto przed posterunek (kol. 14–16). Dwie
  struktury podłoża (grunt lasu i beton posterunku) zostają celowo: beton to podłoga budynku z przekrojem, granica wypada na ścianie.
- Test `tools/test_front.gd`: ściany przekroju tylko na kaflach ścian, nigdy na płycie ani w strefie wydobycia, z teksturą i
  niepustym `occ`; `LAYER_WALL` rozłączna z innymi; `build_walls` na 1.3 i w kryjówce coś buduje, bez cienia; przód strefy przy
  zachodniej sali 1.3 na `SHELL_Z`; plamy błota z `OIL_BLOBS` metakul na płycie.
- Koszt GPU nie mierzony osobno (kilka MultiMeshy prostopadłościanów na mapę).

**Druga runda (gra na 3d0e261):** „podłoże w budynku nie jest spójne, powinien być beton; zamień powiększone skrzynie; ściany do
kopania nie mają asetu; sufit w podziemiach ma dziurę; okna umieszczone niepoprawnie”.
- **Dziura w stropie** — nadproże nad niskim tunelem leżało na `LAYER_WALL`, którą kamera graczy rysuje nad światem; `occ` (bez
  kolumn) z kamery w sali poniżej stropu tunelu wycinał dół nadproża i jego bok. Teraz nadproże to `shell_cells` (płyta świata, głębia
  jak strop); w rzucie oddala się od środka kadru, w skałę, więc nie zasłania sali ani tunelu.
- **Okna i bloki nad drzwiami** — ściana wysuwała się też w kolumnie z otworem: okno `|` zostawało w płaszczyźnie gry w głębi za
  murem, a kawałek ściany pod oknem albo nad drzwiami wisiał 4,5 m przed nimi jak skrzynia. Wysuwa się tylko kolumna lita na całą
  wysokość pasa (lub strefa wydobycia); boki Składu, posterunku i hali 1.2 z oknami i drzwiami zostają w płaszczyźnie gry.
- **Ściana do kopania** — `dig_zone.chunk_mesh` pomijał komórki pierścienia, a kontur brzegu strefy przy powietrzu mapy leży właśnie
  tam: strefa na końcu sali nie miała boku i przez niego widać było mur tła. Komórki pierścienia przy powietrzu dostają ścianę konturu.
- **Beton** — podłoga posterunku 1.3 (wiersz 26, kol. 18–37) z `#` na `C`.
- **Skrzynie `M`** — zamiast jednego modelu `crate` rozciągniętego na blok (2×2 kafle = 2,6 m) stos skrzyń zwykłej wielkości.
  Po grze: „wygląda jeszcze gorzej” → warianty A–D na wizualizacji, wybrane A (bloki betonowe) i C (obudowa maszyny) „w dużo lepszej
  jakości”. Teraz `tools/mblock_bake.py` (Blender):
  - **A** — blok 1,31 × 0,65 × 0,65 m z dwoma czopami i prętem uchwytu (`mblock_a0`, `mblock_a1` — dwa układy ubytków i odcień) oraz
    pół bloku (`mblock_ah`). Bryła wysoka z siatki wokselowej: ubytki tylko przy krawędziach, inna gęstość na każdej z 12 krawędzi,
    większe w narożach, strome ścianki i nierówne dno, drobne szczerby i pory. Siatka gry (ok. 3,3 tys. ścian) to uproszczona bryła
    z samymi dużymi ubytkami; normalne, AO, kolor i chropowatość wypalane z wysokiej na niską. UV: rzut ścian na boki bloku (Smart UV
    na zaszczerbionej siatce dawał setki wysp i czarne plamy). **Od 1.7.948 bez czopów:** w grze wyglądały jak klocki, a takich bloków
    w 1987 r. nie było; dziś to blok fundamentowy z płaskim wierzchem, zatopionymi uchwytami i rowkiem w czołach (dwa warianty pełnego
    i dwa połówki, `mblock_h0`/`h1` zamiast `mblock_ah`).
  - **C** — obudowa transformatora 2×2 kafle: cokół, zbiornik z okapem i śrubami, drzwi z żaluzjami, zawiasami, klamką z kłódką,
    znakiem wysokiego napięcia i tabliczką znamionową, radiator z kolektorami, rura osłonowa, kabel, uziemienie, napis „T-2 15 kV”
    (ok. 7,2 tys. ścian, tekstury 2048).
  - Materiały: skany CC0 z Poly Haven (`art_src/world/polyhaven/tex/`: concrete_wall_006, green_metal_rust, rusty_metal_02) rzutowane
    pudełkowo + maski: odpryski (świeży beton), krawędzie (węzeł Bevel), brud w zagłębieniach, błoto przy ziemi, zacieki wody i rdzy.
  - W grze (`Level3D._build_crates`): mur mijankowy, rząd co pół kafla (czopy wchodzą w gniazda wyższego rzędu, czopy górnego rzędu
    kończą się na górze kafla), w głąb do CRATE_DEPTH w modułach pół kafla, bloki schowane w środku pominięte, losowo obrót o 180°
    i wariant. Blok 2×2 przy tle hali (`b`) to transformator. Na 1.1 kafle `M` to płyty wieży, bez zmian.
  - Zrzuty: `shots_front/f3_m3/m_*.png` (`crop_r17.jpg` — bloki na dachu Składu, `crop_b75.jpg` — transformator w hali).
- Test: kolumna ściany przekroju lita w całym pasie, nadproże 1.3 w `shell_cells`; `--digtest` 68/68.
- Zrzuty: `shots_front/f3_m3/s_c_*.jpg` (Skład, przejścia sala–tunel, posterunek, ściana do kopania), `s_a_crate17l.jpg` (stos skrzyń).
- Zrzuty: `shots_front/f3_m3/` — `s_y_start10l.jpg`, `s_y_post30l.jpg` (start i posterunek), `s_x_mud22l.jpg` (błoto w zachodniej
  sali), `s_x_east183.jpg` (końcowa ściana), `s_z_hub4l.jpg`, `s_z_hub67l.jpg` (kryjówka), `s_z_m2hall98l.jpg` (hala 1.2).

### Wyniki F3 — las z kontrą i podłożem, 1.1–1.3 (2026-11-09, 1.7.526)

Wniosek F0 („ciemna sylwetka znika w nocnym lesie, paralaksa w lesie wymaga mocniejszej kontry od księżyca”) i katalog lasu z F3.

- **Kontra księżyca w shaderze** pierwszego planu (zasada 5: bez nowych świateł; `MoonRim` świeci tylko na `LAYER_FOREST`, a kamera świata
  nie widzi `LAYER_FRONT`): emisja `rim_col × moon × (rim_k × fresnel⁴ × strona + trans_k × albedo)`. „Strona” to iloczyn normalnej
  w kadrze z kierunkiem do tarczy (`Level3D.MOON_DIR` w przestrzeni kamery) — świeci tylko cienka krawędź zwrócona ku księżycowi
  (prawa górna), reszta pnia zostaje ciemna. Karty igliwia, paproci i trawy dostają prześwit (`trans_k × (albedo + 0,06)` — ciemnozielone
  igliwie ma albedo liniowe ok. 0,03, więc sam iloczyn z albedo nic nie dawał; gałąź świerka na tle ciemnych koron ×2,4, kępy igliwia sosny ×2,2). Mnożnik `moon` idzie
  za pogodą i błyskiem burzy tak jak `MoonRim` (`Front3D.set_moon` z `view3d._sync_weather`). Rury i ściany przekroju bez kontry.
- **Zestaw `forest`** (`"open": true` — przycięcie tylko w poziomie z zapasem `OPEN_PAD` 3 m, bo rzut pnia przy brzegu kadru wychodzi
  ×1,25 dalej od środka i przy zwykłym przycięciu pień byłby ucięty pionową linią):
  - pnie sosny, brzozy i martwy pień: proceduralne stożki od podłoża (niżej o 0,3 m, część pod nim odcina `ywin`) do 16 m nad nim
    (koniec zawsze nad kadrem NORMAL), średnica 0,55–0,9 m, lekko pochylone i wygięte, nierówna kora (dwa sinusy po obwodzie), tekstury kory
    z `art/world3d/forest/` (pionowy pas całego drzewa); u dołu szersza szyja (1,5 m, wzdłuż wygiętej osi) i 3–5 krótkich, grubych
    nabiegów korzeni, które schodzą pod podłoże; sosna ma martwy sęk i w 65%
    gałąź z kępami igliwia przy górnym brzegu, martwy pień 3–5 połamanych konarów w płaszczyźnie kadru, brzoza cienką ciemną gałązkę;
    u nasady kępa paproci;
  - zwisająca gałąź świerka (`bough_side`, 2–3 karty pod różnym kątem) z nasadą nad górnym brzegiem kadru;
  - kępa paproci i trawy (3–5 kart, paproć 1,3–2,1 m) na podłożu 6,4–7,8 m przed płaszczyzną gry (`CLUMP_Z`, bliżej kamery niż pnie):
    wchodzi w kadr od dołu, a wierzch w rzucie zostaje pod linią podłogi;
  - w każdej przerwie między pniami gałąź u góry i kępa u dołu (`small` / `small2`; wcześniej jeden mały element na przerwę —
    w lesie wychodziło 5 elementów na 78 m i ani jednej gałęzi).
- **Dlaczego nie modele drzew lasu:** sosny i brzozy z `prep_items3d.py` mają koronę od 30–70% wysokości; pień 4 m przed kamerą
  musiałby mieć 25–55 m, żeby korona wypadła nad kadrem, a przy grubszym pniu (skala w poziomie) korona rozciągała się ×3.
  Pień proceduralny ma pełną kontrolę nad średnicą i wysokością, 1–1,2 tys. trójkątów.
- **Jasność:** biała kora brzozy i szare drewno martwego pnia świeciły jak słup — `alb_k` (brzoza 0,3, martwy pień 0,7, trawa 0,45,
  paproć 0,7). Pierwsze zrzuty: pień cały biały — odwrócone nawinięcie trójkątów (Godot bierze za przód ściany zgodne z ruchem
  wskazówek), więc rysowało się wnętrze z pełnym obrysem.
- **Podłoże przed płaszczyzną gry** (uwaga użytkownika 2026-11-09 po pierwszych zrzutach: „zbudujmy do tego podłoże, aby całość była
  spójna” — pnie schodziły przez dolny brzeg kadru w pustkę przed przekrojem ziemi, kępy wisiały 6 m pod podłogą nad niczym):
  - wpis otwarty buduje płytę terenu (`Front3D._build_ground`) od przodu bryły gruntu (`DEPTH_FRONT`, pierwszy rząd 4 cm za przodem
    bryły i 4 mm nad jej wierzchem — patrz poprawki po zagraniu 1.3) do 16 m ku kamerze, z przodem i bokami 6 m w dół; ten sam materiał co bryła `#`
    (`make_pbr("terrain")`, rzut trójpłaszczyznowy w świecie), więc tekstura przechodzi bez szwu, a przekrój ziemi pod bryłą znika
    pod płytą; warstwa świata — światło, mgła i błysk burzy jak na wierzchu bryły (w warstwie pierwszego planu dostałaby jaśniejsze
    otoczenie i kontrę postaci, szew na przodzie bryły);
  - wysokość: grunt kolumny w wierszu podłogi wpisu (w dole pierwszy lity kafel niżej), minimum z sąsiednimi kolumnami; pas wpisu
    ± 8 kafli, bez wejścia w przekrój obok (hala stacji). Poziomy grunt przed płaszczyzną gry rzutuje się zawsze poniżej linii podłogi
    (kamera nad nim), więc płyta nie wchodzi w pas gry przy żadnej kamerze; kopiec na 1.2 (kolumny 20–27) wystaje z niej swoim przekrojem;
  - nierówność (szum, do 0,3 m, rośnie z odległością od bryły), płasko pod pniami i kępami: element pierwszego planu rysuje się nad
    warstwą świata, więc stoi na płaskim gruncie na wysokości swojego `ywin` (pod nim nic go nie przecina);
  - runo z tych samych kart co na bryle (`Level3D.undergrowth_cards`, wiatr), wyższe dalej od bryły (w rzucie najwyżej przy stopach),
    bez runa pod elementami; co 14–24 m kamień, pniak albo kłoda (modele `rock*`, `stump`, `tree_log`) 5,6–9 m przed płaszczyzną —
    przed pniami, więc w rzucie niżej niż ich nasada;
  - nasada pnia ma osobny materiał kory bez kontry księżyca i normalne bez składowej w górę: szyja i korzenie świeciły na tle
    ciemnego gruntu jak białe kolce (kontra księżyca na wierzchu i kontra postaci padająca z góry zza sceny — grunt jej nie dostaje);
  - paproć schodzi pod podłoże tylko o 20% karty (`FERN_SINK`): `ywin` tnie kartę poziomą linią, przy 42% (jak w runie) przecinał
    gęste liście tuż pod nasadą;
  - poprawka kart z #632: odbita karta (`flip`) ma lustrzane wierzchołki i odwrotne nawinięcie — kamera widziała tył z normalną od siebie,
    który łapał kontrę postaci zza sceny (płaskie, niebieskawe paprocie przy dolnym brzegu, „oszroniona” gałąź świerka); teraz
    odbita karta ma odwróconą kolejność wierzchołków.
- Wpis na 1.2: las od startu do hali stacji (kolumny 2–62, podłoga w wierszu 26): sosna 10 m, trawa 26 m, brzoza 34 m, paproć 48 m,
  martwy pień 55 m, gałąź 62 m, paproć 72 m, sosna 79 m.
- **Wszystkie mapy z powierzchnią** (uwaga użytkownika po zagraniu 1.2: „przebuduj wszystkie mapy w ten sposób”; B1 i kryjówka to
  wnętrza, bez lasu):
  - 1.1: cała powierzchnia (kolumny 2–305, grunt w wierszu 23), bez pni przed jaskinią pod skalnym sufitem (148–191) i strażnicą
    (210–223); 1.2: dodatkowo od hali stacji do masztu (101–285), bez pni przed szopą na bagnie i pompownią; 1.3: skraj lasu
    przy starcie (2–17), arena z kładkami (38–111) i tartak nad stawem (143–189), podłoże kończy się na przekrojach posterunku,
    piwniczki i Składu. Pominięcia pni są w samym wpisie (`"skip": [[c0, c1], …]`) — `FRONT_SKIP` mapy dotyczy wszystkich wpisów,
    także rur tunelu pod spodem;
  - nad rampą kopalni 1.1 i szybami płyta schodzi dołkiem za gruntem kolumny (najwyżej 8 wierszy pod wierszem wpisu; szyb na 1.3
    jest głębszy, test przyjmuje tę granicę): przy płaskiej płycie zejścia nie byłoby widać, bo poziomy grunt przed płaszczyzną gry
    rzutuje się poniżej linii podłogi; pień i kępa stoją tylko na równym podłożu (`Front3D.level_at`, ±1,6 m), kamienie też;
  - **pod powierzchnią las i podłoże gasną** (`Front3D.set_camera_y` z `view3d._front_tick`, także przy „Foreground: OFF”): kopalnia
    1.1 leży tuż pod lasem (sala 1 wiersz pod gruntem), a kamera pod płytą widziała jej przód i ściany dołka jako ścianę tuż przed
    obiektywem, a pnie przycięte do podłoża wisiały nad korytarzem. Wygaszanie od wysokości kamery: pełne przy 4,4 m nad najwyższym
    punktem podłoża (gracz na podłożu: kamera ok. 5,3 m nad nim), zero przy 2,4 m; las przez `vis` w shaderze, płyta i kamienie przez
    przezroczystość węzła, runo znika w połowie. Pułapka: mapa z zawałem (1.1) buduje świat dwa razy (`Geometry`
    i `GeometryAfterCollapse`) — lista węzłów do wygaszania zbiera obie budowy (pierwsza wersja gasiła tylko drugą);
  - las nad tunelami 1.3 nie dzieli kadru z rurami tunelu (`Front3D.over_ground`): pod ziemią gaśnie, a z reguły jednego dużego
    elementu w kadrze rury tunelu wypierały z powierzchni wszystkie pnie;
  - GPU na 1.1 (4K, HIGH, debug, trzy pomiary, z i bez `--nofront --nofrontground`): obóz (kolumna 110) 7,66 → 7,97 ms (+0,31),
    las nad kopalnią (kolumna 275) 8,58 → 8,96 ms (+0,38) — na granicy limitu 0,4 ms.
- Koszt GPU (4K, HIGH, debug ze źródeł, `--perf=15`, trzy pomiary, z i bez `--nofront`): sam las — brzoza (kolumna 24) 8,04 → 8,13 ms (+0,09), martwy pień przy watasze (kolumna 40) 8,20 → 8,32 ms (+0,12); z podłożem brzoza 7,98 → 8,19 ms (+0,21), martwy pień 8,15 → 8,51 ms (+0,36; sam las bez płyty 8,28 ms — płyta z runem ok. +0,23 ms: zajmuje ok. ćwierci ekranu 4K materiałem bryły z warstwą brudu; gęstość runa 3 zamiast 5 kart na metr nic nie zmienia); limit zasady 7 to 0,4 ms.
- Zrzuty: `shots_front/forest/` — bez podłoża `d_c12_s.jpg`, `d_c24_s.jpg`, `d_c40_s.jpg`, `h_c48_s.jpg`, `h_c48w_s.jpg`; z podłożem
  `p_c12_s.jpg` (sosna), `p_c24_s.jpg` (brzoza przy kopcu), `p_c40_s.jpg` (martwy pień przy watasze, kępa paproci), `n_c48_s.jpg`,
  `n_c48w_s.jpg` (kamera WIDE), `n_c40l_s.jpg` i `g_c24l_s.jpg` (pełne światło: płyta, runo, kamień, nasada pnia), `g_c62_s.jpg`
  (koniec podłoża przy hali stacji).
- Zrzuty map: `m1_c30l`, `m1_c110l`, `m1_c170l` (jaskinia bez pni), `m1b_c230l`, `m1b_c242l` (dołek przed rampą), `m1b_c250l`
  i `m1b_c300l` (pod ziemią — bez lasu i płyty), `m1b_c110`, `m1b_c275` (noc), `m2_c120l`, `m2_c190`, `m3_c8l`, `m3_c60l`, `m3_c60`,
  `m3_c170l`, `m3_c170w` (wszystkie `_s.jpg`).
- Zostaje: nagranie w ruchu, decyzja użytkownika po zagraniu.

### Poprawki po zagraniu 1.3 (2026-11-09, 1.7.526)

Uwagi użytkownika ze zrzutami startu 1.3 przy posterunku: „usuń linię oddzielającą plany”, „przebuduj też sceny z budynkami
i tunelami”, „dodaj kompletne ściany (te, gdzie się wchodzi do budynku i wychodzi z niego), aby wrażenia były spójne”.

- **Linia między planami:** pierwszy rząd płyty podłoża leżał 2 cm pod wierzchem bryły (bez migotania dwóch powierzchni), więc z kamery
  nad gruntem było widać 2 cm przodu bryły — w kręgu światła gracza i znajdźki ciemna kreska 1–2 px na przedniej krawędzi bryły (przód
  jest zwrócony do kamery, a światło stoi za nim). Teraz pierwszy rząd leży 4 mm nad wierzchem bryły (`GROUND_LIFT`), 4 cm za jej przodem;
  profil jasności pod graczem na 1.3 (kolumna 8) bez spadku (wcześniej 9 przy ok. 25 wokół). Próba z zakładką 0,3 m nic nie dodała,
  a przy błocie (start 1.3) rysowała twardą krawędź płyty nad niecką — odrzucona. Brzeg niecki błota przed płytą to zmiana materiału, nie linia.
- **Grunt przed budynkami:** wpis otwarty, który kończy się na przekroju budynku z podłogą (albo stropem piwnicy) w wierszu swojego
  gruntu, dokłada pas płyty od przodu płyty podłogi przekroju (`SHELL_Z` − 4 cm) do 16 m, z runem, kamieniami i nierównością liczoną od jego
  początku (`_span`, klucze `z0` i `zb`). Kolumny przyległych budynków łączą się w jeden pas (posterunek z piwniczką 1.3: 18–37 —
  wcześniej kolumna 37 między piwniczką a lasem nie miała płyty, bo przycięcia do dwóch przekrojów nadpisywały się). `ground_y` zwraca
  podłoże pasa dopiero od jego `z0`, więc nad płytą przekroju (z < 5,6 m) płyty lasu nadal nie ma.
- **Podłoga pod ziemią:** tunele i sale pod powierzchnią (wpisy z przekrojem bez podłogi na powierzchni, bez kryjówki — piętra jedno nad
  drugim) dostają płytę od `SHELL_Z` do 16 m (`Front3D._build_floors`, węzły `FrontFloor`): płaska, materiał większości kafli podłogi
  (beton tunelu drezyny 1.2, skała tuneli 1.3 i piwniczki), bez runa i bez wygaszania — spod ziemi widać ją zamiast ciemnego przodu
  fundamentu, a z kamery nad powierzchnią zasłania ją płyta lasu. Siatka płyty jest wspólna (`FrontCalc.plate_arrays`).
- **Ściany wejścia:** skrajna kolumna budynku (`station`, `bunker`) bez sąsiedniego przekroju na tej wysokości, z kawałkiem ściany albo okna
  nad drzwiami (`Level3D.shell_entry`), dostaje ścianę przekroju (`shell_walls`, beton) na całą wysokość pasa, także przed otworem —
  budynek to zamknięta bryła jak podłoga i strop. Wcześniej taka kolumna zostawała w płaszczyźnie gry, bo sam wysunięty kawałek nad drzwiami
  wisiał jak skrzynia (uwaga z 2026-11-08); teraz ściana sięga od podłogi do stropu. Drzwi zostają w pasie gry: postać w nich widać przez
  wygaszanie ściany przy sylwetkach, sam otwór z kamery na wprost jest zasłonięty (widać go z boku w perspektywie). Kolumna z kratką,
  deskami albo barykadą (`ENTRY_KEEP`) zostaje bez ściany — przegroda do zniszczenia musi być widoczna (kratka piwniczki 1.3). Przejścia
  między salami tuneli (sąsiedni wpis) zostają otwarte. Kryjówka bez zmian (same pełne ściany).
- GPU (4K, HIGH, debug, dwa pomiary, przed i po): posterunek 1.3 od środka (kolumna 27, grunt przed płytą podłogi i ściany wejść) 7,23 → 7,44 ms (+0,22; płyta z runem jak w lesie), tunel drezyny 1.2 (kolumna 150, podłoga do 16 m) 6,25 → 6,32 ms (+0,07).
- Zrzuty (`shots_front/forest/`, noc rozjaśniona ×2,5): `t_ab_c8.jpg` (linia przed i po), `u_m3_c14_s` i `u_m3_c14l_s` (ściana wejścia
  posterunku i grunt przed nim), `u_m3_c27_s` (posterunek od środka), `u_m3_c127l_s` (grunt przed Składem), `u_m2_c62l_s`, `w_m2_c104_s`
  (wejście i wyjście hali 1.2), `w_m2_c150_s` (tunel drezyny), `w_m3_c45_s`, `w_m3_c75_s` (tunele 1.3), `w_m3_c34_s` (piwniczka).

### F4 — rozmycie bliskiego planu (sprawdzone 2026-11-08: natywne nie działa w warstwie graczy, odłożone)

- Rozmycie głębi ostrości tylko dla bliskiego planu na kamerze graczy (`CameraAttributesPractical.dof_blur_near_*`): gracze
  stoją 20,2 m od kamery i zostają ostrzy, pierwszy plan przy 15–17 m się rozmywa. Sprawdzić koszt w 4K i krawędzie
  na przezroczystym tle `VpActors`. Zamiennik: miękkie tekstury i mipmapy przesunięte w górę.

### Las bez kontry postaci, z mgłą nocy i miękki (2026-11-11, 1.7.547)

Uwaga z gry na 1.1: sosna ze skanu przed graczem „wygląda jak przyklejona do ekranu, nienaturalnie oświetlona”. Przyczyny: trzy światła
kontry postaci (`view3d.gd`) świeciły też na `LAYER_FRONT` — na pniu ciągły jasny pas przez cały kadr, a z góry biała nasada; do tego
kontra księżyca z shadera (0,7 `FOREST_RIM`, na pniu ze skanu bez przerw na korze) i brak mgły świata w obrazie graczy.

- Wpisy otwarte (las) leżą na `LAYER_TREE` = 1024: kamera graczy, lampy `l3a` i latarka, bez kontry postaci (jak `LAYER_WALL`).
- `haze` = `FOREST_HAZE` 0,4: część koloru zastępuje ciemny kolor mgły świata (`HAZE_COL`); dev `--nohaze`.
- Pień ze skanu: kontra księżyca `PINE_RIM` × `FOREST_RIM`, tylko na łuskach kory (`rim_ridge`) — sylwetka z przerywanym obrysem.
- F4 zamiennikiem: `soft` = `FOREST_SOFT` 0,7 — igliwie z mipmapy o 1,75 poziomu wyżej i z płynną alfą, brzeg pnia z boku
  przechodzi w przezroczystość; dev `--nofrontsoft`. DoF kamery sprawdzony ponownie: Godot 4.7 wyłącza go w viewporcie
  z przezroczystym tłem (ostrzeżenie w logu).
- Zrzuty przed i po: `C:\deadair87\shots_pine` (1.1, kol. 6 i 26).

## Kolejność i rozmiar

| Etap | Co | Rozmiar | Wersja |
|---|---|---|---|
| F0 | zrzuty, nagranie, pomiar, spike A / B | 0,5–1 d | zrobione 2026-11-08, bez wersji: wariant A |
| F1 | `front3d.gd`, shader, dane, ustawienie, test | 1–1,5 d | 1.7.519 |
| F2 | pilot: hala stacji i tunel 1.2 + A/B + bramka; las 1.2 z kontrą po bramce | 0,5–1 d | 1.7.519 (ten sam PR) |
| F2b | przekrój budynku: spike w hali, mechanizm, hala i tunel 1.2 | 2 d | 1.7.521 |
| F3 | katalog i mapy | 2–3 d | po jednym PR na mapę; kryjówka 1.7.522, 1.3 1.7.523, poprawki 1.7.525, las z kontrą i podłożem na 1.1–1.3 1.7.526 |
| F4 | rozmycie bliskiego planu | 0,5 d | natywne DOF nie działa w `VpActors` (1.7.520); tylko własny przebieg, jeśli bramka zażąda |

## Ryzyka

- **Zasłonięty wróg albo pocisk.** Wygaszanie obejmuje postacie i wrogów, ale nie każdą smugę kuli i nie każdy odprysk. Dlatego
  elementy są cienkie i rzadkie (zasada 6), a REDUCED i OFF czekają w menu.
- **Wstrząsy kamery.** Duża ciemna sylwetka przesuwa się przy wstrząsie mocniej niż plan gry (×1,25). Sprawdzić na nagraniu
  wybuchu i ciosu Wołka; w razie potrzeby wstrząs dla pierwszego planu słabszy.
- **Kamery WIDE i CLOSE.** Odległość oka zmienia się z zoomem, więc zmieniają się też skala i pokrycie pierwszego planu.
  Pokrycie mierzyć we wszystkich trzech.
- **Co-op.** Gracze mogą stać daleko od siebie, a punktów wygaszania jest 16. Kolejność: gracze, celownik, wrogowie od najbliższego.
- **Światło.** Wybuch tuż przed pniem bez rozjaśnienia pnia wygląda płasko — stąd uniform błysku (zasada 5).
- **Choroba lokomocyjna i migotanie** przy szybkim biegu: przesuw ×1,17–1,33 jest umiarkowany, ale pnie co kilka metrów dałyby
  stroboskop. Stąd jeden duży element na kadr.

## Do decyzji (przed F1 — 1–3 rozstrzygnięte 2026-11-08 zgodnie z rekomendacją)

1. **Pilot:** po F0 polecam halę stacji 1.2 z tunelem (wnętrze — sylwetka czyta się od razu; walka i bieg w poziomie), las 1.2
   jako drugi krok z kontrą księżyca. Alternatywy: las od razu (więcej pracy nad światłem) albo kryjówka (bez walki).
2. **Wygaszanie przy postaciach** (polecam: element może przejść przez środek kadru) czy zakaz stawiania w pasie gry
   (tylko górny i dolny brzeg kadru, prościej, ale słabsza paralaksa).
3. **Ustawienie „Foreground”** ON / REDUCED / OFF, domyślnie ON (polecam) czy domyślnie REDUCED.
4. **Rozmycie (F4):** sprawdzone w 1.7.520 — natywne rozmycie nie działa w warstwie graczy; własny przebieg tylko na żądanie bramki.

Przed spike'iem F2b (5–7 rozstrzygnięte 2026-11-08 zgodnie z rekomendacją):

5. **Uskok przekroju na powierzchni** (hala to budynek na gruncie):
   - polecam wysunąć tylko budynek z fundamentem (betonowy cokół, widoczna ściana boczna);
   - alternatywa: wysunąć także grunt z trawą o zapas kolumn; uskok wtedy w trawie, ale zmienia się `build_front_edge`;
   - alternatywa: bez przekroju na powierzchni, tylko pod ziemią.
6. **Głębokość przekroju:**
   - polecam `SHELL_Z` = 5,6 m przy obecnych z 3,5–5 m rur;
   - alternatywa: rury bliżej (z 2,5–3,5 m, paralaksa ×1,14–1,21) i przekrój na 4 m. Pas płyty o około 30% węższy, ale słabszy efekt.
7. **Filar hali w katalogu teraz** (w spike'u obok rur) **czy w F3:** polecam w F3 — spike ma sprawdzić samo zakotwienie.
