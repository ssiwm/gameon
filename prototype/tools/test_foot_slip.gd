extends SceneTree
## Poślizg stóp w pętlach kroku (VOICE_MOCAP_PLAN.md B3): postać 3D biegnie w miejscu z prędkością gry, a stopa w podporze (najniżej,
## w pasie 2 cm nad najniższym położeniem) ma cofać się względem ciała w tempie ruchu — wtedy w świecie stoi na gruncie. Mierzy stosunek
## średniej prędkości stopy w podporze do prędkości postaci (1 = brak poślizgu) po klipie, IK i fazie kroku z `char3d.gd`, jak w widoku 3D.
## Zwrot (ANIM_QUALITY_PLAN.md A3a, char3d.gd `_turn_step`): na postoju w obie strony i w biegu — poślizg stóp ≤ 2 px, biodra obracają się
## z modelem (kierunek bioder względem `model_yaw` ±5° od pozy przed zwrotem — bez podwójnego obrotu).
## Tempo biegu tyłem (`_cadence`): sam brak poślizgu nie wystarcza, bo krótki krok da się dopasować do prędkości szybszym przebieraniem nogami.
##   godot --headless --path prototype -s tools/test_foot_slip.gd     → ostatni wiersz: [FOOT-SLIP] PASS / FAIL
## Bez progu poślizgu klip wyglądałby, jakby postać jechała po lodzie (stopa przesuwa się w podporze) albo drobiła w miejscu.

const Char3D := preload("res://scripts/char3d.gd")
const DT := 1.0 / 60.0
const STANCE_M := 0.02                       ## m: stopa w podporze — najwyżej tyle nad najniższym położeniem
## [stan, prędkość px/s, bieg tyłem, wygląd, dolna granica stosunku, górna granica]. Od 1.7.711 tempo i długość kroku idą z prędkości
## (char3d.gd `GAIT`, `_step_rate`), więc w biegu stopa stoi (1,0 ± 0,15; wcześniej 1,1–1,5, przy mieszance sprintu i truchtu 0,8).
## Marsz w kucaniu: gra przesuwa kucającego o ok. 3,7 m/s, a krok klipu ma ok. 1 m przy najwyżej 1,9 cyklu/s i rozsunięciu ×1,7 —
## stopa w podporze cofa się o ok. 0,8–0,9 prędkości postaci (wcześniej 0,15); przy wolnym podłożu (25 px/s) stoi.
const CASES := [
	["run", 95.0, false, "male_scav", 0.85, 1.15],
	["run", 95.0, false, "female_scav", 0.85, 1.15],
	["run", 80.0, false, "male_scav", 0.85, 1.15],
	["run", 70.0, false, "male_scav", 0.85, 1.15],
	["run", 50.0, false, "female_scav", 0.85, 1.15],
	["run", 95.0, true, "male_scav", 0.85, 1.15],
	["run", 50.0, true, "female_scav", 0.85, 1.15],
	["crouch_walk", 45.0, false, "male_scav", 0.75, 1.15],
	["crouch_walk", 45.0, false, "female_scav", 0.7, 1.15],
	["crouch_walk", 25.0, false, "male_scav", 0.85, 1.15],
]

var _fails := 0


