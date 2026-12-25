extends SceneTree
## Test P0–P3 postaci gracza (shader PBR, wizjer hazmatu, 6 kluczy mimiki + kości oczu, karnacje i portrety, dodatki HEADS/BACKS, rany kierunkowe i zużycie broni).
##   godot --headless --path prototype --script tools/test_player_faces.gd

const Char3D := preload("res://scripts/char3d.gd")
const Look := preload("res://scripts/look.gd")

const MORPHS := ["blink", "scream", "pain", "squint", "breath", "brow_furrow"]
const FACE_CHARS := ["male_scav", "female_scav", "male_medic", "female_medic"]
const HAZMAT_CHARS := ["male_hazmat", "female_hazmat"]

var _fails := 0

func _ok(cond: bool, msg: String) -> void:
	print("[PLAYER-FACES] %s  %s" % ["PASS" if cond else "FAIL", msg])
	if not cond:
		_fails += 1

## Szew warg głowy: pary wierzchołków, które w spoczynku leżą w jednym miejscu, a w krzyku się rozchodzą.
## Zwraca [liczba par, rozwarcie w krzyku (mm), największe rozejście w pozostałych kluczach mimiki (mm)].
func _lips(body: MeshInstance3D) -> Array:
	var mesh := body.mesh as ArrayMesh
	var rest: PackedVector3Array = mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
	var shapes := {}
	for k in MORPHS:
		shapes[k] = mesh.surface_get_blend_shape_arrays(0)[body.find_blend_shape_by_name(k)][Mesh.ARRAY_VERTEX]
	var first := {}
	var pairs := 0
	var opened := 0.0
	var leak := 0.0
	for i in rest.size():
		if not first.has(rest[i]):
			first[rest[i]] = i
			continue
		var j: int = first[rest[i]]
		var gap: float = (shapes["scream"][i] - shapes["scream"][j]).length()
		if gap < 0.002:
			continue
		pairs += 1
		opened = maxf(opened, gap)
		for k in MORPHS:
			if k != "scream":
				leak = maxf(leak, (shapes[k][i] - shapes[k][j]).length())
	return [pairs, opened * 1000.0, leak * 1000.0]

