# Źródło Podsłuchacza (v2, ANIM_QUALITY_PLAN.md A6f, 1.7.729)

Stary model z Tripo (`art_src/enemies/tripo/podsluchacz_01_rig.glb`, 6k, bez kości palców) nie miał obrazu-konceptu.
`podsluchacz.png` to koncept Flux schnell (lokalny ComfyUI, `prototype/tools/comfy_gen.py` → `image_flux`, 832×1216, ziarno 21) z opisem:

> full body character concept art of an emaciated ghoul creature with flesh and skin, not a skeleton, standing in a relaxed A-pose,
> front view, symmetrical, arms hanging down at a slight angle away from the body, gaunt humanoid with stringy muscles, sunken belly,
> body fully covered by thick wrinkled leathery dark grey-brown skin stretched tight, ribs hidden under the skin, bald wrinkled head
> with skin over the skull, huge pointed bat ears spread wide, small sunken dark eyes, wide open screaming mouth with long yellowed
> fangs, very long thin arms with bony hands and long dark curved claws, fingers clearly separated, a ragged grey cloth shroud draped
> over both shoulders and upper chest, torn dirty loincloth at the hips, bare thin legs, bare clawed feet, eastern european 1980s
> post-apocalyptic horror, photorealistic, detailed skin texture, studio lighting, plain light grey background, whole figure visible
> from head to feet

Z niego Meshy image-to-3D (meshy-7.1, A-poza, remesh quad 30k, PBR 4K) i auto-rig (`/openapi/v1/rigging`, wysokość 1,8 m).

Pliki:
- `podsluchacz_meshy_rig.glb` — wynik Meshy z auto-rigiem; stawy dla `--joints`.
- `podsluchacz_rig.glb` — rig hybrydowy z `prototype/tools/rig_trellis.py`:

```
blender -b --factory-startup -P prototype/tools/rig_trellis.py -- art_src/enemies_f4/podsluchacz_meshy_rig.glb art_src/enemies_f4/podsluchacz_rig.glb \
  --face=-y --preset=humanoid --joints=art_src/enemies_f4/podsluchacz_meshy_rig.glb --claws --images=AUTO
```

  Potem `python prototype/tools/prep_enemy3d.py --only=podsluchacz` (30k trójkątów, tekstury 2048 px). Od 1.7.862
  (ENEMY_POLISH_PLAN.md E7) prep zapisuje model bez łańcuchów do `podsluchacz_base.glb` i sam uruchamia `rig_secondary.py podsluchacz`:
  płaty uszu na łańcuchach `ear_1` / `ear_2` od głowy (miały 15–20% wag barków i unosiły się z rękami — `strip_arms`). Potem
  `python prototype/tools/bake_enemy_ao.py --only=podsluchacz` (AO w ORM, E6), w Godocie import, `tools/tex_vram.py` i znów import.

## Czaszka na kości głowy (od 1.7.1026, raport Podsluchacz-AAA, `rig_secondary.py` `SKULL`)

Auto-wagi Meshy dały twarzy ok. 45% kości głowy, a resztę szyi, barkom i tułowiowi. W krzyku, gdy głowa idzie w tył, a ręce w bok, oczy
wysuwały się z oczodołów o 14 cm, a policzek ciągnął się za ręką. Teraz `rig_secondary.py podsluchacz` przenosi całą czaszkę i otwartą
żuchwę na `mixamorig:Head` (3207 wierzchołków), z pasem przejścia w szyję (568 wierzchołków), i zdejmuje wagi rąk z szyi. Pliki w tym
katalogu, kształt, UV i tekstury koloru zostają bez zmian: różni się tylko skinning `podsluchacz.glb` i AO policzone na nowo.
