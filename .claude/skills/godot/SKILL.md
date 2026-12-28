---
name: godot
description: Wiedza o Godot 4.7.2 (Forward+, GDScript 2, symulacja 2D z widokiem 3D `view3d.gd`, multiplayer ENet + GodotSteam 4.24, UI/lokalizacja `ui.csv`, audio, eksport `export_build.sh`, testy headless) i konwencje Dead Air '87. Użyj przy pisaniu lub zmianie skryptów `.gd`, scen `.tscn`, shaderów `.gdshader`, `project.godot`, tłumaczeń `ui.csv`, debugowaniu oraz eksporcie gry.
---

# Godot 4.7.2 — Dead Air '87

Projekt: `prototype/` (Godot **4.7.2**, renderer **Forward+** z fallbackiem OpenGL3 pod xvfb, GDScript, viewport `640×360` → okno `1280×720`, `canvas_items` + `keep`). Zawsze wywołuj z `--path prototype` (w PowerShell używaj `godot_console`, żeby widzieć `stdout`/`stderr`; w Git Bash działa `godot`).

## Zasady pracy

1. **Nie zgaduj API.** Sprawdź w `docs.godotengine.org/en/4.7/classes/class_<nazwa>.html` albo przez `grep` w `prototype/scripts/`.
2. **Tylko 3D dla świata.** Symulacja (fizyka kafli, AI, sieć) jest 2D, ale obraz świata jest wyłącznie 3D (`view3d.gd`). Nie dodawaj `_draw()`, `Sprite2D`, `CPUParticles2D` ani `PointLight2D` nałożonych na scenę 3D — wyjątek to interfejs (HUD, menu, celownik, etykiety i paski nad postaciami). Jedyny wyjątek symulacji 2D: strzelnica FPP (`scripts/range3d/`, analityczne przecięcia promienia z bryłami, ten sam `weapon_controller.gd`).
3. **Po każdej zmianie `.gd` sprawdź parser headless** (hook `.claude/hooks/gd-check.sh` robi to automatycznie po `Edit|Write`):
   ```bash
   godot --headless --path prototype --quit-after 2 2>&1 | grep -a -E "SCRIPT ERROR|Parse Error|Compile Error|Failed to load script" | head
   ```
4. **Nowy plik `.gd` → powstaje `.gd.uid`.** Commituj oba; przy usuwaniu/przenoszeniu skryptu usuń lub przenieś `.uid`. `.godot/` i `build/` są w `.gitignore`.
5. **Nowe/zmienione zasoby (`.glb`, tekstury 3D, `ui.csv`, audio):** uruchom `godot --headless --path prototype --import`. Dla modeli i tekstur w `art/*3d/` dodatkowo obowiązuje kompresja VRAM: `--import` → `python tools/tex_vram.py` → `--import` (CI sprawdza `tex_vram.py --check`).
6. **Komendy bez `--headless` otwierają okno i zapisują profil gracza** — uruchamiaj je wyłącznie z tymczasowym `prototype/override.cfg` QA (`custom_user_dir_name` inne niż `DeadAir87`, usuń po pracy; szczegóły w skillu `gameon-qa`).
7. **Buduj węzły w kodzie**, nie ręcznie w `.tscn` (`config_version=5`, 4.6+ nie ma `load_steps` i dodaje unikalne ID — nie „sprzątaj” diffów `.tscn`).

## GDScript 2 — konwencje projektu i zmiany 4.6/4.7

- **Typuj jawnie**, gdy prawa strona to `Variant` (nietypowany `Dictionary`, `get_node`, wynik `call`): użyj `var x: T = ...` albo `as T` zamiast `:=`. Dostępne typowane słowniki: `Dictionary[String, int]`.
- **Importy przez `preload`**, bez globalnych `class_name` (repo ma 0 `class_name`): `const Foo := preload("res://scripts/foo.gd")`. Kolejność w pliku: `extends`, doc-komentarz `##`, `const`, `signal`, `@export`, `var`, `@onready`, funkcje.
- Komentarze i doc-komentarze `##` **po polsku**; kod i identyfikatory **po angielsku**.
- Po `await` zawsze sprawdzaj `if not is_inside_tree(): return` lub `is_instance_valid(n)`.
- **Pułapki 4.7:**
  - zapis elementu `Packed*Array[i] = ...` **nie wywołuje** settera właściwości;
  - metoda dziedzicząca typ zwracany musi mieć jawny `return`;
  - `AudioStreamPlayer` ma domyślny `area_mask = 0` (nadpisania szyny przez `Area2D` wymagają jawnej maski);
  - `InputEvent.DEVICE_ID_MOUSE` / `DEVICE_ID_KEYBOARD` zamiast `0`;
  - `RichTextLabel.add_image()` przyjmuje szerokość/wysokość jako `float` i `width_unit`/`height_unit` (`ImageUnit`);
  - linie `draw_*` (w UI) nie mają już antyaliasingu „feather”.
