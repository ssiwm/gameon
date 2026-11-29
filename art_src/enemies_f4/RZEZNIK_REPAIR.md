# Źródło Rzeźnika (v2, ANIM_QUALITY_PLAN.md A6c, 1.7.722)

Model z Meshy image-to-3D (meshy-7.1, A-poza, remesh quad 30k, PBR 4K) z obrazu `rzeznik.png`;
tasak osobno z `tasak.png` (12k, bez A-pozy). Stary model v1 (TRELLIS/ComfyUI, 117 515 trójkątów,
wagi po powierzchni, tasak wiszący ostrzem w dół) jest w historii Git LFS tego pliku.

Pliki:
- `rzeznik_meshy_rig.glb` — wynik Meshy z auto-rigiem (`/openapi/v1/rigging`, wysokość 2,1 m); stawy dla `--joints`.
- `tasak_meshy.glb` — tasak z Meshy (oś od rękojeści do czubka, łańcuszek przy głowni).
- `rzeznik_rig.glb` — rig hybrydowy z `prototype/tools/rig_trellis.py`:

```
blender -b --factory-startup -P prototype/tools/rig_trellis.py -- art_src/enemies_f4/rzeznik_meshy_rig.glb art_src/enemies_f4/rzeznik_rig.glb \
  --face=-y --preset=brute --joints=art_src/enemies_f4/rzeznik_meshy_rig.glb --claws --claw-min=0.03 --images=AUTO \
  --attach=art_src/enemies_f4/tasak_meshy.glb --attach-bone=RightHand --attach-forward=1,0,-0.35 --attach-edge=0,0,-1
```

  Stawy z auto-rigu Meshy, wagi nasze, 20 kości pazurów (`--claw-min=0.03`: serdeczny i kciuk lewej dłoni mają
  0,033–0,037 H), tasak zaciśnięty w prawej pięści, ostrzem w przód i w dół.
- `rzeznik_base.glb` — wynik `prototype/tools/prep_enemy3d.py --only=rzeznik` przed łańcuchami; prep sam uruchamia
  `rig_secondary.py rzeznik` (fartuch: łuk 5 łańcuchów z przodu bioder) i zapisuje `prototype/art/enemy3d/rzeznik.glb`.

Siatka z Meshy nie jest zamknięta (brzegi fartucha i ubrań), więc `test_enemy_surface.gd` sprawdza Rzeźnika
bez budżetu otwartych krawędzi; rozchodzenie się szwów w pozach dalej musi być 0.
