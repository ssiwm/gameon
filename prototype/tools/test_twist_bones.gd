extends SceneTree
## Kości skrętu rąk (ANIM_QUALITY_PLAN.md A5 pkt 1; tools/glb_twist_bones.py, char3d.gd `_apply_twist`):
## (1) każdy wygląd ma cztery kości skrętu: liście w połowie przedramienia / ramienia, obrót spoczynkowy jak rodzic;
## (2) dłonie we wszystkich stanach z klipami (postój, bieg, kucanie, skok, reanimacja, pchanie, upadek i wstawanie, strzał, przeładowanie,
##     cios) leżą tam, gdzie bez kości skrętu: najwyżej 5 mm i 2° — kości skrętu to liście, więc chwyt broni i IK się nie zmieniają;
## (3) kość skrętu przedramienia bierze połowę skrętu dłoni (TWIST_FOREARM), a ramienia cofa połowę skrętu ramienia (TWIST_ARM).
##   godot --headless --path prototype -s tools/test_twist_bones.gd [-- --looks=male_scav]   → ostatni wiersz: [TWIST] PASS / FAIL
const Char3D := preload("res://scripts/char3d.gd")
const LOOKS := ["male_scav", "female_scav", "male_hazmat", "female_hazmat", "male_medic", "female_medic"]
const DT := 1.0 / 60.0
const POS_MAX := 0.005
const ROT_MAX := 2.0
const TWISTS := ["LeftForeArmTwist", "RightForeArmTwist", "LeftArmTwist", "RightArmTwist"]

var _fails := 0
var _looks: Array = LOOKS.duplicate()


func _check(name: String, ok: bool) -> void:
	print("[TWIST] %s  %s" % ["PASS" if ok else "FAIL", name])
	if not ok:
		_fails += 1


func _initialize() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--looks="):
			_looks = Array(a.trim_prefix("--looks=").split(","))
	_run.call_deferred()


func _new_char(look: String, gun: String) -> Node2D:
	var c: Node2D = Char3D.new()
	c.life_seed = 7
	c.ragdoll_on = false        # ragdoll powalonego (PLAYER_RAGDOLL_PLAN.md) koliduje skórą, a kości skrętu z założenia zmieniają skórę przedramienia —
	                            # tu porównujemy pozę klipu i IK; ragdoll sprawdza test_player_ragdoll.gd
	root.add_child(c)
	if not c.setup(look, gun):
		return null
	c._set_on_screen(true)
	return c


## Przebieg: [stan, prędkość, uzbrojony, akcja] na klatkę; akcja: "" / "fire" / "reload" / "swing" (postęp przez całą sekwencję).
func _seqs() -> Dictionary:
	var s := {}
	for st: String in ["idle", "run", "crouch", "crouch_walk", "jump", "fall", "revive", "push"]:
		var v := 95.0 if st == "run" else (45.0 if st == "crouch_walk" or st == "push" else 0.0)
		s[st + " z bronią"] = _hold(st, v, true, "", 40)
		s[st + " bez broni"] = _hold(st, v, false, "", 40)
	s["upadek i wstanie"] = _hold("down", 0.0, true, "", 70) + _hold("idle", 0.0, true, "", 50)
	s["strzał"] = _hold("idle", 0.0, true, "fire", 30)
	s["przeładowanie"] = _hold("crouch", 0.0, true, "reload", 40)
	s["cios"] = _hold("idle", 0.0, true, "swing", 30)
	return s


func _hold(st: String, v: float, armed: bool, act: String, n: int) -> Array:
	var out: Array = []
	for i in n:
		out.append([st, v, armed, act])
	return out


