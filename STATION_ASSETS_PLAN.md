# Jakość modeli stanowisk Kryjówki

2026-11-28. Zrzuty z ujęcia R1 „kamera na blat” (`WORKSHOP_IMMERSION_PLAN.md`) pokazują mebel na pół ekranu. W takim kadrze szafki i stoły
wyglądały słabo: szafka przypominała zmiętą folię, krawędzie były miękkie, a tekstury rozmyte.

## 1. Diagnoza

- **Potok, nie same źródła.** Źródła z Meshy mają ok. 1,2 mln trójkątów i tekstury 2K, a `prep_items3d.py` zmniejszał je do 6–14 tys.
  trójkątów i 1K. Po decymacji zostawały płaskie ścianki, które w świetle lampy dawały połysk „folii”.
- **Ograniczenia samego Meshy.** Krawędzie są zaokrąglone. Drobiazgi zlewają się z blatem w jedną bryłę z jednym materiałem, więc metal
  i drewno mają tę samą chropowatość. Szafka jest jedną bryłą, więc jej drzwi nie mogą się ruszać (R4 chciał uchylonych drzwi).

## 2. Etap 1 — potok (lokalnie: commit db161f67)

`STATION_2K` w `prep_items3d.py`: tekstury 2048 i 30–60 tys. trójkątów. Godot sam liczy LOD-y przy imporcie.

- Koszt w Kryjówce przy 4K: GPU bez zmian, prims 2,44 → 3,90 mln, tekstury +168 MB VRAM.
- Wyraźnie lepiej wyglądają szafka, pracownia i pirotechnika. Tokarka, prasa i konserwacja są tylko trochę ostrzejsze.
- Tekstury stanowisk (`prototype/art/items3d/<model>_*.jpg`) trafiają do LFS (`.gitattributes`).

## 3. Etap 2 — meble z brył w Blenderze

`tools/station_furniture.py` buduje meble w metrach z fazowanych brył (modyfikator Bevel):

- **materiały** z kafelkowanych tekstur CC0 Poly Haven (`art_src/world/polyhaven/tex/`, pobierane przy pierwszym użyciu); barwi się piksele,
  bo wypiek koloru w Cycles pomijał węzeł Mix;
- **rekwizyty** ze skanów Poly Haven w naturalnej skali, z ekwipunku postaci (`art_src/gear`, `art_src/clothes`) i z broni gry (`gun_m83`
  z osobnymi węzłami magazynka i zamka, więc broń da się „rozłożyć”);
- **wypiek** wszystkich węzłów modelu do jednego atlasu 2K: kolor z okluzją kontaktową (światło lamp w grze jest bezpośrednie, a AO z ORM
  działa tylko na światło otoczenia), mapa normalnych i ORM; jeden materiał na model;
- **ruchome części** (drzwi) jako osobne węzły glTF z początkiem w osi zawiasu, więc Godot obraca je wokół osi Y węzła.

Meshy zostaje tylko tam, gdzie nie ma brył ani skanów CC0: maszyny (tokarka, szlifierka, prasa) i aparatura pracowni.

### Zrobione (1.7.716, lokalnie)

| Model | Było (Meshy) | Jest |
|---|---|---|
| `locker_row` | 60 tys. tr., jedna bryła | 36,7 tys. tr. Korpus i trzy drzwi `door_l` / `door_m` / `door_r`: żaluzje, zamki z kłódką, wizytówki, numery 06–08. Środkowe drzwi otwarte na 160° (na prawym zawiasie, więc nie zasłaniają wnętrza z kamery R1); w środku półka, drążek, plecak, maska, buty i kartki. |
| `locker_bench` | 30 tys. tr. | 12,4 tys. tr. Deski na stalowej ramie, półka na buty z prętów, ręcznik i manierka. |
| `clean_bench` | 60 tys. tr. | 43,9 tys. tr. Dębowy stół z blatem obitym blachą. M-83 leży na klockach, magazynek i zamek obok. Na blacie wyciory, puszka ze szczotkami, oliwiarki, narzędzia, imadło i lampka; pod blatem skrzynka i kanister. |

