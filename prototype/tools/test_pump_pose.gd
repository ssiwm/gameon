extends SceneTree
## Poza pompowania drezyny (HANDCAR_RIDE_PLAN.md E2, char3d.gd `pump` / `_pose_pump_hands`): postać stoi w miejscu pompującego
## (handcar.gd `pump_spot`), drążek rączki chodzi jak w grze (`lever_angle` z drogi przy 115 px/s, `handle_rel`). Dla obu rączek (zwrot
## w lewo i w prawo), samotnie i w drugim miejscu w głąb (`PUMP_DZ`), przez trzy suwy po wejściu w pozę sprawdza:
##  1. nadgarstki dochodzą do celu na drążku (IK w zasięgu ręki): błąd ≤ 3 cm przez cały suw;
##  2. środek wnętrza dłoni leży na wierzchu drążka: odległość od osi drążka = promień + grubość dłoni ± 3 cm, w jego długości;
##  3. dłonie po dwóch stronach postaci (rozstaw ≥ 0,25 m), bez krzyżowania rąk;
##  4. ciało pracuje z drążkiem: biodra niżej i tułów bardziej pochylony w dolnym położeniu niż w górnym (różnica ≥ 5 cm i ≥ 10°);
##  5. broń schowana, a po puszczeniu (pump = 0) dłonie wracają z drążka w ≤ 0,3 s.
## Pasażer (E4): `ride_lean` ±5° pochyla tułów w tę stronę (60–130% kąta), a szarpnięcie przy dojeździe (`lurch`) rzuca tułów do przodu
## (biodra → szyja ≥ 4°) i wysuwa przednią stopę (≥ 7 cm); po 1,5 s sprężyna jest wygaszona, a stopa na miejscu.
## Model mężczyzny i kobiety (inny zasięg rąk).
## godot --headless --path prototype -s tools/test_pump_pose.gd      → ma wypisać [PUMP-POSE] PASS
const Char3D := preload("res://scripts/char3d.gd")
const DT := 1.0 / 60.0
const MODELS := ["male_scav", "female_scav"]
const V := 115.0                             ## px/s: prędkość przelotowa (jeden człowiek bez bota, SOLO_POWER)
var _c: Node2D
var _fail := 0
var _model := ""
var _hc := {}                                ## stałe handcar.gd (skrypt sięga do autoloadów, których narzędzie `-s` nie ma — czytamy je ze źródła)

## Stała `name` z handcar.gd (wartość literalna: liczba albo Vector2).
func _hc_const(name: String) -> Variant:
	if _hc.is_empty():
		var src := FileAccess.get_file_as_string("res://scripts/handcar.gd")
		var re := RegEx.create_from_string("(?m)^const (\\w+) := ([^#\\n]+)")
		for m in re.search_all(src):
			var v = str_to_var(m.get_string(2).strip_edges())
			if v != null:
				_hc[m.get_string(1)] = v
	return _hc.get(name)

func check(label: String, ok: bool) -> void:
	if not ok:
		_fail += 1
	print("[PUMP-POSE] %s  %s" % ["PASS" if ok else "FAIL", label])

## Drążek po stronie `side` względem stóp pompującego (m) przy drodze `ride` (px) — te same wzory co handcar.gd `handle_rel`.
func _handle(side: int, ride: float) -> Vector2:
	var a := sin(TAU * ride / float(_hc_const("STROKE_PX"))) * float(_hc_const("LEVER_AMP"))
	var h := (_hc_const("LEVER_PIVOT") as Vector2) + Vector2(float(side) * (_hc_const("GRIP") as Vector2).x, (_hc_const("GRIP") as Vector2).y).rotated(a)
	var feet := Vector2(float(side) * float(_hc_const("PUMP_DX")), 0.0)
	return Vector2(h.x - feet.x, feet.y - h.y - float(_hc_const("DECK_TOP"))) / Char3D.WP_PER_M

func _process(_d: float) -> bool:
	for model in MODELS:                                      # mężczyzna i kobieta: inna długość rąk i wysokość barków
		_c = Char3D.new()
		root.add_child(_c)
		if not _c.setup(model, "m83"):
			check("%s: model postaci" % model, false)
			continue
		_model = model
		for side in [1, -1]:
			for dz in [0.0, float(_hc_const("PUMP_DZ"))]:
				_run(side, dz)
		for face in [1.0, -1.0]:
			_run_rider(face)
		_c.queue_free()
	print("[PUMP-POSE] %s (%d błędów)" % ["PASS" if _fail == 0 else "FAIL", _fail])
	quit(1 if _fail > 0 else 0)
	return true

