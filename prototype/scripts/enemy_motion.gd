extends RefCounted
## Autorskie klipy riga w natywnej AnimationLibrary. Pozycje kończyn są ułamkiem wysokości bioder;
## Enemy3D retargetuje je do anatomii przez IK. Kontakt jest znacznikiem czasu, nie komendą zadania obrażeń.
const PATH := "res://art/enemy3d/motion.tres"
const KIND := {"wolek": "smash", "rzeznik": "cleave", "slepiec": "claw", "stalker": "grab", "mimik": "jab",
	"podsluchacz": "alarm", "kaplan": "ritual", "skoczek": "pounce", "zerca": "snatch", "trzosek": "bite", "cma": "dive"}
const TIMING := {"smash": [0.60, 0.76], "cleave": [0.50, 0.70], "cleave_low": [0.50, 0.70], "cleave_tight": [0.50, 0.70], "claw": [0.35, 0.46], "grab": [0.40, 0.68],
	"grab_hold": [0.40, 0.55], "jab": [0.40, 0.40], "morph": [0.90, 0.55], "alarm": [0.90, 1.75], "ritual": [0.70, 0.82], "summon": [1.20, 0.70], "summon_break": [0.05, 0.65], "bless": [0.05, 0.85], "mend": [0.05, 0.60], "pounce": [0.30, 0.38],
	"snatch": [0.40, 0.56], "bite": [0.28, 0.42], "snap": [0.28, 0.42], "rake": [0.28, 0.42], "dive": [0.20, 0.40], "charge": [0.70, 0.25], "throw": [0.80, 0.52], "throw_boulder": [0.60, 0.52], "landing": [0.0, 0.24],
	"roar": [0.05, 0.80], "butcher_roar": [0.05, 0.75], "shake": [0.05, 0.55], "charge_paw": [0.70, 0.25], "charge_butcher": [1.00, 0.25], "cower": [0.05, 1.75], "bait": [0.05, 0.42],
	"rend": [0.05, 1.0], "rend_both": [0.05, 1.0], "ram": [0.05, 1.0]}
## Żerca nad ofiarą: nachyleń na s tuż po porwaniu i na końcu czasu oraz s przed końcem, w których je. Wspólne dla obrazu (enemy3d.gd) i dźwięku
## (enemy_devourer.gd), żeby wdech szedł w parze z nachyleniem.
const BEND_RATE := Vector2(0.25, 1.1)
const EAT_LAST := 3.2
## Klipy z odbicia lewo–prawo innego klipu (`keys_of`): te same klucze i czasy, strony ciała zamienione.
const MIRRORS := {"rend_l": "rend", "ram_l": "ram", "cower_l": "cower", "claw_l": "claw"}
## Poprawki kanałów w odbiciu (mnożnik), gdy model nie jest symetryczny: lewa goleń Stalkera jest o 3% dłuższa od prawej i przy nodze złożonej
## w klęku kolano zostawało 0,17 H nad ziemią zamiast 0,07 H — stopa sięga dalej w tył.
const MIRROR_FIT := {"cower_l": {"fL": Vector3(1.25, 1.0, 1.0)}}
## Kłapnięcie Trzoska: `bite` — zęby na ciele (po nim sus w tył), `snap` — zęby w powietrzu; pozę obu niesie klip `attack` z modelu i
## `enemy3d.gd _pose_quad`, kanały poniżej służą modelowi bez klipów.
const BITE_KEYS := [[-1.0,{"pitch": 0.0,"arch": 0.0,"shift": 0.0}],[-0.45,{"pitch": 12.0,"arch": 6.0,"shift": -0.05}],
	[0.0,{"pitch": -15.0,"arch": -8.0,"shift": 0.16}], [0.15,{"pitch": -18.0,"arch": -10.0,"shift": 0.12}], [0.65,{"pitch": -3.0,"arch": -2.0,"shift": 0.03}]]
