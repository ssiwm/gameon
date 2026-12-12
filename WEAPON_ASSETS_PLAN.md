# Bronie z Meshy — plan jakości modeli broni

Stan: M-83 z 7 częściami w `main` (1.7.801); P1: P-83 i SPREAD-12 (1.7.802), ŚRUT-8 (1.7.803), LR-7 (1.7.804), HKM-9 (1.7.805), SOKÓŁ-6 (1.7.806), CIĘGNO-6 (1.7.807), WIDMO-1 (1.7.808), GNIEW-4 (1.7.809), maczeta i kilof (1.7.810) — P1 zakończony, wszystkie 12 broni z Meshy. Analiza 2026-12-06 (12 broni, 42 części z `gun_proc.py`).

## Problem

Modele z `tools/gun_proc.py` mają dobry szkielet (wymiary, podzespoły, punkty dłoni i przyrządów w JSON), ale słabą bryłę i powierzchnię:
kształty o stałym przekroju (prosty magazynek AK, chwyty jak pudełka), materiały proceduralne (malowane słoje, jednolita oksyda),
1,7–10,7 tys. trójkątów, 1,9–5,7 px/mm. Z bliska — strzelnica FPP, ława, oględziny, gabloty — widać to od razu. W rozgrywce karabin
ma ok. 66 px przy 4K, więc tam zysk jest mały.

## Kierunek (decyzje D1–D5)

- **D1 — hybryda.** Bryła i tekstury z Meshy (image-to-3D 7.5, geometria i tekstury 4K, PBR), szkielet z `gun_proc.py`: te same nazwy
  podzespołów (`gun_<klucz>__stock|mag|front|muzzle|bolt|trigger`), te same pola JSON (`rear`, `grip`, `fore`, `hold`, `muzzle`, `trigger`,
  `sight_rear`, `sight_front`), te same części (`gunpart_*`, `mount`, `hides`, `muzzle_add`, `muzzle`). Gra nie wymaga zmian w kodzie modeli.
- **D2 — najpierw pilot.** M-83 z 7 częściami; zrzuty ławy i strzelnicy; potem reszta broni.
- **D3 — 4K tylko z bliska.** `art/char3d/fp/gun_<klucz>.glb` (strzelnica FPP i ława, `gun_stage.gd`), w grze 2K; części 2K.
- **D4 — części.** W pilocie wszystkie 7 części M-83 z Meshy; przy kolejnych broniach z Meshy tylko części zmieniające sylwetkę, drobne
  mogą zostać z `gun_proc.py`, jeśli nie odstają.
- **D5 — licencja.** Wyniki Meshy na płatnym planie należą do nas; repozytorium jest publiczne, więc przed scaleniem potwierdzić plan konta.

## Narzędzie: `prototype/tools/gun_meshy.py`

1. **Źródła** w `art_src/weapons/meshy/` (GLB z Meshy, LFS): `<broń>.glb` i `<broń>_<część>.glb`.
2. **Ustawienie bazy:** najdłuższa oś → X, wylot w +X (cieńszy koniec), skala do długości broni (mm), x = 0 na stopce kolby, oś lufy
   (najcieńszy plaster w ostatnich 12% długości) w y = z = 0.
3. **Punkty i cięcia** w `GUNS[<broń>]` w milimetrach; odczytane z rzutów `--probe` (bok z obu stron, góra) z siatką mm.
4. **Siatka do gry:** decymacja do ok. 45 tys. trójkątów, cięcie płaszczyznami `cuts`, ściany do podzespołów wg brył `comps`
   (pierwsza pasująca wygrywa), rozcięcie szwów i denka (podzespół schowany albo wyjęty nie jest pusty w środku).
5. **UV i wypiek** z oryginału (Cycles, GPU): kolor, chropowatość i metal przez emisję, normalne w przestrzeni stycznej, AO samej siatki
   (złagodzone — gra ma SSAO); ORM jak w `gun_proc.py`. Eksport GLB z JPEG 95.
6. **Części:**
   - `solo` (magazynek, bęben, tłumik, osłona płomienia): obroty `rot`, poprawka proporcji `stretch`, skala do wymiaru `fit`,
     punkt kotwiczenia (`top` — przednia krawędź góry w gnieździe magazynka; `rear` — tył na początku kompensatora bazy);
   - `variant` (cała broń z inną kolbą albo przodem): dopasowanie do bazy (przeszukanie skali i przesunięcia, potem ICP z podobieństwem
     na wspólnych bryłach `keep`), wycięcie podzespołu; przód kończy się przed własnym kompensatorem, a `muzzle` w JSON = nowy wylot
     (gra przesuwa tam fabryczny kompensator bazy);
   - `unbend` (część z wariantu): prostowanie wzdłuż krzywej Béziera. Meshy potrafi wziąć perspektywę obrazu dosłownie i wygiąć wystający
     przód ku widzowi (luneta SOKÓŁ-6: obiektyw o 38°) — każdą długą część obejrzeć z góry (`--probe`), nie tylko z boku.
7. **Całość:** `tools/gun_meshy_all.sh [broń…]`, potem import, `tex_vram.py`, import.

## Koszty Meshy

Koncept text-to-image (nano-banana-2-1) 4 kr., image-to-3D 7.5 z 4K 35 kr. Pilot M-83: koncept bazy, 7 obrazów części, 8 modeli 3D
≈ 320 kr. Pozostałe 11 broni ≈ 860 kr., części ≈ 630 kr. Kredyty miesięczne przepadają 2027-01-06.

## Etapy

- **P0 — pilot M-83** (ten PR): narzędzie, baza 2K + 4K, 7 części, ława z `fp/`, zrzuty ławy i strzelnicy.
- **P1 — karabiny i pistolety** z kolejki: koncept → 3D → `GUNS` / `PARTS` → zrzuty. Części najlepiej jako warianty z tego samego konceptu
  (image-to-image, potem image-to-3D) — dopasowanie do bazy jest automatyczne; część z bazy (powiększony bęben, obrzyn) nie kosztuje kredytów.
  Bęben SPREAD-12 jak w RPK: oś wzdłuż lufy (decyzja użytkownika 2026-12-07) — w konceptach i wariantach nie obracać.
  Po każdej broni: `--workshoptest` (płótno stołu konserwacji, kadr ławy z najdłuższymi częściami), `test_mimic3d.gd`, `test_aim_points.gd`.
- **P2 — miniatury i ikony** z nowych modeli (`tools/concept/weapons_hd_bake.py`), jeśli odstają.
