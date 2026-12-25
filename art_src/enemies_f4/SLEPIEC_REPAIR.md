# Źródło Ślepca (v2, ANIM_QUALITY_PLAN.md A6e, 1.7.728)

Stary model z Tripo (`art_src/enemies/tripo/slepiec_01_rig.glb`, 6k, bez kości palców) nie miał obrazu-konceptu.
`slepiec.png` to koncept Flux schnell (lokalny ComfyUI, `prototype/tools/comfy_gen.py` → `image_flux`, 832×1216, ziarno 31) z opisem:

> full body character concept art of a blind ghoul creature standing in a relaxed A-pose, front view, symmetrical, gaunt sinewy
> humanoid with wiry stringy muscles, body fully covered by thick wrinkled leathery pale grey-mauve skin, ribs not exposed, bald
> elongated skull, small pointed ears, completely eyeless face: smooth skin grown over the eye sockets, no eyes at all, wide lipless
> mouth with jagged teeth, very long thin arms hanging down with bony hands and long dark curved claws, fingers clearly separated,
> short tattered grey cloth rags draped over the shoulders and a torn loincloth at the hips, arms bare, bare clawed feet, slightly
> hunched posture, eastern european 1980s post-apocalyptic horror, photorealistic, detailed skin texture, studio lighting, plain
> light grey background, whole figure visible from head to feet

Z niego Meshy image-to-3D (meshy-7.1, A-poza, remesh quad 30k, PBR 4K) i auto-rig (`/openapi/v1/rigging`, wysokość 1,8 m).

Pliki:
- `slepiec_meshy_rig.glb` — wynik Meshy z auto-rigiem; stawy dla `--joints`.
- `slepiec_rig.glb` — rig hybrydowy z `prototype/tools/rig_trellis.py`:

```
blender -b --factory-startup -P prototype/tools/rig_trellis.py -- art_src/enemies_f4/slepiec_meshy_rig.glb art_src/enemies_f4/slepiec_rig.glb \
  --face=-y --preset=humanoid --joints=art_src/enemies_f4/slepiec_meshy_rig.glb --claws --images=AUTO
```

  Potem `python prototype/tools/prep_enemy3d.py --only=slepiec` (30k trójkątów, tekstury 2048 px). Od 1.7.862
  (ENEMY_POLISH_PLAN.md E7) prep zapisuje model bez łańcuchów do `slepiec_base.glb` i sam uruchamia `rig_secondary.py slepiec`:
  łachman na barkach (dół płachty na plecach i boczne płaty, maska z nasycenia tekstury) na pięciu łańcuchach `rag_<i>` od Spine2.
  Tył ramion pod bocznymi płatami ma auto-wagi rąk — pozycja należy w całości do ręki albo do łachmana (przeważa), bez mieszanki,
  która rozciągałaby skórę przy uniesionej ręce. Potem `python prototype/tools/bake_enemy_ao.py --only=slepiec` (AO w ORM, E6),
  w Godocie import, `tools/tex_vram.py` i znów import.

Model stoi prosto (stary miał garb w siatce) — garb i przysiad daje profil `hunch` / `crouch` w `enemy3d.gd` SPEC.

## Wagi nóg i skóra (od 1.7.1028, raport Slepiec-AAA etap 4)

- **Wagi** (`rig_secondary.py`, `RELAX["slepiec"]`): przepaska i skóra między udami miały wagi z auto-rigu, które zmieniały się skokiem z jednej nogi
  na drugą, więc w wykroku ciągnęły się między nogami pasma siatki. Wagi miednicy, ud i przepaski liczy teraz rozkład harmoniczny (gładkie przejście
  między miejscami, które na pewno należą do jednej kości). Rozkład obejmuje też barki, ramiona i klatkę: zmieniło się 8633 z 23 023 wierzchołków, z tego ok. 3400 na wysokości
  1,0–1,6 m (zniknął ostry płat pod uniesionym ramieniem). Kości łachmana (`rag_*`), rąk i stóp zostają nietknięte. Siatka i liczba trójkątów bez zmian.
- **Skóra** (`enemy_skin.py`, `GHOUL`), nakłada ją `bake_enemy_ao.py --only=slepiec` po wypieku AO: mokre mięso z włóknami, sucha i ciemniejsza kość czaszki,
  brudna tkanina, ciemne palce i pazury. Mapa normalnych bezstratnie w WebP (`slepiec_normal.webp`).
- **Żuchwa** (`rig_jaw.py`, 1.7.1051): kość `jaw` pod czaszką, wybór autora (raport D3, wariant C, 44°). Łata gotowy GLB bez Blendera: siatka, UV i tekstury
  zostają co do bajta, zmieniają się wagi żuchwy (auto-rig dał jej wagi szyi). Rusza nią `blind_motion.gd` (`jaw`). Bez tego kroku model traci żuchwę,
  a `test_slepiec_listen.gd` to zgłasza.
- Kolejność po każdej zmianie: `rig_secondary.py` → `bake_enemy_ao.py --only=slepiec` → `rig_jaw.py` → import → `tex_vram.py` → import.