## Klatki: [ułamek zapowiedzi lub odzyskania równowagi, kanały riga]. Ujemny czas = przed kontaktem.
const KEYS := {
	"landing": [[-1.0,{"drop": 0.0,"lean": 0.0,"pitch": 0.0}],[0.25,{"drop": 0.09,"lean": 6.0,"pitch": -7.0}],[0.58,{"drop": 0.03,"lean": 2.0,"pitch": -2.0}]],
	# Ciężkie ciosy mają pracę całego ciała i jawny obrót dłoni. Stopy pozostają
	# podporą; ciężar przesuwa miednica, a odzyskanie równowagi trwa dłużej niż zamach.
	# Wołek (smash): pięści zaciśnięte wysoko i za głową — z boku, w kamerze gry, muszą wystawać ponad garb, a nie chować się nad barkami;
	# krótkie zawieszenie w szczycie, potem młot obiema pięściami w grunt dokładnie w chwili kontaktu (0.0) z wykrokiem przedniej nogi (fR).
	"smash": [[-1.0,{"lean": 1.0,"drop": 0.01,"shift": 0.0,"pelvis_yaw": 0.0,"chest_yaw": 0.0,"wristR": 0.0,"wristL": 0.0,"claw": 0.22,"hR": Vector3(0.33,1.02,1.04),"hL": Vector3(0.30,1.02,-1.04),"fR": Vector3.ZERO}],
		[-0.72,{"lean": -3.0,"drop": 0.09,"shift": -0.04,"claw": 0.85,"hR": Vector3(-0.02,1.55,0.84),"hL": Vector3(0.02,1.52,-0.84),"wristR": -12.0,"wristL": -12.0}],
		[-0.40,{"lean": -14.0,"drop": 0.0,"shift": -0.08,"claw": 1.35,"hR": Vector3(-0.30,2.62,0.34),"hL": Vector3(-0.27,2.58,-0.34),"wristR": -22.0,"wristL": -22.0,"fR": Vector3(0.0,0.10,0.0)}],
		[-0.20,{"lean": -15.0,"drop": 0.0,"shift": -0.08,"claw": 1.35,"hR": Vector3(-0.32,2.66,0.30),"hL": Vector3(-0.29,2.62,-0.30),"wristR": -24.0,"wristL": -24.0,"fR": Vector3(0.06,0.12,0.0)}],
		[-0.08,{"lean": 4.0,"drop": 0.04,"shift": 0.04,"claw": 1.35,"hR": Vector3(0.56,2.02,0.28),"hL": Vector3(0.53,2.00,-0.28),"wristR": -8.0,"wristL": -8.0,"fR": Vector3(0.20,0.05,0.0)}],
		[0.0,{"lean": 28.0,"drop": 0.17,"shift": 0.12,"claw": 1.35,"hR": Vector3(0.98,0.44,0.28),"hL": Vector3(0.95,0.44,-0.28),"wristR": 16.0,"wristL": 16.0,"fR": Vector3(0.24,0.0,0.0)}],
		[0.14,{"lean": 27.0,"drop": 0.16,"shift": 0.12,"claw": 1.25,"hR": Vector3(0.98,0.48,0.30),"hL": Vector3(0.95,0.48,-0.30),"wristR": 12.0,"wristL": 12.0,"fR": Vector3(0.24,0.0,0.0)}],
		[0.48,{"lean": 14.0,"drop": 0.08,"shift": 0.05,"claw": 0.60,"hR": Vector3(0.62,0.90,0.82),"hL": Vector3(0.58,0.90,-0.82),"wristR": 6.0,"wristL": 6.0,"fR": Vector3(0.12,0.0,0.0)}],
		[0.84,{"lean": 3.0,"drop": 0.02,"shift": 0.005,"claw": 0.25,"hR": Vector3(0.35,1.02,1.04),"hL": Vector3(0.32,1.02,-1.04),"wristR": 0.0,"wristL": 0.0,"fR": Vector3(0.02,0.0,0.0)}]],
	# Rzeźnik (cleave, raport Rzeznik-AAA etap 3 A3): ciężki zamach z prawdziwym łukiem znad głowy (dodatnie `wristR`: ostrze idzie w górę
	# i nad bark, potem tnie ostro w dół — nie kręci się spodem; do −0,70 nadgarstek stawia je pionowo jeszcze przy biodrze, z łokciem w tyle
	# (`elbowR`), a dopiero potem dłoń idzie w górę: przy krawędzi kładki 28 px nie przeskakuje przez jej płytę), wyraźnym zawieszeniem na szczycie (−0.36..−0.18, ok. 52–54 px bez stropu
	# > 50 px z test_headroom), wykrokiem przedniej stopy (`fR`) i kontaktem ostrza na krawędzi gracza (~20–23 px, `reach=22`). Po kontakcie ostrze
	# schodzi do gruntu (klucz 0,10 = 0,07 s; `enemy3d.gd CHOP_T` = 0,06 s: iskry i rysa z `EnemyFx.chop`), tkwi w nim chwilę i dopiero wtedy tasak wraca.
	"cleave": [[-1.0,{"lean": 2.0,"drop": 0.01,"shift": 0.0,"sway": 0.0,"head": 0.70,"pelvis_yaw": 0.0,"chest_yaw": 0.0,"wristR": 0.0,"wristL": 0.0,"hR": Vector3(0.09,0.92,0.72),"hL": Vector3(0.16,0.90,-0.70),"fR": Vector3.ZERO,"fL": Vector3.ZERO,"elbowR": Vector3.ZERO}],
		[-0.70,{"lean": -4.0,"drop": 0.04,"shift": -0.07,"sway": 0.015,"head": 0.45,"pelvis_yaw": -6.0,"chest_yaw": -14.0,"wristR": 106.0,"wristL": 8.0,"hR": Vector3(-0.10,1.06,0.74),"hL": Vector3(0.32,1.16,-0.68),"fR": Vector3(0.04,0.04,0.0),"fL": Vector3(-0.08,0.0,0.0),"elbowR": Vector3(-0.90,-0.40,0.20)}],
		[-0.36,{"lean": -8.0,"drop": 0.01,"shift": -0.06,"sway": 0.015,"head": 0.35,"pelvis_yaw": -8.0,"chest_yaw": -20.0,"wristR": 168.0,"wristL": 14.0,"hR": Vector3(-0.04,1.82,0.62),"hL": Vector3(0.42,1.34,-0.64),"fR": Vector3(0.06,0.06,0.0),"fL": Vector3(-0.10,0.0,0.0),"elbowR": Vector3(-0.20,-0.05,0.10)}],
		[-0.18,{"lean": -9.0,"drop": 0.01,"shift": -0.06,"sway": 0.015,"head": 0.30,"pelvis_yaw": -9.0,"chest_yaw": -22.0,"wristR": 174.0,"wristL": 16.0,"hR": Vector3(-0.06,1.84,0.62),"hL": Vector3(0.44,1.36,-0.64),"fR": Vector3(0.08,0.05,0.0),"fL": Vector3(-0.10,0.0,0.0),"elbowR": Vector3.ZERO}],
		[-0.07,{"lean": 7.0,"drop": 0.04,"shift": 0.03,"head": 0.55,"pelvis_yaw": 4.0,"chest_yaw": 4.0,"wristR": 92.0,"wristL": 0.0,"hR": Vector3(0.32,1.62,0.56),"hL": Vector3(0.28,1.18,-0.70),"fR": Vector3(0.14,0.01,0.0),"fL": Vector3(-0.12,0.0,0.0)}],
		[0.0,{"lean": 18.0,"drop": 0.09,"shift": 0.06,"sway": -0.015,"head": 0.60,"pelvis_yaw": 8.0,"chest_yaw": 15.0,"wristR": 12.0,"wristL": -10.0,"hR": Vector3(0.26,1.12,0.56),"hL": Vector3(0.10,1.04,-0.76),"fR": Vector3(0.16,0.0,0.0),"fL": Vector3(-0.14,0.0,0.0),"elbowR": Vector3.ZERO}],
		[0.10,{"lean": 29.0,"drop": 0.16,"shift": 0.08,"head": 0.45,"pelvis_yaw": 9.0,"chest_yaw": 17.0,"wristR": -6.0,"wristL": -12.0,"hR": Vector3(0.26,0.66,0.57),"hL": Vector3(0.06,0.92,-0.76),"fR": Vector3(0.16,0.0,0.0),"fL": Vector3(-0.14,0.0,0.0)}],
		[0.28,{"lean": 28.0,"drop": 0.15,"shift": 0.08,"head": 0.48,"pelvis_yaw": 9.0,"chest_yaw": 16.0,"wristR": -6.0,"wristL": -12.0,"hR": Vector3(0.26,0.67,0.57),"hL": Vector3(0.07,0.93,-0.76),"fR": Vector3(0.16,0.0,0.0),"fL": Vector3(-0.14,0.0,0.0)}],
		[0.58,{"lean": 11.0,"drop": 0.05,"shift": 0.03,"head": 0.65,"pelvis_yaw": 4.0,"chest_yaw": 6.0,"wristR": 0.0,"wristL": -2.0,"hR": Vector3(0.18,0.90,0.68),"hL": Vector3(0.14,0.90,-0.72),"fR": Vector3(0.06,0.0,0.0),"fL": Vector3(-0.06,0.0,0.0)}],
		[0.86,{"lean": 3.0,"drop": 0.015,"shift": 0.004,"sway": 0.0,"head": 0.70,"pelvis_yaw": 0.0,"chest_yaw": 0.0,"wristR": 0.0,"wristL": 0.0,"hR": Vector3(0.11,0.92,0.72),"hL": Vector3(0.16,0.90,-0.70),"fR": Vector3.ZERO,"fL": Vector3.ZERO}]],
	# Ten sam cios pod niskim stropem (`enemy3d.gd _cleave_low`): `cleave_low` — prześwit 44–50 px (3 kafle: Pompownia 1.2, pod kładkami): ostrze nie
	# mieści się nad głową, więc dłoń idzie na wysokość barku, a tasak pionowo i za bark (wierzch ≤ 44 px), od kontaktu te same klucze co `cleave`;
	# łokieć (`elbowR`) przechodzi z przodu na tył dołem, zaczynając jeszcze w zamachu: prowadzony przodem do samego ciosu mijał o 5° oś ramienia, bo strop
	# 43–45 px dociska dłoń, i przedramię przeskakiwało o 137° w jednej klatce. Bokiem też się nie da: nadgarstek łamie się do tyłu o 140°;
	# `cleave_tight` — poniżej 44 px, schylony: dłoń z tasakiem cofa się za biodro, ostrze leży płasko i tnie w przód, bez przechodzenia przez pion.
	# Skłon przesuwa mu barki, głowę i obie dłonie ok. 11 px w przód (`_squeeze_pose`), dlatego klucze cofają biodra i dłonie: w zapowiedzi ostrze
	# i lewa dłoń nie wchodzą w gracza przed nim (≤ 19 px), a w kontakcie głowa zostaje przed jego hełmem.
	# Bez nich `_clamp_blade` obracał zamach znad głowy skokami co 15° i ostrze falowało 25 → 14 → 24 → 10 → 63 → 13° zamiast się zamierzyć.
	"cleave_low": [[-1.0,{"lean": 2.0,"drop": 0.01,"shift": 0.0,"sway": 0.0,"head": 0.70,"pelvis_yaw": 0.0,"chest_yaw": 0.0,"wristR": 0.0,"wristL": 0.0,"hR": Vector3(0.09,0.92,0.72),"hL": Vector3(0.16,0.90,-0.70),"fR": Vector3.ZERO,"fL": Vector3.ZERO,"elbowR": Vector3.ZERO}],
		[-0.72,{"lean": 0.0,"drop": 0.07,"shift": -0.04,"sway": 0.015,"head": 0.50,"pelvis_yaw": -6.0,"chest_yaw": -12.0,"wristR": 78.0,"wristL": 8.0,"elbowR": Vector3(0.27,-0.45,0.29),"hR": Vector3(0.06,1.12,0.74),"hL": Vector3(0.32,1.10,-0.68),"fR": Vector3(0.04,0.04,0.0),"fL": Vector3(-0.08,0.0,0.0)}],
		[-0.52,{"lean": -3.0,"drop": 0.08,"shift": -0.06,"sway": 0.015,"head": 0.45,"pelvis_yaw": -9.0,"chest_yaw": -18.0,"wristR": 128.0,"wristL": 12.0,"elbowR": Vector3(0.45,-0.75,0.49),"hR": Vector3(-0.06,1.20,0.71),"hL": Vector3(0.42,1.22,-0.64),"fR": Vector3(0.06,0.05,0.0),"fL": Vector3(-0.10,0.0,0.0)}],
		[-0.34,{"lean": -6.0,"drop": 0.08,"shift": -0.07,"sway": 0.015,"head": 0.40,"pelvis_yaw": -11.0,"chest_yaw": -24.0,"wristR": 168.0,"wristL": 14.0,"elbowR": Vector3(0.45,-0.75,0.49),"hR": Vector3(-0.19,1.34,0.68),"hL": Vector3(0.48,1.28,-0.62),"fR": Vector3(0.06,0.06,0.0),"fL": Vector3(-0.10,0.0,0.0)}],
		[-0.18,{"lean": -7.0,"drop": 0.08,"shift": -0.07,"sway": 0.015,"head": 0.38,"pelvis_yaw": -12.0,"chest_yaw": -26.0,"wristR": 176.0,"wristL": 16.0,"elbowR": Vector3(-0.11,-0.87,-0.17),"hR": Vector3(-0.22,1.37,0.68),"hL": Vector3(0.50,1.30,-0.62),"fR": Vector3(0.08,0.05,0.0),"fL": Vector3(-0.10,0.0,0.0)}],
		[-0.12,{"lean": 0.0,"drop": 0.08,"shift": -0.02,"head": 0.46,"pelvis_yaw": -4.0,"chest_yaw": -12.0,"wristR": 140.0,"wristL": 6.0,"elbowR": Vector3(-0.23,-0.90,0.16),"hR": Vector3(-0.04,1.27,0.65),"hL": Vector3(0.40,1.22,-0.66),"fR": Vector3(0.11,0.03,0.0),"fL": Vector3(-0.11,0.0,0.0)}],
		[-0.06,{"lean": 8.0,"drop": 0.07,"shift": 0.03,"head": 0.53,"pelvis_yaw": 4.0,"chest_yaw": 4.0,"wristR": 88.0,"wristL": 0.0,"elbowR": Vector3(-0.69,-0.30,0.66),"hR": Vector3(0.28,1.33,0.58),"hL": Vector3(0.26,1.14,-0.71),"fR": Vector3(0.15,0.01,0.0),"fL": Vector3(-0.12,0.0,0.0)}],
		[0.0,{"lean": 18.0,"drop": 0.09,"shift": 0.06,"sway": -0.015,"head": 0.60,"pelvis_yaw": 8.0,"chest_yaw": 15.0,"wristR": 12.0,"wristL": -10.0,"elbowR": Vector3.ZERO,"hR": Vector3(0.26,1.12,0.56),"hL": Vector3(0.10,1.04,-0.76),"fR": Vector3(0.16,0.0,0.0),"fL": Vector3(-0.14,0.0,0.0)}],
		[0.10,{"lean": 29.0,"drop": 0.16,"shift": 0.08,"head": 0.45,"pelvis_yaw": 9.0,"chest_yaw": 17.0,"wristR": -6.0,"wristL": -12.0,"elbowR": Vector3.ZERO,"hR": Vector3(0.26,0.66,0.57),"hL": Vector3(0.06,0.92,-0.76),"fR": Vector3(0.16,0.0,0.0),"fL": Vector3(-0.14,0.0,0.0)}],
		[0.28,{"lean": 28.0,"drop": 0.15,"shift": 0.08,"head": 0.48,"pelvis_yaw": 9.0,"chest_yaw": 16.0,"wristR": -6.0,"wristL": -12.0,"hR": Vector3(0.26,0.67,0.57),"hL": Vector3(0.07,0.93,-0.76),"fR": Vector3(0.16,0.0,0.0),"fL": Vector3(-0.14,0.0,0.0)}],
		[0.58,{"lean": 11.0,"drop": 0.05,"shift": 0.03,"head": 0.65,"pelvis_yaw": 4.0,"chest_yaw": 6.0,"wristR": 0.0,"wristL": -2.0,"hR": Vector3(0.18,0.90,0.68),"hL": Vector3(0.14,0.90,-0.72),"fR": Vector3(0.06,0.0,0.0),"fL": Vector3(-0.06,0.0,0.0)}],
		[0.86,{"lean": 3.0,"drop": 0.015,"shift": 0.004,"sway": 0.0,"head": 0.70,"pelvis_yaw": 0.0,"chest_yaw": 0.0,"wristR": 0.0,"wristL": 0.0,"hR": Vector3(0.11,0.92,0.72),"hL": Vector3(0.16,0.90,-0.70),"fR": Vector3.ZERO,"fL": Vector3.ZERO}]],
	"cleave_tight": [[-1.0,{"lean": 2.0,"drop": 0.01,"shift": 0.0,"sway": 0.0,"head": 0.70,"pelvis_yaw": 0.0,"chest_yaw": 0.0,"wristR": 0.0,"wristL": 0.0,"hR": Vector3(0.09,0.92,0.72),"hL": Vector3(0.16,0.90,-0.70),"fR": Vector3.ZERO,"fL": Vector3.ZERO,"elbowR": Vector3.ZERO}],
		[-0.70,{"lean": 0.0,"drop": 0.07,"shift": -0.12,"sway": 0.015,"head": 0.50,"pelvis_yaw": -7.0,"chest_yaw": -14.0,"wristR": 34.0,"wristL": 8.0,"hR": Vector3(-0.46,1.00,0.76),"hL": Vector3(0.00,1.06,-0.68),"fR": Vector3(0.04,0.04,0.0),"fL": Vector3(-0.08,0.0,0.0)}],
		[-0.36,{"lean": -4.0,"drop": 0.08,"shift": -0.16,"sway": 0.015,"head": 0.42,"pelvis_yaw": -12.0,"chest_yaw": -28.0,"wristR": 44.0,"wristL": 14.0,"hR": Vector3(-0.58,1.04,0.78),"hL": Vector3(-0.06,1.16,-0.62),"fR": Vector3(0.06,0.06,0.0),"fL": Vector3(-0.10,0.0,0.0)}],
		[-0.18,{"lean": -5.0,"drop": 0.08,"shift": -0.16,"sway": 0.015,"head": 0.40,"pelvis_yaw": -13.0,"chest_yaw": -30.0,"wristR": 46.0,"wristL": 16.0,"hR": Vector3(-0.62,1.05,0.78),"hL": Vector3(-0.06,1.17,-0.62),"fR": Vector3(0.08,0.05,0.0),"fL": Vector3(-0.10,0.0,0.0)}],
		[-0.08,{"lean": 7.0,"drop": 0.08,"shift": -0.08,"head": 0.52,"pelvis_yaw": 2.0,"chest_yaw": 0.0,"wristR": 30.0,"wristL": 0.0,"hR": Vector3(-0.26,1.14,0.64),"hL": Vector3(-0.06,1.12,-0.70),"fR": Vector3(0.14,0.01,0.0),"fL": Vector3(-0.12,0.0,0.0)}],
		[0.0,{"lean": 18.0,"drop": 0.09,"shift": -0.07,"sway": -0.015,"head": 0.60,"pelvis_yaw": 8.0,"chest_yaw": 15.0,"wristR": 12.0,"wristL": -10.0,"hR": Vector3(0.19,1.12,0.58),"hL": Vector3(-0.04,1.04,-0.76),"fR": Vector3(0.16,0.0,0.0),"fL": Vector3(-0.14,0.0,0.0)}],
		[0.10,{"lean": 29.0,"drop": 0.16,"shift": -0.05,"head": 0.45,"pelvis_yaw": 9.0,"chest_yaw": 17.0,"wristR": -6.0,"wristL": -12.0,"hR": Vector3(0.21,0.66,0.59),"hL": Vector3(-0.04,0.92,-0.76),"fR": Vector3(0.16,0.0,0.0),"fL": Vector3(-0.14,0.0,0.0)}],
		[0.28,{"lean": 28.0,"drop": 0.15,"shift": -0.05,"head": 0.48,"pelvis_yaw": 9.0,"chest_yaw": 16.0,"wristR": -6.0,"wristL": -12.0,"hR": Vector3(0.21,0.67,0.59),"hL": Vector3(-0.04,0.93,-0.76),"fR": Vector3(0.16,0.0,0.0),"fL": Vector3(-0.14,0.0,0.0)}],
		[0.58,{"lean": 11.0,"drop": 0.05,"shift": 0.03,"head": 0.65,"pelvis_yaw": 4.0,"chest_yaw": 6.0,"wristR": 0.0,"wristL": -2.0,"hR": Vector3(0.18,0.90,0.68),"hL": Vector3(0.14,0.90,-0.72),"fR": Vector3(0.06,0.0,0.0),"fL": Vector3(-0.06,0.0,0.0)}],
		[0.86,{"lean": 3.0,"drop": 0.015,"shift": 0.004,"sway": 0.0,"head": 0.70,"pelvis_yaw": 0.0,"chest_yaw": 0.0,"wristR": 0.0,"wristL": 0.0,"hR": Vector3(0.11,0.92,0.72),"hL": Vector3(0.16,0.90,-0.70),"fR": Vector3.ZERO,"fL": Vector3.ZERO}]],
	"claw": [[-1.0,{"lean": 4.0,"hR": Vector3(0.08,0.85,0.44),"hL": Vector3(0.22,0.85,-0.44)}],
		[-0.40,{"pelvis_yaw": 8.0,"chest_yaw": -22.0,"wristR": -32.0,"wristL": 7.0,"claw": -0.35,"lean": 1.0,"drop": 0.03,"hR": Vector3(-0.27,1.89,0.71),"hL": Vector3(0.26,0.99,-0.48)}],
		[0.0,{"pelvis_yaw": -6.0,"chest_yaw": 19.0,"wristR": 24.0,"wristL": -8.0,"claw": -0.12,"lean": 15.0,"drop": 0.08,"hR": Vector3(0.98,1.06,0.10),"hL": Vector3(0.56,1.08,-0.34),"fR": Vector3(0.15,0,0),"fL": Vector3(-0.10,0,0)}],
		[0.18,{"pelvis_yaw": -8.0,"chest_yaw": 20.0,"wristR": 31.0,"wristL": -6.0,"claw": 0.62,"lean": 19.0,"hR": Vector3(0.74,0.83,-0.08)}], [0.70,{"pelvis_yaw": 0.0,"chest_yaw": 3.0,"wristR": 4.0,"wristL": 0.0,"claw": 0.2,"lean": 7.0,"drop": 0.03,"hR": Vector3(0.25,0.96,0.34)}]],
	# Stalker (STALKER_PLAN.md ST1.5): przyczajenie całym ciałem zamiast wyciągniętych rąk — biodra w tył i w dół, tułów nad kolanami,
	# głowa nisko, obie ręce szeroko ponad barkami (barki 1,37 H, oczy ok. 1,57 H) z rozczapierzonymi pazurami; w kontakcie wypad całym
	# ciałem do chwytu (dłonie do celu prowadzi enemy3d.gd `_authored_biped` od 68% zapowiedzi).
	"grab": [[-1.0,{"lean": 4.0,"drop": 0.02,"shift": 0.0,"head": 0.8,"hR": Vector3(0.12,0.82,0.38),"hL": Vector3(0.12,0.82,-0.38),"fR": Vector3.ZERO,"fL": Vector3.ZERO}],
		[-0.72,{"pelvis_yaw": 3.0,"chest_yaw": -6.0,"wristR": -18.0,"wristL": -15.0,"claw": -0.35,"lean": 9.0,"drop": 0.10,"shift": -0.07,"head": 0.40,"hR": Vector3(0.06,1.62,0.86),"hL": Vector3(0.03,1.58,-0.86),"fR": Vector3(0.12,0,0),"fL": Vector3(-0.14,0,0)}],
		[-0.45,{"pelvis_yaw": 4.0,"chest_yaw": -9.0,"wristR": -24.0,"wristL": -20.0,"claw": -0.35,"lean": 13.0,"drop": 0.15,"shift": -0.10,"head": 0.28,"hR": Vector3(0.02,1.84,0.96),"hL": Vector3(-0.01,1.80,-0.96),"fR": Vector3(0.16,0,0),"fL": Vector3(-0.18,0,0)}],
		[-0.18,{"pelvis_yaw": 3.0,"chest_yaw": -7.0,"wristR": -26.0,"wristL": -22.0,"claw": -0.35,"lean": 15.0,"drop": 0.16,"shift": -0.11,"head": 0.25,"hR": Vector3(0.08,1.88,0.92),"hL": Vector3(0.05,1.84,-0.92),"fR": Vector3(0.16,0,0),"fL": Vector3(-0.18,0,0)}],
		[0.0,{"pelvis_yaw": -2.0,"chest_yaw": 6.0,"wristR": 12.0,"wristL": 12.0,"claw": 0.12,"lean": 18.0,"drop": 0.08,"shift": 0.09,"head": 0.7,"hR": Vector3(1.02,1.28,0.20),"hL": Vector3(1.02,1.28,-0.20),"fR": Vector3(0.24,0,0),"fL": Vector3(-0.14,0,0)}],
		[0.22,{"pelvis_yaw": -2.0,"chest_yaw": 5.0,"wristR": 21.0,"wristL": 21.0,"claw": 1.05,"lean": 13.0,"drop": 0.06,"shift": 0.06,"head": 0.75,"hR": Vector3(0.88,1.24,0.13),"hL": Vector3(0.88,1.24,-0.13)}],
		[0.67,{"pelvis_yaw": 0.0,"chest_yaw": 1.0,"wristR": 2.0,"wristL": 2.0,"claw": 0.25,"lean": 5.0,"drop": 0.03,"shift": 0.01,"head": 0.8,"hR": Vector3(0.38,1.02,0.32),"hL": Vector3(0.38,1.02,-0.32),"fR": Vector3(0.04,0,0),"fL": Vector3(-0.02,0,0)}]],
	# Mimik (MIMIC_PLAN.md M6): chwyt z przebrania obiema rękami (pierwszy cios po demaskacji; widok trzyma pozę tuż po kontakcie przez
	# cały chwyt, enemy3d.gd `hold_sp`) i zwykły cios jedną ręką z góry. Klient zna rodzaj z `net_bits`, więc zapowiedzi różnią się sylwetką (etap 3).
	"grab_hold": [[-1.0,{"lean": 0.0,"drop": 0.0,"hR": Vector3(0.05,0.75,0.35),"hL": Vector3(0.05,0.75,-0.35)}],
		[-0.50,{"pelvis_yaw": 4.0,"chest_yaw": -10.0,"wristR": -14.0,"wristL": -9.0,"lean": -5.0,"head": 1.3,"hR": Vector3(0.22,1.32,0.42),"hL": Vector3(0.22,1.32,-0.42)}],
		[-0.24,{"pelvis_yaw": 6.0,"chest_yaw": -15.0,"wristR": -22.0,"wristL": -14.0,"lean": -8.0,"head": 1.2,"hR": Vector3(-0.09,1.52,0.54),"hL": Vector3(0.13,1.46,-0.50)}],
		[0.0,{"pelvis_yaw": -4.0,"chest_yaw": 9.0,"wristR": 13.0,"wristL": 16.0,"lean": 14.0,"drop": 0.06,"hR": Vector3(0.95,1.18,0.18),"hL": Vector3(0.95,1.18,-0.18)}],
		[0.20,{"pelvis_yaw": -2.0,"chest_yaw": 5.0,"wristR": 23.0,"wristL": 26.0,"lean": 12.0,"hR": Vector3(0.80,1.12,0.10),"hL": Vector3(0.80,1.12,-0.10)}]],
	# Przemiana (M7): szarpnięcie w tył z głową odrzuconą, potem garbi się nisko z rękami przy ziemi i skacze w chwyt (kontakt jak `grab_hold`).
	"morph": [[-1.0,{"lean": 0.0,"drop": 0.0,"head": 0.8,"hR": Vector3(0.05,0.75,0.35),"hL": Vector3(0.05,0.75,-0.35),"fR": Vector3(0.04,0,0),"fL": Vector3(-0.04,0,0)}],
		[-0.88,{"pelvis_yaw": 6.0,"chest_yaw": -14.0,"wristR": -26.0,"wristL": -11.0,"lean": -16.0,"drop": 0.02,"head": 1.7,"hR": Vector3(-0.02,0.98,0.46),"hL": Vector3(-0.02,0.98,-0.46)}],
		[-0.70,{"lean": -9.0,"head": 1.3,"hR": Vector3(0.04,0.86,0.48),"hL": Vector3(0.04,0.86,-0.48)}],
		[-0.42,{"pelvis_yaw": -5.0,"chest_yaw": 13.0,"wristR": 17.0,"wristL": 8.0,"lean": 24.0,"drop": 0.10,"head": 0.4,"hR": Vector3(0.30,0.42,0.50),"hL": Vector3(0.26,0.40,-0.50),"fR": Vector3(0.14,0,0),"fL": Vector3(-0.12,0,0)}],
		[-0.12,{"pelvis_yaw": 4.0,"chest_yaw": -10.0,"wristR": -12.0,"wristL": -6.0,"lean": 20.0,"drop": 0.13,"head": 0.6,"hR": Vector3(0.14,0.58,0.46),"hL": Vector3(0.12,0.56,-0.46),"fR": Vector3(0.18,0,0),"fL": Vector3(-0.16,0,0)}],
		[0.0,{"pelvis_yaw": -4.0,"chest_yaw": 9.0,"wristR": 13.0,"wristL": 16.0,"lean": 14.0,"drop": 0.06,"head": 0.8,"hR": Vector3(0.95,1.18,0.18),"hL": Vector3(0.95,1.18,-0.18),"fR": Vector3(0.22,0,0),"fL": Vector3(-0.12,0,0)}],
		[0.20,{"pelvis_yaw": -2.0,"chest_yaw": 5.0,"wristR": 23.0,"wristL": 26.0,"lean": 12.0,"hR": Vector3(0.80,1.12,0.10),"hL": Vector3(0.80,1.12,-0.10)}]],
	# Zwykły cios: jedna ręka uniesiona wysoko nad głowę i za siebie, druga wyciągnięta przed ciałem; potem cięcie z góry na skos przez tułów.
	# Uniesiona dłoń wystaje ponad hełm gracza, więc widać ją i w zwarciu, a z chwytem (obie ręce szeroko) nie da się jej pomylić.
	"jab": [[-1.0,{"lean": 0.0,"drop": 0.0,"hR": Vector3(0.05,0.75,0.35),"hL": Vector3(0.05,0.75,-0.35)}],
		[-0.62,{"pelvis_yaw": 6.0,"chest_yaw": -18.0,"wristR": -20.0,"wristL": -6.0,"lean": -6.0,"head": 1.1,"hR": Vector3(-0.10,1.86,0.40),"hL": Vector3(0.40,1.12,-0.34)}],
		[-0.24,{"pelvis_yaw": 8.0,"chest_yaw": -26.0,"wristR": -30.0,"wristL": -8.0,"lean": -9.0,"head": 1.1,"hR": Vector3(-0.22,2.14,0.32),"hL": Vector3(0.50,1.10,-0.30),"fR": Vector3(-0.06,0,0),"fL": Vector3(0.10,0,0)}],
		[0.0,{"pelvis_yaw": -8.0,"chest_yaw": 22.0,"wristR": 24.0,"wristL": -9.0,"lean": 13.0,"drop": 0.05,"hR": Vector3(0.92,1.06,0.12),"hL": Vector3(0.12,0.96,-0.44),"fR": Vector3(0.06,0,0),"fL": Vector3(0.02,0,0)}],
		[0.16,{"pelvis_yaw": -10.0,"chest_yaw": 28.0,"wristR": 14.0,"wristL": -6.0,"lean": 15.0,"drop": 0.07,"hR": Vector3(0.70,0.62,-0.10),"hL": Vector3(0.04,0.92,-0.46),"fR": Vector3(0.08,0,0)}],
		[0.55,{"pelvis_yaw": -2.0,"chest_yaw": 6.0,"wristR": 5.0,"wristL": 0.0,"lean": 4.0,"drop": 0.02,"hR": Vector3(0.36,0.80,0.26),"hL": Vector3(0.08,0.80,-0.38)}]],
	# Alarm Podsłuchacza (raport Podsluchacz-AAA, etap 2), trzy czytelne kroki: „usłyszał” (0,09 s: przykurcz, dłonie podrywają się pod pierś,
	# ciało zamiera do jednej trzeciej zapowiedzi), wdech (klatka w tył, łokcie za plecy, głowa w górę) i krzyk (klatka rzuca się w przód,
	# twarz w górę, jedna ręka nisko przed ciałem, druga odrzucona za plecy: rozpiętość widać z boku). Dłonie zostają poniżej barków, więc nie zasłaniają twarzy ani uszu i mieszczą się pod niską kładką.
	"alarm": [[-1.0,{"pelvis_yaw": 0.0,"chest_yaw": 0.0,"wristR": 0.0,"wristL": 0.0,"claw": 0.20,"lean": 6.0,"drop": 0.000,"shift": 0.00,"head": 0.80,"hR": Vector3(0.22,1.00,0.35),"hL": Vector3(0.16,1.08,-0.36),"fR": Vector3(0.03,0,0),"fL": Vector3(-0.03,0,0)}],
		[-0.9,{"pelvis_yaw": 1.0,"chest_yaw": -3.0,"wristR": -12.0,"wristL": -8.0,"claw": 0.55,"lean": 11.0,"drop": 0.070,"shift": -0.02,"head": 1.10,"hR": Vector3(0.30,1.00,0.34),"hL": Vector3(0.22,1.00,-0.36)}],
		[-0.66,{"pelvis_yaw": 1.0,"chest_yaw": -3.0,"wristR": -12.0,"wristL": -8.0,"claw": 0.55,"lean": 11.5,"drop": 0.075,"shift": -0.02,"head": 1.10,"hR": Vector3(0.30,1.01,0.34),"hL": Vector3(0.22,1.01,-0.36)}],
		[-0.38,{"pelvis_yaw": 3.0,"chest_yaw": -8.0,"wristR": -20.0,"wristL": -16.0,"claw": -0.10,"lean": -5.0,"drop": 0.020,"shift": -0.03,"head": 0.40,"hR": Vector3(-0.08,0.98,0.54),"hL": Vector3(-0.12,1.02,-0.54)}],
		[-0.12,{"pelvis_yaw": 4.0,"chest_yaw": -12.0,"wristR": -26.0,"wristL": -22.0,"claw": -0.35,"lean": -18.0,"drop": 0.030,"shift": -0.06,"head": 0.20,"hR": Vector3(-0.34,1.06,0.56),"hL": Vector3(-0.30,1.10,-0.62)}],
		[0.0,{"pelvis_yaw": -5.0,"chest_yaw": 10.0,"wristR": 18.0,"wristL": 18.0,"claw": -0.35,"lean": 20.0,"drop": 0.070,"shift": 0.08,"head": 2.30,"hR": Vector3(0.52,0.78,0.58),"hL": Vector3(-0.40,0.94,-0.70),"fR": Vector3(0.04,0,0),"fL": Vector3(-0.04,0,0)}],
		# krok w przód dopiero z krzykiem (klucz 0,1): w zapowiedzi obie stopy stoją
		# krzyk trwa tyle co pole ochronne (1,4 s = 0,8 powrotu): druga fala z płuc, powolne słabnięcie i dopiero na koniec wydech z opadnięciem rąk
		[0.1,{"pelvis_yaw": -6.0,"chest_yaw": 12.0,"wristR": 22.0,"wristL": 22.0,"claw": -0.35,"lean": 25.0,"drop": 0.085,"shift": 0.09,"head": 2.50,"hR": Vector3(0.58,0.74,0.62),"hL": Vector3(-0.48,0.98,-0.74),"fR": Vector3(0.16,0,0),"fL": Vector3(-0.12,0,0)}],
		[0.34,{"pelvis_yaw": -4.0,"chest_yaw": 8.0,"wristR": 16.0,"wristL": 16.0,"claw": -0.30,"lean": 17.0,"drop": 0.060,"shift": 0.07,"head": 2.30,"hR": Vector3(0.52,0.72,0.60),"hL": Vector3(-0.42,0.93,-0.70),"fR": Vector3(0.16,0,0),"fL": Vector3(-0.12,0,0)}],
		[0.52,{"pelvis_yaw": -6.0,"chest_yaw": 11.0,"wristR": 20.0,"wristL": 20.0,"claw": -0.34,"lean": 23.0,"drop": 0.080,"shift": 0.08,"head": 2.45,"hR": Vector3(0.56,0.74,0.62),"hL": Vector3(-0.46,0.96,-0.72),"fR": Vector3(0.16,0,0),"fL": Vector3(-0.12,0,0)}],
		[0.76,{"pelvis_yaw": -2.0,"chest_yaw": 5.0,"wristR": 8.0,"wristL": 8.0,"claw": -0.18,"lean": 17.0,"drop": 0.070,"shift": 0.06,"head": 2.00,"hR": Vector3(0.44,0.68,0.54),"hL": Vector3(-0.32,0.86,-0.62),"fR": Vector3(0.13,0,0),"fL": Vector3(-0.1,0,0)}],
		[0.88,{"pelvis_yaw": 0.0,"chest_yaw": 0.0,"wristR": -4.0,"wristL": -4.0,"claw": 0.10,"lean": 14.0,"drop": 0.060,"shift": 0.02,"head": 0.80,"hR": Vector3(0.20,0.66,0.44),"hL": Vector3(-0.08,0.72,-0.46),"fR": Vector3(0.06,0,0),"fL": Vector3(-0.05,0,0)}]],
	# Kapłan krzyczy (raport Kaplan-AAA etap 2): zwija się — ugięte nogi, dłonie przy piersi, głowa w dół — i gwałtownie się otwiera, jedna ręka
	# w przód, druga w tył. Do 1.7.1074 unosił obie dłonie nad głowę jak przy wezwaniu, choć na krzyk trzeba uciekać, a na wezwanie strzelać.
	"ritual": [[-1.0,{"lean": 1.0,"drop": 0.0,"shift": 0.0,"head": 0.8,"hR": Vector3(0.05,0.76,0.35),"hL": Vector3(0.05,0.76,-0.35)}],
		[-0.60,{"pelvis_yaw": -2.0,"chest_yaw": 4.0,"wristR": -10.0,"wristL": -10.0,"claw": 0.5,"lean": 21.0,"drop": 0.11,"shift": -0.03,"head": -0.2,"hR": Vector3(0.24,1.20,0.16),"hL": Vector3(0.22,1.18,-0.16)}],
		[-0.16,{"pelvis_yaw": -4.0,"chest_yaw": 7.0,"wristR": -16.0,"wristL": -16.0,"claw": 0.8,"lean": 28.0,"drop": 0.17,"shift": -0.05,"head": -0.5,"hR": Vector3(0.20,1.14,0.12),"hL": Vector3(0.18,1.12,-0.12)}],
		[0.0,{"pelvis_yaw": -3.0,"chest_yaw": 8.0,"wristR": 14.0,"wristL": 14.0,"claw": -0.40,"lean": -15.0,"drop": 0.0,"shift": 0.05,"head": 0.5,"hR": Vector3(0.82,1.40,0.62),"hL": Vector3(-0.64,1.30,-0.66)}],
		[0.30,{"pelvis_yaw": -1.0,"chest_yaw": 4.0,"wristR": 8.0,"wristL": 8.0,"claw": -0.2,"lean": -8.0,"drop": 0.02,"shift": 0.03,"head": 0.7,"hR": Vector3(0.66,1.24,0.56),"hL": Vector3(-0.48,1.16,-0.60)}]],
	# Kapłan wzywa (ELITE_PLACEMENT_PLAN.md K4): wyprostowany, ręce wysoko i szeroko, w literę V także z boku; potem zamach ku ziemi, po którym
	# Trzoski idą z ciemności.
	"summon": [[-1.0,{"lean": 1.0,"drop": 0.0,"head": 0.8,"hR": Vector3(0.05,0.76,0.35),"hL": Vector3(0.05,0.76,-0.35)}],
		[-0.72,{"pelvis_yaw": 2.0,"chest_yaw": -5.0,"wristR": -13.0,"wristL": -10.0,"claw": -0.1,"lean": -2.0,"hR": Vector3(0.26,1.42,0.52),"hL": Vector3(-0.22,1.42,-0.52)}],
		[-0.38,{"pelvis_yaw": 4.0,"chest_yaw": -9.0,"wristR": -22.0,"wristL": -17.0,"claw": -0.3,"lean": -5.0,"head": 1.2,"hR": Vector3(0.36,1.92,0.42),"hL": Vector3(-0.34,1.94,-0.42)}],
		[-0.12,{"pelvis_yaw": 5.0,"chest_yaw": -12.0,"wristR": -27.0,"wristL": -22.0,"claw": -0.35,"lean": -7.0,"head": 1.3,"hR": Vector3(0.40,1.99,0.38),"hL": Vector3(-0.38,2.01,-0.38)}],
		[0.0,{"pelvis_yaw": -5.0,"chest_yaw": 13.0,"wristR": 23.0,"wristL": 17.0,"claw": 0.6,"lean": 17.0,"drop": 0.12,"head": 0.7,"hR": Vector3(0.72,0.52,0.50),"hL": Vector3(0.72,0.52,-0.50)}],
		[0.30,{"pelvis_yaw": -2.0,"chest_yaw": 5.0,"wristR": 8.0,"wristL": 7.0,"claw": 0.28,"lean": 14.0,"drop": 0.10,"hR": Vector3(0.66,0.60,0.50),"hL": Vector3(0.66,0.60,-0.50)}]],
	# Przerwane wezwanie (raport Kaplan-AAA etap 2): głowa i barki odrzucone w tył, ręce rozrzucone na boki — odwrotnie niż skłon w przód po udanym.
	"summon_break": [[-1.0,{"lean": 1.0,"drop": 0.0,"shift": 0.0,"head": 0.8,"hR": Vector3(0.05,0.76,0.35),"hL": Vector3(0.05,0.76,-0.35)}],
		[0.0,{"pelvis_yaw": 4.0,"chest_yaw": -8.0,"claw": -0.3,"lean": -14.0,"shift": -0.03,"head": 0.0,"hR": Vector3(0.48,1.72,0.62),"hL": Vector3(-0.52,1.74,-0.62)}],
		[0.16,{"pelvis_yaw": 7.0,"chest_yaw": -15.0,"wristR": 20.0,"wristL": 20.0,"claw": -0.45,"lean": -36.0,"drop": 0.06,"shift": -0.12,"head": -0.3,"hR": Vector3(0.52,1.24,0.86),"hL": Vector3(-0.74,1.30,-0.86)}],
		[0.44,{"pelvis_yaw": 4.0,"chest_yaw": -8.0,"wristR": 10.0,"wristL": 10.0,"claw": -0.2,"lean": -20.0,"drop": 0.07,"shift": -0.06,"head": -0.2,"hR": Vector3(0.38,0.94,0.70),"hL": Vector3(-0.52,0.96,-0.70)}],
		[0.76,{"pelvis_yaw": 0.0,"chest_yaw": 0.0,"wristR": 0.0,"wristL": 0.0,"claw": 0.1,"lean": 7.0,"drop": 0.05,"shift": 0.0,"head": 0.3,"hR": Vector3(0.18,0.80,0.44),"hL": Vector3(-0.06,0.80,-0.44)}]],
	# Kapłan leczy: unosi jedną rękę, od razu i wysoko. Klatka kontaktu to zwykła poza, bo gest startuje od razu z `trigger`, bez zapowiedzi.
	"bless": [[-1.0,{"lean": 1.0,"head": 0.8,"hR": Vector3(0.05,0.76,0.35),"hL": Vector3(0.05,0.76,-0.35)}],
		[0.0,{"lean": 1.0,"head": 0.8,"hR": Vector3(0.05,0.76,0.35),"hL": Vector3(0.05,0.76,-0.35)}],
		[0.31,{"pelvis_yaw": -4.0,"chest_yaw": 10.0,"wristR": -16.0,"wristL": 3.0,"claw": -0.24,"lean": -3.0,"head": 1.1,"hR": Vector3(0.62,1.58,0.30),"hL": Vector3(0.06,0.80,-0.36)}],
		[0.66,{"pelvis_yaw": -3.0,"chest_yaw": 8.0,"wristR": -9.0,"wristL": 1.0,"claw": -0.15,"lean": -3.0,"head": 1.1,"hR": Vector3(0.66,1.66,0.30),"hL": Vector3(0.06,0.80,-0.36)}]],
	# Leczenie między pełnymi gestami (co 1 s): ta sama ręka, tylko do piersi.
	"mend": [[-1.0,{"lean": 1.0,"hR": Vector3(0.05,0.76,0.35),"hL": Vector3(0.05,0.76,-0.35)}],
		[0.0,{"lean": 1.0,"hR": Vector3(0.05,0.76,0.35),"hL": Vector3(0.05,0.76,-0.35)}],
		[0.24,{"chest_yaw": 6.0,"wristR": -12.0,"claw": -0.2,"lean": -1.0,"hR": Vector3(0.52,1.20,0.28),"hL": Vector3(0.06,0.78,-0.35)}],
		[0.60,{"chest_yaw": 5.0,"wristR": -8.0,"claw": -0.12,"lean": -1.0,"hR": Vector3(0.50,1.18,0.28),"hL": Vector3(0.06,0.78,-0.35)}]],
	# Pełzacze (enemy3d.gd `_pose_crawler`): `arm` i `leg` to wymach ramion i ud w stopniach, + = w przód (+X szkieletu). Zapowiedź —
	# ręce cofnięte, uda podciągnięte pod tułów (dłonie i stopy i tak trzyma na gruncie IK podparcia); kontakt — wyrzut rąk w przód
	# i odbicie udami w tył. Do 1.7.854 znak `arm` był odwrotny: Skoczek i Żerca chwytały rękami za barkami (ENEMY_POLISH_PLAN.md E1).
	"pounce": [[-1.0,{"lean": 0.0,"shift": 0.0,"lift": 0.0,"arm": 0.0,"leg": 0.0}],[-0.35,{"lean": -12.0,"shift": -0.10,"arm": -24.0,"leg": 20.0}],
		[0.0,{"lean": 16.0,"shift": 0.14,"arm": 46.0,"leg": -20.0}], [0.20,{"lean": 19.0,"arm": 34.0,"leg": -12.0}], [0.65,{"lean": 4.0,"shift": 0.04,"arm": 6.0,"leg": 5.0}]],
	# Żerca stoi wtedy 10,5 px przed graczem (enemy_devourer.gd STOP_GAP), a czaszka wystaje 7 px przed kość głowy: do samego ciosu trzyma ją cofniętą,
	# żeby nie zasłaniała gracza, a dłonie sięgają jego środka, nie dalej (raport Zerca-AAA etap 3).
	"snatch": [[-1.0,{"lean": 0.0,"shift": 0.0,"lift": 0.0,"arm": 0.0,"leg": 0.0}],[-0.80,{"lean": -9.0,"shift": -0.09,"arm": -9.0}],[-0.45,{"lean": -12.0,"shift": -0.12,"arm": -16.0}],
		[-0.02,{"lean": -10.0,"shift": -0.10,"arm": -10.0,"leg": 0.0}],
		[0.0,{"lean": -4.0,"shift": -0.06,"arm": 33.0,"leg": -10.0}], [0.08,{"lean": 9.0,"shift": 0.0,"arm": 31.0,"leg": -10.0}], [0.26,{"lean": 6.0,"shift": 0.0,"arm": 21.0}], [0.70,{"lean": 2.0,"shift": 0.0,"arm": 5.0,"leg": 0.0}]],
	"bite": BITE_KEYS, "snap": BITE_KEYS,
	# Trzosek przy deskach (raport Trzosek-AAA L10): łapy i tułów prowadzi wolf_motion.gd `paws_on_boards`, klip niesie tylko czasy ciosu
	"rake": [[-1.0,{"pitch": 0.0,"arch": 0.0,"shift": 0.0}],[0.0,{"pitch": 0.0,"arch": 0.0,"shift": 0.0}]],
	"dive": [[-1.0,{"roll": 0.0,"shift": 0.0,"lift": 0.0,"wing": 30.0}],[-0.40,{"roll": 10.0,"shift": -0.04,"lift": 0.08,"wing": 58.0}],
		[0.0,{"roll": -32.0,"shift": 0.22,"lift": -0.14,"wing": 18.0}], [0.20,{"roll": -25.0,"shift": 0.18,"lift": -0.10,"wing": -16.0}]],
	"charge": [[-1.0,{"lean": 5.0,"drop": 0.02,"claw": 0.35,"hR": Vector3(0.10,0.82,0.58),"hL": Vector3(0.10,0.82,-0.58)}],
		[-0.45,{"lean": 18.0,"drop": 0.10,"claw": 0.95,"hR": Vector3(-0.14,0.78,0.62),"hL": Vector3(-0.14,0.78,-0.62)}],
		[0.0,{"lean": 28.0,"drop": 0.15,"claw": 1.15,"hR": Vector3(-0.26,0.76,0.66),"hL": Vector3(-0.26,0.76,-0.66)}],
		[0.55,{"lean": 28.0,"drop": 0.16,"claw": 1.15,"hR": Vector3(-0.20,0.74,0.68),"hL": Vector3(-0.20,0.74,-0.68)}]],
	# Zapowiedź szarży Wołka (raport Wolek-AAA A2, `charge.clip` w enemy_defs): odchylenie z prychnięciem (łeb w górę, para z nozdrzy),
	# opad na kostki dłoni przed barkami, dwa grzebnięcia prawą stopą w tył (stopa tuż nad gruntem, żeby kotwica jej nie trzymała),
	# na koniec zaparcie stopy za biodrem. Kontakt oddaje ciało galopowi z przejściem (enemy3d.gd RELEASES), więc dalsza część klipu nie gra.
	"charge_paw": [[-1.0,{"lean": 1.0,"drop": 0.01,"shift": 0.0,"head": 0.6,"claw": 0.22,"wristR": 0.0,"wristL": 0.0,"hR": Vector3(0.33,1.02,1.04),"hL": Vector3(0.30,1.02,-1.04),"fR": Vector3.ZERO,"fL": Vector3.ZERO}],
		[-0.86,{"lean": -10.0,"drop": 0.0,"shift": -0.06,"head": 1.6,"claw": 0.8,"hR": Vector3(0.44,1.22,0.96),"hL": Vector3(0.41,1.20,-0.96)}],
		[-0.66,{"lean": 32.0,"drop": 0.13,"shift": 0.02,"head": 0.35,"claw": 1.2,"wristR": 10.0,"wristL": 10.0,"hR": Vector3(0.70,0.52,0.66),"hL": Vector3(0.66,0.52,-0.66),"fR": Vector3.ZERO,"fL": Vector3.ZERO}],
		[-0.56,{"lean": 34.0,"drop": 0.13,"fR": Vector3(0.10,0.15,0.0)}],
		[-0.44,{"lean": 36.0,"drop": 0.14,"fR": Vector3(-0.40,0.04,0.0)}],
		[-0.34,{"lean": 35.0,"drop": 0.13,"fR": Vector3(0.08,0.14,0.0)}],
		[-0.22,{"lean": 37.0,"drop": 0.14,"fR": Vector3(-0.42,0.04,0.0)}],
		[-0.10,{"lean": 38.0,"drop": 0.15,"shift": 0.04,"head": 0.3,"hR": Vector3(0.72,0.52,0.66),"hL": Vector3(0.68,0.52,-0.66),"fR": Vector3(-0.24,0.0,0.0),"fL": Vector3(0.04,0.0,0.0)}],
		[0.0,{"lean": 39.0,"drop": 0.15,"shift": 0.05,"head": 0.3,"claw": 1.2,"wristR": 10.0,"wristL": 10.0,"hR": Vector3(0.74,0.52,0.66),"hL": Vector3(0.70,0.52,-0.66),"fR": Vector3(-0.26,0.0,0.0),"fL": Vector3(0.04,0.0,0.0)}]],
	# Zapowiedź szarży Rzeźnika (raport Rzeznik-AAA A1/L3, `charge.clip` w enemy_defs, RELEASES): wdech z cofnięciem tasaka na wysokości pasa
	# (szeroko poza fartuch i wysoko nad gruntem, ostrze ułożone po skosie w tył), potem niski przysiad i zaparcie nóg z lewym barkiem do taranu;
	# kontakt płynnie oddaje ciało szarży `sp=2` (enemy3d.gd `charge` + `charge_dir`).
	"charge_butcher": [[-1.0,{"lean": 2.0,"drop": 0.01,"shift": 0.0,"head": 0.7,"pelvis_yaw": 0.0,"chest_yaw": 0.0,"wristR": 0.0,"wristL": 0.0,"hR": Vector3(0.09,0.92,0.72),"hL": Vector3(0.16,0.90,-0.70),"fR": Vector3.ZERO,"fL": Vector3.ZERO}],
		[-0.78,{"lean": -6.0,"drop": 0.02,"shift": -0.04,"head": 1.3,"pelvis_yaw": -4.0,"chest_yaw": -10.0,"wristR": -40.0,"hR": Vector3(-0.16,1.12,0.76),"hL": Vector3(0.32,0.96,-0.72),"fR": Vector3(0.10,0.0,0.0),"fL": Vector3(-0.16,0.04,0.0)}],
		[-0.45,{"lean": 20.0,"drop": 0.13,"shift": -0.05,"head": 0.35,"pelvis_yaw": -8.0,"chest_yaw": -16.0,"wristR": -58.0,"hR": Vector3(-0.24,1.12,0.78),"hL": Vector3(0.42,0.92,-0.72),"fR": Vector3(0.18,0.0,0.0),"fL": Vector3(-0.28,0.0,0.0)}],
		[-0.14,{"lean": 26.0,"drop": 0.16,"shift": -0.04,"head": 0.3,"pelvis_yaw": -10.0,"chest_yaw": -20.0,"wristR": -62.0,"hR": Vector3(-0.26,1.12,0.78),"hL": Vector3(0.48,0.92,-0.72),"fR": Vector3(0.20,0.0,0.0),"fL": Vector3(-0.30,0.0,0.0)}],
		[0.0,{"lean": 26.0,"drop": 0.16,"shift": 0.05,"head": 0.35,"pelvis_yaw": -6.0,"chest_yaw": -12.0,"wristR": -34.0,"hR": Vector3(-0.22,1.12,0.78),"hL": Vector3(0.44,0.94,-0.74),"fR": Vector3(0.22,0.0,0.0),"fL": Vector3(-0.20,0.06,0.0)}]],
	# Rzut skrzynią (WOLEK_PLAN.md W5): szeroki chwyt oburącz nisko, dźwignięcie nad głowę, pełne wypchnięcie w przód i otwarcie palców.
	"throw": [[-1.0,{"lean": 1.0,"drop": 0.01,"shift": 0.0,"wristR": 0.0,"wristL": 0.0,"claw": 0.22,"hR": Vector3(0.32,0.98,0.94),"hL": Vector3(0.30,0.98,-0.94),"fR": Vector3.ZERO}],
		[-0.74,{"lean": 30.0,"drop": 0.20,"shift": 0.06,"wristR": 10.0,"wristL": 10.0,"claw": 0.95,"hR": Vector3(1.17,0.62,0.66),"hL": Vector3(1.15,0.62,-0.66),"fR": Vector3(0.10,0.0,0.0)}],
		[-0.38,{"lean": -10.0,"drop": 0.02,"shift": -0.05,"wristR": -12.0,"wristL": -12.0,"claw": 1.10,"hR": Vector3(0.28,2.34,0.72),"hL": Vector3(0.26,2.34,-0.72),"fR": Vector3(0.04,0.04,0.0)}],
		[-0.14,{"lean": -14.0,"drop": 0.0,"shift": -0.07,"wristR": -16.0,"wristL": -16.0,"claw": 1.10,"hR": Vector3(0.14,2.50,0.70),"hL": Vector3(0.12,2.50,-0.70),"fR": Vector3(0.10,0.06,0.0)}],
		[0.0,{"lean": 16.0,"drop": 0.07,"shift": 0.10,"wristR": 12.0,"wristL": 12.0,"claw": -0.30,"hR": Vector3(1.52,1.88,0.62),"hL": Vector3(1.50,1.88,-0.62),"fR": Vector3(0.20,0.0,0.0)}],
		[0.26,{"lean": 19.0,"drop": 0.09,"shift": 0.10,"wristR": 6.0,"wristL": 6.0,"claw": -0.15,"hR": Vector3(1.40,1.44,0.66),"hL": Vector3(1.38,1.44,-0.66),"fR": Vector3(0.18,0.0,0.0)}],
		[0.72,{"lean": 6.0,"drop": 0.03,"shift": 0.02,"wristR": 2.0,"wristL": 2.0,"claw": 0.22,"hR": Vector3(0.46,1.02,0.86),"hL": Vector3(0.44,1.02,-0.86),"fR": Vector3(0.05,0.0,0.0)}]],
	# Rzut głazem (WOLEK_PLAN.md W5): zagarnięcie z gruntu, szeroki zamach prawą ręką ponad barkiem i pełny wyrzut z przeciwwagą lewej ręki.
	"throw_boulder": [[-1.0,{"lean": 1.0,"drop": 0.01,"shift": 0.0,"pelvis_yaw": 0.0,"chest_yaw": 0.0,"wristR": 0.0,"wristL": 0.0,"claw": 0.22,"hR": Vector3(0.32,0.98,0.94),"hL": Vector3(0.30,0.98,-0.94),"fR": Vector3.ZERO}],
		[-0.72,{"lean": 25.0,"drop": 0.20,"shift": 0.04,"pelvis_yaw": -6.0,"chest_yaw": -12.0,"wristR": 12.0,"wristL": 6.0,"claw": 1.25,"hR": Vector3(0.72,0.48,0.44),"hL": Vector3(0.56,0.68,-0.58),"fR": Vector3(0.08,0.0,0.0)}],
		[-0.24,{"lean": -12.0,"drop": 0.02,"shift": -0.06,"pelvis_yaw": -10.0,"chest_yaw": -18.0,"wristR": -14.0,"wristL": 0.0,"claw": 1.30,"hR": Vector3(-0.22,2.66,0.74),"hL": Vector3(0.74,1.42,-0.66),"fR": Vector3(0.06,0.06,0.0)}],
		[0.0,{"lean": 17.0,"drop": 0.07,"shift": 0.10,"pelvis_yaw": 10.0,"chest_yaw": 16.0,"wristR": 10.0,"wristL": -6.0,"claw": -0.30,"hR": Vector3(1.60,1.94,0.44),"hL": Vector3(-0.10,0.96,-0.78),"fR": Vector3(0.22,0.0,0.0)}],
		[0.26,{"lean": 20.0,"drop": 0.09,"shift": 0.09,"pelvis_yaw": 12.0,"chest_yaw": 18.0,"wristR": 4.0,"wristL": -4.0,"claw": -0.15,"hR": Vector3(1.36,1.26,0.28),"hL": Vector3(-0.08,0.92,-0.80),"fR": Vector3(0.18,0.0,0.0)}],
		[0.72,{"lean": 5.0,"drop": 0.03,"shift": 0.02,"pelvis_yaw": 3.0,"chest_yaw": 4.0,"wristR": 2.0,"wristL": 0.0,"claw": 0.22,"hR": Vector3(0.44,1.00,0.88),"hL": Vector3(0.42,1.00,-0.88),"fR": Vector3(0.04,0.0,0.0)}]],
	# Gesty (enemy3d.gd GESTURES — bez obwódki, waga wchodzi płynnie; raport Wolek-AAA 2026-12-18). Kontakt 0,05 s to tylko początek: cały gest leży
	# w części „odzyskania”, jak `bless` Kapłana.
	# Ryk Wołka przy „zauważył cię” (L4): krótkie zebranie się z głową w dół (wdech), potem pierś do góry, łeb odrzucony, ramiona szeroko w górze
	# z zaciśniętymi pięściami — z boku sylwetka rośnie ponad garb; na końcu osiada i rusza.
	"roar": [[-1.0,{"lean": 1.0,"drop": 0.01,"shift": 0.0,"head": 0.6,"claw": 0.22,"wristR": 0.0,"wristL": 0.0,"hR": Vector3(0.33,1.02,1.04),"hL": Vector3(0.30,1.02,-1.04)}],
		[0.0,{"lean": 2.0,"drop": 0.03,"shift": 0.0,"head": 0.5,"claw": 0.5,"hR": Vector3(0.36,0.96,1.0),"hL": Vector3(0.33,0.96,-1.0)}],
		[0.16,{"lean": 10.0,"drop": 0.08,"shift": 0.03,"head": 0.3,"claw": 1.0,"hR": Vector3(0.42,0.80,0.92),"hL": Vector3(0.40,0.80,-0.92)}],
		[0.36,{"lean": -22.0,"drop": 0.0,"shift": -0.08,"head": 2.0,"claw": 1.35,"wristR": -24.0,"wristL": -24.0,"hR": Vector3(0.30,2.05,1.18),"hL": Vector3(0.26,2.00,-1.18)}],
		[0.62,{"lean": -18.0,"drop": 0.01,"shift": -0.07,"head": 1.85,"claw": 1.30,"wristR": -20.0,"wristL": -20.0,"hR": Vector3(0.34,1.92,1.20),"hL": Vector3(0.30,1.88,-1.20)}],
		[0.84,{"lean": -2.0,"drop": 0.02,"shift": 0.0,"head": 0.8,"claw": 0.5,"wristR": 0.0,"wristL": 0.0,"hR": Vector3(0.30,1.08,1.08),"hL": Vector3(0.28,1.06,-1.06)}]],
	# Ryk Rzeźnika przy „zauważył cię” (raport Rzeznik-AAA L5, GESTURES): otwarta, szeroka sylwetka — głowa odchylona w górę (oczy w oczodołach),
	# lewa ręka z rozczapierzonymi pazurami wyrzucona w przód-górę, prawa cofnięta szeroko w tył z tasakiem uniesionym za barkiem (poniżej 48 px
	# stropu Pompowni, bez zasłaniania lewej ręki i bez ściskania bicepsa), na końcu powrót do postawy marszu. `elbowR` i pośrednie klucze `hR`
	# prowadzą rękę w drodze za bark i z powrotem: ramię mijało tam domyślny kierunek łokcia, więc łokieć przeskakiwał o 12 px, przedramię skręcało
	# się o 91°, a tasak obracał o 168° w jednej klatce.
	"butcher_roar": [[-1.0,{"lean": 2.0,"drop": 0.01,"shift": 0.0,"head": 0.7,"chest_yaw": 0.0,"claw": 0.2,"wristR": 0.0,"wristL": 0.0,"elbowR": Vector3.ZERO,"hR": Vector3(0.09,0.92,0.72),"hL": Vector3(0.16,0.90,-0.70)}],
		[0.0,{"lean": 6.0,"drop": 0.06,"shift": 0.02,"head": 0.4,"chest_yaw": 0.0,"claw": 0.1,"wristR": 0.0,"wristL": 0.0,"elbowR": Vector3(0.40,0.19,0.06),"hR": Vector3(0.08,0.92,0.74),"hL": Vector3(0.24,0.94,-0.70)}],
		[0.06,{"elbowR": Vector3(0.24,-0.67,0.48)}], [0.08,{"hR": Vector3(-0.13,1.28,0.83)}], [0.12,{"elbowR": Vector3(-0.77,-0.57,0.27)}],
		[0.16,{"hR": Vector3(-0.16,1.65,0.86)}], [0.18,{"elbowR": Vector3(-0.16,-0.04,-0.09)}],
		[0.24,{"lean": -13.0,"drop": 0.0,"shift": -0.05,"head": -0.35,"chest_yaw": -16.0,"claw": -0.35,"wristR": -10.0,"wristL": -14.0,"elbowR": Vector3(-0.47,-0.88,0.09),"hR": Vector3(-0.54,1.49,0.73),"hL": Vector3(0.50,1.74,-0.58)}],
		[0.34,{"elbowR": Vector3.ZERO}], [0.40,{"elbowR": Vector3.ZERO}], [0.50,{"elbowR": Vector3(0.65,-0.57,0.50)}],
		[0.58,{"lean": -10.0,"drop": 0.01,"shift": -0.04,"head": -0.30,"chest_yaw": -12.0,"claw": -0.30,"wristR": -8.0,"wristL": -10.0,"elbowR": Vector3(-0.17,-0.64,0.32),"hR": Vector3(-0.50,1.46,0.74),"hL": Vector3(0.46,1.66,-0.60)}],
		[0.64,{"elbowR": Vector3(0.13,-0.46,-0.25)}], [0.67,{"hR": Vector3(-0.24,1.38,0.77)}], [0.70,{"elbowR": Vector3(0.20,-0.85,0.39)}],
		[0.76,{"elbowR": Vector3(0.51,-0.42,-0.47),"hR": Vector3(0.16,1.30,0.97)}],
		[0.86,{"lean": 2.0,"drop": 0.02,"shift": 0.0,"head": 0.75,"chest_yaw": 0.0,"claw": 0.2,"wristR": 0.0,"wristL": 0.0,"elbowR": Vector3(0.11,-0.30,-0.49),"hR": Vector3(0.09,0.92,0.72),"hL": Vector3(0.16,0.90,-0.70)}],
		[0.97,{"elbowR": Vector3.ZERO}]],
	# Otrząśnięcie na końcu ogłuszenia (A5): z pozy `stun` (nisko, łeb zwisa) kilka coraz słabszych przechyłów łba, prostowanie i krótkie parsknięcie
	# z głową w górze. Bez kanałów dłoni — ręce zostają z pozy pod spodem (ogłuszenie → spoczynek).
	"shake": [[-1.0,{"lean": 1.0,"drop": 0.01,"shift": 0.0,"head": 0.6,"head_roll": 0.0}],
		[0.0,{"lean": 18.0,"drop": 0.26,"shift": 0.02,"head": -0.15,"head_roll": 0.0}],
		[0.12,{"lean": 16.0,"drop": 0.22,"head": 0.15,"head_roll": 24.0}],
		[0.26,{"lean": 13.0,"drop": 0.17,"head": 0.35,"head_roll": -26.0}],
		[0.40,{"lean": 9.0,"drop": 0.12,"head": 0.5,"head_roll": 18.0}],
		[0.54,{"lean": 6.0,"drop": 0.07,"head": 0.6,"head_roll": -9.0}],
		[0.70,{"lean": -6.0,"drop": 0.03,"shift": -0.03,"head": 1.1,"head_roll": 0.0}],
		[0.86,{"lean": 0.0,"drop": 0.01,"shift": 0.0,"head": 0.7,"head_roll": 0.0}]],
	# Stalker na kolanach (STALKER_PLAN.md ST3.5, stalker.gd COWER_TIME 1,8 s; do 1.7.901 na miejscu tego klipu był `recoil`, odrzut 0,7 s):
	# szarpnięcie, biodra spadają na piętę, kolano od strony kamery uderza o ziemię w KNEE_AT, a pazury drugiej ręki wbijają się w nią chwilę
	# potem; przedramię od strony kamery nad głową, łokieć ku strzelcowi. Pod koniec podnosi głowę i patrzy spod ręki na strzelca (decyzja D1 a:
	# opór, nie ból), odpycha się od ziemi i wstaje z krokiem. Klęczy prawe kolano; zwrócony w lewo gra odbicie `cower_l`. Kanały tylko tego
	# klipu: `toeR` (rad, pięta w górę), `kpole` (kolana w przód i w dół), `elbowR` (kierunek łokcia, długość = waga).
	"cower": [[-1.0,{"lean": 5.0,"drop": 0.02,"shift": 0.0,"head": 0.8,"head_roll": 0.0,"claw": 0.2,"pelvis_yaw": 0.0,"chest_yaw": 0.0,"roll": 0.0,"hR": Vector3(0.05,0.94,0.44),"hL": Vector3(0.05,0.94,-0.44),"fR": Vector3(0.04,0,0),"fL": Vector3(-0.04,0,0),"toeR": 0.0,"kpole": Vector3(1.0,0.1,0.0),"elbowR": Vector3.ZERO}],
		[0.0,{"lean": 12.0,"drop": 0.07,"shift": -0.02,"head": 0.7,"head_roll": 4.0,"claw": -0.2,"hR": Vector3(0.20,1.24,0.30),"hL": Vector3(0.12,0.98,-0.50),"fR": Vector3(0.0,0.03,0),"fL": Vector3(0.04,0,0),"toeR": 0.25,"elbowR": Vector3(0.45,0.10,0.15)}],
		[0.075,{"lean": 34.0,"drop": 0.24,"shift": -0.04,"head": 0.5,"head_roll": 7.0,"chest_yaw": 6.0,"roll": -5.0,"hR": Vector3(0.28,1.34,0.12),"hL": Vector3(0.30,0.66,-0.36),"fR": Vector3(-0.12,0.06,0),"fL": Vector3(0.22,0,0),"toeR": 0.9,"kpole": Vector3(1.0,-0.2,0.0),"elbowR": Vector3(0.90,0.20,0.30)}],
		[0.155,{"lean": 55.0,"drop": 0.555,"shift": -0.05,"head": 0.36,"head_roll": 5.0,"claw": 0.15,"chest_yaw": 10.0,"roll": -9.0,"hR": Vector3(0.22,0.93,0.07),"hL": Vector3(0.36,0.27,-0.24),"fR": Vector3(-0.16,0.05,0),"fL": Vector3(0.32,0,0),"toeR": 1.13,"kpole": Vector3(1.0,-0.3,0.0),"elbowR": Vector3(0.95,0.15,0.28)}],
		[0.20,{"lean": 60.0,"drop": 0.57,"head": 0.30,"hR": Vector3(0.22,0.80,0.06),"hL": Vector3(0.37,0.20,-0.22),"claw": 0.55}],
		[0.28,{"lean": 54.0,"drop": 0.55,"head": 0.34,"head_roll": 4.0,"hR": Vector3(0.20,0.86,0.06),"hL": Vector3(0.36,0.20,-0.22)}],
		[0.56,{"lean": 56.0,"drop": 0.56,"shift": -0.05,"head": 0.32,"head_roll": 6.0,"chest_yaw": 10.0,"roll": -9.0,"hR": Vector3(0.21,0.84,0.06),"hL": Vector3(0.36,0.20,-0.22),"claw": 0.65}],
		[0.67,{"lean": 49.0,"drop": 0.54,"head": 1.02,"head_roll": -4.0,"claw": 0.35,"hR": Vector3(0.14,1.00,0.10)}],
		[0.79,{"lean": 50.0,"drop": 0.55,"shift": -0.04,"head": 1.04,"head_roll": -6.0,"chest_yaw": 8.0,"roll": -7.0,"hR": Vector3(0.15,0.99,0.10),"hL": Vector3(0.36,0.20,-0.22),"fR": Vector3(-0.16,0.05,0),"fL": Vector3(0.32,0,0),"toeR": 1.13,"kpole": Vector3(1.0,-0.3,0.0),"elbowR": Vector3(0.90,0.10,0.35)}],
		[0.885,{"lean": 44.0,"drop": 0.30,"shift": 0.02,"head": 0.95,"head_roll": -2.0,"hR": Vector3(0.26,1.00,0.30),"hL": Vector3(0.36,0.46,-0.32),"fR": Vector3(-0.15,0.04,0),"fL": Vector3(0.28,0,0),"toeR": 0.95,"kpole": Vector3(1.0,-0.1,0.0),"elbowR": Vector3(0.40,0.0,0.3)}],
		[0.955,{"lean": 20.0,"drop": 0.10,"shift": 0.02,"head": 0.85,"claw": 0.2,"chest_yaw": 2.0,"roll": -1.0,"hR": Vector3(0.12,0.94,0.42),"hL": Vector3(0.12,0.86,-0.42),"fR": Vector3(0.0,0.04,0),"fL": Vector3(0.06,0,0),"toeR": 0.3,"elbowR": Vector3.ZERO}]],
	# Stalker po udanym Q (ST1.4): sprzężenie w eterze — wzdrygnięcie i dłonie do skroni (oczy ok. 1,57 H), łeb wciśnięty między dłonie
	# i szarpany na boki, pół kroku w tył; po 0,4 s ręce opadają. Zwrot ku wabikowi niesie ruch z serwera.
	"bait": [[-1.0,{"lean": 5.0,"drop": 0.02,"shift": 0.0,"head": 0.8,"head_roll": 0.0,"claw": 0.2,"wristR": 0.0,"wristL": 0.0,"hR": Vector3(0.05,0.94,0.44),"hL": Vector3(0.05,0.94,-0.44),"fR": Vector3(0.04,0,0),"fL": Vector3(-0.04,0,0)}],
		[0.0,{"lean": 2.0,"head": 0.6,"claw": 0.4,"hR": Vector3(0.10,1.15,0.36),"hL": Vector3(0.08,1.12,-0.36)}],
		[0.18,{"lean": -9.0,"drop": 0.05,"shift": -0.04,"head": 1.5,"head_roll": 9.0,"claw": 0.9,"wristR": -40.0,"wristL": -40.0,"hR": Vector3(0.14,1.64,0.19),"hL": Vector3(0.12,1.62,-0.19),"fR": Vector3(0.08,0,0),"fL": Vector3(-0.14,0,0)}],
		[0.45,{"lean": -7.0,"drop": 0.05,"head": 1.45,"head_roll": -12.0,"claw": 0.95,"hR": Vector3(0.15,1.66,0.18),"hL": Vector3(0.13,1.62,-0.18)}],
		[0.72,{"lean": -1.0,"drop": 0.03,"head": 1.0,"head_roll": 5.0,"claw": 0.45,"wristR": -12.0,"wristL": -12.0,"hR": Vector3(0.12,1.18,0.34),"hL": Vector3(0.10,1.10,-0.40),"fR": Vector3(0.06,0,0),"fL": Vector3(-0.10,0,0)}]],
	# Stalker rozbija barykadę (STALKER_PLAN.md ST2.6). Gest startuje z `smash_seq`, SMASH_LEAD = 0,35 s przed ciosem serwera, więc uderzenie
	# leży w kluczu 0.35 (część „odzyskania” trwa 1,0 s). Stoi 7 px przed kaflem desek, a ich lico ok. 14 px (0,43 H) od osi ciała: nadgarstek
	# w uderzeniu 0,30 H przed biodrami, pazury sięgają lica. Klucz −1.0 to poza końcowa (klip zaczyna się od 0.0). Bez kanałów stóp: rozkrok
	# daje enemy3d.gd `_react_pose`, a po rozbiciu rusza w trakcie powrotu i nogi niosą marsz.
	# `rend`: między ciosami pazury obu rąk tkwią w deskach; jedna ręka zostaje, druga bierze zamach zza barku, wbija się i rwie w dół
	# (`rend_l` to odbicie, ciosy na przemian). Przejście z barykadą ma 48 px, a on 54: bije zgarbiony, zamach idzie bokiem, nie nad głową.
	"rend": [[-1.0,{"lean": 19.0,"drop": 0.02,"shift": -0.05,"head": 0.8,"head_roll": 0.0,"claw": 0.35,"pelvis_yaw": 0.0,"chest_yaw": 0.0,"wristR": -20.0,"wristL": -20.0,"hR": Vector3(0.28,1.06,0.34),"hL": Vector3(0.28,1.06,-0.34)}],
		[0.0,{"lean": 19.0,"drop": 0.02,"shift": -0.05,"head": 0.8,"head_roll": 0.0,"claw": 0.35,"pelvis_yaw": 0.0,"chest_yaw": 0.0,"wristR": -20.0,"wristL": -20.0,"hR": Vector3(0.28,1.06,0.34),"hL": Vector3(0.28,1.06,-0.34)}],
		[0.13,{"lean": 13.0,"drop": 0.07,"shift": -0.09,"head": 0.95,"head_roll": -5.0,"claw": -0.35,"pelvis_yaw": 4.0,"chest_yaw": -24.0,"wristR": -14.0,"hR": Vector3(-0.08,1.12,0.58),"hL": Vector3(0.29,1.07,-0.32)}],
		[0.23,{"lean": 8.0,"drop": 0.07,"shift": -0.12,"head": 1.05,"head_roll": -8.0,"claw": -0.35,"pelvis_yaw": 7.0,"chest_yaw": -38.0,"wristR": -18.0,"wristL": -22.0,"hR": Vector3(-0.42,1.12,0.50),"hL": Vector3(0.29,1.08,-0.31)}],
		[0.30,{"lean": 19.0,"drop": 0.08,"shift": -0.04,"chest_yaw": -6.0,"wristR": -8.0,"hR": Vector3(0.06,1.14,0.48)}],
		[0.35,{"lean": 31.0,"drop": 0.10,"shift": 0.0,"head": 0.65,"head_roll": 4.0,"claw": 0.1,"pelvis_yaw": -5.0,"chest_yaw": 26.0,"wristR": 14.0,"hR": Vector3(0.285,0.97,0.12),"hL": Vector3(0.28,1.04,-0.33)}],
		[0.46,{"lean": 37.0,"drop": 0.15,"shift": -0.02,"head": 0.55,"head_roll": 6.0,"claw": 1.0,"pelvis_yaw": -6.0,"chest_yaw": 28.0,"wristR": 32.0,"wristL": -18.0,"hR": Vector3(0.28,0.50,0.08),"hL": Vector3(0.28,1.02,-0.33)}],
		[0.62,{"lean": 27.0,"drop": 0.09,"shift": -0.04,"head": 0.7,"head_roll": 0.0,"claw": 0.8,"pelvis_yaw": -2.0,"chest_yaw": 10.0,"wristR": 6.0,"hR": Vector3(0.10,0.66,0.38)}],
		[0.84,{"lean": 19.0,"drop": 0.02,"shift": -0.05,"head": 0.8,"head_roll": 0.0,"claw": 0.35,"pelvis_yaw": 0.0,"chest_yaw": 0.0,"wristR": -20.0,"wristL": -20.0,"hR": Vector3(0.27,1.04,0.35),"hL": Vector3(0.28,1.06,-0.34)}]],
	# Ostatni cios (deski zaraz puszczą): obie łapy zza barków w otwór i rozdarcie na boki, ciałem w przejście — idzie dalej bez zatrzymania.
	"rend_both": [[-1.0,{"lean": 12.0,"drop": 0.02,"shift": 0.0,"head": 0.8,"claw": 0.2,"chest_yaw": 0.0,"wristR": 0.0,"wristL": 0.0,"hR": Vector3(0.05,0.92,0.44),"hL": Vector3(0.05,0.92,-0.44)}],
		[0.0,{"lean": 19.0,"drop": 0.02,"shift": -0.05,"head": 0.8,"claw": 0.35,"chest_yaw": 0.0,"wristR": -20.0,"wristL": -20.0,"hR": Vector3(0.28,1.06,0.34),"hL": Vector3(0.28,1.06,-0.34)}],
		[0.13,{"lean": 11.0,"drop": 0.08,"shift": -0.10,"head": 0.95,"claw": -0.35,"chest_yaw": -5.0,"wristR": -14.0,"wristL": -14.0,"hR": Vector3(-0.06,1.12,0.62),"hL": Vector3(-0.08,1.10,-0.62)}],
		[0.23,{"lean": 5.0,"drop": 0.06,"shift": -0.14,"head": 1.15,"claw": -0.35,"chest_yaw": -7.0,"wristR": -18.0,"wristL": -18.0,"hR": Vector3(-0.40,1.14,0.56),"hL": Vector3(-0.42,1.12,-0.56)}],
		[0.30,{"lean": 19.0,"drop": 0.08,"shift": -0.04,"wristR": -8.0,"wristL": -8.0,"hR": Vector3(0.08,1.14,0.46),"hL": Vector3(0.06,1.12,-0.46)}],
		[0.35,{"lean": 33.0,"drop": 0.11,"shift": 0.0,"head": 0.65,"claw": 0.1,"chest_yaw": 4.0,"wristR": 14.0,"wristL": 14.0,"hR": Vector3(0.30,1.00,0.16),"hL": Vector3(0.29,0.98,-0.16)}],
		[0.47,{"lean": 38.0,"drop": 0.13,"shift": 0.0,"head": 0.6,"claw": 1.0,"chest_yaw": 2.0,"wristR": 24.0,"wristL": 24.0,"hR": Vector3(0.36,0.74,0.52),"hL": Vector3(0.35,0.72,-0.52)}],
		[0.62,{"lean": 25.0,"drop": 0.08,"shift": 0.0,"head": 0.7,"claw": 0.7,"chest_yaw": 0.0,"wristR": 8.0,"wristL": 8.0,"hR": Vector3(0.20,0.80,0.58),"hL": Vector3(0.19,0.79,-0.58)}],
		[0.86,{"lean": 12.0,"drop": 0.02,"shift": 0.0,"head": 0.8,"claw": 0.2,"chest_yaw": 0.0,"wristR": 0.0,"wristL": 0.0,"hR": Vector3(0.05,0.92,0.44),"hL": Vector3(0.05,0.92,-0.44)}]],
	# Drzwi metalowe (cios serwera `charge`): cofa biodra i skręca się, potem barkiem w blachę z ręką złożoną przy piersi; odbija się od drzwi.
	"ram": [[-1.0,{"lean": 17.0,"drop": 0.02,"shift": -0.05,"head": 0.8,"head_roll": 0.0,"claw": 0.2,"pelvis_yaw": 0.0,"chest_yaw": 0.0,"wristR": 0.0,"wristL": 0.0,"hR": Vector3(0.05,0.90,0.44),"hL": Vector3(0.05,0.90,-0.44)}],
		[0.0,{"lean": 17.0,"drop": 0.02,"shift": -0.05,"head": 0.8,"head_roll": 0.0,"claw": 0.2,"pelvis_yaw": 0.0,"chest_yaw": 0.0,"wristR": 0.0,"wristL": 0.0,"hR": Vector3(0.05,0.90,0.44),"hL": Vector3(0.05,0.90,-0.44)}],
		[0.17,{"lean": 9.0,"drop": 0.10,"shift": -0.15,"head": 0.9,"head_roll": 5.0,"claw": 0.5,"pelvis_yaw": -8.0,"chest_yaw": -22.0,"wristR": 10.0,"wristL": -8.0,"hR": Vector3(0.00,0.96,0.30),"hL": Vector3(0.20,1.06,-0.40)}],
		[0.25,{"lean": 12.0,"drop": 0.12,"shift": -0.17,"chest_yaw": -15.0,"hR": Vector3(0.04,1.00,0.22),"hL": Vector3(0.16,1.00,-0.44)}],
		[0.35,{"lean": 32.0,"drop": 0.08,"shift": 0.08,"head": 0.55,"head_roll": -12.0,"claw": 0.8,"pelvis_yaw": 14.0,"chest_yaw": 40.0,"wristR": 14.0,"wristL": 0.0,"hR": Vector3(0.16,0.92,0.04),"hL": Vector3(-0.20,0.80,-0.46)}],
		[0.41,{"lean": 33.0,"drop": 0.10,"shift": 0.07,"head": 0.5,"head_roll": -14.0,"chest_yaw": 41.0,"hR": Vector3(0.16,0.90,0.04),"hL": Vector3(-0.22,0.78,-0.46)}],
		[0.58,{"lean": 18.0,"drop": 0.06,"shift": -0.07,"head": 0.75,"head_roll": -4.0,"claw": 0.5,"pelvis_yaw": 4.0,"chest_yaw": 14.0,"wristR": 4.0,"hR": Vector3(0.08,0.92,0.28),"hL": Vector3(-0.04,0.86,-0.46)}],
		[0.88,{"lean": 17.0,"drop": 0.02,"shift": -0.05,"head": 0.8,"head_roll": 0.0,"claw": 0.2,"pelvis_yaw": 0.0,"chest_yaw": 0.0,"wristR": 0.0,"wristL": 0.0,"hR": Vector3(0.05,0.90,0.44),"hL": Vector3(0.05,0.90,-0.44)}]]}