func _check(name: String, ok: bool) -> void:
	print("[FOOT-SLIP] %s  %s" % ["PASS" if ok else "FAIL", name])
	if not ok:
		_fails += 1


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	await process_frame
	for cs in CASES:
		var c: Node2D = Char3D.new()
		root.add_child(c)
		c.setup(String(cs[3]), "m83")
		var anim := String(cs[0])
		var speed := float(cs[1])
		var back := bool(cs[2])
		c.back_run = back
		var tracks := {"LeftFoot": [], "RightFoot": []}
		for i in 240:
			c.update(DT, anim, 1.0, Vector2(1.0, 0.0), speed, true)
			if i < 60:
				continue                                          # rozpęd i mieszanie stanów
			for bone in tracks:
				(tracks[bone] as Array).append(c._to_px(c._gp(c._b[bone]).origin))
		var dir := -1.0 if back else 1.0                          # bieg tyłem: postać zwrócona w prawo idzie w lewo
		var ratios := []
		for bone in tracks:
			var tr: Array = tracks[bone]
			var ys: Array = []
			for p: Vector2 in tr:
				ys.append(p.y)
			ys.sort()
			var low: float = ys[ys.size() * 9 / 10]                # y w px rośnie w dół: najniższe położenie stopy (10. percentyl — krótki dołek przy lądowaniu nie zawęża podpory)
			var band: float = STANCE_M * c.WP_PER_M
			var sum := 0.0
			var n := 0
			for k in range(1, tr.size()):
				if (tr[k] as Vector2).y >= low - band and (tr[k - 1] as Vector2).y >= low - band:
					sum += ((tr[k] as Vector2).x - (tr[k - 1] as Vector2).x) / DT
					n += 1
			# stopa w podporze cofa się względem ciała: -dir · prędkość stopy / prędkość postaci
			ratios.append(-dir * sum / maxf(n, 1) / speed if n > 0 else 0.0)
		var r := (float(ratios[0]) + float(ratios[1])) * 0.5
		_check("%s %s %d px/s%s: stopa w podporze %.2f × prędkości postaci (L %.2f, P %.2f; %.2f–%.2f)" % [cs[3], anim, int(speed), " tyłem" if back else "",
				r, ratios[0], ratios[1], cs[4], cs[5]], r >= float(cs[4]) and r <= float(cs[5]))
		c.free()
	_cadence()
	_low_back()
	_stop_start()
	_turns()
	print("[FOOT-SLIP] PASS (0)" if _fails == 0 else "[FOOT-SLIP] FAIL (%d)" % _fails)
	quit(0 if _fails == 0 else 1)


## Bieg tyłem ma niemal tyle kroków na sekundę, co bieg przodem z tą samą prędkością. Nagranie o krótkim kroku dawało 6,9 kroku/s (przodem 3,8):
## stopa w podporze stała, ale nogi wyglądały jak na przyspieszonym filmie.
const BACK_CADENCE := 1.2


func _cadence() -> void:
	for look in ["male_scav", "female_scav"]:
		for v in [95.0, 60.0]:
			var steps := []
			for back in [false, true]:
				var c: Node2D = Char3D.new()
				root.add_child(c)
				c.setup(look, "m83")
				c.back_run = back
				for i in 120:
					c.update(DT, "run", 1.0, Vector2(1.0, 0.0), v, true)
				steps.append(2.0 * absf(float(c._cyc_rate)))
				c.free()
			_check("%s bieg tyłem %d px/s: %.1f kroku/s, przodem %.1f (najwyżej %.1f× tyle)" % [look, int(v), steps[1], steps[0], BACK_CADENCE],
					steps[1] > 0.5 and steps[1] <= steps[0] * BACK_CADENCE)


## Marsz tyłem w kucaniu: stopa w locie idzie najwyżej 4,5 cm nad ziemią, więc podpora wynika ze zdarzeń klipu (lądowanie, oderwanie), a nie
## z wysokości. Mierzy, jak daleko stopa zjeżdża w świecie od lądowania do oderwania (netto) i jaką drogę przy tym przebywa, na jeden krok.
const LOW_NET_PX := 1.5
const LOW_PATH_PX := 4.8