## Pochylenie tułowia (°, do przodu postaci dodatnie): biodra → `bone` w osi szkieletu (Spine2 — pochylenie z `lean`; Neck — szarpnięcie,
## które sprężyna reakcji kładzie na Spine1 / Spine2, a biodra przesuwa do przodu).
func _lean(bone := "Spine2") -> float:
	var sp: Vector3 = _c._gp(_c._b[bone]).origin - _c._gp(_c._b["Hips"]).origin
	return rad_to_deg(atan2(sp.x, sp.y))

func _idle(face: float, frames: int) -> void:
	for i in frames:
		_c.update(DT, "idle", face, Vector2(face, 0.0), 0.0, true)

## Pasażer drezyny (HANDCAR_RIDE_PLAN.md E4): pochylenie z przyspieszenia i szarpnięcie przy dojeździe.
func _run_rider(face: float) -> void:
	var tag := "%s, pasażer, zwrot w %s" % [_model, "prawo" if face > 0.0 else "lewo"]
	_c.pump = 0.0
	_c.ride_lean = 0.0
	_c._still_t = 0.0                                             # przenoszenie ciężaru w długim postoju (od 0,8 s) nie wchodzi do punktu odniesienia
	_idle(face, 40)
	var l0 := _lean()
	for v in [5.0, -5.0]:
		_c.ride_lean = v
		_idle(face, 30)
		var d := _lean() - l0
		check("%s: pochylenie z przyspieszenia %+.0f° → tułów %+.1f°" % [tag, v, d], d / v >= 0.6 and d / v <= 1.3)
	_c.ride_lean = 0.0
	_idle(face, 40)
	l0 = _lean("Neck")
	var f0 := {}
	for s in ["Left", "Right"]:
		f0[s] = _c._gp(_c._b[s + "Foot"]).origin.x
	var front := "Left" if float(f0["Left"]) > float(f0["Right"]) else "Right"
	_c.lurch(face, 1.0)                                           # drezyna staje, ciało rzuca w stronę jazdy = przodem postaci
	var lean_max := 0.0
	var step_max := 0.0
	for i in 60:
		_c.update(DT, "idle", face, Vector2(face, 0.0), 0.0, true)
		lean_max = maxf(lean_max, _lean("Neck") - l0)
		step_max = maxf(step_max, _c._gp(_c._b[front + "Foot"]).origin.x - float(f0[front]))
	check("%s: szarpnięcie — tułów do przodu o %.1f°, przednia stopa %.2f m naprzód" % [tag, lean_max, step_max], lean_max >= 4.0 and step_max >= 0.07)
	_idle(face, 30)
	var back := absf(_lean("Neck") - l0)
	var foot_back := absf(_c._gp(_c._b[front + "Foot"]).origin.x - float(f0[front]))
	check("%s: po szarpnięciu postać wraca (sprężyna wygaszona, tułów %.1f°, stopa %.3f m)" % [tag, back, foot_back], not _c.hit_active() and back <= 3.0 and foot_back <= 0.02)