- **Pułapki 4.6:** `AnimationPlayer.current_animation/assigned_animation/autoplay` oraz `Object.is_class()` używają `StringName` (`&"..."`); `FileAccess.get_as_text()` nie ma parametru `skip_cr`; `Control.grab_focus()` ma opcjonalny parametr.
- **Wydajność:** fizyka w `_physics_process(delta)`, wizualia/UI w `_process`; nie mnóż `CharacterBody2D.velocity` przez `delta` przed `move_and_slide()`; w gorących pętlach unikaj alokacji `Array`/`Dictionary`/`Callable` i używaj `distance_squared_to`.

## Widok 3D, Forward+ i strażnik shaderów

Szczegóły warstw, `shader_globals` i sieci: zob. [references/view3d-and-net.md](references/view3d-and-net.md). Najważniejsze reguły:
- **`test_pipeline_features.gd` pilnuje wariantów potoków Forward+.** Włączenie funkcji dodającej wariant każdemu materiałowi (SSS, TAA, FSR 2 / MetalFX, SDFGI, VoxelGI, LightmapGI, cienie 32-bit, `ReflectionProbe`, SSAO/SSIL/SSR, rozbieżne `msaa_3d` między `_vp_bg` i `_vp_fg`) **oblewa CI**, dopóki nie ma powodu w `ALLOW` po pomiarze wczytywania 1.1.
- W testach węzłów 3D bez okna używaj flagi `--view3dheadless`; pod xvfb wymuszaj `--rendering-driver opengl3`.
- Globalne uniformy shaderów (`project.godot` → `[shader_globals]`): `grime_ofs`, `weather_wet`, `weather_rain`, `weather_roof`, `weather_roof_info`.

## Symulacja 2D, mapy i fizyka

- Poziom w `level.gd` trzyma siatkę fizyki w `TileMapLayer` (`_solid`, `_back`; stary `TileMap` usunięty). Mapy leżą w `scripts/maps/<id>.gd` i są wpisane w `MAPS`/`CAMPAIGN` w `level.gd` — po zmianie mapy uruchom `--maptest`.
- Zmiana `monitoring` w `Area2D` lub `add_child` w callbackach fizyki zawsze przez `set_deferred` / `call_deferred`.
- Zapytania przestrzeni: `PhysicsDirectSpaceState2D.intersect_ray(PhysicsRayQueryParameters2D.create(a, b, mask))`; `RayCast2D` po zmianie celu w tej samej klatce wymaga `force_raycast_update()`.

## UI, lokalizacja, wejście i komunikaty

- **Rejestr akcji:** `scripts/actions.gd` (`DEFS`) + autoload `InputSetup`. Każdą nową akcję dopisz tam, a nazwy klawiszy w UI formatuj przez `Actions.key("id")` / `Actions.fmt("Hold [{interact}]")`, nigdy literałem.
- **Lokalizacja:** teksty UI w kodzie **po angielsku** + wiersz z kolumną `pl` w `prototype/translations/ui.csv`; sformatowane napisy przez `tr()`. Po edycji `ui.csv` uruchom `--import` (generuje `ui.pl.translation`) i `--uifittest` (sprawdza mieszczenie EN i PL).
- **Skalowanie HUD:** nie zakładaj sztywno `640×360` — `hud.gd` skaluje warstwę przez `UI_SCALE` (`0.56`) i liczy układ względem `size`; celownik używa `CROSS_SCALE` (`0.7`). Motyw: `ui_theme.gd`.
- **Komunikaty i telemetria:** powiadomienia gracza puszczaj przez autoload `Msg` (`messages.gd`), a zdarzenia rozgrywki przez `session_log.gd` (JSONL dla `tools/fun_report.py` i testów).
- **Statystyki w UI** (kodeks, bronie) licz z danych (`Enemy.KINDS`, `WeaponDef`), nie kopiuj liczb do tekstów.
- **Pauza:** solo pauzuje `get_tree().paused = true` (`PROCESS_MODE_WHEN_PAUSED` w menu); w co-opie świat biegnie dalej.