## Kanały z osobną prawą i lewą stroną.
const SIDED := ["hR", "hL", "fR", "fL", "wristR", "wristL", "toeR", "toeL", "elbowR", "elbowL"]
static var _library: AnimationLibrary

## Ile nachyleń Żerca zaczął do `t` s od porwania z całych `whole` s (ułamek = faza trwającego).
static func feast_turns(t: float, whole: float) -> float:
	return BEND_RATE.x * t + (BEND_RATE.y - BEND_RATE.x) * clampf(t / whole, 0.0, 1.0) * t * 0.5

static func action(kind: String) -> String:
	return String(KIND.get(kind, ""))

static func library() -> AnimationLibrary:
	if _library == null and ResourceLoader.exists(PATH): _library = load(PATH)
	return _library

static func contact(name: String) -> float:
	name = String(MIRRORS.get(name, name))
	return float(TIMING[name][0]) if TIMING.has(name) else 0.0

static func recovery(name: String) -> float:
	name = String(MIRRORS.get(name, name))
	return float(TIMING[name][1]) if TIMING.has(name) else 0.42

## Wszystkie klipy zasobu: własne klucze i odbicia.
static func names() -> Array:
	return KEYS.keys() + MIRRORS.keys()

## Klucze klipu; dla odbicia z `MIRRORS` — źródłowe z zamienionymi stronami (dłonie, łokcie, stopy, palce, nadgarstki) i odwróconymi skrętami.
static func keys_of(name: String) -> Array:
	if not MIRRORS.has(name): return KEYS[name]
	var fit: Dictionary = MIRROR_FIT.get(name, {})
	var out := []
	for entry in KEYS[MIRRORS[name]]:
		var flipped := {}
		for channel: String in entry[1]:
			var value = entry[1][channel]
			var other := channel
			if channel in SIDED:
				other = channel.left(-1) + ("L" if channel.ends_with("R") else "R")
			if value is Vector3: value.z = -value.z
			elif channel in ["pelvis_yaw", "chest_yaw", "head_roll", "roll", "sway"]: value = -float(value)
			if fit.has(other): value *= fit[other]
			flipped[other] = value
		out.append([entry[0], flipped])
	return out