func _low_back() -> void:
	for look in ["male_scav", "female_scav"]:
		for v in [45.0, 35.0, 26.0]:
			var c: Node2D = Char3D.new()
			root.add_child(c)
			c.setup(look, "m83")
			c.back_run = true
			var way := {"Left": 0.0, "Right": 0.0}
			var net := {"Left": 0.0, "Right": 0.0}
			var was := {}
			for i in 330:
				c.update(DT, "crouch_walk", 1.0, Vector2(1.0, 0.0), v, true)
				if i < 90:
					continue
				var ev: Dictionary = c._events_now()
				var u := fposmod(0.25 - float(c._back_ph), 1.0)
				for side in way:
					var x: float = c._gp(c._b[side + "Foot"]).origin.x
					var since := fposmod(float(ev[side][1]) - u, 1.0)
					if since >= fposmod(float(ev[side][1]) - float(ev[side][0]), 1.0):
						was.erase(side)
						continue
					if was.has(side):
						var d: float = (x - float(was[side])) * c.WP_PER_M - v * DT
						way[side] += absf(d)
						net[side] += d
					was[side] = x
			var steps := 4.0 * absf(float(c._cyc_rate))
			c.free()
			for side in way:
				_check("%s marsz tyłem w kucaniu %d px/s, %s stopa: na krok zjazd %+.1f px (≤ %.1f), droga %.1f px (≤ %.1f)" % [look, int(v), "lewa" if side == "Left" else "prawa",
						net[side] / steps, LOW_NET_PX, way[side] / steps, LOW_PATH_PX], absf(net[side]) / steps <= LOW_NET_PX and way[side] / steps <= LOW_PATH_PX)


## Ruszanie i zatrzymanie (char3d.gd `_plant_foot`): prędkość zmienia się jak w player.gd (ACCEL 1100, DECEL 1500 px/s²), stan wg progu
## prędkości gracza. Sumuje przesunięcie w świecie stóp przy ziemi (w pasie 0,25 px od pozy postoju) w 50 klatkach po zatrzymaniu / 30 po
## ruszeniu, przy kilku fazach kroku. Bez blokady stóp: zatrzymanie 3–10 px, ruszanie 2–9 px (stopy sunęły do pozy postoju / biegu).
const STOP_MAX_PX := 1.0
const START_MAX_PX := 2.0


func _stop_start() -> void:
	for look in ["male_scav", "female_scav"]:
		for mode in [["run", "idle", 95.0, 10.0], ["crouch_walk", "crouch", 45.0, 8.0]]:
			if mode[0] == "run":                                       # kucki, z gruntem jak w grze: test_crouch_feet.gd
				var worst_stop := 0.0
				for k in 6:
					var run_n := 70 + k * 5                             # różne fazy kroku w chwili zatrzymania
					worst_stop = maxf(worst_stop, _slide(look, mode, [[60, 0.0], [run_n, 1.0], [50, 0.0]], 60 + run_n, 50, true))
				_check("%s %s → %s: poślizg stóp po zatrzymaniu najwyżej %.2f px (≤ %.1f)" % [look, mode[0], mode[1], worst_stop, STOP_MAX_PX],
						worst_stop <= STOP_MAX_PX)
			var start := _slide(look, mode, [[60, 0.0], [40, 1.0]], 60, 30, false)
			_check("%s %s → %s: poślizg stóp przy ruszaniu %.2f px (≤ %.1f)" % [look, mode[1], mode[0], start, START_MAX_PX], start <= START_MAX_PX)


func _slide(look: String, mode: Array, prof: Array, n0: int, span: int, stop: bool) -> float:
	var c: Node2D = Char3D.new()
	root.add_child(c)
	c.setup(look, "m83")
	var v := 0.0
	var bx := 0.0
	var ys := {"LeftFoot": [], "RightFoot": []}
	var xs := {"LeftFoot": [], "RightFoot": []}
	for seg in prof:
		for i in int(seg[0]):
			var tgt := float(seg[1]) * float(mode[2])
			v = move_toward(v, tgt, (1500.0 if tgt < v else 1100.0) * DT)
			bx += v * DT
			c.update(DT, String(mode[0]) if v > float(mode[3]) else String(mode[1]), 1.0, Vector2(1.0, 0.0), v, true)
			for bone in ys:
				var p: Vector2 = c._to_px(c._gp(c._b[bone]).origin)
				(ys[bone] as Array).append(p.y)
				(xs[bone] as Array).append(p.x + bx)
	c.free()
	var slide := 0.0
	for bone in ys:
		var y: Array = ys[bone]
		var x: Array = xs[bone]
		var ground: float = y[y.size() - 1] if stop else y[n0 - 1]  # poza postoju: po zatrzymaniu / przed ruszeniem
		for i in range(n0 + 1, n0 + span):
			if float(y[i]) >= ground - 0.25 and float(y[i - 1]) >= ground - 0.25:
				slide += absf(float(x[i]) - float(x[i - 1]))
	return slide


