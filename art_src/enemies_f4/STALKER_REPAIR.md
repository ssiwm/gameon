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
  `stalker_base.glb` i sam uruchamia `rig_secondary.py stalker`, który dodaje wtórne kości (włosy i przepaska, niżej). Potem `python prototype/tools/bake_enemy_ao.py --only=stalker` (AO w ORM, E6), w Godocie import,
  `tools/tex_vram.py` i znów import.
  Od 1.7.831 wnętrze dłoni liczy `claw_palm` z linii kostek: pazury Stalkera są wygięte w bok (wachlarz), a stara metoda
  (z samego wygięcia) dawała oś zgięcia prostopadle do dłoni — palce rozchodziły się w bok i krzyżowały. Kciuk to palec
  najdalej od reszty (w grze lewy `Claw4`, prawy `Claw5`). Sprawdza to `test_enemy_springs.gd::_check_bend`.

## Włosy i przepaska (od 1.7.903, STALKER_PLAN.md ST3, `rig_secondary.py` `LOOSE`)

Do 1.7.902 o tym, co jest włosami, rozstrzygały obrys pleców i kolor. W klęku wyszły błędy, których nie było widać w staniu: czubek głowy
miał tylko 70% wagi kości głowy (reszta: szyja, tułów, barki), więc przy uniesionej ręce spod włosów wychodziła wewnętrzna warstwa czaszki,
a oczy z kodu — w całości na kości głowy — wysuwały się z oczodołów. Pasma przy barkach szły za ręką, a od głowy do bioder ciągnęła się
płachta trójkątów, bo Meshy skleił włosy z plecami i przepaską w jedną powłokę. Teraz:

- **Co jest luźne, rozstrzyga grubość siatki** (`loose_parts`): pasma i strzępy mają 3–18 mm, ciało co najmniej 30 mm. Cienkie miejsce należy do
  włosów albo do tkaniny, zależnie od tego, skąd wisi: liczy się droga po cienkiej siatce od włosów na plecach i od pasa.
- **Siatka jest rozcięta** między włosami a resztą (`cut_loose`): za szyją poniżej 1,40 m, z przodu i na barkach poniżej 1,52 m; wyżej włosy wyrastają
  z głowy. Normalne zostają, więc w staniu cięcia nie widać.
- **Łańcuchy:** trzy z tyłu `hair_1`…`hair_3` po 4 człony (z trzema wszystko poniżej 1,05 m było sztywne i w klęku wbijało się 0,2 m w ziemię),
  dwa pasma z przodu `lock_1`, `lock_2` po 2 człony od skroni na klatkę i pierścień 6 łańcuchów `cloth_<i>` z bioder.
- **Głowa jest sztywna** (`head`): czaszka z nasadą włosów ma 100% kości głowy, gardło nie idzie za ręką.

Pilnuje tego `test_enemy_springs.gd`: 0 z 1879 wierzchołków powyżej 1,62 m poza głową, 0 krawędzi rozciągniętych między włosami a ciałem i włosy na
ziemi, a nie pod nią, w czterech chwilach klęku. Wcześniej samo podniesienie głowy rozciągało 463 krawędzie, teraz 54. Wagi i cięcie zmieniają
siatkę, więc po `rig_secondary.py` zawsze trzeba przeliczyć AO (`bake_enemy_ao.py`). Maski materiału na włosach i tkaninie (ST5) muszą objąć także
`lock_*` i `hair_*_4`.

Model stoi prosto (stary miał pochylenie i ugięte kolana w siatce) — daje je profil `hunch` / `crouch` w `enemy3d.gd` SPEC.