func _initialize() -> void:
	# P0: shader PBR i klasyfikacja ról powierzchni
	var sh := Char3D.PALETTE_SHADER
	_ok("diffuse_burley" in sh and "specular_schlick_ggx" in sh and "void light()" in sh and "1.0 - METALLIC" in sh
		and "mat_role" in sh and "wade_wet" in sh and "metallic_mul" in sh and "wound_0" in sh and "wound_eval" in sh,
		"P0: PALETTE_SHADER ma Burley/GGX, mat_role, wade_wet, metallic_mul, wound_0..3 i energooszczędne light()")
	_ok(Char3D.material_role("outfit", "outfit") == 0 and Char3D.material_role("Human.body", "body") == 1
		and Char3D.material_role("Human.low-poly", "low-poly") == 2 and Char3D.material_role("braid", "braid") == 3
		and Char3D.material_role("visor_glass", "visor_glass") == 4 and Char3D.material_role("mouth", "mouth") == 5,
		"P0: material_role rozróżnia strój(0), skórę(1), oczy(2), włosy(3), wizjer(4) i wnętrze ust(5)")
	_ok(Look.portrait_material(Look.code(0, 0, 0, 0, 0)) == null and Look.portrait_material(Look.code(0, 0, 0, 0, 4)) is ShaderMaterial,
		"P0: Look.portrait_material — null dla standardowej palety, ShaderMaterial dla barwionych")

	# P3: kodowanie Look.FACES (bity 14–16), zgodność wstecz i komplet 8 tekstur skóry + 18 portretów
	var roundtrip := true
	var portraits_ok := true
	for g in Look.GENDERS.size():
		for o in Look.OUTFITS.size():
			for p in Look.PALETTES.size():
				for f in Look.FACES.size():
					var c := Look.code(g, o, 0, 0, p, f)
					roundtrip = roundtrip and Look.is_valid(c) and Look.gender_of(c) == g and Look.outfit_of(c) == o \
						and Look.palette_of(c) == p and Look.face_of(c) == f and Look.with_face(Look.code(g, o, 0, 0, p, 0), f) == c
			for f in Look.FACES.size():
				var pp := Look.portrait_path(Look.code(g, o, 0, 0, 0, f))
				portraits_ok = portraits_ok and ResourceLoader.exists(pp)
				if f == 0 or String(Look.OUTFITS[o]) == "hazmat":
					portraits_ok = portraits_ok and pp == "res://art/portraits/look_%s_%s.png" % [Look.GENDERS[g], Look.OUTFITS[o]]
	_ok(roundtrip and not Look.is_valid(7) and not Look.is_valid(1 << 20) and not Look.is_valid(-1) and Look.face_of(Look.code(1, 2)) == 0,
		"P3: Look.code(g,o,h,b,p,f) koduje twarz w bitach 14–16, zachowuje zgodność wstecz i odrzuca 7/(1<<20)/-1")
	_ok(portraits_ok, "P3: wszystkie 18 portretów 3D (look_*.png) istnieją i zgodne z ścieżkami bazowymi")

	# Dodatki 3D HEADS / BACKS: kodowanie, poziomy odblokowania i pliki acc_*.glb
	var acc_code_ok := Look.HEADS.size() == 4 and Look.BACKS.size() == 4
	var acc_files_ok := true
	for h in Look.HEADS.size():
		if h > 0:
			var hp := Look.head_model_path(h)
			acc_files_ok = acc_files_ok and hp != "" and ResourceLoader.exists(hp)
		for b in Look.BACKS.size():
			if h == 0 and b > 0:
				var bp := Look.back_model_path(b)
				acc_files_ok = acc_files_ok and bp != "" and ResourceLoader.exists(bp)
			var c := Look.code(1, 2, h, b, 3, 2)
			acc_code_ok = acc_code_ok and Look.is_valid(c) and Look.head_of(c) == h and Look.back_of(c) == b
	var acc_lvl_ok := Look.head_level(0) == 1 and Look.head_level(1) == 2 and Look.head_level(2) == 4 and Look.head_level(3) == 6 \
		and Look.back_level(0) == 1 and Look.back_level(1) == 2 and Look.back_level(2) == 4 and Look.back_level(3) == 6 \
		and Look.unlock_level(Look.code(0, 0, 3, 0, 0, 0)) == 6 and Look.unlock_level(Look.code(0, 0, 0, 2, 0, 0)) == 4
	_ok(acc_code_ok and acc_lvl_ok and acc_files_ok,
		"P3: HEADS(4) i BACKS(4) kodują się w Look.code (bity 4–10), progi Lv 1/2/4/6 i wszystkie 6 modeli acc_*.glb istnieją")

	var tex_ok := true
	for sex in ["male", "female"]:
		for fd in Look.FACES:
			tex_ok = tex_ok and ResourceLoader.exists("res://art/char3d/faces/skin_%s_%s.webp" % [sex, String(fd["id"])])
	_ok(tex_ok, "P3: komplet 8 tekstur karnacji w art/char3d/faces/")

	# P1 + P2: morph targets, kości oczu, wizjer hazmatu i zachowanie twarzy przy zmianie stroju
	for cn in FACE_CHARS:
		var c := Char3D.new()
		root.add_child(c)
		var ok := c.setup(cn)
		var body_bs := 0
		var brow_bs := 0
		var lash_bs := 0
		for n in c._char_node.find_children("*", "MeshInstance3D", true, false):
			var mi := n as MeshInstance3D
			if mi.layers != 1:
				continue
			var cnt := 0
			for k in MORPHS:
				if mi.find_blend_shape_by_name(k) >= 0:
					cnt += 1
			if mi.name == "body":
				body_bs = cnt
			elif mi.name.begins_with("eyebrow"):
				brow_bs = cnt
			elif mi.name.begins_with("eyelash"):
				lash_bs = cnt
		var has_eyes := c._sk.find_bone("eye_L") >= 0 and c._sk.find_bone("eye_R") >= 0
		var eye_par_ok := has_eyes and c._sk.get_bone_parent(c._sk.find_bone("eye_L")) == c._sk.find_bone("mixamorig_Head") \
			and c._sk.get_bone_parent(c._sk.find_bone("eye_R")) == c._sk.find_bone("mixamorig_Head")
		_ok(ok and body_bs == 6 and brow_bs == 6 and lash_bs == 6 and eye_par_ok,
			"P2 %s: 6 morphów na ciele/brwiach/rzęsach (%d/%d/%d) i kości eye_L/eye_R pod Head" % [cn, body_bs, brow_bs, lash_bs])
		# usta: szew rozchodzi się tylko w krzyku, wnętrze jest rysowane tylko przy otwartych ustach, a pasek hełmu idzie za brodą
		var body := c._char_node.find_child("body", true, false) as MeshInstance3D
		var lips := _lips(body)
		_ok(int(lips[0]) >= 15 and float(lips[1]) >= 14.0 and float(lips[2]) < 0.1,
			"P2 %s: klucz scream rozwiera wargi o %.1f mm (%d par na szwie), pozostałe klucze trzymają je razem (%.2f mm)" % [cn, lips[1], lips[0], lips[2]])
		for _i in 6:
			c.update(1.0 / 30.0, "idle", 1.0, Vector2(0.4, 0.0), 0.0, true, Color.WHITE)
		var strap := c._char_node.find_child("helmet_strap", true, false) as MeshInstance3D
		var strap_k := strap.find_blend_shape_by_name("scream") if strap != null else -1
		var shut := c._mouth != null and not c._mouth.visible
		# sprawdź reakcję _pose_face na krzyk i celowanie w górę
		c.scream_t = 1.0
		var eye_bi := c._sk.find_bone("eye_L")
		var eye_q0 := c._sk.get_bone_rest(eye_bi).basis.get_rotation_quaternion()
		for _i in 15:
			c.update(1.0 / 30.0, "idle", 1.0, Vector2(0.4, -0.9), 0.0, true, Color.WHITE)
		var scream_val := float(c._face_w.get("scream", 0.0))
		var eye_deg := rad_to_deg(eye_q0.angle_to(c._sk.get_bone_pose_rotation(eye_bi)))
		_ok(scream_val > 0.7 and eye_deg > 3.0 and eye_deg < 22.0,
			"P2 %s: krzyk napędza morph (%.2f) i oczy podążają za celowaniem (%.1f°)" % [cn, scream_val, eye_deg])
		var open := c._mouth != null and c._mouth.visible and c._mouth.get_blend_shape_value(c._mouth.find_blend_shape_by_name("scream")) > 0.7
		var strap_v := strap.get_blend_shape_value(strap_k) if strap_k >= 0 else 0.0
		_ok(shut and open and strap_v > 0.7,
			"P2 %s: wnętrze ust ukryte w spoczynku i widoczne w krzyku, pasek hełmu idzie za żuchwą (%.2f)" % [cn, strap_v])
		c.free()

	for cn in HAZMAT_CHARS:
		var c := Char3D.new()
		root.add_child(c)
		var ok := c.setup(cn)
		var visor := c._char_node.find_child("visor_glass", true, false) as MeshInstance3D
		var role := -1
		if visor != null:
			var sm := visor.get_surface_override_material(0) as ShaderMaterial
			if sm != null:
				role = int(sm.get_shader_parameter("mat_role"))
		_ok(ok and visor != null and role == 4, "P1 %s: osobna siatka visor_glass z rolą szkła (mat_role=%d)" % [cn, role])
		c.free()

	# P3: zmiana stroju nie resetuje karnacji operatora
	var op := Char3D.new()
	root.add_child(op)
	op.setup("female_scav")
	op.set_face(2) # deep
	var tex_scav = (op._skin_mats[0][0] as ShaderMaterial).get_shader_parameter("albedo_tex")
	op.set_look("female_medic")
	var tex_medic = (op._skin_mats[0][0] as ShaderMaterial).get_shader_parameter("albedo_tex")
	var scav_deep_p := "res://art/char3d/faces/skin_female_scav_deep.webp"
	var medic_deep_p := "res://art/char3d/faces/skin_female_medic_deep.webp"
	var scav_deep_res := load(scav_deep_p if ResourceLoader.exists(scav_deep_p) else "res://art/char3d/faces/skin_female_deep.webp")
	var medic_deep_res := load(medic_deep_p if ResourceLoader.exists(medic_deep_p) else "res://art/char3d/faces/skin_female_deep.webp")
	_ok(tex_scav == scav_deep_res and tex_medic == medic_deep_res and op._face_id == 2,
		"P3: zmiana stroju (female_scav → female_medic) zachowuje wybraną karnację operatora (deep)")

	# Domknięcie 100%: dodatki 3D HEADS/BACKS, zużycie broni (set_gun_wear) i kierunkowe rany krwi (wound_0..3)
	op.set_accessories(3, 1) # PNV-57E + Radio R-107
	var acc_attached := op._acc_head_node != null and op._acc_head_node.get_parent() == op._sk \
		and op._acc_back_node != null and op._acc_back_node.get_parent() == op._sk and op._acc_mats.size() >= 2
	op.set_look("male_hazmat")
	var acc_kept := op._head_acc == 3 and op._back_acc == 1 and op._acc_head_node != null \
		and op._acc_head_node.get_parent() == op._sk and op._acc_back_node != null and op._acc_back_node.get_parent() == op._sk
	op.set_accessories(0, 0)
	var acc_cleared := op._acc_head_node == null and op._acc_back_node == null and op._acc_mats.is_empty()
	_ok(acc_attached and acc_kept and acc_cleared,
		"P3: dodatki HEADS/BACKS podpinają się pod Skeleton3D, przetrwają set_look() i czyszczą się przy (0, 0)")

	op.set_gun("m83")
	op.set_gun_wear(0.0)
	var gun_m: StandardMaterial3D = op._gun_mats[0][0] if not op._gun_mats.is_empty() else null
	var r0 := gun_m.roughness if gun_m != null else -1.0
	var v0 := gun_m.albedo_color.get_luminance() if gun_m != null else -1.0
	var m0 := gun_m.metallic if gun_m != null else -1.0
	var s0 := gun_m.metallic_specular if gun_m != null else -1.0
	op.set_gun_wear(1.0)
	var r1 := gun_m.roughness if gun_m != null else -1.0
	var v1 := gun_m.albedo_color.get_luminance() if gun_m != null else -1.0
	var m1 := gun_m.metallic if gun_m != null else -1.0
	var s1 := gun_m.metallic_specular if gun_m != null else -1.0
	_ok(gun_m != null and r1 >= r0 and v1 < v0 - 0.15 and m1 < m0 and s1 < s0 - 0.15,
		"P1: set_gun_wear(1.0) okopca i matowi trzymaną broń (rough %.2f→%.2f, lum %.2f→%.2f, met %.2f→%.2f, spec %.2f→%.2f)" % [r0, r1, v0, v1, m0, m1, s0, s1])

	op.px_flip = 1.0
	op.set_damage(0.4, 1.0)
	op.hit(1.0, "bullet")
	op.hit(-1.0, "melee")
	op.hit(1.0, "chip")
	op.hit(1.0, "blast")
	op.hit(-1.0, "pellet") # 5. trafienie powinno przesunąć bufor kołowy (max 4)
	var w_cap := op._wounds.size() == 4
	var w_back := (op._wounds[0] as Vector4).x < 0.0 # po usunięciu bullet[0], melee(-1) jest na [0]
	var w_low := (op._wounds[1] as Vector4).y < 0.70 # chip na łydce
	var sm0 := op._pal_mats[0] as ShaderMaterial
	var sh_w0: Vector4 = sm0.get_shader_parameter("wound_0")
	var w_synced := sh_w0.is_equal_approx(op._wounds[0])
	op.set_damage(0.0, 1.0)
	var sh_w0_clr: Vector4 = sm0.get_shader_parameter("wound_0")
	var w_cleared := op._wounds.is_empty() and sh_w0_clr.is_equal_approx(Vector4.ZERO)
	_ok(w_cap and w_back and w_low and w_synced and w_cleared,
		"P1: kierunkowe rany krwi (wound_0..3) rozróżniają przód/tył i wysokość, buforują 4 i czyszczą się po wyleczeniu")
	op.free()

	print("[PLAYER-FACES] %s" % ("PASS" if _fails == 0 else "FAIL (%d)" % _fails))
	quit(0 if _fails == 0 else 1)
