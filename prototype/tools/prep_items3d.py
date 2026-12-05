"""Modele 3D przedmiotów i rekwizytów dla widoku 3D gry (`view3d.gd`): prawdziwe bryły zamiast kart ze sprite'em.

Uruchomienie (z korzenia repo, Blender w PATH):
    python prototype/tools/prep_items3d.py [--only=shelf,stash,rock] [--tex=1024]
albo bezpośrednio: blender -b --factory-startup -P prototype/tools/prep_items3d.py -- [--only=...] [--tex=1024]

Dwa źródła:
  * proceduralne bryły z `concept/items_proc_bake.py` (te same, z których powstają sprite'y HD): siatki są łączone, rozwijane (Smart UV),
    a materiały węzłowe wypalane w Cycles do tekstur — kolor, mapa normalnych w przestrzeni stycznej, ORM (okluzja, chropowatość, metal), emisja;
  * modele z Tripo (`art_src/world/tripo/*.glb`: warsztat, złom, kłody, płot, skrzynia, beczka, szafka, stół, prycza, generator,
    skrytka, stojak, krzesło, worek, apteczka, amunicja, torba, flary, granaty, stołek, kości): obrót czołem do kamery gry, uproszczenie siatki,
    zmniejszenie tekstur;
  * skany z Poly Haven (CC0, `art_src/world/polyhaven/*.glb` z `tools/polyhaven_fetch.py`): kamienie, pnie, radiostacja, regał i dekoracje map.
Wynik: prototype/art/items3d/<nazwa>.glb. Jednostka modelu = 1 piksel świata gry, początek układu w stopach (środek szerokości, z = 0),
front bryły w stronę −Y Blendera (= +Z w Godocie, ku kamerze gry) — dokładnie tak, jak sprite z `ItemsHd.make` leży względem swojego węzła.
"""
import math
import os
import subprocess
import tempfile
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.abspath(os.path.join(HERE, "..", ".."))
OUT = os.path.join(ROOT, "prototype", "art", "items3d")
TRIPO = os.path.join(ROOT, "art_src", "world", "tripo")