## Globalne pozy obu dłoni w każdej klatce przebiegu.
func _trace(look: String, gun: String, seq: Array, tw: float) -> Array:
	Char3D.twist = tw
	var c := _new_char(look, gun)
	var out: Array = []
	for i in 30:
		c.update(DT, "idle", 1.0, Vector2.RIGHT, 0.0, bool(seq[0][2]))
	for i in seq.size():
		var f: Array = seq[i]
		var u := float(i) / float(seq.size() - 1)
		c.reload_t = u if f[3] == "reload" else -1.0
		c.swing_t = u if f[3] == "swing" else -1.0
		c.fire_t = float(i % 6) * DT if f[3] == "fire" else -1.0      # seria: strzał co 6 klatek
		c.update(DT, f[0], 1.0, Vector2(1.0, -0.3).normalized(), f[1], f[2])
		out.append([c._gp(c._b["LeftHand"]), c._gp(c._b["RightHand"])])
	c.queue_free()
	return out


func _run() -> void:
	await process_frame
	var tw0: float = Char3D.twist
	for look: String in _looks:
		var c := _new_char(look, "maczeta")
		if c == null:
			_check("%s: model się wczytuje" % look, false)
			continue
		var sk: Skeleton3D = c._sk
		var ok := true
		var why := ""
		for n: String in TWISTS:
			var b := sk.find_bone(Char3D.PRE + n)
			var par := sk.find_bone(Char3D.PRE + n.trim_suffix("Twist"))
			if b < 0 or sk.get_bone_parent(b) != par or not sk.get_bone_children(b).is_empty():
				ok = false
				why += " %s: brak / zły rodzic / nie liść;" % n
				continue
			var rest := sk.get_bone_rest(b)
			if rest.basis.get_rotation_quaternion().angle_to(Quaternion.IDENTITY) > 0.01 or absf(rest.origin.x) + absf(rest.origin.z) > 0.002:
				ok = false
				why += " %s: spoczynek poza osią rodzica;" % n
		_check("%s: cztery kości skrętu (liście na osi rodzica)%s" % [look, why], ok)
		# (3) podział skrętu w pozie celowania w dół (dłoń przednia mocno skręcona)
		c.set_gun("m83")
		for i in 30:
			c.update(DT, "idle", 1.0, Vector2(0.2, 0.98).normalized(), 0.0)
		if ok:
			for side in ["Left", "Right"]:
				var hand_tw: float = c._bone_twist(c._b[side + "Hand"], true)
				var fore_tw: float = c._bone_twist(c._b[side + "ForeArmTwist"], false)
				var arm_tw: float = c._bone_twist(c._b[side + "Arm"], false)
				var at_tw: float = c._bone_twist(c._b[side + "ArmTwist"], false)
				_check("%s %s: przedramię %.1f° = połowa dłoni %.1f°, ramię %.1f° = −połowa %.1f°" % [look, side, rad_to_deg(fore_tw),
					rad_to_deg(hand_tw), rad_to_deg(at_tw), rad_to_deg(arm_tw)],
					absf(fore_tw - hand_tw * c.TWIST_FOREARM) < 0.01 and absf(at_tw + arm_tw * c.TWIST_ARM) < 0.01)
		c.queue_free()
		await process_frame
		# (2) dłonie bez zmian
		var seqs := _seqs()
		var dp := 0.0
		var dr := 0.0
		var where := ""
		for name: String in seqs:
			var gun := "maczeta" if name == "cios" else "m83"
			var a := _trace(look, gun, seqs[name], 0.0)
			var b := _trace(look, gun, seqs[name], 1.0)
			for i in a.size():
				for k in 2:
					var ta: Transform3D = a[i][k]
					var tb: Transform3D = b[i][k]
					var p := ta.origin.distance_to(tb.origin)
					var r := rad_to_deg(ta.basis.get_rotation_quaternion().angle_to(tb.basis.get_rotation_quaternion()))
					if p > dp or r > dr:
						where = "%s kl. %d %s" % [name, i, "lewa" if k == 0 else "prawa"]
					dp = maxf(dp, p)
					dr = maxf(dr, r)
			await process_frame
		_check("%s: dłonie jak bez kości skrętu — %.2f mm, %.2f° (najgorzej: %s)" % [look, dp * 1000.0, dr, where], dp <= POS_MAX and dr <= ROT_MAX)
	Char3D.twist = tw0
	print("[TWIST] %s" % ("PASS" if _fails == 0 else "FAIL (%d)" % _fails))
	quit(0 if _fails == 0 else 1)
