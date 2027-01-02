---
name: gameon-qa
description: Dobór testów headless i sieciowych Dead Air '87, bezpieczne zrzuty 3D w oknie (`override.cfg` QA), weryfikacja CI oraz checklista PR (Gate 0, `config/version`, `CHANGELOG.md`, `TESTS.md`, `tex_vram.py`). Użyj przed commitem/PR-em, przy debugowaniu regresji, uruchamianiu testów lub robieniu zrzutów ekranu `shot_*.gd`.
---

# QA, testy i checklista PR — Dead Air '87 (`gameon`)

Wszystkie komendy uruchamiaj z korzenia repo `gameon/` (każdy test kończy się linią `PASS` / `FAIL`). Pełny spis i szczegółowy zakres testów: `prototype/TESTS.md` oraz `.github/workflows/tests.yml`.

## 1. Mapa zmian → które testy uruchomić

| Zmieniony obszar | Obowiązkowe testy |
|---|---|
| **Mapy** (`scripts/maps/*.gd`, `level.gd`, `nav.gd`) | `--maptest --autoquit=4`, `test_structures.gd`, `test_niches.gd`, `test_steps.gd`, `test_front.gd`, `test_headroom.gd`, `clip_audit.gd -- --check` (dla 1.1 też `test_watchtower.gd`, dla 1.2 `test_arena_gate.gd`, dla hubu `test_hub_camera.gd`) |
| **Widok 3D, shadery, materiały, światła** (`view3d.gd` i części `view3d_*.gd`, `level3d.gd` i jej moduły `timber3d.gd` / `deck3d.gd` / `liquid3d.gd` / `wetland3d.gd` / `decal3d.gd` / `rockmat3d.gd` / `shell3d.gd` / `forest3d.gd` / `atmos3d.gd`, `front3d.gd`, `shaders/`, `project.godot`) | `test_pipeline_features.gd`, `test_shadow_casts.gd`, `test_gfx_ready.gd`, `test_front.gd`, `test_world_finish.gd`, `test_rockskin.gd`, `test_rockring.gd`, `test_crag.gd`, `test_niches.gd`, `--host --nobot --mission=z1_m2 --view3dheadless --collapseviewtest --collapseall --autoquit=600` |
| **Postacie 3D, ruch, IK, animacje** (`char3d.gd`, `char_clips.gd`, `art/char3d/`) | `test_proportions.gd`, `test_standing_legs.gd`, `test_combat_motion.gd`, `test_aim_points.gd`, `test_weapon_grips.gd`, `test_foot_terrain.gd`, `test_leg_mesh.gd`, `test_foot_slip.gd`, `test_hit_react.gd`, `test_pose_accent.gd`, `test_start_stop.gd`, `test_inertia.gd`, `test_run_jump.gd`, `test_twist_bones.gd`, `test_mantle.gd`, `test_draw.gd` |
| **Wrogowie, AI, bossowie, zwłoki** (`enemy*.gd`, `stalker.gd`, `director.gd`, `corpse*.gd`, `art/enemy3d/`) | `--host --enemytest --autoquit=420`, `--host --stalkertest --autoquit=300`, `audit_enemy_assets.gd`, `test_enemy_motion.gd`, `test_enemy_springs.gd` (z `--fixed-fps 60`), `test_enemy_surface.gd`, `test_stalker_wet.gd`, `test_gait_speed.gd`, `test_quad_gait.gd`, `test_idle_life.gd`, `test_trzosek_rest.gd`, `test_trzosek_bite.gd`, `test_trzosek_pack.gd`, `test_trzosek_motion.gd`, `test_trzosek_skin.gd`, `test_headroom.gd`, `clip_audit.gd -- --check` (dla bossów: `--veintest`, `--leechtest`; dla zwłok/Mimika: `--corpsetest`, `--mimiccorpsetest`, `test_corpses.gd`, `test_mimic3d.gd`; dla porwania: `--dragtest`) |
| **Destrukcja i strefy wydobycia** (`breakable.gd`, `dig_*.gd`, `impact_marks.gd`) | `--host --mission=z1_m2 --destructiontest --autoquit=240`, `--host --nobot --mission=t_dig --digtest --autoquit=400`, `test_dig_face.gd`, `test_impact_marks.gd`, `test_flare_dig.gd` (wybrany punkt kopania: `--digonly=slope|claw|submerge|resurface|tremor|grab|undermine|plug`) |
| **Bronie, walka, sieć, gabloty, warsztat** (`weapon*.gd`, `combat.gd`, `lag_comp.gd`, `player.gd`, `steam_net.gd`, `workshop*.gd`, `cabinet.gd`) | `bash prototype/tools/test_weapons.sh`, `bash prototype/tools/test_cabinets.sh`, `bash prototype/tools/test_net_session.sh`, `--host --port=8952 --workshoptest --autoquit=60`, `test_service_net.gd` (host, gości uruchamia sam), `--host --rangetest --autoquit=150` |
| **Pętla gry, bot, drezyna, łup, baterie, taśmy, geody** | `--host --funtest --autoquit=100`, `--host --bottest --autoquit=90`, `--host --nobot --mission=z1_m2 --nobottest --autoquit=60`, `--host --mission=z1_m2 --ridetest --char3dheadless --autoquit=100`, `test_pump_pose.gd`, `--host --mission=z1_m1 --batterytest --autoquit=40`, `--tapetest`, `--geodetest`, `test_loot_rarity.gd`, `--resulttest` |
| **UI, tłumaczenia, sterowanie, komunikaty, okno** (`pause_menu.gd`, `hud.gd`, `ui_theme.gd`, `ui.csv`, `actions.gd`, `messages.gd`, `interact*.gd`, `hit_marks.gd`) | `godot --headless --path prototype --import`, `--uifittest`, `--host --mission=z1_m2 --actionbartest --autoquit=90`, `test_input_bindings.gd`, `test_hit_marks.gd` (host i klient), `test_equipped_ui.gd`, `test_interact.gd`, `test_messages.gd`, `test_note_contrast.gd`, `test_brightness.gd`, `test_fps.gd`, `test_window_fit.gd`, `test_characters.gd` |
| **Audio, muzyka, pogoda, głos, zamykanie** (`audio*.gd`, `music*.gd`, `weather*.gd`, `voice.gd`, `sound_grid.gd`) | `test_sound_grid.gd`, `test_audio_loops.gd`, `test_weather_clock.gd`, `test_weather_sound.gd`, `test_music.gd`, `test_voice.gd`, `test_shutdown.gd` (plus `python prototype/tools/test_audio_dsp.py` i `audio_audit.py` po zmianie generatorów) |
| **Modele GLB / tekstury 3D** (`art/*3d/`) | `python prototype/tools/tex_vram.py --check`, `python prototype/tools/glb_glove_weights.py prototype/art/char3d/mpfb/*.glb --check`, `python prototype/tools/glb_mouth.py prototype/art/char3d/mpfb/*.glb --check`, `godot --headless --path prototype --import` |

