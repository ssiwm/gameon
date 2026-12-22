# Katalog narzędzi Blender / 3D (`prototype/tools/`)

Referencja dla skilla `blender`. Zamiast pisać nowy skrypt `bpy` od zera, sprawdź poniższe generatory — edytuj źródło generatora, nie wynikowe `.glb` ani tekstury.

## Postacie gracza (`art/char3d/`)

| Skrypt | Co robi | Uruchomienie | Uwagi |
|---|---|---|---|
| `char_mpfb.py` | Generuje realistyczne postacie gracza z dodatku MPFB (szkielet Mixamo, stroje, wagi rękawic) | `blender -b -P prototype/tools/char_mpfb.py -- ...` | **Bez `--factory-startup`!** Po zmianie uruchom `glb_glove_weights.py --check` |
| `cloth_garments.py`, `hang_garments.py` | Dopasowanie i symulacja tkanin/ubrań MPFB | `blender -b -P prototype/tools/cloth_garments.py -- ...` | Wymaga MPFB (bez `--factory-startup`) |
| `prep_char3d.py`, `prep_char3d_all.py` | Czyści postać Tripo (Mixamo), normalizuje do 1,8 m, decymuje przed `Armature`, skaluje PBR i eksportuje GLB | `blender -b --factory-startup -P prototype/tools/prep_char3d.py -- SRC.glb DST.glb [--faces=12000] [--tex=2048]` | `export_apply=False`, JPEG 90 |
| `glb_glove_weights.py` | Naprawia / sprawdza błędne wagi rękawic MPFB bezpośrednio w buforze GLB | `python prototype/tools/glb_glove_weights.py prototype/art/char3d/mpfb/*.glb [--check]` | Sprawdzane w CI |
| `glb_mouth.py` | Usta postaci MPFB z odsłoniętą twarzą: szczelina warg, zęby, język i wnętrze w buforze GLB (`char_mpfb.py` woła je samo) | `python prototype/tools/glb_mouth.py prototype/art/char3d/mpfb/*.glb [--check]` | Wymaga numpy; w CI usta sprawdza `test_player_faces.gd` |
| `glb_twist_bones.py`, `glb_gear_springs.py` | Dodaje kości skrętu przedramion i łańcuchy sprężyn ekwipunku w GLB | `python prototype/tools/glb_twist_bones.py ...` | Testy: `test_twist_bones.gd`, `test_proportions.gd` |
| `fp_arms.py`, `fp_grip.py` | Ręce FPP i chwyt broni do strzelnicy (`art/char3d/fp/`) | `blender -b --factory-startup -P prototype/tools/fp_arms.py -- ...` | Tekstury w `fp/` dostają kompresję BC7 HQ w `tex_vram.py` |

## Animacje postaci (`art/char3d/anim/`)

| Skrypt | Co robi | Uruchomienie | Uwagi |
|---|---|---|---|
| `prep_anim3d.py` | Retargeting klipów (UE / Unity / Mixamo) na nasz szkielet Mixamo (`--list`, `--map`, `--step-sync`, `--keep-travel`) | `blender -b --factory-startup -P prototype/tools/prep_anim3d.py -- --from=PLIK.glb --map=Src:dst --step-sync` | Sam szkielet + klip, bez siatki |
| `bake_combat_anim.py` | Wypieka autorskie klipy walki TPP z `art_src/animations/combat.blend` | `blender -b --factory-startup -P prototype/tools/bake_combat_anim.py` | Test: `test_combat_motion.gd` |

## Wrogowie (`art/enemy3d/`)