R4 szafki (`station_state3d.gd`):

- gdy w szafce coś czeka, lewe drzwi uchylają się o 0,38 rad (1,4 rad/s);
- kartka „!” wisi w węźle obracanym razem z drzwiami;
- `LOCKER_NOTE` leży na nowym licu (z = 2,1 px);
- `--workshoptest` sprawdza węzły drzwi, uchylenie, kartkę na licu i zamknięcie.

`prep_items3d.py` nie buduje już tych trzech modeli, żeby ich nie nadpisać.

### Reszta stanowisk (1.7.716)

| Model | Jest |
|---|---|
| `pyro_bench` | 39,8 tys. tr. Stół z blachy na ramie z kątowników, osłona z pasem ostrzegawczym na przedłużonych nogach; szpula lontu, tacki z granatami `frag` i `smoke` z gry, spłonki na filcu, puszki prochu, granat trzonkowy, lupa, lampka; na półce skrzynki amunicyjne i skrzynia. |
| `expl_locker` | 33 tys. tr. Czerwona szafa, oba skrzydła otwarte (`door_l`, `door_r`, romb „!” na licu), półki z desek: skrzynki amunicyjne, ładunki, granaty, flary, fosfor, miny. |
| `reload_bench` | 40,8 tys. tr. Dębowy stół (blat 1,0 m jak dawniej), prasa i dozownik prochu z wagą wycięte z bryły Meshy (`cut`: ściany w całości w pudełku, uproszczone), bloki z łuskami, puszki spłonek; na półce puszki prochu. |
| `ammo_shelf` | 50 tys. tr. Regał z kątowników perforowanych (dwa przęsła, krzyżulce), skrzynki amunicyjne, skrzynie, kartony, pudełka `ammo`, puszki. |
| `lab_desk` | 42,6 tys. tr. Stalowe biurko z kontenerem szuflad i matą; oscyloskop, mierniki i rozebrane radio wycięte z Meshy, mikroskop i multimetr ze skanów, notatki z lupą, przewody. |
| `specimen_case` | 40,8 tys. tr. Gablota z czterema półkami słojów (preparat w półprzezroczystej formalinie, pokrywki, etykiety); szyby i płyn to węzły `glass*` z własnym materiałem (bez wypieku, alfa w glTF). |
| `gunsmith_bench` | 33,5 tys. tr. Ława z blatem obitym blachą, krzyżulce z pręta; Śrut-8 z gry na filcu w głębi, imadło po lewej, narzędzia po prawej; na półce skrzynka narzędziowa, skrzynka amunicyjna i pojemnik z częściami. |
| `scrap_bin` | 19 tys. tr. Wanna z blachy na kółkach, uchwyt z rury, klapa odchylona do tyłu, górka złomu. |
| `parts_cabinet` | 24,4 tys. tr. 72 szufladki z wizytówkami, trzy wysunięte z drobiazgami, nóżki rozstawione. |

Każdy mebel stoi tyłem tam, gdzie tył bryły z Meshy, a blaty mają dawne wysokości, więc punkty R4 (`PRESS_TOP`, `PRESS_SHELF`, `LAB_TOP`,
`LAB_GEODE`, `BENCH_TOP`, `BENCH_PART`) zostały bez zmian; przedni pas blatów jest wolny na rzeczy stanu. Z Meshy w całości zostają tylko
tokarka i szlifierka (etap 1).

Uwaga przy kolorach: tekstura `green_metal_rust` po przejściu do szarości (`mono`) ma jasność ok. 0,35, więc farba potrzebuje mnożnika 0,8–1,3;
pełny metal (`metal` ≈ 1) bez odbić otoczenia w grze gaśnie — łuski mają 0,55.

Po każdym kroku:

- import → `python tools/tex_vram.py` → import;
- `--workshoptest`, `test_proportions.gd`, `test_interact.gd` (z profilem QA: z prawdziwym profilem PL test I2 pada na polskim tekście);
- zrzuty R1 przed i po (`--shotws --shot<stanowisko>`).