func _run(side: int, dz: float) -> void:
	var face := -float(side)                                      # przodem do przegubu
	var tag := "%s, rączka %s, %s" % [_model, "wschodnia (zwrot w lewo)" if side > 0 else "zachodnia (zwrot w prawo)", "sam" if dz == 0.0 else "drugi w głąb %.2f m" % dz]
	_c.pump = 0.0
	_c.pump_z = 0.0
	for i in 30:
		_c.update(DT, "idle", face, Vector2(face, 0.0), 0.0, true)
	var ride := 0.0
	var wrist_err := 0.0
	var palm_err := 0.0
	var along_bad := 0.0
	var spread_min := INF
	var hip_hi := -INF
	var hip_lo := INF
	var lean_hi := 0.0
	var lean_lo := 0.0
	var h_hi := -INF
	var h_lo := INF
	var gun_seen := false
	_c.pump = 1.0
	_c.pump_z = dz
	var t := 0.0
	while t < 0.5 + 3.0 / (V / float(_hc_const("STROKE_PX"))):
		t += DT
		ride += V * DT
		_c.pump_hand = _handle(side, ride)
		_c.update(DT, "idle", face, Vector2(face, 0.0), 0.0, false)
		if t < 0.5:
			continue                                              # wejście w pozę (PUMP_TIME) i krok w głąb
		var grip: Dictionary = _c.pump_grip
		var hands := {}
		for s in ["Left", "Right"]:
			if not grip.has(s):
				continue
			var hb: Transform3D = _c._gp(_c._b[s + "Hand"])
			wrist_err = maxf(wrist_err, hb.origin.distance_to(grip[s][1]))
			var hd: Dictionary = _c._hand[s]
			var axes := hb.basis * (hd["fix"] as Basis).inverse()
			var palm := hb.origin + axes.x * float(hd["len"]) * Char3D.PALM_AT - axes.y * float(hd["thick"])     # środek wnętrza dłoni
			# oś drążka w układzie szkieletu: przez środek drążka pod dłonią, w głąb świata
			var bar_p: Vector3 = grip[s][0]
			var bar_d := (Basis(Vector3.UP, -_c.model_yaw) * Vector3(0.0, 0.0, 1.0)).normalized()
			var rel := palm - bar_p
			var off := rel - bar_d * rel.dot(bar_d)
			palm_err = maxf(palm_err, absf(off.length() - Char3D.PUMP_BAR_R))
			var centre := Basis(Vector3.UP, -_c.model_yaw) * Vector3(_c.pump_hand.x, _c.pump_hand.y, -_c._pump_z_m)     # środek drążka (0,76 m)
			along_bad = maxf(along_bad, absf((palm - centre).dot(bar_d)) - 0.38)
			hands[s] = palm
		if hands.size() == 2:
			spread_min = minf(spread_min, (hands["Left"] as Vector3).distance_to(hands["Right"]))
		var hip: float = _c._gp(_c._b["Hips"]).origin.y
		var sp: Vector3 = _c._gp(_c._b["Spine2"]).origin - _c._gp(_c._b["Hips"]).origin
		var lean := rad_to_deg(atan2(sp.x, sp.y))                    # do przodu (+x szkieletu) dodatnie
		if _c.pump_hand.y > h_hi:
			h_hi = _c.pump_hand.y
			hip_hi = hip
			lean_hi = lean
		if _c.pump_hand.y < h_lo:
			h_lo = _c.pump_hand.y
			hip_lo = hip
			lean_lo = lean
		if _c._gun != null and (_c._gun as Node3D).visible:
			gun_seen = true
	check("%s: nadgarstki na celu przez 3 suwy (błąd %.3f m)" % [tag, wrist_err], wrist_err <= 0.03)
	check("%s: wnętrze dłoni na wierzchu drążka (błąd %.3f m, poza drążkiem %.2f m)" % [tag, palm_err, maxf(along_bad, 0.0)], palm_err <= 0.03 and along_bad <= 0.0)
	check("%s: dłonie po dwóch stronach (rozstaw %.2f m)" % [tag, spread_min], spread_min >= 0.25 and spread_min < 0.6)
	check("%s: ciało za drążkiem — biodra %.2f m niżej, tułów %.0f° bardziej pochylony w dole (drążek %.2f–%.2f m)" % [tag, hip_hi - hip_lo, lean_lo - lean_hi, h_lo, h_hi],
		hip_hi - hip_lo >= 0.05 and lean_lo - lean_hi >= 10.0)
	check("%s: broń schowana przy pompowaniu" % tag, not gun_seen)
	# puszczenie: dłonie schodzą z drążka
	_c.pump = 0.0
	var off_t := -1.0
	var tt := 0.0
	while tt < 0.6:
		tt += DT
		ride += V * DT
		_c.pump_hand = _handle(side, ride)
		_c.update(DT, "idle", face, Vector2(face, 0.0), 0.0, true)
		if off_t < 0.0 and _c._pump_w <= 0.0:
			off_t = tt
	check("%s: po puszczeniu ręce wracają z drążka po %.2f s" % [tag, off_t], off_t > 0.0 and off_t <= 0.3)
	_c.pump_z = 0.0
	for i in 30:
		_c.update(DT, "idle", face, Vector2(face, 0.0), 0.0, true)
