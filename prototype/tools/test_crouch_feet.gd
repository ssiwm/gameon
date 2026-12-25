extends "res://tools/test_leg_mesh.gd"
## Stopy w kuckach: ruszenie, zatrzymanie i ponowne ruszenie w różnych fazach kroku, przodem i tyłem, na płaskim, zboczu 40° i stopniach 8 i 16 px.
## Tak samo postój po skoku (`landing`: zatrzymanie w locie, na stojąco i w kuckach) i po biegu (`stop`: przodem i tyłem), na płaskim, zboczu i stopniach.
## I po zawróceniu na stopniach (`turn`), gdy ciało oprze się o stopień i krok urywa się na jedną klatkę: uniesiona stopa schodzi na ziemię, zamiast spaść.
## But dotykający gruntu w dwóch kolejnych klatkach nie jedzie po nim (char3d.gd `_foot_latch`), a noga nie przeskakuje w jednej klatce.
## Bez `_foot_latch` poślizg w tych samych przebiegach: płasko 238 px, zbocze 616 px, stopnie 8 px 592 px, stopnie 16 px 509 px, lądowania 119 px, zatrzymania z biegu 43 px.
## Bez startu kroku z wysokości stopy (`high` w `_step_ground`) stopa po zawróceniu spada w jednej klatce o 0,65 m.
## W pełnym biegu (`run`, przodem i tyłem) but w wymachu nie szura po ziemi; bez `_swing_clear` poślizg 249 px, z nim 13 px.
## W biegu tyłem po stopniach 8 px (`back`) but w podporze dotyka stopnia i nie spada o stopień w jednej klatce obrazu; dawniej bez dotknięcia 77 ze 144 podpór i 0,53 m.
##   godot --headless --path prototype -s tools/test_crouch_feet.gd            # cztery tereny, lądowania, zatrzymania i zawroty naraz (procesy potomne)
##   godot --headless --path prototype -s tools/test_crouch_feet.gd -- --ter=slope
const TOUCH := 0.015                         ## m: podeszwa bliżej gruntu dotyka go
const SLIP := 0.25                           ## px na klatkę: mniejsze przesunięcie styku to przetaczanie buta
const LEG_STEP := 0.34                       ## m: kostka przesuwa się względem bioder w klatce najwyżej tyle
const LEG_STEP_RUN := 0.40                   ## m: ... gdy hamuje z biegu
const LEG_STEP_LOOP := 0.45                  ## m: ... w pełnym biegu, także po zeskoku ze stopnia
const DROP := 0.32                           ## m: po zawróceniu, w klatce zmiany kroku na postój albo odwrotnie, kostka opada względem bioder najwyżej tyle
const BACK_MISS := 0.18                      ## część podpór w biegu tyłem, w których podeszwa ani razu nie jest bliżej stopnia niż 4 cm (przodem 0,19)
const BACK_DROP := 0.40                      ## m: tyle kostka opada tam względem bioder najwyżej w 1/30 s (przodem 0,34)
const BACK_LIFT := 0.40                    ## m: ... i największe jej uniesienie w tym czasie (bieg przodem 0.31; szarpnięcie w górę przy odrywaniu 0.60)
const BACK_BARE := 0.04                    ## część podpór na zsypie (4 px co 4 px), w których na stopniu leży mniej niż 1 px buta: sam czubek muska krawędź
const PHASES := 16
const WHO := ["male_scav", "male_medic", "male_hazmat", "female_scav"]
const HANG := 0.03                           ## m: ciało stoi na gruncie, a obie podeszwy są wyżej — postać wisi
const HANG_MAX := {"flat": 2, "slope": 2, "dig12": 2, "terrace": 5, "landing": 1, "stop": 6, "turn": 6, "run": 14}      ## klatek z rzędu; po zeskoku z 16 px noga dochodzi do gruntu kilka klatek po ciele
## teren → [suma poślizgu ze wszystkich przebiegów, największy w jednej klatce] (px)
const MAX := {"flat": [1.5, 0.6], "slope": [18.0, 2.4], "dig12": [6.0, 1.3], "terrace": [16.0, 1.4], "landing": [2.0, 0.5], "stop": [4.0, 1.6], "turn": [2.0, 0.6], "run": [20.0, 2.4], "back": []}

