---
name: blender
description: Praca z Blenderem 5.2.5 LTS w trybie headless (`bpy`) dla pipeline'u 3D Dead Air '87 — przygotowanie i eksport modeli `.glb` (postacie MPFB/Tripo, wrogowie Meshy/TRELLIS, bronie, rekwizyty, pre-fraktura, meble, animacje 3D) oraz post-processing pod Godota (`tex_vram.py`, `glb_glove_weights.py`). Użyj przy tworzeniu, modyfikacji, riggowaniu, decymacji, wypiekaniu lub eksporcie assetów 3D.
---

# Blender 5.2.5 LTS — pipeline 3D pod Godota

Dead Air '87 renderuje świat **wyłącznie w 3D** (`view3d.gd`; nie generuj już nowych sprite sheetów 2D pixel-art). Brak serwera MCP/pluginu do Blendera — cała praca idzie przez powtarzalne skrypty Pythona (`bpy`) uruchamiane w tle.

Gotowe generatory projektu i ich opcje CLI: zob. [references/tools.md](references/tools.md).

## Uruchamianie (Windows / Git Bash / PowerShell)

- **Git Bash** (wrapper `~/.local/bin/blender` → `blender.exe`):
  ```bash
  blender -b --factory-startup -P prototype/tools/skrypt.py -- --arg1 x
  ```
- **PowerShell** (`~/.local/bin/blender` to skrypt `#!/bin/sh` i nie zadziała bezpośrednio):
  ```powershell
  & "C:\Program Files\Blender Foundation\Blender 5.2\blender.exe" -b --factory-startup -P prototype/tools/skrypt.py -- --arg1 x
  ```
- **Ważny wyjątek — postacie MPFB (`char_mpfb.py`, `cloth_garments.py`, `hang_garments.py`):** uruchamiaj **BEZ `--factory-startup`**, ponieważ musi być dostępny zainstalowany dodatek `bl_ext.user_default.mpfb`:
  ```bash
  blender -b -P prototype/tools/char_mpfb.py -- ...
  ```
- Własne argumenty czytaj po `--`: `argv = sys.argv[sys.argv.index("--") + 1:]`.
- Przy `--factory-startup` domyślna scena (kostka, kamera, światło) nadal istnieje — czyść ją na starcie: `bpy.ops.wm.read_factory_settings(use_empty=True)`.
- Zawsze sprawdzaj kod wyjścia i szukaj `Error:` / `Traceback` w logu. Skrypty trzymaj w `prototype/tools/` z polskim docstringiem i przykładem uruchomienia w nagłówku.

## Pułapki Blendera 5.x

- **Silniki renderu:** EEVEE ma ID **`BLENDER_EEVEE`** (nie `BLENDER_EEVEE_NEXT`). W `--factory-startup` Cycles może wymagać włączenia: `bpy.ops.preferences.addon_enable(module="cycles")`, potem `scene.render.engine = 'CYCLES'`, `scene.cycles.device = 'CPU'` (do wypieku tekstur PBR w `prep_items3d.py` itp.).
- **API danych zamiast `bpy.ops`:** preferuj `bpy.data.objects.new`, `bpy.data.meshes.new`, `mesh.from_pydata`, `bmesh`. Gdy musisz użyć operatora w tle: `with bpy.context.temp_override(...)`.
- Zaznaczenie i aktywny obiekt: `obj.select_set(True)`, `bpy.context.view_layer.objects.active = obj`.
- Nie zgaduj nazw właściwości z Blendera 2.x/3.x — sprawdzaj `dir(...)` / `bpy.types.X.bl_rna.properties` w tym samym uruchomieniu.

## Konwencje assetów 3D projektu

- **Źródła i LFS:** ciężkie źródła (`.glb` z Tripo/Meshy/TRELLIS, `.blend`, tekstury) trzymaj w `art_src/` (`*.glb` i `art_src/animations/combat.blend` idą przez Git LFS — patrz `.gitattributes`). Gotowe pliki gry trafiają do `prototype/art/{char3d,enemy3d,items3d,world3d}/`.
- **Jednostki i osie:** metry, Blender Z w górę → glTF eksporter z domyślnym `export_yup=True` konwertuje na Y w górę w Godocie.
  - **Postacie (`char3d/`):** wysokość ~`1.8 m` (IK liczone w metrach), szkielet Mixamo, metaliczność zerowana w grze/eksporcie, usunięte śmieciowe siatki bez wag (`len(o.vertex_groups) == 0`).
  - **Wrogowie (`enemy3d/`):** przodem do `+X`, stopy na `z = 0`, maks. 4 wagi na wierzchołek (`enemy_mesh_repair.py`). Przy decymacji modeli z atlasem TRELLIS/Meshy używaj `--uvkeep` (szanuje granice wysp UV).
  - **Bronie (`char3d/gun_*.glb`):** lufa w `+X`, góra w `+Z`, origin w chwycie tylnej dłoni + plik towarzyszący `<nazwa>.json` (`hands`, `length`, `rear`, `fore`, `muzzle` w metrach).