# modele z Tripo: nazwa → (plik, strona kamery jak w tools/build_items.sh / wypieku rekwizytów świata, szerokość w pikselach świata, trójkąty)
TRIPO_MODELS = {
    "workshop": ("workshop.glb", "+X", 30.0, 14000),
    "scrap_pile": ("scrap_pile.glb", "+X", 14.0, 6000),
    "logs": ("logs.glb", "-Y", 18.0, 6000),
    "fence": ("fence.glb", "-Y", 20.0, 6000),
    # meble i sprzęt (Tripo, 2026-10-11): szerokość i wysokość jak bryła sprite'a w art/items/items.json — model mieści się w tej ramce
    "crate": ("crate.glb", "+X", 14.0, 8000, 14.0, True),      # True: wypełnia ramkę dokładnie (kształt kolizji 14×14 — na skrzyni się stoi)
    "barrel": ("barrel.glb", "+X", 10.0, 6000, 15.0, True),
    "locker": ("locker.glb", "+X", 13.0, 6000, 31.0),
    "table": ("table.glb", "-Y", 40.0, 10000, 19.0),
    "cot": ("cot.glb", "-Y", 36.0, 8000, 13.0),
    "generator": ("generator.glb", "-Y", 35.5, 14000, 25.8),
    "cache": ("cache.glb", "+X", 19.6, 8000, 12.5),
    "rack": ("rack.glb", "+X", 48.0, 8000, 36.2),
    "chair": ("chair.glb", "+X", 9.5, 6000, 18.0),
    "stash": ("stash.glb", "+X", 10.8, 6000, 11.7),
    # pickupy i drobne rekwizyty (Tripo, druga partia)
    "medkit": ("medkit.glb", "+X", 16.7, 4000, 10.4),
    "ammo": ("ammo.glb", "+X", 10.4, 4000, 8.6),
    "supply": ("supply.glb", "+X", 16.8, 5000, 10.5),
    "flare_box": ("flare_box.glb", "+X", 14.4, 5000, 12.8),
    # granaty od PYRO_CLARITY_PLAN.md P2 (2026-12-05): TRELLIS 2 lokalnie z obrazów Flux (art_src/world/trellis/*_source.png) zamiast
    # pierwszej partii Tripo — z bliska na stole pirotechnicznym i w ręku; ta sama ramka w świecie
    "frag": ("../trellis/pyro_frag.glb", "-Y", 5.8, 6000, 7.2),
    "phos": ("../trellis/pyro_phos.glb", "-Y", 5.6, 6000, 11.6),
    "smoke": ("../trellis/pyro_smoke.glb", "-Y", 5.6, 6000, 8.4),        # TRELLIS: wyższy niż Tripo — ramka wysokości (test_proportions)
    "stool": ("stool.glb", "-Y", 9.6, 5000, 10.5),
    "bones": ("bones.glb", "-Y", 17.7, 5000, 8.0),
    "flare": ("flare.glb", "-Y", 3.4, 2000, 15.8),
    # trzecia partia: tablice, lampa, sprzęt z diodami, strzelnica, drezyna (korpus + osobno koło i dźwignia)
    "handcar": ("handcar.glb", "-Y", 92.4, 12000),             # kształt dopasowuje reshape_handcar (bez kół, pokład na wysokości stóp)
    "handcar_wheel": ("handcar_wheel.glb", "+X", 6.8, 4000, 6.8, True),
    "handcar_lever": ("handcar_lever.glb", "+X", 46.0, 4000, 8.0),
    "board": ("board.glb", "+X", 60.0, 5000, 40.0),
    "results_board": ("results_board.glb", "+X", 116.0, 5000, 66.0, True, 5.0),
    "lamp": ("lamp.glb", "-Y", 9.5, 4000, 11.7),
    "mine": ("../trellis/pyro_mine.glb", "-Y", 15.7, 8000, 9.4),           # PYRO_CLARITY_PLAN.md P2: TRELLIS 2 (jak granaty)
    "charge": ("../trellis/pyro_charge.glb", "-Y", 9.0, 8000, 8.5),        # po poziomowaniu (LEVEL) długość wzdłuż X
    "defib": ("defib.glb", "+X", 17.3, 5000, 10.3),
    # szafka osobista (LOCKER_CLARITY_PLAN.md D8, 2026-12-05): TRELLIS 2 z obrazów Flux — nieśmiertelnik z łańcuszkiem na haczyku drzwi
    # i złożony kombinezon hazmat z maską na półce (gra skaluje je do TAG_SIZE / HAZMAT_SIZE, station_state3d.gd)
    "locker_dogtag": ("../trellis/locker_dogtag.glb", "-Y", 0.9, 4000),
    "locker_hazmat_folded": ("../trellis/locker_hazmat_folded.glb", "-Y", 3.9, 12000),
    # SOWA i zestaw czyszczący (SUPPLY_CLARITY_PLAN.md A3, 2026-12-03): z Meshy (obraz z Flux → image-to-3D, art_src/world/meshy/) — stoją
    # frontem do kamery na ławie ZAOPATRZENIE, blisko obiektywu: gęstsza siatka i tekstury 2K (BENCH_2K)
    "scanner": ("../meshy/scanner_sowa.glb", "-Y", 9.6, 14000, 14.9),
    "cleankit": ("../meshy/cleankit_box.glb", "-Y", 14.0, 16000, 14.0),
    "range_target": ("range_target.glb", "+X", 16.0, 5000, 35.0),
    "range_sign": ("range_sign.glb", "+X", 34.0, 4000, 34.5),
    "tag": ("tag.glb", "+X", 6.8, 3000, 8.7),
    # czwarta partia: reszta przedmiotów + radiostacja; drzewa, kłoda i słup mają wysokość / długość 100 jednostek (skalę nadaje gra)
    "tools_wall": ("tools_wall.glb", "+X", 30.0, 9000, 26.0),
    "padlock": ("padlock.glb", "+X", 4.4, 3000, 6.2),
    "flare_stuck": ("flare_stuck.glb", "-Y", 9.1, 3000, 16.0),   # flara wyjścia wbita w ziemię
    "rubble": ("rubble.glb", "-Y", 26.0, 4000, 8.0),             # gruz po rozbitym zamurowanym przejściu
    # szczątki (lokalnie: SDXL → TRELLIS 2 przez tools/comfy_gen.py, źródła w art_src/gibs/): największy wymiar poziomy = 100 jednostek,
    # skalę nadaje gra (`view3d.gd: mirror_gib`)
    "gib_meat_b": ("../../gibs/meat_b.glb", "-Y", 100.0, 1200, 1000.0),
    "gib_meat_c": ("../../gibs/meat_c.glb", "-Y", 100.0, 1200, 1000.0),
    "gib_gut_a": ("../../gibs/gut_a.glb", "-Y", 100.0, 1500, 1000.0),
    "gib_bone_a": ("../../gibs/bone_a.glb", "-Y", 100.0, 1000, 1000.0),
    "gib_bone_b": ("../../gibs/bone_b.glb", "-Y", 100.0, 1000, 1000.0),            # kłódka zablokowanej broni na stojaku
    "stake": ("stake.glb", "+X", 4.0, 2500, 8.9),
    "post": ("post.glb", "-Y", 1000.0, 1500, 100.0),
    # kładki: odcinek o długości 100 jednostek (x), góra pokładu = góra bryły; gra układa odcinki jeden za drugim (`Level3D.build_level`).
    # Deski leżą w poprzek kładki, więc łączenia odcinków wypadają w szczelinach między deskami; krata ma ramę — łączenie to styk paneli.
    "walkway_plank": ("walkway_plank.glb", "+X", 100.0, 5000, 17.6, True, 99.0),
    "walkway_grate": ("walkway_grate.glb", "-Y", 100.0, 6000, 8.0, True, 33.0),
    # Poly Haven (CC0, skany; źródła pobiera tools/polyhaven_fetch.py do art_src/world/polyhaven/). Front modeli Poly Haven leży na −Y Blendera.
    # Zamienniki modeli z Tripo — te same nazwy, ramki i skale w grze:
    "tree_log": ("../polyhaven/dead_tree_trunk.glb", "-Y", 100.0, 6000, 1000.0),
    "rock": ("../polyhaven/rock_moss_set_01__rock01.glb", "-Y", 14.0, 3000, 9.0),
    "radio_set": (["../polyhaven/metal_office_desk.glb", "../polyhaven/vintage_radio_transceiver.glb"], "-Y", 43.9, 10000),   # radio na biurku: 1,8 m w skali gry 0,5
    "shelf": ("../polyhaven/steel_frame_shelves_01.glb", "-Y", 31.8, 4400, 29.5),        # 1,93 m w skali gry 0,8 (granica 2,0 w test_proportions)
    # nowe dekoracje mapy (view3d.gd: DECO_MODELS) w naturalnej skali: szerokość w px świata = metry / 0,082
    "rock_b": ("../polyhaven/rock_moss_set_01__rock04.glb", "-Y", 14.0, 3000, 9.0),
    # głazy pomostów z natury (step3d.gd `_rock`, 2026-11-22: zamiast zaokrąglonych pudeł „z plasteliny”): granit, szerokość 100 jednostek,
    # gra dopasowuje bryłę do pudła a–b (skala osobno w osiach)
    "step_rock_a": ("../polyhaven/namaqualand_boulder_03.glb", "-Y", 100.0, 3500, 1000.0),
    "step_rock_b": ("../polyhaven/namaqualand_boulder_05.glb", "-Y", 100.0, 3000, 1000.0),
    "step_rock_c": ("../polyhaven/boulder_01.glb", "-Y", 100.0, 3500, 1000.0),
    "step_scree": ("../polyhaven/namaqualand_boulder_02.glb", "-Y", 100.0, 4000, 1000.0),
    "rock_c": ("../polyhaven/rock_moss_set_01__rock05.glb", "-Y", 14.0, 3000, 9.0),
    "fire_pit": ("../polyhaven/stone_fire_pit.glb", "-Y", 17.7, 3900),
    "stump": ("../polyhaven/tree_stump_01.glb", "-Y", 17.4, 5000),
    "trunk_big": ("../polyhaven/dead_tree_trunk_02.glb", "-Y", 49.4, 7000),
    # pierwszy plan lasu (front3d.gd, uwaga z gry 2026-11-09: zamiast kart 256 px): rośliny i pniak ze skanów, szerokość jak w naturze
    "ph_fern_a": ("../polyhaven/fern_02__a.glb", "-Y", 11.0, 2500),
    "ph_fern_b": ("../polyhaven/fern_02__b.glb", "-Y", 11.0, 2500),
    "ph_fern_c": ("../polyhaven/fern_02__c.glb", "-Y", 11.0, 2500),
    "ph_fern_d": ("../polyhaven/fern_02__d.glb", "-Y", 11.0, 2500),
    # shrub_04 to rząd krzaczków w jednym pliku: rozdzielony po korzeniach na pojedyncze (shrub_04__s0..s3); shrub_03 odrzucony (rozmazane liście)
    "ph_shrub_a": ("../polyhaven/shrub_04__s0.glb", "-Y", 6.0, 6000),
    "ph_shrub_b": ("../polyhaven/shrub_04__s1.glb", "-Y", 6.0, 5000),
    "ph_shrub_c": ("../polyhaven/shrub_04__s2.glb", "-Y", 6.0, 5000),
    "ph_shrub_d": ("../polyhaven/shrub_04__s3.glb", "-Y", 6.0, 4000),
    "ph_nettle_a": ("../polyhaven/nettle_plant__medium_a_lod0.glb", "-Y", 6.0, 4000),
    "ph_nettle_b": ("../polyhaven/nettle_plant__small_a_lod0.glb", "-Y", 5.0, 3000),
    "ph_nettle_c": ("../polyhaven/nettle_plant__tall_a_lod0.glb", "-Y", 6.0, 4000),
    # sosna pierwszego planu (front3d.gd: `pine`, od 1.7.545): pine_tree_01 z igliwiem zamienionym na karty (tools/pine_cards.py), wysokość 100 jednostek
    # las w głębi (level3d.gd: FOREST_MODELS, TRUNK_MODELS; od 1.7.545 zamiast proceduralnych sosen i świerków z kart 256 px): te same skany
    # w wersji lekkiej (`pine_cards.py --lite`, kilka tysięcy trójkątów, atlas igliwia 1024); „świerki” to jodły fir_tree_01
    "tree_pine_a": ("../polyhaven/pine_tree_01__a_lite.glb", "-Y", 1000.0, 20000, 100.0),
    "tree_pine_b": ("../polyhaven/pine_tree_01__b_lite.glb", "-Y", 1000.0, 20000, 100.0),
    "tree_pine_c": ("../polyhaven/pine_tree_01__c_lite.glb", "-Y", 1000.0, 20000, 100.0),
    "tree_spruce_a": ("../polyhaven/fir_tree_01__a_lite.glb", "-Y", 1000.0, 20000, 100.0),
    "tree_spruce_b": ("../polyhaven/fir_tree_01__b_lite.glb", "-Y", 1000.0, 20000, 100.0),
    "tree_spruce_c": ("../polyhaven/fir_tree_01__c_lite.glb", "-Y", 1000.0, 20000, 100.0),
    # podrost: młode świerki ze skanu Poly Haven `fir_sapling_medium` (pine_cards.py --src=fir_sapling_medium --lite)
    "tree_spruce_young_a": ("../polyhaven/fir_sapling_medium__a_lite.glb", "-Y", 1000.0, 20000, 100.0),
    "tree_spruce_young_b": ("../polyhaven/fir_sapling_medium__b_lite.glb", "-Y", 1000.0, 20000, 100.0),
    "tree_spruce_young_c": ("../polyhaven/fir_sapling_medium__c_lite.glb", "-Y", 1000.0, 20000, 100.0),
    "ph_pine_a": ("../polyhaven/pine_tree_01__a.glb", "-Y", 1000.0, 90000, 100.0),
    "ph_pine_b": ("../polyhaven/pine_tree_01__b.glb", "-Y", 1000.0, 90000, 100.0),
    "ph_pine_c": ("../polyhaven/pine_tree_01__c.glb", "-Y", 1000.0, 90000, 100.0),
    "ph_branches_a": ("../polyhaven/dry_branches_medium_01__a.glb", "-Y", 18.0, 3000),
    "ph_branches_b": ("../polyhaven/dry_branches_medium_01__b.glb", "-Y", 18.0, 3000),
    "ph_grass_a": ("../polyhaven/grass_medium_02__a.glb", "-Y", 5.0, 2000),
    "ph_grass_b": ("../polyhaven/grass_medium_02__c.glb", "-Y", 5.0, 2000),
    "ph_grass_c": ("../polyhaven/grass_medium_02__e.glb", "-Y", 5.0, 2000),
    "barrel_stove": ("../polyhaven/barrel_stove.glb", "-Y", 7.3, 5000),
    "mil_crate": ("../polyhaven/wooden_military_crate.glb", "-Y", 15.1, 6000),
    "tyre": ("../polyhaven/old_tyre.glb", "-Y", 7.3, 2000),
    "barrier": ("../polyhaven/concrete_road_barrier_02.glb", "-Y", 19.1, 4000),
    # wnętrza Składu (1.3) i Pompowni (1.2): regały, rury, kompresor, wózek, beczka — w naturalnej skali (szerokość i wysokość w px świata = metry / 0,082)
    "shelf_n": ("../polyhaven/steel_frame_shelves_01.glb", "-Y", 13.4, 4400, 26.2),
    "shelf_b": ("../polyhaven/steel_frame_shelves_02.glb", "-Y", 7.25, 4400, 26.2),
    "pipes": ("../polyhaven/modular_industrial_pipes_01.glb", "-Y", 17.1, 7000, 23.9),         # zestaw rur ułożony w panel 1,4 × 1,95 m
    "compressor": ("../polyhaven/old_military_compressor.glb", "+X", 20.5, 8000, 14.4),       # model leży wzdłuż osi Y: bokiem do kamery
    "cart": ("../polyhaven/industrial_storage_cart.glb", "-Y", 19.6, 5000, 16.8),
    # stanowisko tokarki i szlifierki (WORKSHOP_PLAN.md, pilot assetów stanowisk, 2026-10-22): maszyny z Meshy (obraz z Flux → image-to-3D,
    # tools/meshy_prop.py, źródła i parametry w art_src/world/meshy/), wyposażenie z Poly Haven. Szerokości w naturalnej skali (1 px = 0,082 m):
    # tokarka TUR-50 1,6 m, szlifierka na kolumnie 0,82 m (1,19 m wysokości, tarcze 0,44 m, jak 3Б634), wózek-stół 1,27 m z imadłem, skrzynia narzędziowa 0,69 m z wiertarką stołową.
    "lathe": ("../meshy/lathe.glb", "-Y", 19.6, 60000),
    "bench_grinder": ("../meshy/bench_grinder.glb", "-X", 10.0, 30000),   # Meshy 2026-12-05: model leży wzdłuż osi Y, przód na -X
    "lathe_cart": (["../polyhaven/tool_cart.glb", "../polyhaven/bench_vice_01.glb"], "-Y", 15.6, 30000),
    "drill_chest": (["../polyhaven/metal_tool_chest.glb", "../polyhaven/old_drill_press.glb"], "-Y", 8.4, 30000),
    # taboret 0,45 m (Poly Haven) i gaśnica 0,28 m przy stole pirotechnika. Same meble prasy, pirotechniki, pracowni, konserwacji, szafek
    # i ławy (`reload_bench`, `ammo_shelf`, `pyro_bench`, `expl_locker`, `lab_desk`, `specimen_case`, `clean_bench`, `parts_cabinet`,
    # `locker_row`, `locker_bench`, `gunsmith_bench`, `scrap_bin`) od 1.7.716 buduje tools/station_furniture.py (STATION_ASSETS_PLAN.md);
    # źródła z Meshy zostają w art_src/world/meshy/ — prasa i aparatura pracowni są z nich wycinane.
    # pracownia (LAB_CLARITY_PLAN.md P2, 2026-12-05): preparaty do słojów (6–9 cm, rodzaj wg numeru słoja) i części badane na tacy bez modelu
    # broni (cewka LR-7, kanister HKM-9, głowice WRATH-4, moduł SPECTER-1) — Meshy jak szlifierka; station_state3d.gd dopasowuje skalę do słoja
    # i tacy, tu tylko rząd wielkości i budżet trójkątów (małe przedmioty z bliska pod lampą biurka)
    "lab_spec_embryo": ("../meshy/lab_spec_embryo.glb", "-Y", 0.9, 8000),
    "lab_spec_tentacle": ("../meshy/lab_spec_tentacle.glb", "-Y", 0.9, 8000),
    "lab_spec_organ": ("../meshy/lab_spec_organ.glb", "-Y", 0.9, 8000),
    "lab_spec_eye": ("../meshy/lab_spec_eye.glb", "-Y", 0.9, 8000),
    "lab_spec_claw": ("../meshy/lab_spec_claw.glb", "-Y", 0.9, 8000),
    "lab_spec_root": ("../meshy/lab_spec_root.glb", "-Y", 0.9, 8000),
    "lab_part_lr7_coil": ("../meshy/lab_part_lr7_coil.glb", "-Y", 1.3, 8000),
    "lab_part_hkm_mix": ("../meshy/lab_part_hkm_mix.glb", "-Y", 1.0, 8000),
    "lab_part_g4_heavy": ("../meshy/lab_part_g4_heavy.glb", "-Y", 1.4, 8000),
    "lab_part_g4_cluster": ("../meshy/lab_part_g4_cluster.glb", "-Y", 1.4, 8000),
    "lab_part_w1_over": ("../meshy/lab_part_w1_over.glb", "-Y", 1.5, 8000),
    # prasa (PRESS_CLARITY_PLAN.md P2, 2026-12-05): paczka 7,62×39 w papierze i pudełko 12/70 (gotowa dostawa na półce stołu, wybrany nabój
    # przygaszony), blok elaboracyjny z nabojami 7,62 i tacka z łuskami 12/70 (partia w prasie na blacie) — Meshy jak pracownia;
    # station_state3d.gd dopasowuje skalę (PRESS_SIZE), tu rząd wielkości i budżet trójkątów
    "press_box_762": ("../meshy/press_box_762.glb", "-Y", 1.4, 6000),
    "press_box_12": ("../meshy/press_box_12.glb", "-Y", 1.3, 6000),
    "press_block_762": ("../meshy/press_block_762.glb", "-Y", 1.6, 10000),
    "press_tray_12": ("../meshy/press_tray_12.glb", "-Y", 1.8, 12000),
    # stół pirotechniczny (PYRO_CLARITY_PLAN.md D7): nabój 40 mm z Meshy (obraz Flux skrócony do proporcji 40×46 mm) — jeden model dla śrutu,
    # flary i dymu, pasek rodzaju dokłada station_state3d.gd; skalę dopasowuje PYRO_SIZE
    "pyro_40mm": ("../meshy/pyro_40mm.glb", "-Y", 0.55, 6000),
    "stool_metal": ("../polyhaven/metal_stool_02.glb", "-Y", 5.5, 2500),
    "pyro_ext": ("../polyhaven/korean_fire_extinguisher_01.glb", "-Y", 3.4, 3000),
    "barrel_n": ("../polyhaven/barrel_03.glb", "-Y", 7.75, 2500, 11.4),
    "jerrycan": ("../polyhaven/metal_jerrycan.glb", "-Y", 4.3, 3000, 5.6),                    # kanister 35 × 46 cm w naturalnej skali
    "gas_mask": ("../polyhaven/old_gas_mask.glb", "-Y", 2.6, 5000, 13.8),                     # maska z wężem i filtrem (1,13 m): wisi na ścianie za głowicę
}
# modele z Tripo ze świecącymi elementami (diody, ekrany, żarówka): emisja = jasne, nasycone piksele koloru (żarówka: jasne, blade)
# podłoga chropowatości rekwizytów z Tripo: ich ORM bywa gładki jak lakier (beczka 0,24, flara 0,16, fosfor 0,05) — w snopie latarki
# z mapą normalnych dawało to migające „światełka” (aliasing odblasku); r' = lo + r·(1 − lo) zachowuje wzór, podnosi dół skali
ROUGH_FLOOR = {"barrel": 0.5, "ammo": 0.4, "flare": 0.35, "phos": 0.35, "lathe": 0.3}   # tokarka z Meshy (2026-12): chromowane gałki suportu przepalały się w lampie stanowiska
# mina i ładunek od PYRO_CLARITY_PLAN.md P2 bez diod w modelu (dioda miny to kropka w view3d.gd) — brązowy papier ładunku świeciłby jak dioda
EMISSIVE = {"defib": "led", "scanner": "screen", "lamp": "bulb", "stake": "led"}   # screen: zielony luminofor ekranu SOWY (A3)
# modele stanowisk Kryjówki (WORKSHOP_IMMERSION_PLAN.md R1: kamera na blat, mebel na pół wysokości ekranu): tekstury 2K i gęstsza siatka
# (30–60 tys. trójkątów; Godot liczy LOD-y przy imporcie). Przy 1K i 6–14 tys. z ok. 1,2 mln trójkątów źródła Meshy z bliska widać było
# płaskie ścianki („zmięta folia”) i rozmyte tekstury (2026-11-28, STATION_ASSETS_PLAN.md).
## SUPPLY_CLARITY_PLAN.md A2: szablon na boku bryły z Tripo (napis, kolor liniowy) — apteczka zapasu drużyny różni się od opatrunku (A1)
SIDE_STENCIL = {"medkit": ("АПТЕЧКА", (0.42, 0.035, 0.03))}
## Źródła przechylone przez TRELLIS (wzniesienie kamery konceptu odtworzone jako przechył bryły): poziomowanie po osiach głównych siatki —
## najkrótsza oś w górę, najdłuższa wzdłuż X; wartość = dodatkowy obrót wokół Z w stopniach (strona z zapalnikiem ku kamerze).
LEVEL = {"charge": 0.0, "locker_hazmat_folded": 0.0}
STATION_2K = {"lathe", "bench_grinder", "lathe_cart", "drill_chest"}
# kolor podstawowy razy tyle (liniowo): jasnoszary lakier szlifierki z Meshy (2026-12-05) pod lampą tokarki z bliska wychodził prawie biały
ALBEDO_GAIN = {"bench_grinder": 0.62}
BENCH_2K = {"scanner", "cleankit"}                              # przedmioty ławy ZAOPATRZENIE (A3): z bliska jak meble stanowisk
# przedmioty proceduralne o większej teksturze (duże bryły blisko kamery)
BIG = {"generator", "handcar", "shelf", "locker", "table", "cot", "results_board", "board", "rack", "tools_wall"}