func _process(_d: float) -> bool:
	var ter := ""
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--ter="):
			ter = a.trim_prefix("--ter=")
	if MAX.has(ter):
		quit(0 if (_back_stairs() if ter == "back" else _one(ter)) else 1)
		return true
	var jobs := {}
	for t: String in MAX:
		jobs[t] = WorkerThreadPool.add_task(_child.bind(t))
	for t: String in jobs:
		WorkerThreadPool.wait_for_task_completion(jobs[t])
	var bad := 0
	for t: String in MAX:
		var r: Array = _res.get(t, [1, ""])
		for line in str(r[1]).split("\n"):
			if line.begins_with("[CROUCH-FEET]") or line.contains("SCRIPT ERROR"):
				print(line)
		bad += 0 if int(r[0]) == 0 and str(r[1]).contains("[CROUCH-FEET] PASS") else 1
	print("[CROUCH-FEET] RAZEM: PASS" if bad == 0 else "[CROUCH-FEET] RAZEM: FAIL (%d)" % bad)
	quit(0 if bad == 0 else 1)
	return true

var _res := {}
var _lock := Mutex.new()
var _log: PackedStringArray = []            ## `--ter=… -- --v`: wszystkie klatki z poślizgiem

func _child(ter: String) -> void:
	var log := OS.get_user_data_dir().path_join("crouch_feet_%s.txt" % ter)      # przez plik: potok na Windows gubi polskie znaki
	var code := OS.execute(OS.get_executable_path(), ["--headless", "--path", ProjectSettings.globalize_path("res://"), "--log-file", log, "-s", "tools/test_crouch_feet.gd", "--", "--ter=" + ter])
	_lock.lock()
	_res[ter] = [code, FileAccess.get_file_as_string(log)]
	_lock.unlock()

func _one(ter: String) -> bool:
	_line = Line2D.new()
	_mark = ColorRect.new()
	root.add_child(_line)
	root.add_child(_mark)
	var sum := 0.0
	var touched := 0
	var top := [0.0, ""]
	var leg := [0.0, ""]
	var hung := [0, ""]
	for q: Array in _runs(ter):
		var name: String = q[0]
		_start(q)
		var was := {}
		var run := 0
		var state := ""
		var from := 21
		for i in int(q[6]):
			_step()
			var switched: bool = _c._anim_key != state
			state = _c._anim_key
			if ter == "landing" or ter == "stop" or ter == "turn":
				from = 21 if _c._anim_key == "idle" or _c._anim_key == "crouch" else 9999
			var low := INF
			var hip: Vector3 = _c._gp(_c._b["Hips"]).origin
			for side: String in ["Left", "Right"]:
				var pts := _sole(side)
				var best := INF                                       # punkt podeszwy, który trzyma najlepiej
				for j in pts.size():
					var edge := maxf(_ground(pts[j].x - 1.0), _ground(pts[j].x + 1.0)) - _ground(pts[j].x)      # but wystaje za krawędź stopnia
					low = minf(low, pts[j].y - maxf(edge, 0.0) / Char3D.WP_PER_M)
					if was.has(side) and pts[j].y < TOUCH and (was[side][j] as Vector2).y < TOUCH:
						best = minf(best, absf(pts[j].x - (was[side][j] as Vector2).x))
				was[side] = pts
				var ankle: Vector3 = _c._gp(_c._b[side + "Foot"]).origin - hip
				if _tick > from:
					touched += 1 if best != INF else 0
					if best != INF and best > SLIP:
						sum += best
						_log.append("%s klatka %d %s: %.2f px" % [name, _tick, side, best])
						if best > float(top[0]):
							top = [best, "%s, klatka %d" % [name, _tick]]
					var d := (ankle - (was[side + "a"] as Vector3)).length() if ter != "turn" else 0.0
					if d > float(leg[0]):
						leg = [d, "%s, klatka %d" % [name, _tick]]
				if ter == "turn" and switched and _tick > 40 and _tick < 75:
					var d := (was[side + "a"] as Vector3).y - ankle.y
					if d > float(leg[0]):
						leg = [d, "%s, klatka %d" % [name, _tick]]
				was[side + "a"] = ankle
			run = run + 1 if low > HANG and _tick > from and absf(_y - _support()) < 0.01 and float(_c.ground_m) > -0.05 else 0
			if run > int(hung[0]):
				hung = [run, "%s, klatka %d" % [name, _tick]]
			if run > 1:
				_log.append("%s klatka %d: wisi %.2f m" % [name, _tick, low])
		_c.free()
	var leg_max := LEG_STEP_RUN if ter == "stop" else (DROP if ter == "turn" else (LEG_STEP_LOOP if ter == "run" else LEG_STEP))
	var lim: Array = MAX[ter]
	var ok: bool = touched > int({"turn": 500, "run": 150}.get(ter, 1000)) and sum <= float(lim[0]) and float(top[0]) <= float(lim[1]) and float(leg[0]) <= leg_max and int(hung[0]) <= int(HANG_MAX[ter])
	if "--v" in OS.get_cmdline_user_args():
		print("\n".join(_log))
	print("[CROUCH-FEET] %s  %s: poślizg razem %.1f px (≤ %.1f), w klatce %.2f px (≤ %.1f) %s; krok kostki %.2f m (≤ %.2f) %s; postać wisi %d kl. (≤ %d) %s; klatek styku %d" % ["PASS" if ok else "FAIL", ter, sum, lim[0], top[0], lim[1], top[1], leg[0], leg_max, leg[1], hung[0], HANG_MAX[ter], hung[1], touched])
	return ok

