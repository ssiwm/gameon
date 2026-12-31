# 100STYLE — mocap stylów chodu (Ian Mason)

- Autor: Ian Mason, University of Edinburgh — „The 100STYLE Dataset”, https://www.ianxmason.com/100style/
- Pobrano 2026-11-27 z Zenodo (rekord 8127870), pliki BVH pojedynczych stylów wyjęte z archiwum `100STYLE.zip` (HTTP Range).
- Licencja: **CC BY 4.0** — wolno komercyjnie, wymagane podanie autora (dopisek w `prototype/art/char3d/anim/CREDITS.md`).
- Nagrania: Xsens, 60 kl./s, jeden wykonawca; szkielet `Hips`, `Chest`–`Chest4`, `Neck`, `Head`, `*Collar`, `*Shoulder` (ramię), `*Elbow`,
  `*Wrist`, `*Hip`, `*Knee`, `*Ankle`, `*Toe`. `Frame_Cuts.csv` z archiwum podaje granice ujęć (FW / FR / BW / BR / SW / SR / ID).

Surowe BVH nie są w repo (rozmiar); lokalnie leżą w `C:\deadair87\char_src\mocap\100STYLE\<Styl>\`. Wybór klipów: VOICE_MOCAP_PLAN.md B1
(strona porównania z filmami `tools/shot_mocap.gd`), w grze od 1.7.709.

| Plik gry | Źródło | Polecenie (z korzenia repo) |
|---|---|---|
| `idle_swat.glb` (stan `idle`) | `Swat/Swat_ID.bvh`, ujęcie 636–1395 | `blender -b --factory-startup -P prototype/tools/prep_anim3d.py -- --from=<100STYLE>/Swat/Swat_ID.bvh --range=636:1395 --loop=3.5:6.0 --yaw=-14 --name=idle_swat` |
| `crouch_run_toes.glb` (stan `crouch_walk`, od 1.7.711) | `OnToesCrouched/OnToesCrouched_FR.bvh`, ujęcie 446–4722 | `blender -b --factory-startup -P prototype/tools/prep_anim3d.py -- --from=<100STYLE>/OnToesCrouched/OnToesCrouched_FR.bvh --range=446:4722 --loop=0.4:1.2 --step-sync --name=crouch_run_toes` |
| `run_back.glb` (stan `run_back`, `rev: true`) | `Swat/Swat_BR.bvh`, ujęcie 3360–3490 | `blender -b --factory-startup -P prototype/tools/prep_anim3d.py -- --from=<100STYLE>/Swat/Swat_BR.bvh --range=3360:3490 --skip=0.0 --loop=0.75:0.86 --step-sync --gait=run_back --name=run_back` |
| `crouch_back.glb` (stan `crouch_back`, `rev: true`) | `OnToesCrouched/OnToesCrouched_BR.bvh`, ujęcie 4280–4480 | `blender -b --factory-startup -P prototype/tools/prep_anim3d.py -- --from=<100STYLE>/OnToesCrouched/OnToesCrouched_BR.bvh --range=4280:4480 --skip=0.02 --loop=0.50:0.90 --step-sync --name=crouch_back` |
| `run_limp.glb` (stan `run_limp`, rany 1 HP) | `LimpLeft/LimpLeft_FR.bvh`, ujęcie 850–1040 | `blender -b --factory-startup -P prototype/tools/prep_anim3d.py -- --from=<100STYLE>/LimpLeft/LimpLeft_FR.bvh --range=850:1040 --skip=0.02 --loop=0.55:0.95 --step-sync --name=run_limp` |

W 1.7.709–1.7.710 marsz w kucaniu grał `crouch_walk_toes.glb` (`OnToesCrouched_FW`, ujęcie 409–8991, `--loop=0.7:2.0`): krok ok. 0,55 m
przy 3,7 m/s gry dawał rozkrok albo ślizg — wersja biegnąca (FR) ma krok ok. 1 m, a tempo i długość kroku dobiera `char3d.gd` (`GAIT`).

Zmiany względem nagrania: wycięta jedna pętla (postój 3,5 s, krok w kucaniu 0,8 s), ruch w miejscu, obrót przodem do kierunku gry
(postój dodatkowo o 14°, żeby barki były skręcone jak w pozie celowania), przeniesienie na szkielet postaci gry; w grze marsz w kucaniu
ma biodra niżej (`drop` w `char_clips.gd`), żeby sylwetka miała wysokość hitboxa kucania.

`run_back` od 1.7.1144 (`--gait=run_back`, `GAITS` i `regait` w `prep_anim3d.py`): nagrany bieg tyłem ma krok ok. 0,7 m na cykl, a gra cofa
postać z prędkością biegu (95 px/s = 7,8 m/s), więc brakującą drogę nadrabiało tempo — 6,9 kroku na sekundę. Z nagrania zostają miednica, tułów,
głowa i ręce (dwie harmoniczne cyklu, bez szwu pętli), a nogi i pion bioder mają nowy krok 3,8 m na cykl: podpora przez 17% cyklu z prędkością
ziemi, lot, stopa ląduje przodem. W grze to 4,1 kroku na sekundę przy 3,8 w biegu przodem; pilnuje tego `test_foot_slip.gd`.

**TR1 (przejścia, ANIM_QUALITY_PLAN.md A3, pobrane 2026-11-29):** `Neutral_TR1`, `Swat_TR1`, `Rushed_TR1` — 6–7 tys. klatek każde,
ujęcia wg `Frame_Cuts.csv` (TR1_START / TR1_STOP). Kandydatów przejść szuka `prototype/tools/mocap_events.py PLIK.bvh` (zwroty miednicy
o ok. 180°, ruszanie, zatrzymanie; podaje gotowe `--exact=a:b`). Zwrotów w miejscu w TR1 nie ma, są tylko nawroty w marszu i biegu
(1,1–1,7 s). Klip `turn_swat` (`Swat_TR1.bvh --exact=3495:3563 --no-hips-yaw`) sprawdzony w A3a i odrzucony, bo ślizgał stopy.
Zwrot na postoju liczy kod (`char3d.gd` `_turn_step`).