| Skrypt | Co robi | Uruchomienie | Uwagi |
|---|---|---|---|
| `prep_enemy3d.py` | Główny pipeline wszystkich wrogów (Tripo/Meshy/TRELLIS, `--only=...`, `--uvkeep`, `--hero`, `--anim`) | `python prototype/tools/prep_enemy3d.py [--only=wolek,slepiec]` | Uruchamia Blendera w tle; sprawdza budżet trójkątów i tekstur per rodzaj |
| `rig_trellis.py` | Automatyczny rig 23 kości Mixamo (lub `--preset=crawler`, `--joints`, `--claws`, `--attach`) na statycznej siatce Meshy/TRELLIS | `blender -b --factory-startup -P prototype/tools/rig_trellis.py -- ...` | Wynik trafia do `art_src/enemies_f4/*_rig.glb` |
| `rig_secondary.py` | Dokłada kości wtórnego ruchu (łańcuchy Kapłana / Rzeźnika) | `blender -b --factory-startup -P prototype/tools/rig_secondary.py -- ...` | Test: `test_enemy_springs.gd` |
| `rig_lupacz.py` | Szkielet i zwijanie pancernej kuli Łupacza | `blender -b --factory-startup -P prototype/tools/rig_lupacz.py -- ...` | Test: `--enemytest`, `audit_enemy_assets.gd`, `test_enemy_surface.gd` (wagi podbrzusza i dłoni, szwy `Body` ≤ 1 mm: bliźniaki szwów UV z uśrednionymi wagami) |
| `enemy_hero_mesh.py`, `enemy_mesh_repair.py` | Moduły pomocnicze: odbudowa powierzchni hero (Wołek), spawanie szwów UV, normalizacja maks. 4 wag | importowane przez `prep_enemy3d.py` | Test: `test_enemy_surface.gd`, `audit_enemy_assets.gd` |

## Bronie (`art/char3d/gun_*.glb`)

| Skrypt | Co robi | Uruchomienie | Uwagi |
|---|---|---|---|
| `prep_gun3d.py` | Ustawia broń Tripo (`+X` lufa, `+Z` góra, origin = tylna dłoń), wypieka emisję (`--emit`) i zapisuje `<nazwa>.json` | `blender -b --factory-startup -P prototype/tools/prep_gun3d.py -- SRC.glb DST.glb LEN RFX RFZ FFX FFZ` | Testy: `test_aim_points.gd`, `test_weapon_grips.gd` |
| `gun_meshy.py`, `gun_proc.py`, `make_hud_models.py` | Modele broni z Meshy, proceduralne części broni i modele podglądu HUD | `blender -b --factory-startup -P prototype/tools/gun_proc.py -- ...` | Zbiorcze wrappery: `gun_meshy_all.sh`, `gun_parts_all.sh`, `gun_proc_all.sh` |

## Przedmioty, świat i destrukcja (`art/items3d/`, `art/world3d/`)

| Skrypt | Co robi | Uruchomienie | Uwagi |
|---|---|---|---|
| `prep_items3d.py` | Wypieka proceduralne bryły (Cycles → albedo/normal/ORM/emissive) i przygotowuje modele Tripo | `python prototype/tools/prep_items3d.py [--only=shelf,stash] [--tex=1024]` | Wrapper: `build_items.sh` |
| `handcar3d.py` | Drezyna z fazowanych brył: korpus z latarnią, dźwignia, koło (`handcar*.glb`); tekstury Poly Haven w metrach, wymiary z `handcar.gd` / `view3d.gd` | `blender -b --factory-startup -P prototype/tools/handcar3d.py -- [--only=body,lever,wheel] [--preview=KATALOG]` | Potem cykl importu + `tex_vram.py`; testy: `--ridetest`, `test_pump_pose.gd` |
| `fracture_gen.py`, `rubble_pile_gen.py` | Pre-fraktura Voronoi / ukośne drzazgi desek / bryły gruzu zawału (`bmesh.bisect_plane`, bez UV — triplanarny shader w grze) | `blender -b --factory-startup -P prototype/tools/fracture_gen.py -- ...` | Test: `--destructiontest` |
| `station_furniture.py`, `front_parts.py`, `pine_cards.py`, `mblock_bake.py`, `polyhaven_fetch.py` | Meble stanowisk kryjówki, rury/elementy pierwszego planu, karty igliwia sosen z Poly Haven, wypiek bloków | `blender -b --factory-startup -P prototype/tools/<skrypt>.py -- ...` | Testy: `test_front.gd`, `test_structures.gd` |

## Zewnętrzne generatory i tekstury PBR (poza Blenderem)

- `meshy_api.py`, `meshy_prop.py`, `tripo_gen.py`, `comfy_gen.py` — pobieranie/generowanie źródeł 3D do `art_src/`.
- `world_pbr_import.py`, `world_pbr_gen.py`, `world_decals_gen.py`, `world_forest_gen.py` — tekstury PBR i dekale do `prototype/art/world3d/` (po każdej zmianie uruchom `tex_vram.py` + `--import`).