## Bieg tyłem w dół stopni 8 px w różnych fazach kroku: czy but ląduje na stopniu i jak szybko opada (co druga klatka, jak na obrazie 30 kl./s).
func _back_stairs() -> bool:
	_line = Line2D.new()
	_mark = ColorRect.new()
	root.add_child(_line)
	root.add_child(_mark)
	var stands := 0
	var miss := 0
	var drop := [0.0, ""]
	var lift := [0.0, ""]
	var rests := 0
	var bare := 0
	for who: String in ["male_hazmat", "female_scav", "male_scav"]:
		for k in 4:
			_start(["bieg tyłem", "gravel", "run", true, false, -70.0 + 2.3 * k, 110, who, {20: "1"}])
			var best := {}
			for i in 110:
				_step()
				for side: String in ["Left", "Right"]:
					if _tick >= 50 and bool((_c._ft[side] as Dictionary).get("c", false)):
						best[side] = maxf(float(best.get(side, 0.0)), _rest_px(side))
					elif best.has(side):                                 # koniec podpory
						rests += 1
						bare += int(float(best[side]) < 1.0)
						best.erase(side)
			_c.free()
	for who: String in ["male_hazmat", "female_medic", "male_scav"]:
		for k in 6:
			_start(["bieg tyłem", "dig12", "run", true, false, -70.0 + 2.0 * k, 110, who, {20: "1"}])
			var low := {}
			var ys := {"Left": [], "Right": []}
			for i in 110:
				_step()
				if _tick < 50:
					continue
				for side: String in ys:
					if bool((_c._ft[side] as Dictionary).get("c", false)):
						low[side] = minf(float(low.get(side, INF)), _c._sole_gap(side).x)
					elif low.has(side):                                  # koniec podpory
						stands += 1
						miss += int(float(low[side]) > 0.04)
						low.erase(side)
					var a: Array = ys[side]
					a.append(_c._gp(_c._b[side + "Foot"]).origin.y - _c._gp(_c._b["Hips"]).origin.y)
					if a.size() > 2 and float(a[-3]) - float(a[-1]) > float(drop[0]):
						drop = [float(a[-3]) - float(a[-1]), "%s %d, klatka %d" % [who, k, _tick]]
					if a.size() > 2 and float(a[-1]) - float(a[-3]) > float(lift[0]):
						lift = [float(a[-1]) - float(a[-3]), "%s %d, klatka %d" % [who, k, _tick]]
			_c.free()
	var ok := stands > 100 and miss <= BACK_MISS * stands and float(drop[0]) <= BACK_DROP and float(lift[0]) <= BACK_LIFT and rests > 60 and bare <= BACK_BARE * rests
	print("[CROUCH-FEET] %s  back: podpory bez dotknięcia stopnia %d z %d (≤ %.0f%%); opadanie stopy %.2f m w 1/30 s (≤ %.2f) %s; unoszenie %.2f m (≤ %.2f) %s; na zsypie podpory samym czubkiem %d z %d (≤ %.0f%%)" % ["PASS" if ok else "FAIL", miss, stands, 100.0 * BACK_MISS, drop[0], BACK_DROP, drop[1], lift[0], BACK_LIFT, lift[1], bare, rests, 100.0 * BACK_BARE])
	return ok

