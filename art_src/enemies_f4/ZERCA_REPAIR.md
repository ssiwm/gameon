# Źródło Żercy (v2, ANIM_QUALITY_PLAN.md A6d, 1.7.727)

Model z Meshy image-to-3D (meshy-7.1, A-poza, remesh quad 30k, PBR 4K) z obrazu `zerca.png`; wariant `a` z dwóch
(drugi miał otwartą klatkę żeber i oderwane kawałki sznura). Stary model v1 (TRELLIS 2, 20k, bez kości palców) nie był
w źródłach — został tylko w historii Git LFS `prototype/art/enemy3d/zerca.glb`.

Pliki:
- `zerca_meshy_rig.glb` — wynik Meshy z auto-rigiem (`/openapi/v1/rigging`, wysokość 1,9 m); stawy dla `--joints`.
- `zerca_rig.glb` — rig hybrydowy z `prototype/tools/rig_trellis.py`:

```
blender -b --factory-startup -P prototype/tools/rig_trellis.py -- art_src/enemies_f4/zerca_meshy_rig.glb art_src/enemies_f4/zerca_rig.glb \
  --face=-y --preset=crawler --joints=art_src/enemies_f4/zerca_meshy_rig.glb --claws --images=AUTO
```

  Stawy z auto-rigu Meshy, wagi nasze, 16 kości pazurów (4 palce na dłoń). Potem `python prototype/tools/prep_enemy3d.py --only=zerca`
  zapisuje `prototype/art/enemy3d/zerca.glb` (30k trójkątów, tekstury 2048 px); w Godocie import, `tools/tex_vram.py` i znów import.

Spoczynek jest zgarbiony, z rękami przy udach (Meshy zostawia pozę stwora z obrazu mimo A-pozy) — tak ma być: `enemy3d.gd`
`_pose_crawler` trzyma dłonie i stopy w punktach spoczynkowych.
