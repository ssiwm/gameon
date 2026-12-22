# Materiały świata 3D — źródła i licencje

Zestaw hybrydowy (`tools/world_pbr_import.py`): skany CC0 po gradingu do stylu gry (przyciemnienie, wyciszenie nasycenia, chłodny odcień,
zmniejszenie do 512² albo 1024²) oraz materiały proceduralne z `tools/world_pbr_gen.py`. Dekale (grafiti, uszkodzenia) i warstwy brudu powstają w
`tools/world_decals_gen.py`.

Skany pochodzą z [ambientCG](https://ambientcg.com) — licencja **CC0 1.0** (domena publiczna; bez obowiązku podania autora, podajemy z uprzejmości):

| Materiał w grze | Asset ambientCG |
|---|---|
| concrete | Poly Haven `dirty_concrete` (od 1.7.232; poprzednio ambientCG Concrete034) |
| metal | MetalPlates013 |
| grate | MetalWalkway013 |
| plank | Planks037A |
| post | Wood096 |
| wall | Bricks097 (od 1.7.933 mur z przetasowanych cegieł skanu, `brickwork`; kafel 4,76 m zamiast 2,38 m) |
| terrain | Poly Haven `forest_ground_04` (od 1.7.933; wcześniej proceduralna) |

Proceduralne: mud, oil, water. Dekale i grime: wyłącznie generatory w repo.

Z [Poly Haven](https://polyhaven.com) (CC0): `roof` — blacha falista z tekstury `rusty_corrugated_iron` (Charlotte Baglioni), mapy kolor / normalne / ARM
1K po gradingu jak reszta; `world_pbr_import.py --only=roof` pobiera je do `art_src/world_pbr_cc0/polyhaven/`. Panoramy HDRI w `hdri/` (`kloppenheim_07`,
`debris_basement_corridor`) — niewidoczne dla gracza „niebo odbić” na stali broni; przycięte i znormalizowane przez `tools/polyhaven_fetch.py --hdri`.

Budynek 3D (`building3d.gd`, od 1.7.527) — Poly Haven (CC0), 1K po gradingu przyciemnionym do tonu betonu gry: `bld_wall` (ściany, słupy, pilastry)
`concrete_layers_02`, `bld_slab` (stropodach, belki, żebra) `concrete`, `bld_cut` (płaszczyzna przekroju) `granular_concrete`, `bld_plinth` (cokół)
`concrete_wall_007`; `world_pbr_import.py --only=bld_wall,bld_slab,bld_cut,bld_plinth`.

Strefy wydobycia (`dig_ground.gd`, od 1.7.559) — Poly Haven (CC0), 1K po gradingu do tonu gruntu gry: `dig_dirt` (ziemia) `brown_mud_dry`
i `dig_gravel` (żwir) `floor_pebbles_01` (Rob Tuytel), `dig_rock` (skała i żyła) `quarry_wall` (Dimitrios Savva); mieszane triplanarnie z `terrain`
w ścianach wykopu i bryłkach urobku; `world_pbr_import.py --only=dig_dirt,dig_gravel,dig_rock`.

Skała z modeli (`rockskin/` pod ziemią, `crag/` — ostaniec, wychodnia i zawały): geometria proceduralna z `tools/rockskin/`, kolor i faktura wypalone ze skanów
Poly Haven (CC0) `rock_face` (stare ściany spękań), `rock_face_03` (świeże przełomy), `gravel_road` (miał na podłodze) i `rough_concrete` (beton hali);
źródła w `art_src/world/polyhaven/tex/`. Tor drezyny (`rockskin/rs_track_*`, od 1.7.934): geometria i kolory z `tools/rockskin/track_gen.py`,
faktura kamieni z `rock_face`, podkładów z `rough_wood`, opaski peronu z `rough_concrete` (Poly Haven, CC0).
Posadzki hal (`rockskin/rs_slabfloor_*`, od 1.7.935): geometria i kolory z `tools/rockskin/floor_gen.py`, faktura z `rough_concrete` (Poly Haven, CC0).
Tynk z lamperią (`rockskin/rs_plaster_*`, od 1.7.936): geometria i kolory z `tools/rockskin/plaster_gen.py`, faktura z `rough_concrete` (Poly Haven, CC0), cegła w ubytkach z `wall_*` (jw.).
Strzelnica (`range/`, od 1.7.962): geometria z `tools/range_kit.py`, tekstury z `tools/range_tex.py`: zielona farba z `green_metal_rust`, biała z `rusty_metal_02`, stal z `rusty_metal_sheet`,
drewno z `rough_wood`, sklejka z `wood_table_worn`, beton z `concrete_wall_006` (Poly Haven, CC0); wełna drzewna, worek, filc, piasek, ocynk i tarcza proceduralne.
Las w menu (`menu/`, od 1.7.963): geometria z `tools/menu_kit.py`, paproć, ściółka i mech proceduralne z `tools/menu_tex.py`; stal, drewno, beton i lakier wspólne ze strzelnicą i kryjówką.

Pierwszy plan (`front/pipe_parts.glb`, od 1.7.519): części rur z modelu Poly Haven `modular_industrial_pipes_01` (CC0) — sama geometria wycięta przez `tools/front_parts.py`; tekstury te same co dekoracji `pipes` w `art/items3d/`.


Sosna pierwszego planu (`art/items3d/ph_pine_a`–`c`, od 1.7.545): model Poly Haven `pine_tree_01` (CC0) — pień, konary i tekstury kory ze skanu, igliwie zamienione na karty z atlasem wyrenderowanym z geometrii igieł skanu (`tools/pine_cards.py`). Źródło (ok. 1 GB) nie jest w repo: `python prototype/tools/polyhaven_fetch.py --res=2k pine_tree_01`.

Las w głębi (od 1.7.545): sosny `tree_pine_a`–`c` i świerki `tree_spruce_a`–`c` (`art/items3d/`) to lekkie wersje tych samych skanów Poly Haven `pine_tree_01` i `fir_tree_01` (CC0; `pine_cards.py --lite`, pośrednie `art_src/world/polyhaven/*__X_lite.glb` tylko lokalnie, jak źródła), a karty dalekiego pasa `art/world3d/forest/pine_a`, `pine_b`, `spruce_a`–`c` to boczne rendery pełnych skanów (`pine_cards.py --far`). Podrost `tree_spruce_young_a`–`c`: skan Poly Haven `fir_sapling_medium` (CC0) tą samą drogą. Źródła `fir_tree_01` (ok. 570 MB) i `fir_sapling_medium` (ok. 90 MB, `--res=2k`) też tylko lokalnie.

## Porównania z Poly Haven (2026-10-15, `tools/world_pbr_compare.py`)

Obecna tekstura kontra trzej kandydaci po tym samym gradingu, potem zrzuty w grze przed i po. Wynik:

| Materiał | Decyzja | Uzasadnienie |
|---|---|---|
| concrete | **podmieniony** na `dirty_concrete` (1.7.232) | plamy brudu i okruchy zamiast smug; skupiska okruchów powtarzają się co 3 m |
| metal | zostaje MetalPlates013 | rdzawe kandydaty mają beżowo-różowy odcień i lustrzane powtórzenia, `metal_plate` to blacha ryflowana (kafel 0,5 m) |
| terrain | zostaje materiał proceduralny (do 1.7.932; od 1.7.933 `forest_ground_04`, bo z bliska proceduralne igły wyglądały jak plecionka) | kandydaci (`forrest_ground_01`, `leaves_forest_ground`, `brown_mud_leaves_01`) są rozmyci albo wyglądają jak żwir |
| wall (cegła) | zostaje Bricks097 | `dark_brick_wall`, `red_brick_03`, `worn_brick_wall` są bardziej jednolite od obecnej ściany z łatami tynku |
| plank, post, grate | bez porównania | to tylko zapas, gdy brak modelu kładki lub słupa |

Modele: las ze skanów z samą decymacją (`fir_tree_01` 7,8 mln trójkątów — od 1.7.545 użyty po zamianie igieł na karty, patrz wyżej; `fir_sapling` i `pine_sapling_small` po uproszczeniu do 9 tys. to wiotkie szkielety) i lampy (modele Poly Haven nie mają emisji, a lampy map są spięte z `lamp.gd`, `_sync_lamps` i `_scan_lights`) odrzucone — zostają świerki z kart i lampa z Tripo.

Pamiątki kwater (`memento_patrol.png`, `memento_station.png`, `memento_sklad.png`, od 1.7.609): rysowane proceduralnie przez `prototype/tools/gen_mementos.py` (PIL), bez cudzych zdjęć.
