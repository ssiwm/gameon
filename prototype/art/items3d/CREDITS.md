# Modele 3D przedmiotów i dekoracji — źródła skanów

Większość modeli w tym katalogu powstaje z Tripo albo z brył proceduralnych (`tools/prep_items3d.py`). Część to skany z
[Poly Haven](https://polyhaven.com) — licencja **CC0 1.0** (domena publiczna; bez obowiązku podania autora, podajemy z uprzejmości).
Źródła pobiera `tools/polyhaven_fetch.py` do `art_src/world/polyhaven/`, a `tools/prep_items3d.py` upraszcza siatki i ustawia skalę.

| Model w grze | Asset Poly Haven | Gdzie |
|---|---|---|
| rock, rock_b, rock_c | rock_moss_set_01 (kamienie 1, 4, 5) | kamienie w lesie (dekoracja 3) |
| tree_log | dead_tree_trunk | powalone pnie w lesie |
| radio_set | metal_office_desk + vintage_radio_transceiver | radiostacja w kryjówce |
| shelf | steel_frame_shelves_01 | regały w kryjówce |
| fire_pit | stone_fire_pit | wygasłe ognisko patrolu (1.1) |
| stump | tree_stump_01 | pniaki (las, 1.1, 1.2) |
| trunk_big | dead_tree_trunk_02 | duży powalony pień (1.1) |
| barrel_stove | barrel_stove | koksowniki (1.2, 1.3, kryjówka) |
| mil_crate | wooden_military_crate | skrzynie wojskowe (1.1, kryjówka) |
| tyre | old_tyre | opona w bagnie (1.2) |
| barrier | concrete_road_barrier_02 | zapora przy posterunku (1.3) |
| shelf_n | steel_frame_shelves_01 | regały w Składzie i Pompowni, naturalna skala (1.2, 1.3) |
| shelf_b | steel_frame_shelves_02 | wąski regał (1.2, 1.3) |
| pipes | modular_industrial_pipes_01 | panel rur przy ścianie (1.2, 1.3) |
| compressor | old_military_compressor | kompresor w Pompowni (1.2) |
| cart | industrial_storage_cart | wózek w Składzie (1.3) |
| barrel_n | barrel_03 | beczki we wnętrzach (1.2, 1.3) |
| jerrycan | metal_jerrycan | kanistry (1.1, 1.2, 1.3, B1, kryjówka) |
| gas_mask | old_gas_mask | maska wisząca na ścianie (1.2, 1.3, B1, kryjówka) |
| lathe_cart | tool_cart + bench_vice_01 | wózek-stół z imadłem przy tokarce (kryjówka) |
| drill_chest | metal_tool_chest + old_drill_press | skrzynia narzędziowa z wiertarką stołową przy tokarce (kryjówka) |
| stool_metal | metal_stool_02 | taboret przy prasie elaboracyjnej, stole pirotechnicznym, w pracowni i przy stole konserwacji (kryjówka) |
| pyro_ext | korean_fire_extinguisher_01 | gaśnica przy stole pirotechnicznym (kryjówka) |
| step_rock_a, step_rock_b, step_rock_c | namaqualand_boulder_03, namaqualand_boulder_05, boulder_01 | głazy ostańców i pomostów z natury (`step3d.gd`, 1.1–1.3) |
| step_scree | namaqualand_boulder_02 | osypisko u stóp ostańca (`step3d.gd`) |

## Bloki `M` (`tools/mblock_bake.py`)

Modele `mblock_a0`, `mblock_a1`, `mblock_ah` (betonowe bloki z czopami) i `mblock_c` (obudowa transformatora) są budowane
proceduralnie; ich tekstury wypalane są z tekstur Poly Haven (CC0) zapisanych w `art_src/world/polyhaven/tex/`:
`concrete_wall_006` (beton), `green_metal_rust` (farba obudowy), `rusty_metal_02` (rdza, pręt uchwytu) — kolor, chropowatość, wysokość.

## Modele z Meshy (image-to-3D)

Maszyny, których nie ma w bibliotekach CC0: obraz wejściowy z FLUX.1 schnell (lokalnie, `tools/comfy_gen.py image --flux`), model z Meshy
(`tools/meshy_prop.py`, płatne kredyty konta autora gry — wyniki planu płatnego należą do autora). Źródła, obrazy wejściowe i parametry zadań
w `art_src/world/meshy/`; `tools/prep_items3d.py` upraszcza siatki i ustawia naturalną skalę. Od 1.7.716 meble pozostałych stanowisk buduje
`tools/station_furniture.py` (niżej); ze źródeł Meshy `reload_bench.glb` i `lab_desk.glb` wycina tylko prasę z dozownikiem prochu oraz oscyloskop
z miernikami i radiem.

| Model w grze | Źródło | Gdzie |
|---|---|---|
| lathe | `art_src/world/meshy/lathe.glb` (tokarka w stylu TUR-50) | tokarka i szlifierka (kryjówka) |
| bench_grinder | `art_src/world/meshy/bench_grinder.glb` (szlifierka stołowa na kolumnie) | tokarka i szlifierka (kryjówka) |

## Meble stanowisk z brył (Blender)

Od 1.7.716 (`STATION_ASSETS_PLAN.md`) `tools/station_furniture.py` buduje meble z fazowanych brył z teksturami Poly Haven (CC0, `art_src/world/polyhaven/tex/`:
`green_metal_rust` — farba szafek i ramy ławki, `wood_table_worn` — dąb i deski, `rusty_metal_sheet` — blacha blatu i puszki, `denim_fabric` — splot
płótna, ręcznika i szmat po zabarwieniu, `metal_plate` — blacha stołu pirotechnika i kątowniki regału) i wstawia rekwizyty: skany Poly Haven
(`old_gas_mask`, `oil_tin`, `small_oil_can_01`, `lubricant_spray`, `cleaner_tin_01`, `screwdrivers_02`, `tongue_groove_pliers`, `measuring_tape_01`,
`bench_vice_01`, `desk_lamp_arm_01`, `wooden_military_crate`, `metal_jerrycan`, `ammo_box`, `stick_grenade`, `can_rusted`, `cardboard_box_01`,
`magnifying_glass_01`, `vintage_microscope`, `retro_multimeter`, `metal_toolbox`, `cross_pein_hammer`, `adjustable_wrench`, `combination_wrench`,
`pipe_wrench`, `rusted_hacksaw`, `vintage_hand_drill`; pobiera je `tools/polyhaven_fetch.py`), ekwipunek postaci (`art_src/gear`: plecak, manierka,
ładownica; buty z `art_src/clothes`), modele z gry (karabin M-83 i Śrut-8 z `art/char3d/`, granaty, miny, ładunki, flary i pudełka nabojów
z `art/items3d/`) oraz wycinki brył z Meshy (wyżej).
Całość wypieczona w Cycles do jednego atlasu (kolor z okluzją, normalne, ORM).

| Model w grze | Co to | Gdzie |
|---|---|---|
| locker_row | trzy szafki wojskowe z żaluzjami, zamkami i numerami; drzwi to osobne węzły z osią zawiasu, środkowa otwarta (plecak, maska, buty) | szafki osobiste (kryjówka) |
| locker_bench | ławka szatniowa z deskami na stalowej ramie, półką na buty, ręcznikiem i manierką | szafki osobiste (kryjówka) |
| clean_bench | dębowy stół z blatem z blachy: M-83 na klockach, magazynek i zamek obok, wyciory, szczotki, oliwiarki, imadło, lampka; pod blatem skrzynka i kanister | stół konserwacji (kryjówka) |
| parts_cabinet | szafka z 72 szufladkami z tworzywa z wizytówkami, trzy wysunięte, na rozstawionych nóżkach | stół konserwacji (kryjówka) |
| pyro_bench | stalowy stół z osłoną przeciwodłamkową i pasem ostrzegawczym: szpula lontu, tacki granatów, spłonki, puszki prochu, lampka; na półce skrzynki amunicyjne | stół pirotechniczny (kryjówka) |
| expl_locker | czerwona szafa na materiały wybuchowe, oba skrzydła otwarte (węzły `door_l`, `door_r`): skrzynki, granaty, ładunki, miny, flary | stół pirotechniczny (kryjówka) |
| reload_bench | dębowy stół elaboracyjny: prasa i dozownik prochu (wycinki z Meshy), bloki z łuskami, puszki spłonek; na półce puszki prochu | prasa elaboracyjna (kryjówka) |
| ammo_shelf | regał z kątowników perforowanych: skrzynki amunicyjne, skrzynie, kartony, pudełka nabojów, puszki | prasa elaboracyjna (kryjówka) |
| lab_desk | stalowe biurko z kontenerem szuflad i matą: oscyloskop, mierniki i radio (wycinek z Meshy), mikroskop, multimetr, notatki z lupą | pracownia (kryjówka) |
| specimen_case | gablota ze słojami w formalinie (płyn i szyby półprzezroczyste, bez wypieku: węzły `glass*`), skrzydła otwarte na boki | pracownia (kryjówka) |
| gunsmith_bench | ława z blatem obitym blachą: Śrut-8 na filcu, imadło, narzędzia; na półce skrzynka narzędziowa i pojemnik z częściami | ława (kryjówka) |
| scrap_bin | wózek z wanną z blachy na kółkach, klapa odchylona, górka złomu (rury, blachy, pierścienie, klucze) | ława (kryjówka) |

## Modele pochodne

| Model w grze | Źródło | Gdzie |
|---|---|---|
| medkit_open | `medkit.glb` otwarty przez `tools/medkit_open.py`: skorupa przecięta pod wiekiem, wykładzina i wyposażenie z brył, bez własnych tekstur | apteczka na ziemi przy opatrywaniu kolegi |