Szybki test zamykania z kontrolą wycieków zasobów:
```bash
godot --headless --path prototype -s tools/test_shutdown.gd --quit-after 1800 -- --shutdown-window --shutdowntrace
```
W logu nie może być `SCRIPT ERROR`, `Parse Error`, `ERROR:` ani `Leaked instance:`.

## 2. Bezpieczne uruchamianie z oknem (`override.cfg` QA)

**Każde uruchomienie bez `--headless`** (`tools/shot_*.gd`, `--shot=`, `--ekeyshots=`, `--notifyshots=`, `workbench_qa.gd`, `shutdown_render_qa.gd`) wczytuje i zapisuje `settings.cfg` / profil gracza! Prawdziwy profil leży w `%APPDATA%\DeadAir87` (Linux: `~/.local/share/DeadAir87`), a pierwszy start w oknie kopiuje tam jeszcze zapisy starszych wersji gry (`user_dir.gd`).

1. **Przed uruchomieniem** utwórz tymczasowy `prototype/override.cfg`:
   ```ini
   [application]
   config/use_custom_user_dir=true
   config/custom_user_dir_name="DeadAir87_QA"
   ```
   Nazwa musi być **inna niż `DeadAir87`**. Własny folder ma teraz także zwykła gra (`project.godot`), więc ani samo
   `use_custom_user_dir=true`, ani kopia projektu z inną `config/name` nie chroni profilu. Skrypt, który tego pilnuje, pyta `UserDir.is_home()`.
2. **Uruchamiaj zrzuty sekwencyjnie** (równoległe instancje na tym samym katalogu użytkownika powodują pojawienie się ekranu kalibracji jasności zamiast sceny).
3. Jeśli testujesz pod xvfb / bez GPU, dodaj `--rendering-driver opengl3`.
4. **Po zakończeniu usuń `prototype/override.cfg`** — nie jest w `.gitignore` i nie wolno go commitować!

Edytor i `--import` pomijają `override.cfg`: zapisów nie czytają, ale zakładają w prawdziwym folderze pusty `objectdb_snapshots/`. Próba prawdziwego startu (bez `override.cfg`) tylko z podmienionym `APPDATA` (Linux: `XDG_DATA_HOME`), bo ta zmienna przenosi cały `user://` razem ze starym folderem gry; najpierw sprawdź to skryptem `-s` z `print(OS.get_user_data_dir())`.

## 3. Raport FUN i Gate 0

- Zamrożenie zawartości (`GATE0_PLAN.md` R0) jest **wyłączone od 2026-12-22**: do playtestów w styczniu 2027 trwa pełny refaktoring do jakości AAA. Nowe i przebudowane modele, wrogowie, mapy i stanowiska nie wymagają wyjątku ani wpisu w `GDD.md` §23.3.
- Postęp do playtestu mierz z `prototype/`:
  ```bash
  python tools/fun_report.py --gate0 --by-map
  ```

## 4. Checklista przed commitem i PR-em

1. **Gałąź robocza:** nigdy nie commituj bezpośrednio na `main` — zawsze gałąź + PR do `main`.
2. **Wersja i changelog:** PR zmieniający grę podbija `config/version` w `prototype/project.godot` i dopisuje wiersz w `CHANGELOG.md` (tytuł = tytuł PR-a).
3. **Pliki `.uid` i `.import`:** każdy nowy `.gd` ma towarzyszący `.gd.uid`; usunięty `.gd` ma usunięty `.gd.uid`. Nowe/zmienione zasoby 3D przeszły `--import` → `tex_vram.py` → `--import` i `tex_vram.py --check`.
4. **Tłumaczenia:** nowy tekst UI ma wpis EN + PL w `prototype/translations/ui.csv`, wygenerowany `ui.pl.translation` (`--import`) i zielony `--uifittest`.
5. **Dokumentacja:** jeśli dodałeś lub zmieniłeś test — dopisz komendę + krótki temat do `CLAUDE.md` oraz pełny opis do `prototype/TESTS.md`. Jeśli zmieniłeś mechanikę — zaktualizuj `prototype/README.md` / `GDD.md` / `WEAPONS.md`. Zamknięte plany z korzenia przenieś przez `git mv` do `docs/plans/`.
6. **Czystość drzewa:** brak `prototype/override.cfg`, brak tymczasowych logów i zrzutów w repo.