if "bpy" not in sys.modules and not any(a.endswith("blender") or a.endswith("blender.exe") for a in sys.argv[:1]):
    try:
        import bpy  # noqa: F401
    except ImportError:
        # uruchomione zwykłym Pythonem: odpal Blendera z tym samym skryptem
        os.makedirs(OUT, exist_ok=True)
        r = subprocess.run(["blender", "-b", "--factory-startup", "-P", os.path.abspath(__file__), "--"] + sys.argv[1:])
        sys.exit(r.returncode)

import bpy  # noqa: E402
import numpy as np  # noqa: E402
from mathutils import Matrix, Vector  # noqa: E402

argv = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
ONLY = set()
TEX = 1024
for a in argv:
    if a.startswith("--only="):
        ONLY = set(a[7:].split(","))
    elif a.startswith("--tex="):
        TEX = int(a[6:])
os.makedirs(OUT, exist_ok=True)


def want(name):
    return not ONLY or name in ONLY


def export_glb(obj, name):
    bpy.ops.object.select_all(action="DESELECT")
    obj.select_set(True)
    bpy.context.view_layer.objects.active = obj
    path = os.path.join(OUT, name + ".glb")
    bpy.ops.export_scene.gltf(filepath=path, export_format="GLB", use_selection=True, export_apply=True, export_yup=True,
                              export_image_format="AUTO" if name.startswith(("tree_spruce", "tree_pine", "ph_pine")) else "JPEG", export_jpeg_quality=88, export_animations=False)
    print("SAVED", name, os.path.getsize(path) // 1024, "kB", len(obj.data.polygons), "faces")


# ------------------------------------------------------------------ bryły proceduralne

def load_proc():
    """Wykonuje definicje z items_proc_bake.py (materiały, bryły, MODELS) bez jego pętli renderu."""
    src = open(os.path.join(HERE, "concept", "items_proc_bake.py"), encoding="utf-8").read()
    src = src[:src.index("# ---------------------------------------------------------------- render")]
    old = sys.argv
    sys.argv = ["x", "--", os.path.join(tempfile.gettempdir(), "items3d_tmp")]
    ns = {"__name__": "items_proc"}
    exec(compile(src, "items_proc_bake.py", "exec"), ns)
    sys.argv = old
    base_mat = ns["mat"]

    def mat(name, col, kind="solid", rough=0.55, metal=0.0, **kw):          # zapamiętujemy chropowatość i metal (węzły ich nie niosą)
        m = base_mat(name, col, kind, rough, metal, **kw)
        m["rough"] = rough
        m["metal"] = metal if kind != "metal" else max(metal, 0.85)
        m["emits"] = kw.get("emit") is not None
        return m
    ns["mat"] = mat
    return ns


def bake_image(name, colorspace="sRGB", fill=(0, 0, 0, 1), size=TEX):
    img = bpy.data.images.new(name, size, size, alpha=False, float_buffer=False)
    img.colorspace_settings.name = colorspace
    img.generated_color = fill
    return img


def bake_pass(obj, img, kind):
    """Wypala przebieg na teksturę `img`: każdy materiał dostaje aktywny węzeł obrazu jako cel."""
    for m in obj.data.materials:
        nt = m.node_tree
        node = nt.nodes.get("BakeTarget") or nt.nodes.new("ShaderNodeTexImage")
        node.name = "BakeTarget"
        node.image = img
        for n in nt.nodes:
            n.select = False
        node.select = True
        nt.nodes.active = node
    sc = bpy.context.scene
    sc.cycles.samples = 24 if kind == "AO" else 6
    bpy.ops.object.select_all(action="DESELECT")
    obj.select_set(True)
    bpy.context.view_layer.objects.active = obj
    bpy.ops.object.bake(type="NORMAL" if kind == "NORMAL" else "EMIT", margin=6, use_clear=True)


def build_proc(ns, name, builder):
    sc = bpy.context.scene
    ns["clear"]()
    for m in list(bpy.data.materials):                       # świeża paleta dla każdego modelu: wypiek przepina węzły materiałów na stałe
        bpy.data.materials.remove(m)
    P = ns["P"] = ns["palette"]()
    builder(P)
    dg = bpy.context.evaluated_depsgraph_get()
    dg.update()
    # wszystkie części (siatki z modyfikatorami, krzywe) → jedna siatka
    parts = []
    for ob in ns["OBJS"]:
        me = bpy.data.meshes.new_from_object(ob.evaluated_get(dg), preserve_all_data_layers=True, depsgraph=dg)
        me.transform(ob.matrix_world)
        new = bpy.data.objects.new(ob.name + "_m", me)
        sc.collection.objects.link(new)
        parts.append(new)
    if not parts:
        return None
    bpy.ops.object.select_all(action="DESELECT")
    for p in parts:
        p.select_set(True)
    bpy.context.view_layer.objects.active = parts[0]
    if len(parts) > 1:
        bpy.ops.object.join()
    obj = bpy.context.view_layer.objects.active
    obj.name = name
    ns["clear"]()
    me = obj.data
    vs = np.array([v.co[:] for v in me.vertices])
    lo, hi = vs.min(axis=0), vs.max(axis=0)
    me.transform(Matrix.Translation((-(lo[0] + hi[0]) * 0.5, 0.0, -lo[2])))      # stopy w z = 0, środek szerokości w x = 0 (jak ramka sprite'a)
    for p in me.polygons:
        p.use_smooth = True
    # rozwinięcie UV
    bpy.ops.object.mode_set(mode="EDIT")
    bpy.ops.mesh.select_all(action="SELECT")
    bpy.ops.uv.smart_project(angle_limit=math.radians(66.0), island_margin=0.012)
    bpy.ops.object.mode_set(mode="OBJECT")
    size = TEX * 2 if name in BIG else TEX
    mats = [m for m in me.materials if m is not None]
    set_pass = ns["set_pass"]
    # kolor
    alb = bake_image(name + "_alb", size=size)
    for m in mats:
        set_pass(m, "alb")
    bake_pass(obj, alb, "EMIT")
    # okluzja
    ao = bake_image(name + "_ao", "Non-Color", (1, 1, 1, 1), size)
    for m in mats:
        set_pass(m, "ao")
    bake_pass(obj, ao, "AO")
    # chropowatość / metal jako stałe na materiał
    rm = bake_image(name + "_rm", "Non-Color", size=size)
    emit_any = False
    for m in mats:
        nt = m.node_tree
        pas = nt.nodes[m["pass_nodes"]["pas"]]
        for l in list(nt.links):
            if l.to_node == pas:
                nt.links.remove(l)
        pas.inputs["Color"].default_value = (1.0, float(m.get("rough", 0.6)), float(m.get("metal", 0.0)), 1.0)
        emit_any = emit_any or bool(m.get("emits", False))
    bake_pass(obj, rm, "EMIT")
    # emisja (diody, ekrany, żarówka)
    emi = None
    if emit_any:
        emi = bake_image(name + "_emi", size=size)
        for m in mats:
            set_pass(m, "emi")
        bake_pass(obj, emi, "EMIT")
    # normalne w przestrzeni stycznej: tymczasowy Principled z wyjściem węzła Bump
    nrm = bake_image(name + "_nrm", "Non-Color", (0.5, 0.5, 1, 1), size)
    for m in mats:
        nt = m.node_tree
        bsdf = nt.nodes.new("ShaderNodeBsdfPrincipled")
        bump = next((n for n in nt.nodes if n.type == "BUMP"), None)
        if bump is not None:
            nt.links.new(bump.outputs["Normal"], bsdf.inputs["Normal"])
        out = next(n for n in nt.nodes if n.type == "OUTPUT_MATERIAL")
        nt.links.new(bsdf.outputs["BSDF"], out.inputs["Surface"])
    bake_pass(obj, nrm, "NORMAL")
    # ORM = (AO, rough, metal); okluzja także lekko w kolorze (styki części ciemniejsze)
    n = size * size
    a_ao = np.array(ao.pixels[:]).reshape(n, 4)
    a_rm = np.array(rm.pixels[:]).reshape(n, 4)
    a_alb = np.array(alb.pixels[:]).reshape(n, 4)
    occ = np.clip(a_ao[:, 0], 0.0, 1.0)
    a_alb[:, :3] *= (0.55 + 0.45 * occ)[:, None]
    alb.pixels[:] = a_alb.reshape(-1).tolist()
    orm = bake_image(name + "_orm", "Non-Color", size=size)
    a_orm = np.ones((n, 4))
    a_orm[:, 0] = occ
    a_orm[:, 1] = a_rm[:, 1]
    a_orm[:, 2] = a_rm[:, 2]
    orm.pixels[:] = a_orm.reshape(-1).tolist()
    # materiał wynikowy
    fm = bpy.data.materials.new(name)
    fm.use_nodes = True
    nt = fm.node_tree
    bsdf = next(nd for nd in nt.nodes if nd.type == "BSDF_PRINCIPLED")

    def tex(img):
        t = nt.nodes.new("ShaderNodeTexImage")
        t.image = img
        return t
    nt.links.new(tex(alb).outputs["Color"], bsdf.inputs["Base Color"])
    sep = nt.nodes.new("ShaderNodeSeparateColor")
    nt.links.new(tex(orm).outputs["Color"], sep.inputs["Color"])
    nt.links.new(sep.outputs["Green"], bsdf.inputs["Roughness"])
    nt.links.new(sep.outputs["Blue"], bsdf.inputs["Metallic"])
    nm = nt.nodes.new("ShaderNodeNormalMap")
    nt.links.new(tex(nrm).outputs["Color"], nm.inputs["Color"])
    nt.links.new(nm.outputs["Normal"], bsdf.inputs["Normal"])
    if emi is not None:
        nt.links.new(tex(emi).outputs["Color"], bsdf.inputs["Emission Color"])
        bsdf.inputs["Emission Strength"].default_value = 1.0
    me.materials.clear()
    me.materials.append(fm)
    for p in me.polygons:
        p.material_index = 0
    export_glb(obj, name)
    bpy.data.objects.remove(obj, do_unlink=True)
    for img in (alb, ao, rm, nrm, orm) + ((emi,) if emi is not None else ()):
        bpy.data.images.remove(img)
    return True


# ------------------------------------------------------------------ modele z Tripo

def reshape_handcar(obj):
    """Korpus drezyny z Tripo → kształt, którego wymaga gra (`handcar.gd`): bez własnych kół (koła i dźwignia to osobne, animowane modele),
    pokład o grubości 3,35 px (góra pokładu = stopy graczy, 5,35 px nad torem przy korpusie 2 px nad torem), słup latarni skrócony przez
    usunięcie środkowego odcinka pręta (latarnia zostaje nieściśnięta). Liczby to ułamki wysokości modelu źródłowego (pomiar przekrojów)."""
    import bmesh
    me = obj.data
    vs = np.array([v.co[:] for v in me.vertices])
    lo, hi = vs.min(axis=0), vs.max(axis=0)
    H = hi[2] - lo[2]
    px = 92.4 / (hi[0] - lo[0])                               # pikseli świata na jednostkę modelu (szerokość pokładu jak sprite)
    z_cut = lo[2] + 0.111 * H                                 # poniżej: koła, osie, belka ramy i wsporniki resorów (nadkola)
    z_deck = lo[2] + 0.167 * H                                # góra pokładu
    z_p0, z_p1 = lo[2] + 0.333 * H, lo[2] + 0.733 * H         # usuwany odcinek pręta latarni
    bm = bmesh.new()
    bm.from_mesh(me)
    bmesh.ops.delete(bm, geom=[v for v in bm.verts if v.co.z < z_cut], context="VERTS")
    z_bot = lo[2] + 0.1155 * H                                # spód desek pokładu: strzępy ramy tuż pod nim spłaszczamy do tej płaszczyzny
    xc, xh = (lo[0] + hi[0]) * 0.5, (hi[0] - lo[0]) * 0.5
    top = [v.co.x for v in bm.verts if z_deck - 0.012 * H < v.co.z <= z_deck]          # zasięg desek pokładu w x
    x_a, x_b = min(top) - 0.004 * xh, max(top) + 0.004 * xh
    bmesh.ops.delete(bm, geom=[v for v in bm.verts if v.co.z < z_deck and not (x_a <= v.co.x <= x_b)], context="VERTS")      # zderzaki za końcami pokładu
    for v in bm.verts:
        if v.co.z < z_bot:
            v.co.z = z_bot
    z_cut = z_bot
    deck_k = 3.35 / ((z_deck - z_cut) * px)
    for v in bm.verts:
        z = v.co.z
        if z <= z_deck:
            nz = (z - z_cut) * deck_k
        else:
            zz = min(z, z_p0) + max(z - z_p1, 0.0)             # pręt między z_p0 a z_p1 zapada się do z_p0
            nz = (z_deck - z_cut) * deck_k + (zz - z_deck)
        v.co.z = nz
        v.co.y *= 0.62                                         # płytszy pokład (ok. 14 px)
    bm.to_mesh(me)
    bm.free()
    me.update()


def _join(meshes):
    bpy.ops.object.select_all(action="DESELECT")
    for o in meshes:
        o.select_set(True)
    bpy.context.view_layer.objects.active = meshes[0]
    if len(meshes) > 1:
        bpy.ops.object.join()
    obj = bpy.context.view_layer.objects.active
    bpy.ops.object.parent_clear(type="CLEAR_KEEP_TRANSFORM")
    bpy.ops.object.transform_apply(location=True, rotation=True, scale=True)
    return obj


def _bounds(obj):
    vs = np.array([v.co[:] for v in obj.data.vertices])
    return vs.min(axis=0), vs.max(axis=0)


def _level_matrix(me):
    """Obrót kładący bryłę płasko: osie główne siatki (PCA wierzchołków) → najdłuższa na X, najkrótsza na Z (zwrot w górę jak w źródle)."""
    vs = np.array([v.co[:] for v in me.vertices])
    w, v = np.linalg.eigh(np.cov((vs - vs.mean(axis=0)).T))
    small, large = v[:, 0], v[:, 2]
    if small[2] < 0:
        small = -small
    if large[0] < 0:
        large = -large
    mid = np.cross(small, large)
    return Matrix((tuple(large) + (0.0,), tuple(mid) + (0.0,), tuple(small) + (0.0,), (0.0, 0.0, 0.0, 1.0)))


def build_tripo(name, fname, cam, width_wp, faces, height_wp=None, stretch=False, depth_wp=None):
    # fname może być listą plików: kolejne bryły stoją na poprzedniej (np. radio na biurku), środkiem w osi X, przy tylnej krawędzi
    srcs = [os.path.join(TRIPO, f) for f in (fname if isinstance(fname, (list, tuple)) else [fname])]
    if not all(os.path.exists(s) for s in srcs):
        print("SKIP", name, "(brak", fname, ")")
        return
    bpy.ops.wm.read_factory_settings(use_empty=True)
    parts = []
    for src in srcs:
        before = set(bpy.data.objects)
        bpy.ops.import_scene.gltf(filepath=src)
        part = _join([o for o in bpy.data.objects if o not in before and o.type == "MESH"])
        if parts:
            lo0, hi0 = _bounds(parts[-1])
            lo, hi = _bounds(part)
            part.data.transform(Matrix.Translation(((lo0[0] + hi0[0] - lo[0] - hi[0]) * 0.5,
                                                    hi0[1] - hi[1] - 0.08 * (hi0[1] - lo0[1]), hi0[2] - lo[2])))
        parts.append(part)
    obj = _join(parts)
    me = obj.data
    if name in LEVEL:
        me.transform(_level_matrix(me))
        me.transform(Matrix.Rotation(math.radians(LEVEL[name]), 4, "Z"))
    # strona, z której patrzy wypiek 2D, ma trafić na −Y (ku kamerze gry)
    rot = {"-Y": 0.0, "+Y": 180.0, "+X": -90.0, "-X": 90.0}[cam]
    me.transform(Matrix.Rotation(math.radians(rot), 4, "Z"))
    if name == "handcar":
        reshape_handcar(obj)
    if name == "walkway_plank":                                  # bez nóg: zostają deski i belki nośne (kładka wisi na słupach mapy)
        import bmesh
        vz = np.array([v.co.z for v in me.vertices])
        zc = vz.min() + 0.45 * (vz.max() - vz.min())
        bm = bmesh.new()
        bm.from_mesh(me)
        bmesh.ops.delete(bm, geom=[v for v in bm.verts if v.co.z < zc], context="VERTS")
        bm.to_mesh(me)
        bm.free()
        me.update()
    vs = np.array([v.co[:] for v in me.vertices])
    lo, hi = vs.min(axis=0), vs.max(axis=0)
    k = width_wp / max(hi[0] - lo[0], 1e-6)
    if height_wp is not None:                                    # mieści się w ramce: ogranicza też wysokość
        k = min(k, height_wp / max(hi[2] - lo[2], 1e-6))
    me.transform(Matrix.Translation((-(lo[0] + hi[0]) * 0.5, -(lo[1] + hi[1]) * 0.5, -lo[2])))
    if stretch and height_wp is not None:
        kx = width_wp / max(hi[0] - lo[0], 1e-6)
        kz = height_wp / max(hi[2] - lo[2], 1e-6)
        ky = min(kx, kz)
        if depth_wp is not None:                                 # płaskie bryły (tablice): ograniczona głębokość
            ky = min(ky, depth_wp / max(hi[1] - lo[1], 1e-6))
        me.transform(Matrix.Diagonal((kx, ky, kz, 1.0)))
    else:
        me.transform(Matrix.Scale(k, 4))
    if len(me.polygons) > faces:
        # import glTF zostawia wierzchołki rozcięte na szwach UV (Meshy: tysiące wysp) — bez zszycia upraszczanie rwie siatkę na strzępy;
        # UV siedzą w narożnikach ścian, więc zszycie ich nie rusza, a cieniowanie liczymy potem od nowa (gładkie do 35°)
        import bmesh
        bm = bmesh.new()
        bm.from_mesh(me)
        bmesh.ops.remove_doubles(bm, verts=bm.verts, dist=1e-4)
        bm.to_mesh(me)
        bm.free()
        if me.has_custom_normals:
            bpy.context.view_layer.objects.active = obj
            bpy.ops.mesh.customdata_custom_splitnormals_clear()
        dec = obj.modifiers.new("dec", "DECIMATE")
        dec.ratio = faces / float(len(me.polygons))
        bpy.ops.object.modifier_apply(modifier="dec")
        bpy.ops.object.shade_smooth_by_angle(angle=math.radians(35.0))
    for m in bpy.data.materials:                                 # mapy normalnych z Tripo są ostre — w bliskim świetle latarki dawały „pogniecioną” powierzchnię
        if m.node_tree:
            for nd in m.node_tree.nodes:
                if nd.type == "NORMAL_MAP":
                    nd.inputs["Strength"].default_value = 0.55
    for img in bpy.data.images:
        lim = 2048 if name.startswith("ph_pine") or name in STATION_2K or name in BENCH_2K else TEX   # sosna pierwszego planu: kora 2K i atlas igliwia 2048 (kafle 680 px)
        if name.startswith(("tree_pine", "tree_spruce")) and "needles" not in img.name:
            lim = 512                                               # las w głębi: pień ma kilka pikseli szerokości, atlas igliwia zostaje 1024
        if img.size[0] > lim:
            img.scale(lim, lim)
    if name in ALBEDO_GAIN:
        done = set()
        for m in bpy.data.materials:
            bsdf = next((nd for nd in m.node_tree.nodes if nd.type == "BSDF_PRINCIPLED"), None) if m.node_tree else None
            src = bsdf.inputs["Base Color"].links[0].from_node if bsdf is not None and bsdf.inputs["Base Color"].links else None
            img = getattr(src, "image", None)
            if img is None or img.name in done:
                continue
            done.add(img.name)
            px = np.array(img.pixels[:], dtype=np.float32).reshape(-1, 4)
            px[:, :3] *= ALBEDO_GAIN[name]                              # piksele obrazu sRGB Blender trzyma liniowo
            img.pixels[:] = px.reshape(-1)
            img.pack()
            print("ALBEDO", name, img.name, ALBEDO_GAIN[name])
    if name in ROUGH_FLOOR:
        lo = ROUGH_FLOOR[name]
        done = set()
        for m in bpy.data.materials:
            if not m.node_tree:
                continue
            for bsdf in (nd for nd in m.node_tree.nodes if nd.type == "BSDF_PRINCIPLED"):
                inp = bsdf.inputs["Roughness"]
                if not inp.links:
                    inp.default_value = lo + inp.default_value * (1.0 - lo)
                    continue
                sep = inp.links[0].from_node                     # glTF: obraz → Separate Color (Green) → Roughness
                tex = sep.inputs[0].links[0].from_node if sep.inputs and sep.inputs[0].links else sep
                img = getattr(tex, "image", None)
                if img is None or img.name in done:
                    continue
                done.add(img.name)
                w, h = img.size
                px = np.array(img.pixels[:], dtype=np.float32).reshape(-1, 4)
                r0 = float(np.median(px[:, 1]))
                px[:, 1] = lo + px[:, 1] * (1.0 - lo)
                img.pixels[:] = px.reshape(-1)
                img.pack()
                print("ROUGH", name, img.name, "%.2f -> %.2f" % (r0, float(np.median(px[:, 1]))))
    if name in EMISSIVE:
        for m in bpy.data.materials:
            if not m.node_tree:
                continue
            bsdf = next((nd for nd in m.node_tree.nodes if nd.type == "BSDF_PRINCIPLED"), None)
            if bsdf is None or not bsdf.inputs["Base Color"].links:
                continue
            src_img = bsdf.inputs["Base Color"].links[0].from_node.image
            w, h = src_img.size
            px = np.array(src_img.pixels[:]).reshape(h * w, 4)
            rgb = px[:, :3]
            v = rgb.max(axis=1)
            sat = (v - rgb.min(axis=1)) / np.maximum(v, 1e-6)
            if EMISSIVE[name] == "bulb":
                mask = (v > 0.72) & (sat < 0.3)
            elif EMISSIVE[name] == "screen":                         # luminofor: zieleń wyraźnie ponad czerwienią i błękitem (oliwka ma r ≈ g)
                mask = (rgb[:, 1] > 0.18) & (rgb[:, 1] > rgb[:, 0] * 1.6) & (rgb[:, 1] > rgb[:, 2] * 1.5)
            else:
                mask = (v > 0.55) & (sat > 0.62) & ~((rgb[:, 1] > rgb[:, 2] * 1.1) & (rgb[:, 0] > rgb[:, 2] * 1.1) & (sat < 0.8))     # bez żółci i oliwki
            out = np.zeros_like(px)
            out[:, 3] = 1.0
            out[mask, :3] = rgb[mask]
            emi = bpy.data.images.new(name + "_emi", w, h, alpha=False)
            emi.pixels[:] = out.reshape(-1).tolist()
            emi.pack()
            t = m.node_tree.nodes.new("ShaderNodeTexImage")
            t.image = emi
            m.node_tree.links.new(t.outputs["Color"], bsdf.inputs["Emission Color"])
            bsdf.inputs["Emission Strength"].default_value = 1.0
            print("EMI", name, int(mask.sum()), "px")
    if name in SIDE_STENCIL:
        obj = side_stencil(obj, *SIDE_STENCIL[name])
    export_glb(obj, name)


def side_stencil(obj, text, rgb):
    """Napis szablonem na prawym boku bryły (+X — strona widoczna na renderach kart `bake_items.gd` i na blacie ławy): punkt na powierzchni
    z promienia od środka bryły, tekst na płasko w płaszczyźnie YZ czołem w +X, lekko wytłoczony, z własnym materiałem; łączony z bryłą."""
    lo, hi = _bounds(obj)
    zc = lo[2] + (hi[2] - lo[2]) * 0.4
    depth = hi[1] - lo[1]
    x = -1e9                                                    # bok bywa wypukły: najdalszy punkt powierzchni na długości napisu
    for t in np.linspace(-0.3, 0.3, 9):
        for dz in (-0.04, 0.0, 0.04):
            hit, loc, _n, _i = obj.ray_cast(Vector((hi[0] + 1.0, t * depth, zc + dz * (hi[2] - lo[2]))), Vector((-1.0, 0.0, 0.0)))
            if hit:
                x = max(x, loc.x)
    x = x if x > -1e8 else hi[0]
    cu = bpy.data.curves.new("stencil", "FONT")
    cu.body = text
    cu.size = 0.5 * depth / (0.62 * len(text))                          # napis na ok. połowę głębokości boku — z dala od zaokrąglonych krawędzi
    cu.align_x = "CENTER"
    cu.align_y = "CENTER"
    cu.extrude = 0.02
    txt = bpy.data.objects.new("stencil", cu)
    bpy.context.scene.collection.objects.link(txt)
    txt.location = (x + 0.035, 0.0, zc)
    txt.rotation_euler = (math.radians(90), 0.0, math.radians(90))     # płaszczyzna YZ, czołem w +X, czytany od lewej do prawej
    m = bpy.data.materials.new("stencil_" + text)
    m.use_nodes = True
    bsdf = next(nd for nd in m.node_tree.nodes if nd.type == "BSDF_PRINCIPLED")
    bsdf.inputs["Base Color"].default_value = (*rgb, 1.0)
    bsdf.inputs["Roughness"].default_value = 0.75
    cu.materials.append(m)
    bpy.ops.object.select_all(action="DESELECT")
    txt.select_set(True)
    bpy.context.view_layer.objects.active = txt
    bpy.ops.object.convert(target="MESH")
    txt = bpy.context.view_layer.objects.active
    return _join([obj, txt])


def main():
    procs = None
    for name, spec in TRIPO_MODELS.items():
        if want(name):
            build_tripo(name, *spec)
    bpy.ops.wm.read_factory_settings(use_empty=True)
    sc = bpy.context.scene
    sc.render.engine = "CYCLES"
    sc.cycles.device = "CPU"
    sc.render.bake.use_selected_to_active = False
    sc.world = bpy.data.worlds.new("w")
    procs = load_proc()
    procs["P"] = procs["palette"]()
    for name, (builder, _ppw) in procs["MODELS"].items():
        if name in TRIPO_MODELS or not want(name):
            continue
        try:
            build_proc(procs, name, builder)
        except Exception as e:                                   # jeden zepsuty model nie zatrzymuje reszty
            import traceback
            traceback.print_exc()
            print("FAIL", name, e)
    print("DONE-ITEMS3D")


main()