## Zwrot: 100 klatek w stronę `face`, potem w drugą (postój: w miejscu; bieg: nawrót z prędkością gry — rodzaj (a), patrzenie i ruch razem,
## oraz bieg tyłem po zwrocie — rodzaj (b) od strony celowania). Poślizg: suma przesunięć w świecie stóp przy ziemi (w pasie 0,25 px od
## najniższego położenia stopy w oknie) przez 0,5 s od zwrotu. Na postoju bez A3a stopy sunęły z modelem o ok. 8 px.
const TURN_MAX_PX := 2.0
const HIP_MAX_DEG := 5.0


func _turns() -> void:
	for look in ["male_scav", "female_scav"]:
		for mode in [["postój", 0.0, 1.0, false], ["postój", 0.0, -1.0, false], ["bieg, nawrót", 95.0, 1.0, false], ["bieg, potem tyłem", 95.0, 1.0, true]]:
			var c: Node2D = Char3D.new()
			root.add_child(c)
			c.setup(look, "m83")
			var v := 0.0
			var bx := 0.0
			var ys := {"LeftFoot": [], "RightFoot": []}
			var xs := {"LeftFoot": [], "RightFoot": []}
			var hip := []
			for i in 160:
				var face: float = float(mode[2]) * (1.0 if i < 100 else -1.0)
				var dir: float = float(mode[2]) if bool(mode[3]) else face        # (b): ruch dalej w pierwotną stronę
				var tgt: float = float(mode[1]) * dir
				v = move_toward(v, tgt, (1500.0 if absf(tgt) < absf(v) or signf(tgt) != signf(v) else 1100.0) * DT)
				bx += v * DT
				c.back_run = absf(v) > 10.0 and signf(v) != face
				c.update(DT, "run" if absf(v) > 10.0 else "idle", face, Vector2(face, 0.0), absf(v), true)
				for bone in ys:
					var p: Vector2 = c._to_px(c._gp(c._b[bone]).origin)
					(ys[bone] as Array).append(p.y)
					(xs[bone] as Array).append(p.x + bx)
				var l: Vector3 = c._gp(c._b["LeftUpLeg"]).origin - c._gp(c._b["RightUpLeg"]).origin
				hip.append(rad_to_deg(atan2(-l.x, -l.z)))              # kierunek bioder w osi szkieletu (obraca się razem z modelem)
			c.free()
			var slide := 0.0
			for bone in ys:
				var y: Array = ys[bone]
				var x: Array = xs[bone]
				var ground := -INF
				for i in range(100, 130):
					ground = maxf(ground, float(y[i]))
				for i in range(101, 130):
					if float(y[i]) >= ground - 0.25 and float(y[i - 1]) >= ground - 0.25:
						slide += absf(float(x[i]) - float(x[i - 1]))
			var hip_dev := 0.0
			for i in range(100, 160):
				hip_dev = maxf(hip_dev, absf(wrapf(float(hip[i]) - float(hip[98]), -180.0, 180.0)))
			var name := "%s zwrot (%s, %s): " % [look, mode[0], "w lewo" if float(mode[2]) > 0.0 else "w prawo"]
			_check(name + "poślizg stóp %.2f px (≤ %.1f)" % [slide, TURN_MAX_PX], slide <= TURN_MAX_PX)
			if float(mode[1]) == 0.0:
				_check(name + "biodra względem modelu najwyżej %.1f° od pozy przed zwrotem (≤ %.0f°)" % [hip_dev, HIP_MAX_DEG], hip_dev <= HIP_MAX_DEG)
