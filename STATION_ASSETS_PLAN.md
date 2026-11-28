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

### Dalej (kolejność wg tego, co widać w kadrze R1)

1. `pyro_bench` i `expl_locker`: stalowy stół z osłoną, tacki z granatami z modeli gry (`frag`, `smoke`, `phos`), szpula lontu. Szafa
   z otwieranym skrzydłem jako węzeł.
2. `reload_bench` i `ammo_shelf`: stół i regał z brył, puszki amunicji (`ammo`) z gry. Prasę wyciąć z bryły Meshy (część nad blatem
   w zakresie x prasy) albo wygenerować osobno. Trzeba ponownie zmierzyć `PRESS_TOP` / `PRESS_SHELF`.
3. `lab_desk` i `specimen_case`: biurko z brył i skany `vintage_microscope`, `retro_multimeter`, `vintage_radio_transceiver`, oscyloskop
   z Meshy. Gablota z szybami i słojami. Trzeba ponownie zmierzyć `LAB_TOP`.
4. `gunsmith_bench` i `scrap_bin`: ława z blatem ze stali, imadło (`bench_vice_01`), skrzynki części. Trzeba ponownie zmierzyć
   `BENCH_TOP` / `BENCH_PART`.
5. `parts_cabinet`: szafka z szufladkami (szuflady jako węzły).
6. Tokarka, szlifierka i wózki zostają z etapu 1 (Meshy / Poly Haven 2K).

Po każdym kroku:

- import → `python tools/tex_vram.py` → import;
- `--workshoptest`, `test_proportions.gd`, `test_interact.gd` (z profilem QA: z prawdziwym profilem PL test I2 pada na polskim tekście);
- zrzuty R1 przed i po (`--shotws --shot<stanowisko>`).