static func sample(name: String, time: float) -> Dictionary:
	var lib := library()
	if lib == null or not lib.has_animation(name): return {}
	var clip := lib.get_animation(name)
	var out := {}
	for track in clip.get_track_count():
		out[String(clip.track_get_path(track).get_concatenated_subnames())] = clip.value_track_interpolate(track, clampf(time, 0.0, clip.length))
	return out

## Generator tworzy zasób, runtime go tylko wczytuje. Końcowa klatka wraca do pierwszej pozy.
static func build() -> AnimationLibrary:
	var lib := AnimationLibrary.new()
	for name: String in names():
		var keys := keys_of(name)
		var clip := Animation.new()
		clip.length = contact(name) + recovery(name)
		clip.set_meta("contact", contact(name))
		clip.set_meta("recovery", recovery(name))
		var tracks := {}
		var first: Dictionary = keys[0][1]
		for entry in keys:
			for channel in entry[1]:
				if not tracks.has(channel):
					var track := clip.add_track(Animation.TYPE_VALUE)
					clip.track_set_path(track, NodePath(":" + channel))
					clip.track_set_interpolation_type(track, Animation.INTERPOLATION_CUBIC)
					tracks[channel] = track
		for channel in tracks:
			var initial = first.get(channel, Vector3.ZERO if channel in ["hR","hL","fR","fL"] else 0.0)
			clip.track_insert_key(tracks[channel], 0.0, initial)
			for entry in keys:
				if entry[1].has(channel):
					var t: float = contact(name) * (1.0 + float(entry[0])) if float(entry[0]) < 0.0 else contact(name) + recovery(name) * float(entry[0])
					clip.track_insert_key(tracks[channel], t, entry[1][channel])
			clip.track_insert_key(tracks[channel], clip.length, initial)
			_bounded_track(clip, tracks[channel])
		lib.add_animation(name, clip)
	return lib