- **Budżety:** decymuj `DECIMATE` **przed** modyfikatorem `Armature` (na geometrii spoczynkowej), skaluj tekstury (`--tex`, typowo 512–2048 px) i pakuj jako JPEG (`export_image_format="JPEG"`, jakość ~90) tam, gdzie nie ma alfy.

## Eksport GLB — statyczne vs rigowane (krytyczna różnica!)

- **Modele rigowane (postacie, wrogowie, animacje) — `export_apply=False`:**
  ```python
  bpy.ops.export_scene.gltf(
      filepath=dst, export_format="GLB",
      export_image_format="JPEG", export_jpeg_quality=90,
      export_animations=keep_anim, export_apply=False,
  )
  ```
  Zastosowanie modyfikatorów (`export_apply=True`) na siatce z `Armature` psuje skinning!
- **Modele statyczne (rekwizyty, meble, pre-fraktura, elementy pierwszego planu) — `export_apply=True`:** wcześniej zastosuj skalę `bpy.ops.object.transform_apply(scale=True)` (wszystkie skale `1.0`).
- Nazwy kości, węzłów i akcji bez spacji; osobne klipy jako osobne akcje/tory NLA.

## Obowiązkowa checklista po wygenerowaniu GLB (wymagana przez CI!)

Po zapisaniu nowego lub przebudowanego modelu do `prototype/art/*3d/`:
1. **Jeśli zmieniłeś postać MPFB (`art/char3d/mpfb/*.glb`):**
   ```bash
   python prototype/tools/glb_glove_weights.py prototype/art/char3d/mpfb/*.glb --check
   python prototype/tools/glb_mouth.py prototype/art/char3d/mpfb/*.glb --check
   ```
   (bez `--check` pierwsze naprawia wagi rękawic w miejscu, drugie wycina usta z zębami i językiem).
2. **Podwójny import z kompresją VRAM** (bez tego CI obleje `tex_vram.py --check`, a VRAM wzrośnie ~4×):
   ```bash
   godot --headless --path prototype --import
   python prototype/tools/tex_vram.py
   godot --headless --path prototype --import
   python prototype/tools/tex_vram.py --check
   ```
3. **Dane skóry** (wróg, postać gracza, klip z `art/char3d/anim/`; po imporcie, bo liczą się z zaimportowanej siatki):
   ```bash
   godot --headless --path prototype -s tools/bake_model_data.gd
   ```
   Zacommituj zmienione `*_data.res` razem z GLB. Bez tego gra liczy te dane od nowa przy każdym wczytaniu, a CI obleje `test_model_data.gd`.
   Rzeźnik po zmianie szkieletu albo kształtu ciała: najpierw `bake_enemy_hull.gd`.
4. **Weryfikacja w Godocie** (dobierz do kategorii modelu):
   - wrogowie: `godot --headless --path prototype -s tools/audit_enemy_assets.gd`, `test_enemy_motion.gd`, `test_proportions.gd`, `clip_audit.gd -- --check`,
   - postacie/animacje: `test_proportions.gd`, `test_twist_bones.gd`, `test_combat_motion.gd`, `test_foot_slip.gd`,
   - broń: `test_aim_points.gd`, `test_weapon_grips.gd`,
   - podgląd wizualny: sprawdź wyrenderowany PNG narzędziem `read_file` lub odpowiednim `tools/shot_*.gd` (z `override.cfg` QA — zob. skill `gameon-qa`).

Źródła: [Blender Python API](https://docs.blender.org/api/current/), [Blender CLI](https://docs.blender.org/manual/en/latest/advanced/command_line/index.html), [Godot 4.7: Importing 3D scenes](https://docs.godotengine.org/en/4.7/tutorials/assets_pipeline/importing_3d_scenes/index.html).
