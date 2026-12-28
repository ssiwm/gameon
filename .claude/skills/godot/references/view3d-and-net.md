# Widok 3D (`view3d.gd`), Forward+ i sieć — szczegóły

Referencja dla skilla `godot`. Czytaj przy zmianach w `view3d.gd`, `level3d.gd`, `char3d.gd`, `enemy3d.gd`, `front3d.gd`, shaderach, synchronizacji sieciowej lub wydajności ładowania.

## Architektura widoku 3D (`view3d.gd`)

- **Dwa SubViewporty współdzielące jeden `World3D`**:
  - `_vp_bg` (warstwa renderu 1, `z_index = -60`): teren z `level3d.gd` (materiały i części w osobnych plikach: `rockmat3d.gd`, `timber3d.gd`, `deck3d.gd`, `shell3d.gd`, `liquid3d.gd`, `wetland3d.gd`, `forest3d.gd`, `decal3d.gd`, `atmos3d.gd`), budynki (`building3d.gd`), las i pierwszy plan (`front3d.gd`), niebo, mgła, światła, wrogowie (`enemy3d.gd`), zwłoki (`corpse3d.gd`), strefy wydobycia (`dig_entrance3d.gd`).
  - `_vp_fg` (warstwa renderu 2, `z_index = +1`): modele graczy (`char3d.gd`) i ich broń, przy wspólnym oświetleniu i cieniach ze światem (kopie „tylko cień” w warstwie świata — test `tools/test_shadow_casts.gd`).
- Części widoku w osobnych plikach (`view3d_dig.gd`, `view3d_marks.gd`, `view3d_weather.gd`, `view3d_hub.gd`, `view3d_rubble.gd`) to węzły-dzieci: wspólny stan czytają przez `_view`, a woła się je przez pola `dig3d`, `marks3d`, `weather3d`, `hub3d`, `rubble3d`.
- Kamera 3D jest dopasowana do `Camera2D` tak, by płaszczyzna `z = 0` odpowiadała współrzędnym 2D (celowanie myszą i kolizje zostają 2D).
- **Ważne przy usuwaniu podglądów 3D** (np. `char3d.gd` w trybie preview): przy `NOTIFICATION_PREDELETE` odepnij tekstury SubViewportów od sprite'a / `CanvasTexture` zanim Godot zwolni SubViewport — inaczej RenderingDevice wypisuje wycieki RID przy wyjściu (kontrola: `tools/shutdown_render_qa.gd`).

## Strażnik potoków shaderów (`tools/test_pipeline_features.gd`)

W Forward+ włączenie niektórych funkcji powoduje kompilację dodatkowego wariantu potoku dla **każdego** materiału w grze (podwajając czas pierwszego ładowania mapy). Test skanuje `scripts/`, `scenes/`, `art/`, `shaders/` i `project.godot` pod kątem:
- `SSS` (`SSS_STRENGTH`, `SSS_TRANSMITTANCE`, `subsurf_scatter_enabled = true`)
- `TAA` (`use_taa = true`), `FSR 2 / MetalFX` (`SCALING_3D_MODE_FSR2` itp.)
- `SDFGI`, `VoxelGI`, `LightmapGI`
- cienie 32-bitowe (`*_16_bits = false`)
- `ReflectionProbe` (działa dopiero, gdy pierwsza sonda wejdzie w kadr: drugi wariant wszystkich materiałów i atlas na 64 sondy, ok. 0,5 GB pamięci karty do końca sesji; od 1.7.1135 gra nie ma żadnej), `SSAO / SSIL / SSR`
- `msaa_3d` — dodatkowo `_vp_bg` i `_vp_fg` muszą mieć **identyczne** MSAA.

Jeśli dodasz nowe użycie (lub usuniesz istniejące z `ALLOW`), zaktualizuj `ALLOW` w `tools/test_pipeline_features.gd` i zmierz czas ładowania 1.1. Nieużywany wpis w `ALLOW` też powoduje FAIL.

## Tekstury 3D i kompresja VRAM (`tools/tex_vram.py`)

Import headless (`godot --headless --import`) zostawia tekstury wyciągnięte z GLB oraz tekstury PBR ładowane z kodu jako nieskompresowane RGBA8 bez mipmap. Po każdej zmianie w `art/{enemy3d,items3d,world3d,char3d}/`:
1. `godot --headless --path prototype --import`
2. `python prototype/tools/tex_vram.py` (ustawia `compress/mode=2`, `compress/normal_map=1` wg GLB, `mipmaps/generate=true`, `roughness/mode=3` + `src_normal` dla par ORM świata, BC7 high quality dla `char3d/fp/`)
3. `godot --headless --path prototype --import`
4. Kontrola: `python prototype/tools/tex_vram.py --check`

## Globalne uniformy shaderów (`project.godot`)

Zdefiniowane w `[shader_globals]`:
- `grime_ofs` (`vec3`) — przesunięcie warstwy brudu mapy (współdzielonej w pamięci między mapami),
- `weather_wet` (`float`), `weather_rain` (`float`) — mokrość powierzchni i intensywność deszczu,
- `weather_roof` (`sampler2D`), `weather_roof_info` (`vec4`) — maska zadaszenia pod deszczem.

## Multiplayer (ENet + GodotSteam 4.24)

- Transport: `ENetMultiplayerPeer` (port **8910**, LAN/IP) albo `SteamMultiplayerPeer` z `addons/godotsteam/` (`steam_net.gd`). **GodotSteam 4.24** zawiera już `SteamMultiplayerPeer` — nie dokładaj osobnego addonu.
- Uwierzytelnienie wersji (`SceneMultiplayer`): klient porównuje `config/version` + `build_stamp.txt`; niezgodny build jest odrzucany przed wejściem (test `--fakebuild=X` w `tools/test_net_session.sh`).
- Autorytet:
  - węzeł gracza z `MultiplayerSynchronizer` (20 Hz): autorytet klienta, ale obraz zdalnego gracza idzie z bufora interpolacji `player.gd view_pos()` (50–250 ms);
  - świat, wrogowie, pociski, obrażenia, łup, interakcje: **serwer** (`multiplayer.is_server()`). Kompensacja opóźnienia do 150 ms w `lag_comp.gd`: kula i szyna klienta trafiają cel tam, gdzie go widział. Obejmuje każdy cel z metodą `lag_rect` (wrogowie, Stalker, Żyła, Pijawka); miejsce, strefę trafień i stan z ostatniej 0,5 s trzyma `lag_history.gd`. Nowy cel do strzelania, który się rusza, dokłada zapis (`_hist.note` w tiku serwera), `lag_rect` i `_hist.clear()` w `reset_enemy`; test: `tools/test_lag_targets.gd`.
- `@rpc("any_peer"|"authority", "call_local"|"call_remote", "reliable"|"unreliable"|"unreliable_ordered", channel)`: identyczne sygnatury i ścieżki węzłów u wszystkich peerów; w handlerach `any_peer` po stronie serwera zawsze sprawdzaj `multiplayer.get_remote_sender_id()`.
- Lokalne testy sieciowe:
  - `bash prototype/tools/test_weapons.sh`
  - `bash prototype/tools/test_cabinets.sh`
  - `bash prototype/tools/test_net_session.sh`
