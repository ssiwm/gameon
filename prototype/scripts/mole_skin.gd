extends RefCounted
## Skóra Łupacza (raport Lupacz-AAA etap 2): odpryski po kulach na całych płytach i mokry połysk żywego mięsa. Rany ciała liczy `body_wounds.gd`.
## Odprysk to jasny, suchy, świeży kamień w miejscu trafienia: mówi „odbiło się”. Rany nie dostaje żadna cała płyta. Punkt trafienia daje kontrakt
## widoku (`hit_at`), więc każdy gracz widzi odprysk w tym samym miejscu. Rozbita albo odrośnięta płyta traci swoje odpryski.

const MAX := 4
const CHIP_R := 0.115                        ## m modelu: promień odprysku
const FN := """
uniform vec4 chip_at[4];          // xyz: odprysk w świecie, w: promień (m) — mole_skin.gd
uniform int chip_n = 0;
varying float v_flesh;            // mokre mięso: odbicie w `light()` jak u wody, a nie suchej skóry
"""
## Odprysk wydłużony w poziomie (kula ślizga się po płycie), z poszarpanym brzegiem z UV: trzyma się kamienia, a nie świata.
const FRAG := """
	float chip_k = 0.0;
	if (chip_n > 0 && raw < 0.5) {
		vec3 hw = (INV_VIEW_MATRIX * vec4(VERTEX, 1.0)).xyz;
		float jag = 0.26 * sin(UV.x * 410.0 + 1.9 * sin(UV.y * 270.0)) * sin(UV.y * 350.0 + 1.4 * sin(UV.x * 230.0));
		for (int i = 0; i < chip_n; i++) {
			vec3 q = (hw - chip_at[i].xyz) / max(chip_at[i].w, 1.0e-4) * vec3(0.72, 1.35, 1.0);
			chip_k = max(chip_k, 1.0 - smoothstep(0.55, 0.78, length(q) + jag));
		}
		ALBEDO = mix(ALBEDO, vec3(0.36, 0.345, 0.31), chip_k * 0.9);
		EMISSION += vec3(0.36, 0.345, 0.31) * (0.35 * sil * chip_k);
	}
"""
## Mięso: czerwień tekstury kilka razy mocniejsza od zieleni. Metal hełmu i lampy siedzi w ORM.B, więc maski wody (`wet`) ten model mieć nie może.
const ROUGH := """
	float flesh = smoothstep(2.0, 3.4, c.r / max(c.g, 0.004)) * smoothstep(0.015, 0.06, c.r) * (1.0 - METALLIC);
	v_flesh = flesh * (1.0 - chip_k);
	ROUGHNESS = mix(ROUGHNESS, 0.24, 0.9 * flesh * (1.0 - raw));
	ROUGHNESS = mix(ROUGHNESS, 0.95, chip_k);
"""

var chips: Array = []                         ## {bone, at — w układzie kości, r (m), plate}


## Odprysk w punkcie `at` (świat) na kości `bone` płyty `plate`; najwyżej MAX, nowy zastępuje najstarszy.
func hit(sk: Skeleton3D, bone: int, at: Vector3, r: float, plate: int) -> void:
	for h: Dictionary in chips:
		if int(h["plate"]) == plate and at.distance_to(_xf(sk, h) * (h["at"] as Vector3)) < 0.6 * float(h["r"]):
			h["r"] = minf(float(h["r"]) * 1.15, r * 1.6)
			return
	if chips.size() >= MAX:
		chips.pop_front()
	chips.append({"bone": bone, "at": _xf(sk, {"bone": bone}).affine_inverse() * at, "r": r, "plate": plate})


func _xf(sk: Skeleton3D, h: Dictionary) -> Transform3D:
	return sk.global_transform * sk.get_bone_global_pose(int(h["bone"]))


## Płyta pękła albo odrosła: bez śladów po dawnych kulach.
func drop(plate: int) -> void:
	chips = chips.filter(func(h: Dictionary) -> bool: return int(h["plate"]) != plate)


## Miejsca odprysków z bieżącej pozy do materiałów płyt (`mats`: numer płyty → materiał).
func push(sk: Skeleton3D, mats: Dictionary) -> void:
	for i in mats:
		var at := PackedVector4Array()
		for h: Dictionary in chips:
			if int(h["plate"]) == int(i):
				var p := _xf(sk, h) * (h["at"] as Vector3)
				at.append(Vector4(p.x, p.y, p.z, float(h["r"])))
		var n := at.size()
		at.resize(MAX)
		(mats[i] as ShaderMaterial).set_shader_parameter("chip_at", at)
		(mats[i] as ShaderMaterial).set_shader_parameter("chip_n", n)