## Ile px długości buta leży na gruncie (najwyżej 0,6 px pod podeszwą).
func _rest_px(side: String) -> float:
	var from := INF
	var to := -INF
	var h := INF
	for q in _sole(side):
		from = minf(from, q.x)
		to = maxf(to, q.x)
		h = minf(h, q.y * Char3D.WP_PER_M + _ground(q.x))
	var n := 0
	for i in int((to - from) * 10.0) + 1:
		n += int(h - _ground(from + 0.1 * i) < 0.6)
	return 0.1 * n

## Przebiegi w układzie `CASES` z test_leg_mesh.gd.
func _runs(ter: String) -> Array:
	var out := []
	if ter == "landing":
		for spot: Array in [["flat", false, 0.0], ["dig12", true, 100.0], ["terrace", true, 106.0], ["dig12", false, -10.0]]:
			for anim: String in ["run", "crouch_walk"]:
				for k in 8:
					var who: String = WHO[k % 4]
					var name := "skok %s%s, %s, zatrzymanie %d, %s" % [spot[0], " w górę" if spot[1] else "", "bieg" if anim == "run" else "kucki", 40 + k * 2, who]
					out.append([name, spot[0], anim, false, spot[1], spot[2], 96, who, {20: "1", 24 + k: "j", 40 + k * 2: "0"}])
		return out
	if ter == "stop":
		for spot: Array in [["flat", false, 0.0], ["dig12", false, -10.0], ["terrace", false, -10.0], ["slope", false, 40.0], ["slope", true, 150.0]]:
			for back: bool in [false, true]:
				for k in 8:
					var who: String = WHO[k % 4]
					var name := "bieg %s%s%s, zatrzymanie %d, %s" % [spot[0], " w górę" if spot[1] else "", " tyłem" if back else "", 44 + k * 2, who]
					out.append([name, spot[0], "run", back, spot[1], spot[2], 96, who, {20: "1", 44 + k * 2: "0"}])
		return out
	if ter == "run":
		for spot: Array in [["flat", false, 0.0], ["slope", false, 40.0], ["slope", true, 170.0], ["dig12", false, 0.0]]:
			for back: bool in [false, true]:
				for who: String in ["male_hazmat", "female_medic"]:
					out.append(["bieg %s%s%s, %s" % [spot[0], " w górę" if spot[1] else "", " tyłem" if back else "", who], spot[0], "run", back, spot[1], spot[2], 100, who, {20: "1"}])
		return out
	if ter == "turn":
		for steps: String in ["dig12", "terrace"]:
			for k in PHASES:
				var who: String = WHO[k % 4] if k % 5 else "female_medic"
				out.append(["zawrót %s, klatka %d, %s" % [steps, 40 + k, who], steps, "run", false, false, -10.0, 100, who, {20: "1", 40 + k: "-1", 48 + k: "0", 76: "1"}])
		return out
	for up: bool in ([false] if ter == "flat" else [false, true]):
		for back: bool in [false, true]:
			for k in PHASES:
				var stop := 44 + k * 2
				var who: String = WHO[k % 4]
				var name := "%s%s, stop %d, %s" % ["w górę" if up else "w dół", " tyłem" if back else "", stop, who]
				out.append([name, ter, "crouch_walk", back, up, -10.0, 100, who, {20: "1", stop: "0", 76 + k: "1"}])
	return out

## Punkty podeszwy od palców do pięty: x w px świata, y — prześwit (m).
func _sole(side: String) -> Array[Vector2]:
	var foot: int = _c._b[side + "Foot"]
	var rest: Transform3D = _c._sk.get_bone_global_rest(foot)
	var at: Transform3D = _c._gp(foot)
	var turn := at.basis.orthonormalized() * rest.basis.orthonormalized().inverse()
	var tip: float = (_c._sk.get_bone_global_rest(_c._leg_toe[side]).origin - rest.origin).x
	var out: Array[Vector2] = []
	for p: Vector2 in [Vector2(tip, 0.004), Vector2(0.6 * tip, 0.004), Vector2(0.2 * tip, 0.012), Vector2(-0.07, 0.012)]:
		var w: Vector3 = at.origin + turn * Vector3(p.x, p.y - rest.origin.y, 0.0)
		var x: float = _x + _c._to_px(w).x + float(_c.ground_x_m) * Char3D.WP_PER_M
		out.append(Vector2(x, w.y + _gm() + (_y - _ground(x)) / Char3D.WP_PER_M))
	return out