## Monotoniczny Hermite, wypieczony w 120 Hz, dla każdego klipu (od ENEMY_POLISH_PLAN.md E3; wcześniej tylko 5 ciężkich ciosów).
## Swobodny spline kubiczny przestrzeliwał cele IK i kąty nadgarstka przy nierównych odstępach klatek: dłonie Kapłana w `summon`
## szły do 2,34 H zamiast 2,02 H, a `pounce`, `dive` i `morph` wychodziły o 2–8° poza swoje klucze.
static func _slope(times: Array[float], values: Array[float], index: int) -> float:
	if index == 0 or index == times.size() - 1: return 0.0
	var before := times[index] - times[index - 1]
	var after := times[index + 1] - times[index]
	var a := (values[index] - values[index - 1]) / before
	var b := (values[index + 1] - values[index]) / after
	if a * b <= 0.0: return 0.0
	var w1 := 2.0 * after + before
	var w2 := after + 2.0 * before
	return (w1 + w2) / (w1 / a + w2 / b)

static func _hermite(times: Array[float], values: Array[float], time: float) -> float:
	var i := 0
	while i < times.size() - 2 and time > times[i + 1]: i += 1
	var duration := times[i + 1] - times[i]
	var u := clampf((time - times[i]) / duration, 0.0, 1.0)
	var u2 := u * u
	var u3 := u2 * u
	return (2.0 * u3 - 3.0 * u2 + 1.0) * values[i] + (u3 - 2.0 * u2 + u) * duration * _slope(times, values, i) + (-2.0 * u3 + 3.0 * u2) * values[i + 1] + (u3 - u2) * duration * _slope(times, values, i + 1)

static func _bounded_track(clip: Animation, track: int) -> void:
	var times: Array[float] = []
	var components: Array = [[], [], []]
	var vector := clip.track_get_key_value(track, 0) is Vector3
	for key in clip.track_get_key_count(track):
		times.append(clip.track_get_key_time(track, key))
		var value = clip.track_get_key_value(track, key)
		for axis in (3 if vector else 1): components[axis].append(float(value[axis]) if vector else float(value))
	var samples: Array[float] = times.duplicate()
	for frame in ceili(clip.length * 120.0): samples.append(minf(frame / 120.0, clip.length))
	samples.sort()
	for key in range(clip.track_get_key_count(track) - 1, -1, -1): clip.track_remove_key(track, key)
	clip.track_set_interpolation_type(track, Animation.INTERPOLATION_LINEAR)
	for time in samples:
		var value := Vector3.ZERO
		for axis in (3 if vector else 1):
			var values: Array[float] = []
			values.assign(components[axis])
			value[axis] = _hermite(times, values, time)
		clip.track_insert_key(track, time, value if vector else value.x)
