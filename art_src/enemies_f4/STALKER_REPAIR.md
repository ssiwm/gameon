# Źródło Stalkera (v2, ANIM_QUALITY_PLAN.md A6g, 1.7.730)

Stary model z Tripo (`art_src/enemies/tripo/stalker_01_rig.glb`, 6k, bez kości palców) nie miał obrazu-konceptu.
`stalker.png` to koncept Flux schnell (lokalny ComfyUI, `prototype/tools/comfy_gen.py` → `image_flux`, 832×1216, ziarno 44) z opisem:

> full body character concept art of a very tall gaunt stalker creature standing in an A-pose, front view, symmetrical, both arms held
> clearly away from the torso at 25 degrees with empty space between arms and body, elongated thin humanoid with long limbs, body
> covered by glossy wet black tar-like skin, sinewy flesh, not a skeleton, elongated head with long wet straight black hair falling
> over the face down to the chest, face hidden behind the hair, long thin bare arms with long bony fingers ending in dark claws,
> fingers clearly separated, short tattered wet dark rags over the shoulders and a torn ragged loincloth of dark cloth strips at the
> hips, bare thin legs, bare long feet, eastern european 1980s post-apocalyptic horror, photorealistic, detailed wet skin texture,
> studio lighting, plain light grey background, whole figure visible from head to feet, single figure, nothing else in the image

Z niego Meshy image-to-3D (meshy-7.1, A-poza, remesh quad 30k, PBR 4K) i auto-rig (`/openapi/v1/rigging`, wysokość 2,1 m).

Pliki:
- `stalker_meshy_rig.glb` — wynik Meshy z auto-rigiem; stawy dla `--joints`.
- `stalker_rig.glb` — rig hybrydowy z `prototype/tools/rig_trellis.py`:

```
blender -b --factory-startup -P prototype/tools/rig_trellis.py -- art_src/enemies_f4/stalker_meshy_rig.glb art_src/enemies_f4/stalker_rig.glb \
  --face=-y --preset=humanoid --joints=art_src/enemies_f4/stalker_meshy_rig.glb --claws --claw-min=0.03 --images=AUTO
```

  `--claw-min=0.03`: przy domyślnym 0,04 lewa dłoń miała 4 pazury, prawa 3. Potem `python prototype/tools/prep_enemy3d.py --only=stalker`
  (30k trójkątów, tekstury 2048 px). Od 1.7.862 (ENEMY_POLISH_PLAN.md E7) prep zapisuje model bez łańcuchów do
  `stalker_base.glb` i sam uruchamia `rig_secondary.py stalker`: włosy za plecami na trzech łańcuchach `hair_<i>` od głowy
  (maska: obrys pleców z boku, ciemny kolor włosów, z dala od kości rąk) i przepaska na pierścieniu 6 łańcuchów `cloth_<i>` z bioder
  (`min_z` 0,55 — bez łydek). Auto-wagi dawały włosom ok. 50% wag rąk; `strip_arms` je przenosi, a pozycja z resztką ręki należy
  w całości do ręki albo do pasma. Potem `python prototype/tools/bake_enemy_ao.py --only=stalker` (AO w ORM, E6), w Godocie import,
  `tools/tex_vram.py` i znów import.
  Od 1.7.831 wnętrze dłoni liczy `claw_palm` z linii kostek: pazury Stalkera są wygięte w bok (wachlarz), a stara metoda
  (z samego wygięcia) dawała oś zgięcia prostopadle do dłoni — palce rozchodziły się w bok i krzyżowały. Kciuk to palec
  najdalej od reszty (w grze lewy `Claw4`, prawy `Claw5`). Sprawdza to `test_enemy_springs.gd::_check_bend`.

Model stoi prosto (stary miał pochylenie i ugięte kolana w siatce) — daje je profil `hunch` / `crouch` w `enemy3d.gd` SPEC.