## Multiplayer, audio i zamykanie gry

- **Sieć (ENet port 8910 + GodotSteam 4.24 w `addons/godotsteam/`):** serwer rozstrzyga pociski, obrażenia i interakcje (`lag_comp.gd`), klient robi predykcję i interpolację obrazu (`view_pos()`). Zawsze waliduj `multiplayer.get_remote_sender_id()`. Nie dodawaj drugiego addonu `steam-multiplayer-peer`. Szczegóły: [references/view3d-and-net.md](references/view3d-and-net.md).
- **Audio:** szyny w `default_bus_layout.tres`, dźwięk po ścieżce A* (`sound_grid.gd`), pliki generowane przez `tools/bake_audio.py` (`audio/` w repo + lokalne nagrania `audio_licensed/` poza repo). Pętle muszą być w PCM (bez QOA — sprawdza `test_audio_loops.gd`). Szczegóły w skillu `audio-pipeline`.
- **Zamykanie gry:** zawsze przez `Audio.quit_game(code)` (nie gołe `SceneTree.quit()` w skryptach z aktywnym audio), żeby zwolnić playback i nie zostawiać wycieków `RID` (sprawdzają `test_shutdown.gd` i `shutdown_render_qa.gd`).

## Autoloady (`project.godot`)

Zanim dodasz nowy stan globalny, sprawdź istniejące 16 autoloadów:
`Characters`, `InputSetup`, `Settings`, `FpsOverlay`, `NoiseMgr`, `Audio`, `Feel`, `Arsenal`, `Scrap`, `Profile`, `Difficulty`, `Voice`, `LagComp`, `Director`, `Msg`, `CpuAwake`.

## Eksport i szybka weryfikacja

- **Eksport buildu zawsze przez skrypt** (nie gołym `godot --headless --export-release`):
  ```bash
  prototype/tools/export_build.sh Windows --both   # lub Linux; bez --both sama zwykła, --debug sama debug; --allow-synth bez audio_licensed/
  prototype/tools/package_build.sh Windows --both  # paczki ZIP dla testerów (te same przełączniki)
  ```
  Dlaczego: skrypt zapisuje `build_stamp.txt` (weryfikacja zgodności buildu w sieci), pilnuje obecności `audio_licensed/`, robi spis shaderów map (`pipe_book.json`, od 1.7.1125 — bez niego pierwsze wczytanie na nowym komputerze staje na sekundy), eksportuje z oknem (bo `--headless` po cichu pomija **Shader Baker**) i przywraca `project.godot` sprzed zapisu edytora (`HEADLESS_EXPORT=1` tylko w środowisku bez ekranu).
- **Zwykła i debug:** testerzy grają na zwykłej. Paczka debug (`build/<system>-debug/`, „debug” w nazwie ZIP-a i pod wersją w stopce menu) jest dla kogoś, komu gra sama się wyłącza: szablon release po odwołaniu do pustego obiektu (`null`) kończy proces bez słowa, a debug zapisuje w dzienniku `error` z plikiem i wierszem i gra dalej; po awarii samego silnika zostawia w logu ślad wywołań skryptu. Skrypty ma ok. 1,7 raza wolniejsze, więc płynność i sesje bez awarii liczą się tylko na zwykłej. Obie z jednego commita grają razem w sieci. Nie włączaj `always_track_call_stacks` w zwykłej: kosztuje 25–30% czasu skryptów, a przy awarii i tak nic nie wypisuje.
- Pełna mapa testów (`-s tools/test_*.gd`, flagi `--*test`, `test_weapons.sh`, `test_cabinets.sh`, `test_net_session.sh`) i procedury QA: skill `gameon-qa` oraz `prototype/TESTS.md`.
- Przy zmianie mechaniki zaktualizuj `README.md` / `GDD.md` / `WEAPONS.md`; PR zmieniający grę podbija `config/version` w `prototype/project.godot` i dopisuje wiersz w `CHANGELOG.md`.

Źródła: [Godot 4.7 classes](https://docs.godotengine.org/en/4.7/classes/index.html), [Upgrading 4.6 → 4.7](https://docs.godotengine.org/en/4.7/tutorials/migrating/upgrading_to_godot_4.7.html), [Reducing shader stutter](https://docs.godotengine.org/en/4.7/tutorials/performance/pipeline_compilations.html).
