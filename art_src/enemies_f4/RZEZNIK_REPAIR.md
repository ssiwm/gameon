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
  --face=-y --preset=brute --joints=art_src/enemies_f4/rzeznik_meshy_rig.glb --claws --claw-min=0.03 --claw-pivot=0.02 --images=AUTO \
  --attach=art_src/enemies_f4/tasak_meshy.glb --attach-bone=RightHand --attach-forward=1,0,-0.35 --attach-edge=0,0,-1
```

  Stawy z auto-rigu Meshy, wagi nasze, 20 kości pazurów (`--claw-min=0.03`: serdeczny i kciuk lewej dłoni mają
  0,033–0,037 H), tasak zaciśnięty w prawej pięści, ostrzem w przód i w dół.
  Chwyt (1.7.811): `--claw-pivot=0.02` cofa zawias czterech pazurów (bez kciuka) z błony między palcami o 3,6 cm w głąb dłoni,
  tam gdzie u człowieka jest staw śródręczno-paliczkowy; skóra dłoni przed zawiasem idzie z najbliższym palcem jak kłykcie.
  Z zawiasem przy błonie gruba dłoń nie pozwalała pazurom objąć rękojeści: obejmowały ją na 73–152°, a czubki zostawały pod nią
  (w ujęciu ze szkieletem pięść zamykała się pod rękojeścią). Teraz 173–222°, czubki przed rękojeścią. Drewno rękojeści tasaka
  (15 cm) było krótsze od czterech pazurów (22 cm): palec wskazujący i kciuk leżały na okuciu i piętce ostrza — `--attach`
  wydłuża drewno o 7 cm w największej przerwie między wierzchołkami (ostrze odsuwa się od pięści) i kładzie jego środek na środku
  palców. Rękojeść leży na osi kanału pięści — okręgów przez kłykieć, staw i czubek palców zgiętych jak w grze
  (`GRIP_CURL` = 1,4 / 1,1 rad) — odsunięta od skóry dłoni i wyprostowanych pazurów do styku (4,4 cm; pazura, który dotyka jej
  już prosty, gra nie dopasowuje), ostrze po stronie palca wskazującego, głowica z łańcuszkiem pod małym palcem.
  `--attach-forward` w dłoni z pazurami nie działa (zostaje w poleceniu bez skutku);
  `--attach-edge` ustawia krawędź tnącą. Kość `mixamorig:RightGrip` (oś rękojeści) czyta `enemy3d.gd`: `_fit_grip` zgina każdy
  pazur do styku z rękojeścią, a `_aim_blade` obraca dłoń, żeby ostrze w spoczynku szło w `death_blade.rest_dir` (kierunek sprzed
  1.7.811 — klipy i zamach się nie zmieniają). Wcześniej rękojeść leżała o 35° ukośnie i 4 cm od kanału pięści: dwa palce
  przechodziły przez nią, dwa zamykały się obok. Chwyt sprawdza `prototype/tools/test_enemy_springs.gd`.
- `rzeznik_base.glb` — wynik `prototype/tools/prep_enemy3d.py --only=rzeznik` przed łańcuchami; prep sam uruchamia
  `rig_secondary.py rzeznik` (fartuch: łuk 5 łańcuchów z przodu bioder) i zapisuje `prototype/art/enemy3d/rzeznik.glb`.
  Na końcu prep uruchamia `prototype/tools/rzeznik_chains.py` (raport Rzeznik-AAA etap 6, 1.7.1033): usuwa strzępy, które Meshy zostawił po
  łańcuchach i sznurówkach, zaszywa dziury i kładzie prawdziwe łańcuchy (109 ogniw po 48 trójkątów) z kaflem stali w pustym rogu atlasu.
  Potem `python prototype/tools/bake_enemy_ao.py --only=rzeznik` (AO liczy się już z łańcuchami), import headless, `python tools/tex_vram.py` (z `prototype/`) i import jeszcze raz. Siatka i wagi wychodzą za każdym razem
  bajt w bajt takie same; mapa AO może różnić się o 1/255 w pojedynczych pikselach.
- `prototype/art/enemy3d/rzeznik_hull.json` — otoczka ciała (888 punktów na kościach) zapisana z modelu Etapu 5 (`rzeznik.glb` z `b6db39e4`) narzędziem
  `prototype/tools/bake_enemy_hull.gd`. Zwłoki i schylanie liczą się na niej, nie na siatce, więc poprawki wyglądu nie zmieniają ruchu. Zapisz ją od
  nowa tylko przy nowym szkielecie albo kształcie ciała.

Siatka z Meshy nie jest w pełni zamknięta (po zaszyciu zostaje 50 otwartych krawędzi, wcześniej 1524), więc `test_enemy_surface.gd` sprawdza Rzeźnika
bez budżetu otwartych krawędzi; rozchodzenie się szwów w pozach dalej musi być 0.
