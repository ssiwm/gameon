extends Node2D
## Postać 3D renderowana w czasie rzeczywistym do tekstury (`--char3d`, patrz CHAR3D_SPIKE.md).
##
## Model z rigiem Mixamo (art/char3d/<płeć>_<strój>.glb, tools/prep_char3d.py) żyje w małym SubViewport z kamerą
## ortogonalną patrzącą z boku; wynik wyświetla zwykły Sprite2D (obrys robi shader, oświetlenie 2D robi gra).
## Pozy łączą klipy lokomocji i walki z Blendera oraz końcowe dwukostkowe IK rąk i nóg; broń (art/char3d/gun_<klucz>.glb, chwyty w .json)
## leży w dłoniach przy KAŻDYM kącie celowania, animacji, broni i wyglądzie. Przeładowanie, dobycie i cios to ruch broni
## (ten sam co w weapon_view) plus lewa dłoń sięgająca do magazynka. Czyta tylko stan zreplikowany w graczu — poza nic
## nie rozstrzyga w gameplayu, więc każdy peer widzi to samo. Rozgrywka bierze stąd tylko `aim_points`: chwyt i wylot lufy
## z pozy nominalnej (postawa, kąt, broń, model), bez udziału bieżącej klatki animacji.
##
## Układ: model patrzy w +X, kamera stoi na +Z (bliższa jest prawa strona postaci), stopy w y = 0.
## Zwrot w lewo: w widoku 3D model obraca się wokół pionu (`model_yaw`, obrót przodem do kamery w TURN_TIME) — broń zostaje w prawej
## ręce, więc patrząc w lewo postać pokazuje lewy bok; w podglądzie 2D (sprite) to dalej odbicie flip_h.

const GunModel := preload("res://scripts/gun_model.gd")
const Parts := preload("res://scripts/parts.gd")
const CHAR_H_M := 1.8                       ## wysokość postaci odniesienia (m)
const CHAR_H_WP := 22.0                     ## ... w pikselach świata
const WP_PER_M := CHAR_H_WP / CHAR_H_M
## Jakość renderu (pokrętła kosztu na słabszym GPU): pikseli renderu na piksel świata (4 = jak arkusze HD postaci) i MSAA.
## Niska jakość: --char3d-lq (SS 2, bez MSAA) — ok. 3× mniej pikseli do wyrenderowania.
static var ss := 4
static var msaa := true
## Mapa normalnych (drugi przebieg renderu): światła 2D (latarka, flara) dają relief jak na sprite'ach HD. Kosztuje drugi render siatki; wyłączane w niskiej jakości.
static var normals := true
## Kołysanie warkocza (CHARACTER_QUALITY_PLAN.md Q1): kości `braid_*` z tools/char_mpfb.py prowadzi SpringBoneSimulator3D. Sam widok;
## w niskiej jakości wyłączone (warkocz sztywno za głową).
static var braid_spring := true
## Sprężyny wiszącego ekwipunku (ANIM_QUALITY_PLAN.md A5 pkt 2): kości `gear_*` z tools/glb_gear_springs.py (maska przy biodrze scava,
## torba i stetoskop medyka) prowadzi SpringBoneSimulator3D jak warkocz. Sam widok; w niskiej jakości i poza ekranem wyłączone,
## zwłoki (corpse3d.gd) wczytują model bez symulacji.
static var gear_spring := true
const GEAR_SPRING_R := 0.02                 ## m: promień końca łańcucha w zderzeniach
const GEAR_SPRING_GAP := 0.005              ## m: o tyle koniec łańcucha może wejść głębiej niż w spoczynku (kapsuła ciała)
## kość → [sztywność, opór, grawitacja, długość przedłużenia (m)]: maska kołysze się luźno na pasku, torba na plecach tylko podskakuje
## (szelki), stetoskop waha się na piersi
const GEAR_SPRINGS := {"gear_mask": [1.0, 0.4, 1.0, 0.24], "gear_bag": [3.5, 0.6, 0.6, 0.34], "gear_steth": [1.6, 0.45, 1.0, 0.26]}
const BRAID_ROOT := "braid_1"
const BRAID_END := "braid_3"
const VIEW_YAW_DEG := 15.0                  ## obrót kamery wokół postaci (widok 3/4): widać pierś, twarz i ekwipunek; 0 = czysty profil
const FRAME_WP := Vector2(44.0, 44.0)       ## ramka w pikselach świata (zapas na broń podniesioną i wyciągniętą)
const CAM_Y := 1.25                         ## wysokość środka ramki (m)
const PRE := "mixamorig_"
const DIR := "res://art/char3d/"
const BACK_TOOL_DEPTH := 0.27                  ## m: kilof na plecach tyle za kręgosłupem (szyja) — przypięty na zewnątrz plecaka, obuch widać nad nim (pod plecakiem znikał)
const DEFAULT_CHAR := "male_scav"
const DEFAULT_GUN := "m83"

const Look := preload("res://scripts/look.gd")
const CharClips := preload("res://scripts/char_clips.gd")
const IdleLife := preload("res://scripts/idle_life.gd")
const Motion := preload("res://scripts/weapon_motion.gd")
const PartsPose := preload("res://scripts/weapon_parts_pose.gd")
const CombatMotion := preload("res://art/char3d/anim/combat_motion.gd")
const Ragdoll := preload("res://scripts/enemy_ragdoll.gd")
const SkinHull := preload("res://scripts/skin_hull.gd")
static var _combat_motion: Dictionary = CombatMotion.CURVES

## Materiał modelu z paletą kolorów (look.gd, PALETTES): kolor + normalne + ORM (AO z AO_LIGHT_AFFECT, szorstkość, metaliczność),
## jawna rola materiału (`mat_role`: 0 strój/ekwipunek, 1 skóra z wrap-diffuse, 2 oczy, 3 włosy, 4 szkło wizjera) zamiast heurystyki HSV,
## która barwiła ciemną skórę `male_medic` i brudziła gałki oczne.
## Zużycie stroju w shaderze palety (`grime`): mniej nasycona, ciemniejsza tkanina i błoto od butów; dev `--noactorgrime`.
const GRIME := 0.6
const PALETTE_SHADER := """
shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx;
uniform sampler2D albedo_tex : source_color, hint_default_white, filter_linear_mipmap, repeat_enable;
uniform vec4 albedo_mul : source_color = vec4(1.0);   // kolor materiału (części bez tekstury: ekwipunek, czapka z MPFB)
uniform sampler2D normal_tex : hint_normal, filter_linear_mipmap, repeat_enable;
uniform sampler2D orm_tex : hint_default_white, filter_linear_mipmap, repeat_enable;
uniform bool has_normal = false;
uniform bool has_orm = false;
uniform int mat_role = 0;                 // 0 = strój/ekwipunek, 1 = skóra, 2 = oczy, 3 = włosy/warkocz, 4 = szkło wizjera
uniform float metallic_mul = 0.0;         // mnożnik metaliczności z kanału B ORM (0 na starych GLB z B=1, 1 na modelach z maską metalu)
uniform float ao_light = 0.6;             // udział AO w świetle bezpośrednim (jak enemy3d.gd AO_LIGHT)
uniform float hue_target = -1.0;          // < 0: bez zmiany barwy
uniform float sat_mul = 1.0;
uniform float val_mul = 1.0;
uniform float damage = 0.0;               // 0..1: ilość krwi na stroju (player.gd, z zdrowia); maska w przestrzeni UV — przyklejona do ciała przy animacji
uniform float blood_seed = 0.0;
uniform vec4 wound_0 = vec4(0.0);         // (x, y, z, r): kierunkowe plamy krwi ze strefy trafienia (układ szkieletu, r=0 = puste)
uniform vec4 wound_1 = vec4(0.0);
uniform vec4 wound_2 = vec4(0.0);
uniform vec4 wound_3 = vec4(0.0);
uniform float grime = 0.0;                // 0..1: zużycie stroju — barwna tkanina traci nasycenie i jasność, błoto od butów w górę (GRIME)
uniform float soil = 0.0;                 // 0..1: urobek na stroju po kopaniu (player.gd `soil`, kopanie P2e) — kurz i grudy na całej postaci
uniform vec3 soil_col = vec3(0.36, 0.29, 0.21);   // kolor pyłu ostatnio kopanego materiału (dig_materials.gd `dust`)
uniform float rain_wet = 0.0;             // 0..1: strój przemoczony deszczem (view3d.gd `_sync_wet`, WEATHER_PLAN.md W6) — ciemniejszy i błyszczący
uniform float wade_wet = 0.0;             // 0..1: zamoczenie butów i nogawek od brodzenia w wodzie / bagnie (view3d.gd `_sync_rigs`)
varying float wy;                         // wysokość w świecie (m): krew gęstsza na tułowiu i ramionach niż na łydkach
float bh(vec2 p) {
	vec3 p3 = fract(vec3(p.xyx) * 0.1031);
	p3 += dot(p3, p3.yzx + 33.33);
	return fract((p3.x + p3.y) * p3.z);
}
float bn(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(bh(i), bh(i + vec2(1.0, 0.0)), f.x), mix(bh(i + vec2(0.0, 1.0)), bh(i + vec2(1.0, 1.0)), f.x), f.y);
}
vec3 rgb2hsv(vec3 c) {
	vec4 K = vec4(0.0, -1.0 / 3.0, 2.0 / 3.0, -1.0);
	vec4 p = mix(vec4(c.bg, K.wz), vec4(c.gb, K.xy), step(c.b, c.g));
	vec4 q = mix(vec4(p.xyw, c.r), vec4(c.r, p.yzx), step(p.x, c.r));
	float d = q.x - min(q.w, q.y);
	float e = 1.0e-10;
	return vec3(abs(q.z + (q.w - q.y) / (6.0 * d + e)), d / (q.x + e), q.x);
}
vec3 hsv2rgb(vec3 c) {
	vec4 K = vec4(1.0, 2.0 / 3.0, 1.0 / 3.0, 3.0);
	vec3 p = abs(fract(c.xxx + K.xyz) * 6.0 - K.www);
	return c.z * mix(K.xxx, clamp(p - K.xxx, 0.0, 1.0), c.y);
}
vec2 wound_eval(vec3 p, vec4 w, float wn, float speck, float glass_k) {
	if (w.w <= 0.001) return vec2(0.0);
	vec3 dv = p - w.xyz;
	// naturalny spływ krwi grawitacyjnie w dół z węższym strumieniem zamiast miękkiego koła
	if (dv.y < 0.0) {
		float drip_n = bn(vec2(p.x * 46.0 + p.z * 38.0, p.y * 8.0));
		dv.y *= mix(0.68, 0.36, smoothstep(0.45, 0.85, drip_n));
	}
	float n3 = bn(p.xy * 30.0 + vec2(p.z * 21.0, -p.z * 17.0)) * 0.58 + bn(p.xy * 84.0 + p.z * 37.0) * 0.42;
	float rad = w.w * (0.64 + 0.62 * n3);
	float d = length(dv) / max(rad, 0.01);
	// poszarpane brzegi wsiąkającej w tkaninę krwi + drobne krople rozbryzgu (bez efektu aerografu / ketchupu)
	float edge = (1.0 - d) * 0.88 + n3 * 0.54 + (speck - 0.5) * 0.30;
	float core_blob = smoothstep(0.54, 0.66, edge);
	float drops = smoothstep(0.76, 0.85, speck * (1.22 - d * 0.68)) * (1.0 - smoothstep(0.80, 1.32, d));
	float wb = max(core_blob, drops * 0.80) * glass_k;
	float wc = smoothstep(0.70, 0.86, edge) * wb;
	return vec2(wb, wc);
}
varying float ly;                         // wysokość nad początkiem modelu (stopy) [m]: błoto na nogawkach
varying vec3 lpos;                        // lokalna pozycja wierzchołka w układzie szkieletu (strefy trafień krwi)
void vertex() {
	wy = (MODEL_MATRIX * vec4(VERTEX, 1.0)).y;
	ly = wy - MODEL_MATRIX[3].y;
	lpos = VERTEX;
}
void fragment() {
	vec3 c = texture(albedo_tex, UV).rgb * albedo_mul.rgb;
	bool is_cloth = (mat_role == 0);
	bool is_skin = (mat_role == 1);
	bool is_eye = (mat_role == 2);
	bool is_hair = (mat_role == 3);
	bool is_glass = (mat_role == 4);
	if (is_cloth && (hue_target >= 0.0 || sat_mul != 1.0 || val_mul != 1.0)) {
		vec3 h = rgb2hsv(c);
		// tylko nasycone piksele tkaniny/stroju dostają obrót barwy; szarości, czerń, biel i czerwony krzyż medyka zostają
		float red_cross = (1.0 - smoothstep(0.02, 0.04, min(h.x, 1.0 - h.x))) * smoothstep(0.54, 0.66, h.y);
		float colored = smoothstep(0.12, 0.28, h.y) * (1.0 - red_cross);
		float nh = h.x;
		if (hue_target >= 0.0) {
			float dh = fract(h.x - 0.17 + 0.5) - 0.5;      // odległość od barwy oliwkowej: część różnic odcieni zostaje
			nh = fract(hue_target + dh * 0.35);
		}
		vec3 t = vec3(nh, clamp(h.y * sat_mul, 0.0, 1.0), clamp(h.z * val_mul, 0.0, 1.0));
		c = mix(c, hsv2rgb(t), colored);
		c *= mix(1.0, val_mul, (1.0 - colored) * (1.0 - red_cross));
	}
	float boot_dust = 0.0;
	float boot_zone = 0.0;
	if (is_cloth) {
		// naturalne przykurzenie i matowienie dolnych 24 cm butów i rantów podeszwy (koniec sterylnych „czekoladowych” butów)
		float dn = bn(UV * 26.0 + 5.0) * 0.60 + bn(UV * 82.0 + 13.0) * 0.40;
		boot_zone = 1.0 - smoothstep(0.18, 0.29, ly);
		boot_dust = (1.0 - smoothstep(0.01, 0.22, ly)) * smoothstep(0.22, 0.72, dn);
		c = mix(c, vec3(0.135, 0.118, 0.095), boot_dust * 0.48);
	}
	if (grime > 0.0 && is_cloth) {
		// zużycie (uwaga z gry 2026-11-11: czysty, jaskrawy kombinezon świecił w nocnej scenie jak naklejka): barwna tkanina
		// szarzeje i ciemnieje, skóra, oczy, włosy i szkło zostają czyste; plamy błota z szumu w UV gęstnieją ku butom
		vec3 hg = rgb2hsv(c);
		float lum = dot(c, vec3(0.3, 0.59, 0.11));
		vec3 dull = mix(vec3(lum), c, 1.0 - 0.32 * grime) * (1.0 - 0.2 * grime);
		c = mix(c, dull, smoothstep(0.15, 0.45, hg.y));
		float mn = bn(UV * 13.0 + 3.0) * 0.65 + bn(UV * 41.0 + 7.0) * 0.35;
		float mud = (1.0 - smoothstep(0.1, 0.95, ly)) * smoothstep(0.42, 0.72, mn);
		c = mix(c, vec3(0.055, 0.045, 0.032), mud * grime * 0.75);
	}
	if (soil > 0.001 && !is_eye && !is_glass) {
		// urobek po kopaniu: płaty pyłu z szumu w UV (stałe na ciele), z ilością rosną i zlewają się; na skórze słabiej
		float sn = bn(UV * 19.0 + 23.0) * 0.6 + bn(UV * 57.0 + 4.0) * 0.4;
		float cover = smoothstep(1.0 - 0.42 * soil, 1.0 - 0.2 * soil, sn) * (is_skin ? 0.38 : (is_hair ? 0.45 : 1.0));
		vec3 dust = soil_col * (0.6 + 0.3 * bn(UV * 140.0));
		c = mix(c, dust, cover * 0.6);
	}
	float wet = 0.0;
	float blood_cloth = 0.0;
	float blood_fresh = 0.0;
	if (!is_eye) {
		float blood_all = 0.0;
		float core_all = 0.0;
		if (damage > 0.001) {
			// plamy krwi: szum w UV (stały na ciele), próg spada z obrażeniami; rdzeń ciemniejszy, brzeg zaschnięty
			vec2 bp = UV * 9.0 + vec2(blood_seed, blood_seed * 0.63);
			float n = bn(bp) * 0.55 + bn(bp * 2.3 + 5.0) * 0.3 + bn(bp * 5.1 + 11.0) * 0.15;
			float zone = smoothstep(0.15, 1.1, wy);
			float thr = 1.0 - damage * 0.62 - 0.1 * zone;
			blood_all = smoothstep(thr, thr + 0.07, n) * (is_glass ? 0.45 : 1.0);
			core_all = smoothstep(thr + 0.07, thr + 0.2, n);
		}
		if (wound_0.w > 0.001 || wound_1.w > 0.001 || wound_2.w > 0.001 || wound_3.w > 0.001) {
			float wn = bn(UV * 16.0 + 19.0) * 0.60 + bn(UV * 44.0 + 3.0) * 0.40;
			float speck = bn(UV * 88.0 + 7.0);
			float gk = is_glass ? 0.55 : 1.0;
			vec2 w0 = wound_eval(lpos, wound_0, wn, speck, gk);
			vec2 w1 = wound_eval(lpos, wound_1, wn, speck, gk);
			vec2 w2 = wound_eval(lpos, wound_2, wn, speck, gk);
			vec2 w3 = wound_eval(lpos, wound_3, wn, speck, gk);
			float wb = max(max(w0.x, w1.x), max(w2.x, w3.x));
			float wc = max(max(w0.y, w1.y), max(w2.y, w3.y));
			blood_all = max(blood_all, wb);
			core_all = max(core_all, wc);
		}
		if (blood_all > 0.001) {
			// dwuwarstwowa krew AAA (TLOU2/RE4R): szeroki matowy wsiąknięty brzeg ciemny oxblood + małe, ciemno-karmazynowe mokre jądro (zero keczupu!)
			float weave_b = 0.82 + 0.34 * bn(UV * 195.0 + 17.0);
			float bm = clamp(blood_all * weave_b, 0.0, 1.0);
			vec3 dried = vec3(0.024, 0.0042, 0.0036);
			vec3 fresh = vec3(0.052, 0.0020, 0.0019);
			vec3 bcol = mix(dried, fresh, smoothstep(0.35, 0.85, core_all));
			vec3 soaked = mix(c * vec3(0.20, 0.026, 0.022), bcol, 0.78 + 0.20 * core_all);
			c = mix(c, is_cloth ? soaked : bcol, bm * 0.95);
			if (is_cloth) {
				blood_cloth = bm * (1.0 - 0.55 * smoothstep(0.45, 0.88, core_all));
				blood_fresh = bm * smoothstep(0.48, 0.88, core_all);
			} else {
				wet = bm * (0.35 + 0.65 * core_all);
			}
		}
	}
	if (rain_wet > 0.001 && !is_eye) {
		// mokra tkanina ciemnieje (woda w splocie), skóra mniej; z góry (ramiona, kaptur) mokro najpierw, nogawki później
		float top_w = mix(smoothstep(0.2, 1.3, ly), 1.0, smoothstep(0.5, 1.0, rain_wet));
		float dw = rain_wet * top_w * (is_skin ? 0.35 : (is_glass ? 0.2 : 1.0));
		c *= 1.0 - 0.38 * dw * (is_glass ? 0.2 : 1.0);
		wet = max(wet, dw * 0.75);
	}
	if (wade_wet > 0.001 && is_cloth) {
		// zamoczenie butów i nogawek od brodzenia w wodzie i bagnie (do ~0,75 m nad podeszwą)
		float wn = bn(UV * 17.0 + 9.0) * 0.14;
		float low_w = (1.0 - smoothstep(0.28 + wn, 0.76 + wn, ly)) * wade_wet;
		c *= 1.0 - 0.42 * low_w;
		wet = max(wet, low_w * 0.88);
	}
	ALBEDO = c;
	float skin_pore = 0.5;
	if (is_skin) {
		// R12 P1-6: Sub-milimetrowy mikro-detal porów skóry na pełnym atlasie UV postaci (1400× ≈ 0,6 mm, amplituda 0,032 — koniec 4 mm „kraterów/ospy” na prawym policzku!)
		float p0 = bn(UV * 1400.0 + 11.0);
		float px = bn(UV * 1400.0 + vec2(11.35, 11.0));
		float py = bn(UV * 1400.0 + vec2(11.0, 11.35));
		skin_pore = p0 * 0.60 + bn(UV * 2600.0 + 3.0) * 0.40;
		vec3 nm = has_normal ? texture(normal_tex, UV).xyz : vec3(0.5, 0.5, 1.0);
		nm.xy = clamp(nm.xy + vec2(px - p0, py - p0) * 0.032, 0.0, 1.0);
		NORMAL_MAP = nm;
	} else if (is_cloth) {
		// mikro-splot tkaniny ripstop/brezentu w zbliżeniach (nadaje ostrość mundurom, opaskom i plecakom bez dodatkowych tekstur)
		float w0 = bn(UV * 310.0 + 3.0);
		float wx = bn(UV * 310.0 + vec2(3.45, 3.0));
		float wy_n = bn(UV * 310.0 + vec2(3.0, 3.45));
		vec3 nm = has_normal ? texture(normal_tex, UV).xyz : vec3(0.5, 0.5, 1.0);
		nm.xy = clamp(nm.xy + vec2(wx - w0, wy_n - w0) * 0.11, 0.0, 1.0);
		NORMAL_MAP = nm;
	} else if (has_normal) {
		NORMAL_MAP = texture(normal_tex, UV).xyz;
	}
	float met = 0.0;
	if (has_orm) {
		vec4 o = texture(orm_tex, UV);
		AO = o.r;
		AO_LIGHT_AFFECT = ao_light;
		ROUGHNESS = o.g;
		met = (is_cloth || is_glass) ? o.b * metallic_mul : 0.0;
	} else {
		ROUGHNESS = is_eye ? 0.14 : (is_glass ? 0.06 : 0.85);
		met = is_glass ? 0.18 : 0.0;
	}
	float is_cornea = (is_skin && ROUGHNESS < 0.14) ? (1.0 - smoothstep(0.08, 0.14, ROUGHNESS)) : 0.0;
	if (is_skin && ROUGHNESS > 0.25) {
		ROUGHNESS = clamp(ROUGHNESS + (skin_pore - 0.5) * 0.05 + 0.03, 0.30, 0.95);
	}
	if (boot_zone > 0.001) {
		ROUGHNESS = mix(ROUGHNESS, max(ROUGHNESS, 0.72), boot_zone * 0.80);
	}
	if (boot_dust > 0.001) {
		ROUGHNESS = mix(ROUGHNESS, max(ROUGHNESS, 0.90), boot_dust * 0.72);
	}
	if (is_eye || is_cornea > 0.05) {
		// subtelnie wilgotna rogówka (wyłącznie na samej tęczówce — zero przepalonej białej plamy na dole gałki!)
		ROUGHNESS = mix(ROUGHNESS, 0.11, is_eye ? 1.0 : is_cornea);
		SPECULAR = mix(0.46, 0.72, is_eye ? 1.0 : is_cornea);
		METALLIC = 0.0;
	} else if (is_glass) {
		// ciemne, krystaliczne zakrzywione szkło okularów GP-5 z ostrym odbiciem Fresnela (koniec mętnej „plasteliny”!)
		float ndv = clamp(dot(normalize(NORMAL), normalize(VIEW)), 0.0, 1.0);
		float fres = pow(1.0 - ndv, 2.6);
		vec3 refl = reflect(-normalize(VIEW), normalize(NORMAL));
		float sky_g = smoothstep(-0.10, 0.55, refl.y);
		float speck_g = bn(UV * 110.0 + 4.0) * 0.5 + bn(UV * 240.0 + 9.0) * 0.5;
		vec3 glass_env = mix(vec3(0.015, 0.026, 0.024), vec3(0.42, 0.50, 0.56), sky_g);
		float rim_dust = smoothstep(0.76, 0.98, 1.0 - ndv) * smoothstep(0.55, 0.85, speck_g);
		ALBEDO = mix(vec3(0.010, 0.018, 0.016), vec3(0.14, 0.13, 0.11), rim_dust * 0.30);
		EMISSION = glass_env * (0.08 + 0.86 * fres) * (1.0 - rim_dust * 0.40);
		ROUGHNESS = mix(0.05, 0.20, rim_dust * 0.5);
		SPECULAR = 1.0;
		METALLIC = 0.14;
	} else {
		float r_blood = mix(ROUGHNESS, max(ROUGHNESS * 0.88, 0.82), blood_cloth);
		r_blood = mix(r_blood, 0.14, blood_fresh);
		ROUGHNESS = mix(r_blood, is_skin ? 0.34 : 0.18, wet);
		SPECULAR = mix(mix(0.46, 0.76, blood_fresh), is_skin ? 0.58 : 0.78, wet);
		METALLIC = met * (1.0 - 0.5 * max(wet, max(blood_cloth * 0.6, blood_fresh * 0.8)));
	}
}
void light() {
	vec3 n_dir = normalize(NORMAL);
	float ndotl_raw = dot(n_dir, LIGHT);
	float ndotl = clamp(ndotl_raw, 0.0, 1.0);
	float raw_ndotv = dot(n_dir, VIEW);
	float ndotv = clamp(raw_ndotv, 0.02, 1.0);
	float diff_k = 1.0 - METALLIC;
	float cornea_l = (mat_role == 1 && ROUGHNESS < 0.14) ? (1.0 - smoothstep(0.08, 0.14, ROUGHNESS)) : (mat_role == 2 ? 1.0 : 0.0);
	if (mat_role == 1) {
		// Skóra: naturalny ciepły terminator podskórny (imitacja SSS bez osobnego bufora i bez wariantów potoku)
		float wrap = mix(0.16, 0.05, cornea_l);
		float wndl = clamp((ndotl_raw + wrap) / (1.0 + wrap), 0.0, 1.0);
		float band = clamp(1.0 - abs(ndotl_raw - 0.05) * 2.9, 0.0, 1.0) * (1.0 - cornea_l);
		vec3 sss_tint = vec3(0.115, 0.026, 0.012) * band;
		DIFFUSE_LIGHT += (vec3(wndl) + sss_tint) * LIGHT_COLOR * ATTENUATION * diff_k / PI;
	} else if (ndotl > 0.0) {
		vec3 h_sum = LIGHT + VIEW;
		float ldoth_d = length(h_sum) > 1.0e-3 ? clamp(dot(LIGHT, normalize(h_sum)), 0.0, 1.0) : 0.5;
		float fd90 = 0.5 + 2.0 * ROUGHNESS * ldoth_d * ldoth_d;
		float fl = 1.0 + (fd90 - 1.0) * pow(1.0 - ndotl, 5.0);
		float fv = 1.0 + (fd90 - 1.0) * pow(1.0 - ndotv, 5.0);
		DIFFUSE_LIGHT += LIGHT_COLOR * ATTENUATION * ndotl * diff_k * (fl * fv / PI);
	}
	vec3 h_vec = LIGHT + VIEW;
	float h_len = length(h_vec);
	if (ndotl > 0.0 && SPECULAR_AMOUNT > 0.0 && h_len > 1.0e-3 && raw_ndotv > 0.0) {
		vec3 hv = h_vec / h_len;
		float ndoth = clamp(dot(n_dir, hv), 0.0, 1.0);
		float ldoth = clamp(dot(LIGHT, hv), 0.0, 1.0);
		// Tłumienie Fresnela przez roughness + osłona kontry/krawędzi stycznych (100% usuwa biały trójkąt R1C3 i srebrny „kolczyk” nozdrzy!)
		float spec_guard = smoothstep(0.0, 0.16, raw_ndotv) * smoothstep(0.12, 0.34, ldoth);
		float a = max(ROUGHNESS * ROUGHNESS, 0.0025);
		float a2 = a * a;
		float denom = ndoth * ndoth * (a2 - 1.0) + 1.0;
		float d_ggx = a2 / max(PI * denom * denom, 1.0e-5);
		float vis_v = ndotl * sqrt(ndotv * ndotv * (1.0 - a2) + a2);
		float vis_l = ndotv * sqrt(ndotl * ndotl * (1.0 - a2) + a2);
		float v_ggx = 0.5 / max(vis_v + vis_l, 1.0e-4);
		float dielec = (mat_role == 4) ? 0.065 : mix((mat_role == 1 ? 0.020 : 0.04), 0.045, cornea_l);
		vec3 f0 = mix(vec3(dielec), ALBEDO, METALLIC);
		vec3 f_max = max(vec3(1.0 - ROUGHNESS * 0.85), f0);
		vec3 fresnel = f0 + (f_max - f0) * pow(1.0 - ldoth, 5.0);
		SPECULAR_LIGHT += LIGHT_COLOR * ATTENUATION * ndotl * (d_ggx * v_ggx) * fresnel * SPECULAR_AMOUNT * spec_guard;
		// Punktowy, ostry blik rogówki (pinpoint catchlight — wyłącznie maleńki punkt światła na tęczówce!)
		if (cornea_l > 0.15) {
			float catch_l = pow(ndoth, 460.0) * 0.34 * cornea_l * spec_guard;
			SPECULAR_LIGHT += LIGHT_COLOR * ATTENUATION * catch_l;
		}
	}
}
"""

const OUTLINE_SHADER := """
shader_type canvas_item;
uniform vec4 outline_color : source_color = vec4(0.078, 0.055, 0.094, 1.0);
uniform float width = 2.0;
uniform bool flip_n = false;          // sprite odbity poziomo (flip_h): składowa X normalnych odwrócona, żeby światło padało z właściwej strony
void fragment() {
	vec4 c = texture(TEXTURE, UV);
	vec2 px = TEXTURE_PIXEL_SIZE * width;
	float a = 0.0;
	for (int r = 1; r <= 2; r++) {
		for (int i = 0; i < 8; i++) {
			float ang = float(i) * 0.785398;
			a = max(a, texture(TEXTURE, UV + vec2(cos(ang), sin(ang)) * px * (float(r) * 0.5)).a);
		}
	}
	a = smoothstep(0.1, 0.7, a);
	COLOR = vec4(mix(outline_color.rgb, c.rgb / max(c.a, 0.001), c.a), max(a, c.a));
	vec3 n = texture(NORMAL_TEXTURE, UV).rgb;
	if (flip_n) {
		n.x = 1.0 - n.x;
	}
	NORMAL_MAP = mix(vec3(0.5, 0.5, 1.0), n, c.a);
}
"""

var _vp: SubViewport
var _vpn: SubViewport                        ## drugi przebieg: normalne widokowe (R=+X, G=+Y w górę, B=do kamery, ×0,5+0,5) tego samego świata 3D
var _camn: Camera3D
var _sun: DirectionalLight3D
var _rim: DirectionalLight3D
var _canvas_tex: CanvasTexture
## Podgląd postaci w menu (warsztat, lobby): zawsze pełna jakość, bez mapy normalnych (brak świateł 2D), własny `ss`, obrót kamery.
var preview := false
var preview_ss := 12
var view_yaw := VIEW_YAW_DEG                 ## stopnie; w podglądzie kręci się „na stole obrotowym”
var _damage := 0.0                           ## 0..1 obrażenia (krew w materiale i pochylenie tułowia)
var _blood_seed := 0.0
var _pal_mats: Array = []                    ## ShaderMaterial postaci (paleta kolorów) — uniformy ustawia _apply_palette
var _acc_mats: Array = []                    ## ShaderMaterial dodatków 3D (HEADS / BACKS) — te same uniformy co _pal_mats
var _palette := 0
var _face_id := 0                            ## karnacja / twarz operatora (Look.FACES, niezależna od stroju)
var _head_acc := 0                           ## dodatek na głowę (Look.HEADS, bity 4–7)
var _back_acc := 0                           ## dodatek na plecy (Look.BACKS, bity 8–10)
var _acc_head_node: Node3D
var _acc_back_node: Node3D
var _acc_head_n: Node3D
var _acc_back_n: Node3D
var _acc_head_inv := Basis.IDENTITY
var _acc_back_inv := Basis.IDENTITY
var _wounds: Array = []                      ## do 4 kierunkowych plam krwi Vector4(x, y, z, r) w układzie szkieletu
var _wound_seq := 0
var _skin_mats: Array = []                   ## [ShaderMaterial, bazowa tekstura albedo] — podmiana skóry w _apply_face
var _hair_mats: Array = []                   ## [ShaderMaterial, bazowy albedo_mul] — przyciemnienie włosów/warkocza/brwi
var _face_meshes: Array = []                 ## [MeshInstance3D, Dictionary(nazwa -> indeks morph)] — mimika P2
var _eye_rest: Dictionary = {}               ## "eye_L"/"eye_R" -> [bone_idx, rest_quat, yaw_axis_local, pitch_axis_local]
var scream_t := 0.0                          ## 0..1 aktywny krzyk (player.gd `_scream_ring`)
var breath_w := 0.0                          ## 0..1 zadyszka / wysiłek (player.gd `winded`, bieg, skradanie)
var combat_w := 0.0                          ## 0..1 napięcie bojowe (strzał, cios, chwyt, niski stan zdrowia)
var face_override: Dictionary = {}           ## opcjonalne nadpisanie wag mimiki i kąta oczu (QA / testy)
var _blink_cd := 2.6
var _blink_t := -1.0
var _saccade_cd := 1.4
var _eye_off := Vector2.ZERO
var _eye_cur := Vector2.ZERO
var _face_w := {"blink": 0.0, "scream": 0.0, "pain": 0.0, "squint": 0.0, "breath": 0.0, "brow_furrow": 0.0}
var _rev := 0
var _last_zoom := 2.0
var _last_h := 1080.0
var _gun_n: Node3D
var _tool: Node3D                             ## narzędzie na plecach (B1: kilof ma każdy), ukryte, gdy jest w dłoniach
var _tool_n: Node3D
var _tool_key := ""
var _normal_mat: ShaderMaterial
var _cam: Camera3D
var _sprite: Sprite2D
var _notifier: VisibleOnScreenNotifier2D
var _root3d: Node3D
var _char_node: Node
var _char_name := ""
var _sk: Skeleton3D
var _gun: Node3D
var _gun_key := ""
var _gun_fit := 0                              ## kod części trzymanej broni (parts.gd) — model z częściami (gun_model.gd)
var _hands := 2
var _gun_len := 1.2
var _gun_notch := 0                    ## nacięcia na kolbie zbudowanej broni (n + 16 × głębokie)
var _gun_info := {"rear": Vector3.ZERO, "fore": Vector3(0.4, 0.03, 0.0), "muzzle": Vector3(0.9, 0.08, 0.0)}   ## dane trzymanej broni (gun_info): układ Godota (x, y w górę, z do kamery)
static var _gun_infos := {}                  ## klucz broni → dane z gun_<klucz>.json (raz na sesję)
var _b := {}                                 ## nazwa kości → indeks
var _leg_len := {}                           ## długości [udo, goleń] (m)
var _leg_hinge := {}                         ## anatomiczna oś kolana w układzie uda i goleni
var _knee_rest := {}                         ## strona → [przód kolana, linia biodro–kostka] w układzie miednicy spoczynku (Ragdoll.pelvis)
var _foot_front := {}                        ## strona → przód kolana spoczynku w układzie stopy: dokąd stopa kieruje kolano
var _foot_rel := {}                          ## strona → stopa w układzie goleni w spoczynku (skręt stopy względem goleni)
var _shin_ax := {}                           ## strona → oś goleni w jej własnym układzie
var _stand_foot := {}                        ## strona → docelowe podparcie stopy, dopasowane do szerokości bioder
var _leg_toe := {}                           ## kość palców: przy podparciu zachowuje płaską podeszwę z pozy spoczynkowej
var _stand_w := 0.0                          ## udział korekty postoju; wygaszany przy kroku, skoku, upadku i chwytaniu
var _arm_len := {}                           ## długości [ramię, przedramię] (m)
var _arm_hinge := {}                         ## strona → [oś zgięcia łokcia w układzie kości ramienia, … przedramienia] (z pozy spoczynkowej); brak = ręka prosta w spoczynku
var _hand_rel := {}                          ## strona → orientacja dłoni względem przedramienia w spoczynku (do podziału skrętu nadgarstka)
var _hand := {}                              ## strona → {"fix": Basis, "len": m, "thick": m}: układ anatomiczny dłoni zmierzony z siatki (_measure_hands)
var _fing := {}                              ## strona → [[kość, obrót spoczynkowy, oś zgięcia w układzie kości, człon 1–3, kciuk?], …] (_measure_fingers)
var _curl := {"Left": 0.0, "Right": 0.0}     ## zacisk palców w tej klatce (0 = jak w spoczynku, 1 = pełny chwyt); ustawiają go pozy rąk
static var _hand_cache := {}                 ## nazwa modelu → to samo (pomiar raz na model)
var _face := 1.0                             ## −1..1: zwrot w trakcie obrotu (1 = w prawo, −1 = w lewo); w połowie postać stoi przodem do kamery
var _turn_on := false                       ## zwrot na postoju w toku (A3a): stopy stoją w świecie, potem dostawiane po kolei
var _turn_tail := 0.0                       ## s od końca obrotu modelu (dostawianie stóp)
var _turn_w := 0.0                          ## udział stóp zwrotu w celu stopy (wygasa, gdy postać ruszy albo kucnie)
var _turn_feet := {}                        ## strona → stopa w świecie przy rozpoczęciu zwrotu (oś szkieletu obrócona o model_yaw)
var _turn_first := "Left"                   ## stopa dostawiana jako pierwsza (dalej od swojej pozy postoju)
var _foot_tgt := {"Left": Vector3.ZERO, "Right": Vector3.ZERO}   ## cel stopy z ostatniej klatki (oś szkieletu)
var _snap_turn := false                     ## strzał od ostatniej klatki (`shot_fired`): obrót modelu kończy się od razu
var _cam_c := 1.0                            ## −1..1: po której stronie modelu jest kamera (+1 = +Z, prawy bok); przy obrocie przechodzi płynnie przez 0
var _grip_depth_offset := 0.0                ## poprzednia korekta głębokości: wybiera ciągłą gałąź rozwiązania IK
var _pose_dt := 0.0                           ## s ostatniego `update` (prędkość korekty głębokości chwytu, `_fit_weapon_grips`)
var model_yaw := 0.0                         ## rad: obrót modelu wokół pionu w widoku 3D (czyta view3d.gd zamiast odbicia lustrzanego)
var _vis_aim := NAN                          ## rad: kąt broni modelu (goni kąt celowania sprężyną — broń ma bezwładność); NAN = pierwsza klatka
var _vis_vel := 0.0                          ## rad/s
var _last_recoil := 0.0
var _stance := {}                            ## czy kuca → punkty postawy (biodra, kręgosłup, barki) do liczenia barków „nominalnych" (_stance_pts)
var _posed := false                          ## pierwsza poza już policzona (drzewo klipów działa dopiero od pierwszej klatki)
var _origin_x := 0.163                       ## oś ciała (m) — biodra w pozie spoczynkowej
var _ankle_y := 0.077                        ## wysokość kostki na podłożu (m)
var _time := 0.0
var _phase := 0.0
var _on_screen := true

## Wejście od widoku broni (weapon_view.gd), ustawiane co klatkę przed update().
var gun_extra := 0.0                         ## rad — dodatkowy obrót lufy w dół (odrzut, dobycie, przeładowanie, zamach), względem kierunku patrzenia
var gun_kick_px := 0.0                       ## px — cofnięcie broni wzdłuż lufy (odrzut)
var reload_t := -1.0                         ## 0..1 trwającego przeładowania, <0 = brak (lewa dłoń sięga do magazynka)
var swing_t := -1.0                          ## 0..1 trwającego ciosu, <0 = brak
var throw_t := -1.0                          ## 0..1 trwającego rzutu (flara, granat), <0 = brak: prawa ręka zamachem nad głową, broń schowana
## Reakcja na trafienie (ANIM_QUALITY_PLAN.md A1): `hit()` z player.gd daje impuls sprężynie drugiego rzędu (lekko niedotłumionej, ok. 0,35 s)
## na tułowiu (Spine1, Spine2, barki), głowie, ugięciu i biodrach. Kierunek z boku świata, z którego przyszło trafienie, wielkość wg rodzaju.
## Kolejne trafienia dodają się do bieżącego ruchu, z limitem kąta. Broń palna zostaje przy torze pocisku: ręce wybierają ruch barku.
const HIT_KINDS := ["melee", "bullet", "pellet", "blast", "grab", "chip", "ff"]
## torso / head: ° szczytu (tułów + = do przodu, głowa + = w tył), drop: m ugięcia, sway: m bioder od źródła, step: m kroku ratunkowego,
## keep: ile ruchu barku od reakcji ręce wybierają, gdy postać nie strzela (1 = broń bez ruchu)
const HIT_REACT := {
	"melee": {"torso": 17.0, "head": 22.0, "drop": 0.03, "sway": 0.05, "step": 0.16},
	"blast": {"torso": 18.0, "head": 15.0, "drop": 0.10, "sway": 0.05, "keep": 0.7},
	"bullet": {"torso": 8.0, "head": 10.0, "drop": 0.012},
	"pellet": {"torso": 8.0, "head": 10.0, "drop": 0.012},
	"grab": {},                                              # chwyt ma własną pozę (`_grab_w`)
	"chip": {"torso": 4.0, "head": 6.0},
	"ff": {"torso": 5.0, "head": 6.0},
}
const HIT_OMEGA := 15.0                      ## 1/s: częstość własna sprężyny reakcji (z HIT_ZETA szczyt po ok. 0,08 s, wygaszenie do ok. 0,35 s)
const HIT_ZETA := 0.55                       ## tłumienie sprężyny reakcji (< 1: jedno lekkie odbicie)
const HIT_TORSO_MAX := 24.0                  ## ° limit wychylenia tułowia przy serii trafień
const HIT_HEAD_MAX := 30.0                   ## ° limit szarpnięcia głowy
const HIT_DROP_MAX := 0.12                   ## m limit ugięcia
const HIT_SWAY_MAX := 0.07                   ## m limit przesunięcia bioder
const HIT_STEP_T := Vector3(0.20, 0.40, 0.70)    ## s: krok ratunkowy — stopa dochodzi, stoi, wraca
const HIT_STEP_LIFT := 0.06                  ## m uniesienia stopy w kroku ratunkowym
var _hr_x := Vector4.ZERO                    ## stan sprężyny reakcji: tułów (°), głowa (°), ugięcie (m), biodra w osi szkieletu (m)
var _hr_v := Vector4.ZERO                    ## prędkość sprężyny reakcji
var _hr_keep := 1.0                          ## `keep` ostatniego trafienia
var _hr_dsr := Vector3.ZERO                  ## przesunięcie prawego barku od reakcji w tej klatce (`_pose_arms` je odejmuje)
var _hr_dsl := Vector3.ZERO                  ## to samo dla lewego barku
var _hr_step_t := -1.0                       ## s od ciosu z krokiem ratunkowym, <0 = brak
var _hr_step := 0.0                          ## m kroku ratunkowego w osi szkieletu (znak = kierunek)
var _hr_step_side := "Left"                  ## stopa, która robi krok
var hit_count := 0                           ## ile reakcji przyjął model (testy)
var land_t := -1.0                           ## 0..1 amortyzacji lądowania (ugięcie kolan), <0 = brak (player.gd)
var land_str := 0.6                          ## siła lądowania 0..1 (z prędkości spadania)
## Przesadzenie póz pod skalę gry (ANIM_QUALITY_PLAN.md A4): postać ma ok. 145 px na ekranie i subtelne pozy znikają. Siła
## `accent` (0 = jak przed A4, 1 = pełne; w grze 0,5 — wybór po filmach A4) mnoży: wybicie do skoku (wyprost tułowia i stóp w pierwszych 0,08 s lotu) i podkurczenie
## kolan w apeksie, mocniejsze ugięcie przy lądowaniu z wybiegiem tułowia do przodu i odbiciem, odchylenie tułowia przeciw ruchowi przy
## hamowaniu (sprężyna z lekkim wybiegiem do przodu po zatrzymaniu), wybieg tułowia po końcu zwrotu oraz przy strzale z ciężkiej broni
## odchylenie barków i pół kroku tylnej stopy w tył. Sam widok: ruch barków z tych póz w strzale wybierają ręce (`_acc_dsr`), strzał
## kasuje wybieg zwrotu, a stopa podporowa przy strzale stoi.
static var accent := 0.5
const ACC_LAUNCH_T := 0.08                   ## s wybicia do skoku
const ACC_LAUNCH_RISE := 0.07                ## m wyprostu bioder przy wybiciu
const ACC_LAUNCH_LEAN := -6.0                ## ° tułowia przy wybiciu (− = prościej, pierś do przodu i w górę)
const ACC_LAUNCH_TOE := 12.0                 ## ° mocniej wyciągniętych palców stóp przy wybiciu (nogi i tak są proste — biodra ogranicza IK nóg)
const ACC_TUCK := Vector2(0.07, 0.10)        ## m podkurczenia stopy przedniej w apeksie (przód, w górę); tylna połowa w przód, tyle samo w górę
const ACC_LAND_DROP := 0.5                   ## × ugięcia lądowania
## Skok z biegu (przegląd animacji 2026-12-08, P3). Poza lotu szła tylko z prędkości pionowej, z prawą nogą zawsze z przodu: rozkrok
## z ostatniego kroku (10,9 px) znikał w 0,13 s, a gdy prowadziła lewa, nogi zamieniały się w powietrzu; tułów prostował się z 30° w biegu
## do 1–4° w locie i wracał do 38° po lądowaniu. Teraz prowadzi noga, która była z przodu przy odbiciu (`_air_lead`), z biegu zostaje
## rozkrok (AIR_STRIDE, w apeksie częściowo podkurczony) i tułów pochylony o AIR_RUN_LEAN.
const AIR_RUN_PX := Vector2(30.0, 90.0)      ## px/s prędkości poziomej: od pierwszej skok jest skokiem z biegu, przy drugiej w pełni
const AIR_RUN_LEAN := 20.0                   ## ° pochylenia tułowia w locie przy pełnym skoku z biegu
const AIR_STRIDE := [Vector3(0.30, 0.22, 0.0), Vector3(-0.30, 0.16, 0.0)]  ## m kostki w rozkroku [prowadząca: kolano w przód i w górę, odbijająca: z tyłu]
const AIR_STRIDE_APEX := 0.45                ## udział rozkroku po 0,4 s lotu (reszta to podkurczenie kolan)
const AIR_LEAD_AHEAD := 0.08                 ## s: noga prowadząca to ta, która tyle po odbiciu byłaby z przodu (w mijaniu stóp — ta wysuwana)
const ACC_LAND_LEAN := 0.5                   ## × pochylenia lądowania
const ACC_LAND_FOLLOW := 10.0                ## ° wybiegu tułowia do przodu po ugięciu (z odbiciem w tył)
const ACC_BRAKE_LEAN := 12.0                 ## ° odchylenia tułowia przeciw ruchowi przy pełnym hamowaniu
const ACC_BRAKE_DECEL := 1400.0              ## px/s² hamowania dającego pełne odchylenie (gra hamuje z 95 px/s w ok. 4 klatki)
const ACC_SPRING := Vector2(16.0, 0.45)      ## sprężyna odchylenia przy hamowaniu: częstość (rad/s), tłumienie (< 1: wybieg do przodu po zatrzymaniu)
const ACC_TURN_YAW := 18.0                   ## ° wybiegu tułowia po końcu zwrotu
const ACC_TURN_T := 0.32                     ## s wybiegu z powrotem
const ACC_HEAVY_LEAN := 8.0                  ## ° odchylenia barków przy strzale z ciężkiej broni
const ACC_HEAVY_STEP := 0.15                 ## m pół kroku tylnej stopy w tył przy strzale z ciężkiej broni
const ACC_HEAVY_LIFT := 0.035                ## m uniesienia stopy w tym kroku
## Pasażer drezyny (HANDCAR_RIDE_PLAN.md E4): pochylenie z przyspieszenia drezyny i szarpnięcie przy nagłym zatrzymaniu (`lurch`).
var ride_lean := 0.0                         ## ° pochylenia tułowia (+ = do przodu postaci), player.gd `_ride_inertia`
var _ride_lean := 0.0                        ## ° bieżące (goni `ride_lean` najwyżej RIDE_LEAN_RATE — zwrot postaci nie przerzuca go skokiem)
const RIDE_LEAN_RATE := 40.0                 ## °/s
const LURCH := {"torso": 14.0, "head": 8.0, "drop": 0.03, "sway": 0.03, "step": 0.14}   ## szarpnięcie przy pełnym zatrzymaniu (jak HIT_REACT)
var _acc_brake := 0.0                        ## 0..1 bieżące hamowanie (opada w ok. 0,1 s)
var _acc_lean := 0.0                         ## ° odchylenia ze sprężyny hamowania
var _acc_lean_v := 0.0
var _acc_turn_t := -1.0                      ## s od końca obrotu modelu (wybieg tułowia), <0 = brak
var _acc_turning := false                    ## model obraca się (zwrot w toku)
var _acc_step := 0.0                         ## 0..1 pół kroku tylnej stopy przy strzale z ciężkiej broni
var _acc_step_side := ""                     ## stopa tylna w chwili strzału
var _acc_dsr := Vector3.ZERO                 ## przesunięcie prawego barku od przesadzenia w tej klatce (`_pose_arms` odejmuje je w strzale)
var _acc_dsl := Vector3.ZERO
## Ruszanie i zatrzymanie z kodu (ANIM_QUALITY_PLAN.md A3b). Mocap TR1 (100STYLE) się nie nadaje: tam ruszanie trwa ok. 0,5 s do 1,3 m/s,
## a gra rozpędza postać do 7,8 m/s w ok. 0,08 s i hamuje w 4 klatki — klip ślizgałby stopy jak zwrot w A3a. Ciało 2D zostaje bez zmian,
## a poza dostaje dwie krótkie krzywe na wierzchu mieszanki stanów: przy ruszaniu z miejsca „wypad” (biodra niżej, tułów do przodu),
## przy zatrzymaniu z biegu przysiad na ugiętych kolanach i wybieg tułowia do przodu po zatrzymaniu nóg (z małym odbiciem). Siła rośnie
## z prędkością sprzed hamowania; ponowny ruch w trakcie jednej krzywej wygasza ją w 0,1 s. Ruch barków z tych póz w strzale wybierają
## ręce tak jak przy A4 (`_acc_dsr`). `transitions` = 0 wyłącza (filmy i testy porównawcze).
static var transitions := 1.0
const STOP_T := 0.45                         ## s przysiadu i wybiegu po zatrzymaniu
const STOP_DROP := 0.112                     ## m przysiadu bioder przy zatrzymaniu z pełnego biegu (95 px/s)
const STOP_LEAN := 10.0                      ## ° wybiegu tułowia do przodu po zatrzymaniu nóg
const START_T := 0.30                        ## s wypadu przy ruszaniu z miejsca
const START_DROP := 0.06                     ## m bioder niżej w wypadzie
const START_LEAN := 4.5                      ## ° tułowia do przodu w wypadzie (ponad pochylenie biegu)
const SS_FULL_V := 95.0                      ## px/s prędkości dającej pełne zatrzymanie z biegu
const SS_FULL_V_CROUCH := 45.0               ## px/s pełnego marszu w kucaniu (player.gd CROUCH_SPEED)
const SS_CROUCH := 0.6                       ## × obu krzywych w kucaniu
var _stop_t := -1.0                          ## 0..1 krzywej zatrzymania, <0 = brak
var _stop_k := 0.0                           ## siła zatrzymania (prędkość sprzed hamowania, kucanie)
var _start_t := -1.0                         ## 0..1 krzywej ruszania, <0 = brak
var _start_k := 0.0
var _ss_vmax := 0.0                          ## px/s szczyt prędkości z ostatnich chwil (hamowanie trwa kilka klatek)
var _ss_prev := "idle"                       ## stan z poprzedniej klatki
var back_run := false                        ## biegnie tyłem względem kierunku celowania: krok w przeciwną stronę, tułów odchylony
var _back_w := 0.0                           ## 0..1 wygładzone `back_run` (klip „run_back” i odchylenie tułowia bez skoku przy zmianie kierunku)
## Oddech i rozglądanie się na postoju i w kucaniu (warstwa „żywe ciało” jak u wrogów, IDLE_PLAN.md; CHARACTER_QUALITY_PLAN.md Q2) —
## na wierzchu klipu postoju, który sam niemal stoi w miejscu. Ziarno: `life_seed` (gracz: id peera), inaczej id obiektu.
var life_seed := -1
## licznik egzemplarzy bez ziarna (1.7.738): deterministyczne ziarno w narzędziach i testach jak w enemy3d.gd — do 1.7.737 brane z
## `get_instance_id()`, które zależy od liczby wcześniej utworzonych obiektów, więc niezwiązana zmiana przesuwała fazę oddechu
## i wynik progów (test_weapon_grips „turn” w CI #879). Gracze w grze mają ziarno z player.gd.
static var _life_count := 0
var _life: IdleLife
const LIFE_PROFILE := {"breath": 3.4, "tics": ["look"], "rate": [6.0, 14.0]}
const BREATH_CHEST := 2.2                    ## ° wychylenia klatki (Spine2; Spine1 połowa) między wydechem a wdechem
const LOOK_YAW := 16.0                       ## ° obrotu głowy przy rozejrzeniu się
var _jog_w := 0.0                            ## 0..1 udział truchtu w stanie „run” (prędkość poniżej biegu: błoto, woda, ciężki ekwipunek)
const JOG_SPEED := [62.0, 86.0]              ## px/s: poniżej pierwszej — sam trucht, powyżej drugiej — sam sprint (bieg gracza 95)
const RUN_BLEND_TIME := 0.15                 ## s przejścia sprint ↔ trucht ↔ bieg tyłem
## Tempo i długość kroku z prędkości (stopa w podporze stoi na ziemi). Gra przesuwa postać szybko (bieg 95 px/s ≈ 7,8 m/s, kucanie 45 px/s
## ≈ 3,7 m/s), a krok klipu ma swoją długość, więc samo tempo z prędkości dawało poślizg: w biegu stopa cofała się 1,2–1,5 × szybciej niż
## ziemia, w kucaniu 0,15 ×. Teraz tempo bierze się z naturalnej kadencji dla prędkości (cykle/s = a + b · m/s w granicach), a resztę
## różnicy wybiera długość kroku: stopy klipu rozsuwają się albo zsuwają wzdłuż kierunku ruchu (`_stride_k`) w granicach `k`; dopiero gdy
## i to nie wystarcza, tempo wychodzi poza naturalne (do `c_max`). Długość kroku klipu mierzy `_stride_of` (raz na model i klip).
## stan → [a, b, c_min, c_max, k_min, k_max]
const GAIT := {
	"run": [0.95, 0.12, 0.8, 2.2, 0.6, 1.2],
	"crouch_walk": [1.0, 0.18, 0.8, 1.9, 0.6, 1.7],
}
const GAIT_BACK := 1.1                       ## bieg tyłem: krótszy krok w szybszym tempie niż przodem
const STRIDE_RATE := 6.0                     ## 1/s: jak szybko długość kroku goni docelową (bez skoku przy zmianie prędkości)
const STRIDE_SAMPLES := 32                   ## chwil klipu przy pomiarze długości kroku
const JOG_MIX_STEP := 0.25                   ## co tyle udziału truchtu mierzona jest długość kroku mieszanki sprint + trucht
static var _strides := {}                    ## „model|plik klipu:rev” → [m na cykl, środek toru stopy x: lewa, prawa] albo [] (brak klipu)
var _stride_k := 1.0                         ## bieżący mnożnik długości kroku klipu (1 = jak w nagraniu)
var _stride_c := {}                          ## stan kroku → [m na cykl, środek x lewej, prawej] dla tego modelu (z `_strides`)
static var _gait_ev := {}                    ## ten sam klucz co `_strides` → strona → [faza początku podpory, faza końca, x stopy na początku, na końcu] albo {}
var _gait_ev_c := {}                         ## stan kroku (nazwa jak w `_stride_c`) → zdarzenia z `_gait_ev`
## Stopa w podporze przy ruszaniu i zatrzymaniu (`_plant_foot`)
const PLANT_UP := 0.04                       ## m: stopa najwyżej tyle nad kostką postoju liczy się jako stojąca
const PLANT_BRAKE_V := 80.0                  ## px/s: poniżej tej prędkości zwalniający krok liczy się jako hamowanie (`_braking`)
const PLANT_START_W := 0.9                   ## przy ruszaniu stopa trzyma się ziemi, póki klip kroku ma mniej niż tyle wagi
const PLANT_END_W := 0.15                    ## przy zatrzymaniu stopa idzie krokiem, gdy klip kroku spadnie poniżej tyle wagi (krok kończy się ok. 0,3 s po zatrzymaniu, przed uspokojeniem postoju)
const PLANT_MAX := 0.3                       ## m: przytrzymana stopa najwyżej tyle od stopy klipu, potem idzie krokiem
const PLANT_STEP_T := 0.16                   ## s: dostawienie stopy
const PLANT_LIFT := 0.07                     ## m: uniesienie stopy przy dostawieniu (pełne od 15 cm odległości)
var _travel := 0.0                           ## m: droga postaci wzdłuż osi x szkieletu
var _plant := {"Left": NAN, "Right": NAN}    ## x świata (m, z `_travel`) stopy przytrzymanej w podporze albo NAN
var _plant_u := {"Left": -1.0, "Right": -1.0} ## postęp dostawienia przytrzymanej stopy 0..1, -1 = trzymana / brak
var _anim_key := "idle"                      ## stan, do którego idzie postać (argument `update`)
var _braking := false                        ## stan kroku, ale postać zwalnia poniżej `PLANT_BRAKE_V`
var _speed_was := 0.0                        ## px/s: prędkość z poprzedniej klatki
var push_strain := false                     ## stan „push”: napiera, a skrzynia stoi — krok kończy się w rozkroku i postać zapiera się mocniej (player.gd)
var _strain_w := 0.0                         ## 0..1 waga zaparcia (płynne wejście i wyjście)
var dying := 0.0                             ## 0..1 ostatnie sekundy wykrwawiania: drgawki i zapadanie się w ziemię (player.gd)
var charge_t := 0.0                          ## 0..1 ładowania szyny (widmo1): drżenie, odchylenie tułowia
var cycle_t := -1.0                          ## 0..1 cyklu po strzale (pompka, zamek), <0 = brak (weapon_view.gd)
var gun_recoil_m := -1.0                     ## metry wizualnego cofnięcia; <0 = dawny interfejs podglądów
var gun_recoil_rad := -1.0                   ## radiany niezależnego odrzutu modelu
var fire_t := -1.0                          ## sekundy od strzału (wspólny profil z weapon_view)
var reload_variant := Motion.TACTICAL
var _combat_clip := ""
var _parts_pose: PartsPose
var _parts_pose_n: PartsPose
var recoil_px := 0.0                         ## px odrzutu broni (to samo co gun_kick_px, ale także po strzale poza przeładowaniem): wznos lufy i cofnięcie ciała
var grabbed := false                         ## chwycony przez Pijawkę (player.gd): szamocze się, nogi dyndają nad ziemią
var _grab_w := 0.0                           ## 0..1 waga pozy chwycenia (płynne wejście i wyjście)
var grab_ground := false                     ## chwyt spod ziemi (Łupacz): nogi w gruncie, ciało zapada się zamiast wisieć
var drag_lift := 0.0                         ## 0/1: leżący ciągnięty za kostki przez Żercę (player.gd `drag_face`): nogi uniesione do jego łap
var _drag_lift_w := 0.0
var _hauled := false                        ## Żerca ciągnął go, odkąd leży (`_rag_start`)
var drag_turn := NAN                         ## −1…1: zwrot ciągniętego przez Żercę (player.gd `_drag_dir`); obraca się tyłem do kamery, razem z nim
var _drag_turned := false
var drag_sit := 0.0                          ## m: podniesienie ciągniętego, żeby skóra leżała na gruncie, a nie 2 px w nim (view3d.gd `_sync_rigs`)
const DRAG_SIT_MAX := 0.4                      ## m
const DRAG_SIT_V := 0.8                        ## m/s
const DRAG_LEG_LIFT := 15.0                  ## stopnie: nogi ciągniętego w górę — kostki z ok. 0,24 na 0,45 m, na wysokości łap Żercy (enemy3d.gd DRAG_HANDS_Y)
const GROUND_SINK := 0.35                    ## m: o tyle zapada się chwycony spod ziemi przez cały chwyt (enemy_mole.gd GRAB_S)
const GROUND_SINK_S := 3.0
var _sink := 0.0
var air_vy := 0.0                            ## px/s prędkość pionowa w locie (− w górę): steruje pozą skoku (wyprost, podciągnięte kolana, sięganie do ziemi)
var _air_lead := 1.0                         ## noga z przodu w locie: +1 prawa, −1 lewa — ta, która była z przodu przy odbiciu
var _air_run := 0.0                          ## 0–1 skoku z biegu (AIR_RUN_PX): rozkrok i pochylenie tułowia w locie
var _feet_x := Vector2.ZERO                  ## x kostek [prawa, lewa] w osi szkieletu po ułożeniu ostatniej klatki (stopy przy odbiciu)
var _feet_was := Vector2.ZERO                ## to samo klatkę wcześniej (kierunek ruchu stóp przy odbiciu)
var climb_t := -1.0                          ## 0..1 podciągnięcia przy wskakiwaniu przez kratę `=` (player.gd), <0 = brak
var mantle_h := NAN                          ## m: wierzch pomostu `-` nad stopami przy wspinaniu od dołu (player.gd `_mantle_h`), NAN = brak
var mantle_z := 0.0                          ## m: wysunięcie modelu ku kamerze przed przednią krawędź pomostu (czyta view3d.gd)
var _mw := 0.0                               ## 0..1 waga pozy podciągania
var _m_h := 0.0                              ## ostatni wierzch pomostu nad stopami (m) — pozy wygasają po zejściu z pomostu
var _m_over := -1.0                          ## s od chwili, gdy stopy minęły wierzch pomostu (wypchnięcie); <0 = jeszcze pod wierzchem
const MANTLE_Z := 1.0                        ## m: model przed pomostem (przód desek ±0,65, płyt ostańca do +0,8; bark 0,2 od osi)
const MANTLE_EDGE_Z := 0.65                  ## m: przednia krawędź pomostu w świecie — tu kładzie się dłoń
const MANTLE_IN := Vector2(2.0, 2.5)         ## m wierzchu nad stopami: wysunięcie od 2,5 (odbicie spod pomostu) do pełnego przy 2,0 (głowa pod spodem)
const MANTLE_OUT := 0.22                     ## s: powrót nad pokład od minięcia wierzchu (lądowanie ok. 0,3 s później)
var _air_t := 0.0                            ## s w powietrzu (od odbicia)
var sink_m := 0.0                            ## m: o tyle opuszczamy model pod podłoże (czyta view3d.gd)
var ground_m := 0.0                          ## m: cały model (z bronią) przesunięty w pionie do linii terenu względem stóp ciała 2D (− w dół; czyta view3d.gd)
## Praca przy stole warsztatu (WORKSHOP_IMMERSION_PLAN.md R2, player.gd `station`): postać obraca się półbokiem do ściany, pochyla nad blatem
## i opiera dłonie na jego przedniej krawędzi; bez broni w dłoniach. Ustawia player.gd co klatkę; przejście trwa WORK_TIME.
var work := 0.0                              ## 0..1 — cel: pracuje przy stole
var work_hand := Vector3.ZERO                ## m: środek dłoni na blacie względem stóp, w osiach świata (z bezwzględne); y = 0 — dłonie luźno (szafka)
var work_lean := 0.0                         ## ° pochylenia tułowia nad blatem
var work_z := 0.0                            ## m: o ile postać podchodzi w głąb, ku stołowi (cel)
var work_z_m := 0.0                          ## m: bieżące przesunięcie w głąb (czyta view3d.gd, jak mantle_z)
var _work_w := 0.0                           ## 0..1 — bieżący udział pozy pracy
const WORK_TIME := 0.35                      ## s: wejście w pozę pracy i wyjście z niej
const WORK_YAW := deg_to_rad(58.0)           ## obrót od boku ku ścianie (półbokiem do kamery — widać twarz z profilu i dłonie na blacie)
const WORK_SPREAD := 0.17                    ## m: dłonie na blacie od środka (wzdłuż stołu)
## Pompowanie drezyny (HANDCAR_RIDE_PLAN.md E2): obie dłonie nachwytem na poprzecznym drążku rączki dźwigni, tułów i kolana idą za drążkiem
## (w dole pochylenie i ugięcie, w górze wyprost), tułów przodem do dźwigni, broń schowana (`armed = false` z player.gd). Nakładka na postój
## jak praca przy stole; drążek co klatkę z handcar.gd `handle_rel` (kąt dźwigni to funkcja drogi, więc u każdego gracza ten sam).
var pump := 0.0                              ## 0..1 — cel: pompuje
var pump_hand := Vector2.ZERO                ## m: środek drążka względem stóp: x wzdłuż toru (oś świata), y w górę
var pump_z := 0.0                            ## m: miejsce w głąb przy rączce (+ ku kamerze); drążek leży na osi toru, w głębi z = 0 postaci bez przesunięcia
var _pump_w := 0.0                           ## 0..1 — bieżący udział pozy pompowania
var _pump_z_m := 0.0                         ## m: bieżące przesunięcie w głąb z miejsca przy rączce (część `work_z_m`)
const PUMP_TIME := 0.15                      ## s: chwyt drążka i puszczenie
const PUMP_SPREAD := 0.19                    ## m: dłonie na drążku od środka postaci (szerokość barków)
const PUMP_BAR_HALF := 0.34                  ## m: dłoń najdalej tyle od środka drążka (drążek 0,76 m, view3d.gd PUMP_BAR_LEN)
const PUMP_BAR_R := 0.035                    ## m: promień drążka (view3d.gd PUMP_BAR_R) — wnętrze dłoni na jego wierzchu
const PUMP_H := Vector2(1.44, 0.72)          ## m: drążek w górnym i dolnym położeniu (handcar.gd LEVER_AMP, GRIP, LEVER_PIVOT)
const PUMP_LEAN := Vector2(14.0, 34.0)       ## ° pochylenia ponad postój: drążek w górze / w dole (w górze tułów sięga ku drążkowi 0,5 m przed stopami)
const PUMP_DROP := Vector2(0.0, 0.16)        ## m ugięcia kolan: drążek w górze / w dole
const PUMP_FINGERS := deg_to_rad(35.0)       ## palce nad drążkiem w dół (od poziomu) — dłoń obejmuje go od góry
var pump_grip := {}                          ## strona → [środek drążka pod dłonią, cel nadgarstka] (m, szkielet) — z ostatniej pozy, dla testu
var _mc := {}                                ## bieżący cios bronią białą (krzywe ruchu), puste = brak ciosu
const AW_STATES := ["idle", "run", "jump", "fall", "crouch", "crouch_walk", "revive", "push", "work"]
## Pchanie skrzyni (stan „push”): cykle kroku na sekundę przy prędkości skrzyni (prop.gd PUSH_SPEED). Klip Push_Loop przesuwa stopę ok. 0,8 m
## na cykl, a skrzynia jedzie 3,7 m/s — pełne dopasowanie dawałoby dreptanie, więc krok jest szybszy niż w klipie, ale stopy trochę suną.
const PUSH_CYCLES := 1.5
const PUSH_SPEED_PX := 45.0                  ## = prop.gd PUSH_SPEED (tu bez preloadu: char3d.gd ładują też narzędzia bez gry)
const PUSH_HOLD_PHASE := 0.625               ## ułamek cyklu klipu pchania z obiema stopami na ziemi (lewa z przodu, prawa z tyłu) — poza naporu
const PUSH_STRAIN_LEAN := 7.0                ## ° dodatkowego pochylenia przy naporze na stojącą skrzynię
## Dłonie na ścianie pchanej skrzyni (m, szkielet: +x przód, +y góra, +z lewa strona): ściana 5 px (pół szerokości hitboxu gracza) przed osią ciała,
## skrzynia ma 14 px (1,15 m) — środek dłoni kawałek pod górną krawędzią, dłoń płasko na deskach, palce w górę.
const PUSH_FACE_X := 5.0 * 0.082
const PUSH_HAND_Y := 0.90
const PUSH_HAND_Z := 0.17
var _push_w := 0.0                           ## 0..1 udział stanu „push” w tej klatce (dłonie dociągane do skrzyni)
## Pozy specyficzne dla broni: promień początku układu broni od barku (m) i opuszczenie względem linii celowania (− = wyżej, na ramieniu), rodzaj przeładowania
## (mag / shell / cell / rail / bolt / pistol), cykl po strzale (pump / bolt), mnożniki wznosu lufy (climb) i cofnięcia ciała (body), odchylenie tułowia (lean, °),
## side — przesunięcie broni w poprzek ciała względem prawego barku (m, − = ku środkowi; domyślnie −0,13), wrist — kąt śródręcza dłoni tylnej względem lufy
## (°, + = knykcie wyżej niż nadgarstek; chwyt pistoletowy 12, szyjka kolby −8, rękojeść broni białej −50), grip_dy — przesunięcie dłoni tylnej wzdłuż
## chwytu (m, − = niżej: rękawica jest większa od pistoletu, więc trzyma go nisko, żeby zamek wystawał nad dłoń), follow — jak GUN_FOLLOW, dla tej broni.
const WEAPON_POSE := {
	"m83": {"reload": "mag", "radial": 0.30, "perp": 0.11, "side": -0.088, "wrist": 22.0, "grip_dx": 0.022, "grip_dy": 0.010, "climb": 1.0, "body": 1.0, "shoulder": true},
	"sokol6": {"reload": "mag", "radial": 0.31, "perp": 0.11, "side": -0.088, "wrist": 22.0, "grip_dx": 0.022, "grip_dy": 0.010, "climb": 1.0, "body": 1.0, "shoulder": true},
	"p64": {"reload": "pistol", "follow": 0.8, "radial": 0.56, "perp": 0.16, "side": -0.21, "wrist": 10.0, "grip_dy": -0.010, "climb": 1.6, "body": 0.6},
	"spread12": {"reload": "mag", "radial": 0.30, "perp": 0.11, "side": -0.088, "wrist": 22.0, "grip_dx": 0.022, "grip_dy": 0.010, "climb": 1.2, "body": 1.3, "shoulder": true},      # od 1.7.313 półautomat na komorze AK z bębnem: chwyt pistoletowy, bez pompki
	"srut8": {"reload": "shell", "cycle": "pump", "radial": 0.28, "perp": 0.10, "side": -0.092, "climb": 1.4, "body": 1.7, "lean": -2.0, "wrist": -8.0, "shoulder": true},
	"lr7": {"reload": "cell", "radial": 0.30, "perp": 0.11, "climb": 0.5, "body": 0.5},
	"hkm9": {"reload": "cell", "radial": 0.24, "perp": 0.20, "climb": 0.3, "body": 0.5, "lean": 3.0, "wrist": -8.0},
	"gniew4": {"reload": "shell", "radial": 0.20, "perp": -0.03, "climb": 1.2, "body": 2.2, "lean": -6.0},
	"widmo1": {"reload": "rail", "radial": 0.27, "perp": 0.10, "climb": 1.0, "body": 2.4, "lean": -6.0},
	"ciegno6": {"reload": "bolt", "cycle": "bolt", "radial": 0.31, "perp": 0.10, "side": -0.078, "climb": 0.8, "body": 1.2, "wrist": -8.0, "shoulder": true},
	"maczeta": {"wrist": -50.0},
	"kilof": {"wrist": -50.0},
}
## Kolba w barku (CHARACTER_QUALITY_PLAN.md Q6): broń z `shoulder` w WEAPON_POSE ma stopkę kolby tuż przed stawem barku, a nie przed
## piersią, linię lufy wyżej (policzek przy kolbie), a głowa schodzi do kolby. Wylot rozgrywki liczy ta sama funkcja (`_gun_origin`).
const SHOULDER_POCKET := 0.064                ## m: stopka kolby w dołku strzeleckim barku (otwarty kąt prawego łokcia i zero łamania nadgarstka w biegu!)
const SHOULDER_PERP := 0.042                  ## m: domyślny odstęp kolby w stromym celowaniu (gwarantuje 0 błędów `srut8 sweep` w `test_weapon_grips`)
const CHEEK_NECK := 22.0                      ## °: skłon szyi opuszczający policzek bezpośrednio na grzbiet kolby (P1-4: prawdziwy cheek-weld stojąc!)
const CHEEK_HEAD := -18.5                     ## °: ujemna wartość → wyprost głowy do poziomu (wzrok 0° prosto przez szczerbinkę i muszkę!)
const CHEEK_ROLL := 16.0                      ## °: naturalny przechył głowy policzkiem ku kolbie na prawym barku
const HEAD_FOLLOW_FREE := 0.3                ## ułamek kąta celowania, o który głowa dodatkowo idzie za celem bez kolby przy policzku
const CHEEK_FOLLOW := 0.45                    ## ułamek kąta celowania, o który głowa dodatkowo idzie za lufą (oko na przyrządach)
var _weld_w := 0.0                           ## 0..1 wygładzony „policzek przy kolbie” (broń z kolbą w rękach, bez przeładowania i ciosu)
var _armed_now := true                       ## czy w bieżącej klatce postać trzyma broń (bez broni skręt tułowia jest naturalnie stonowany)
const PALM_AT := 0.45                        ## środek dłoni: ułamek długości dłoni od nadgarstka (tam leży chwyt)
const FINGERS := ["Index", "Middle", "Ring", "Pinky"]
const FINGER_CURL := [74.0, 84.0, 60.0]      ## ° zgięcia członów palca przy pełnym chwycie (ciasne objęcie chwytu pistoletowego i P-64 bez szpar!)
const THUMB_CURL := [48.0, 42.0, 28.0]       ## ° zgięcia członów kciuka (pewne objęcie grzbietu chwytu pistoletowego i łoża!)
const CURL_RELAX := 0.30                     ## luźna dłoń: palce naturalnie, lekko ugięte
const CURL_HOLD := 0.88                      ## dłoń przednia pod łożem: pewne, ścisłe objęcie drewnianego łoża AK-74 bez odstających palców
const PISTOL_CLAVICLE_FOLLOW := 1.0          ## oburęczny chwyt z przodu: barki podążają za dłońmi także przy zwrocie i celowaniu w górę
const PISTOL_CLAVICLE_MAX := 75.0            ## limit obrotu obojczyka; długości ramienia i przedramienia pozostają bez zmian
const ELBOW_AIM_FWD := 1.0                   ## łokcie przy celowaniu w górę: dodatek „do przodu” kierunku wygięcia (× sin kąta), zob. `_pose_arms`
## Kości skrętu rąk (ANIM_QUALITY_PLAN.md A5 pkt 1, tools/glb_twist_bones.py): liście ForeArmTwist w połowie przedramienia i ArmTwist w połowie
## ramienia z wagami gradientem po długości kości. Skręt dłoni (pronacja) rozkłada się na nadgarstek i środek przedramienia, zamiast iść
## w całości na przedramię (łokieć skręcał się wtedy do 86°, nadgarstek do 100° i siatka zwijała się jak cukierek); ArmTwist cofa część
## skrętu ramienia przy barku. Chwyty potrafią wymagać skrętu dłoni do 180° (kilof, M-83 w dół): do 2 × TWIST_SEG_MAX skręt dzielą po połowie
## środek przedramienia i nadgarstek, a łokieć się nie skręca; dopiero nadmiar przejmuje przedramię (przy 180° po 60° na łokieć, środek
## i nadgarstek). Model bez kości skrętu (indeks −1) zostaje przy dawnym podziale w `_set_hand`. `twist` = 0 wyłącza (porównania).
static var twist := 1.0
const TWIST_FOREARM := 0.5                   ## ułamek skrętu dłoni względem przedramienia, o który obraca się ForeArmTwist
const TWIST_SEG_MAX := 60.0                  ## °: skręt na odcinek ręki, od którego nadmiar idzie na łokieć (test_weapon_grips: ≤ 60° na odcinek)
const TWIST_ARM := 0.5                       ## ułamek skrętu ramienia (względem spoczynku), który ArmTwist cofa przy barku
const WRIST_FLEX_MAX := 85.0                 ## °: najwyżej tyle między przedramieniem a palcami (`_set_hand`); dalej dłoń odchyla się za przedramieniem
const GRIP_HALF := 0.013                     ## pół grubości chwytu / rękojeści (m): o tyle dłoń leży obok jego osi
const SHOT_STEADY := Vector2(0.25, 0.45)     ## s od strzału: do x broń nie bierze ruchu barku (lufa na torze pocisku), do y wraca do `follow`
const GUN_FOLLOW := 0.5                      ## ile ruchu barku względem pozy nominalnej przechodzi na broń (1 = broń sztywno przy barku, 0 = nieruchoma w pozie nominalnej)
const AIM_SPRING := 34.0                     ## 1/s: sztywność sprężyny, którą broń MODELU goni kierunek celowania (rozgrywka celuje od razu)
const AIM_STEP := 1.0 / 120.0                ## s: najdłuższy krok całkowania tej sprężyny (dłuższa klatka dzieli się na podkroki)
const MELEE_GUARD := 0.95                    ## rad: uniesienie ostrza w gardzie (broń biała w spoczynku)
const GRIP_DEPTH_SPEED := 1.2                ## m/s: najszybsza zmiana korekty głębokości chwytu w trakcie zwrotu (`_fit_weapon_grips`) — bez przeskoku broni
const TURN_TIME := 0.16                      ## s: obrót postaci przy zmianie kierunku (przodem do kamery)
const TURN_STEP_T := 0.12                    ## s: krok jednej stopy po zwrocie na postoju (dwie stopy po kolei)
const TURN_LIFT := 0.05                      ## m: uniesienie stopy w tym kroku
const UP_REACH := 0.16                       ## m: o tyle dalej od barku jest broń przy celowaniu pionowo w górę
const CROUCH_DROP := 0.48                    ## m: o tyle niżej są biodra w przysiadzie (poza z kodu i barki nominalne)
const SPINE_AIM := 0.13                      ## ułamek kąta celowania, o który pochyla się każda z trzech kości kręgosłupa
const SPINE_AIM_UP := 0.060                    ## … i dodatkowo przy celowaniu w górę (rośnie z sinusem kąta): tułów odchyla się do tyłu, a głowa
                                             ## odsuwa się od rąk — bez tego przy celowaniu stromo w górę ręce zasłaniały twarz
const BODY_YAW := -22.0                      ## °: tułów zwrócony ku kamerze — w obie strony (znak z `_cam_c`), więc po obrocie w lewo widać pierś,
                                             ## dłonie i broń, a nie plecak. Poza nominalna (rozgrywka) liczy go zawsze jak dla zwrotu w prawo, żeby wylot
                                             ## był lustrzany; różnicę (bark ok. 0,18 m dalej w przód przy zwrocie w lewo) wybierają ręce (GUN_FOLLOW).
const AW_RATE := 13.0                        ## 1/s: tempo mieszania póz bazowych (przejścia ~80 ms)
## Mieszanie z bezwładnością (ANIM_QUALITY_PLAN.md A3 pkt 5): przy przerwanym przejściu między stanami na ziemi (nowy cel, gdy wagi
## są jeszcze w drodze — ruszenie w połowie przysiadu, zatrzymanie w połowie wypadu, krótkie kucnięcie) wagi idą sprężyną krytycznie
## tłumioną z zachowaną prędkością zamiast wykładniczo. Wykładnicze mieszanie przy zmianie celu odwraca prędkość wag w jednej klatce —
## tułów szarpał (do 7,8°/klatkę²). Świeże przejście z pozy w spoczynku zostaje wykładnicze: zaczyna od razu, a poza często już się rusza
## (hamowanie, A3b) — powolny start sprężyny dawał tam szarpnięcie. Wagi, nie kości: biodra, kręgosłup i cele stóp liczą się z wag, a nogi
## i ręce kładzie potem IK — przesunięcie kości osobno walczyłoby z IK i z blokadą stóp (`_plant_foot` też czyta wagi). Skok, upadek
## i reanimacja zostają przy mieszaniu wykładniczym. `inertia` = 0 wyłącza (filmy porównawcze).
static var inertia := 1.0
const INERTIA_OMEGA := 20.0                  ## rad/s sprężyny wag (95% przejścia w ok. 0,24 s)
const INERTIA_STATES := ["idle", "run", "crouch", "crouch_walk"]
var _aw_v := {}                              ## stan → prędkość wagi (1/s)
var _aw_key := ""                            ## stan docelowy wag z poprzedniej klatki
var _aw_spring := false                      ## przejście przerwane — wagi idą sprężyną aż do spokoju
var _aw_key_t := 0.0                         ## s od ostatniej zmiany stanu docelowego
const INERTIA_MIN_T := 0.06                  ## s: krótszy stan pośredni (np. jedna klatka postoju przy nawrocie w biegu) nie przerywa przejścia
var _aw := {}                                ## wagi póz bazowych — płynne przejścia zamiast przeskoków
var _down := 0.0                             ## 0..1 postęp upadku (rośnie przy „down”, maleje przy wstawaniu po reanimacji)
## Ragdoll powalonego (PLAYER_RAGDOLL_PLAN.md, enemy_ragdoll.gd): klip „down” jest celem napędu jak poza upadku zwłok, a o ułożeniu
## decydują ciężar, pchnięcie trafienia, ściany, pomosty i zwłoki. Powalony żyje: po upadku napięcie mięśni zostaje (RAG_TONE), więc na
## równym gruncie leży jak w klipie (Mimik w przebraniu powalonego, corpse3d.gd „downed”, wygląda tak samo), a przeszkody pozę zmieniają.
## Ciało 3D trzyma się ciała 2D (RAG_TETHER) — tam kolega podnosi rannego. Wyłącznie obraz, liczony u każdego klienta.
const RAG_TORSO_K := Vector2(220.0, 22.0)    ## 1/s²: napęd tułowia ku klipowi do kontaktu z gruntem i po rozluźnieniu (enemy3d.gd)
const RAG_CONTACT := 0.5                     ## s od początku upadku: tułów klipu „down” na gruncie (wcześniej — oparcie o zwłoki, pomost, uskok)
const RAG_RELAX := 0.35                      ## s po kontakcie: napęd przestaje ciągnąć położenie ciała, zostaje obrót
const RAG_FADE := 0.6                        ## s po rozluźnieniu: napięcie mięśni schodzi do RAG_TONE
const RAG_TONE := 0.8                        ## napęd tułowia i kończyn leżącego (zwłoki: 0) — ranny trzyma pozę, ale ciężar i przeszkody ją zmieniają
const RAG_LIMB_K := 150.0                    ## 1/s²: napęd kończyn ku klipowi (zwłoki 38 — opadają do granic stożków; ranny trzyma kolano i dłoń)
const RAG_LEG_ZETA := 1.0                    ## tłumienie napędu nóg (enemy_ragdoll.gd `limb_zeta`): sama sprężyna RAG_LIMB_K z oporem DRAG to ok. 0,25
                                             ## tłumienia krytycznego — kopnięcie nogi z klipu przy lądowaniu na plecach przelatywało cel (stopa 0,88 m
                                             ## zamiast 0,66 m) i szarpało tułów, który unosił cel jeszcze wyżej
const RAG_TETHER := 0.35                     ## m: środek tułowia najdalej tyle w poziomie od środka tułowia klipu (enemy_ragdoll.gd `tether`)
const RAG_HANG := 0.5                        ## m: tułów najniżej tyle pod tułowiem klipu (wąski słup — zwisa przez krawędź, nie spada)
const RAG_WARM := 12                         ## kroków bez rozpędu, gdy ragdoll startuje u puszczonego przez Żercę: poza klipu tkwi 2 px w gruncie i ciało wyskakiwało z niego o 5 px
const RAG_IN := 0.12                         ## s: wejście ragdolla (startuje z pozy klipu, więc bez skoku)
const RAG_OUT := 0.35                        ## s: przejście z ułożenia ragdolla w klip wstawania albo w pozę ciągniętego przez Żercę
const RAG_PULL := 0.25                       ## m: przy uskoku skóra ściągana w dół tylko z tej wysokości nad podporą (enemy3d.gd)
const RAG_KICK := 1.3                        ## m/s: pchnięcie trafienia, które powaliło (wybuch × 2), z dala od źródła
const RAG_HIT_KICK := 0.5                    ## m/s: pchnięcie trafienia leżącego
const RAG_HIT_T := 0.4                       ## s: trafienie najwyżej tyle przed upadkiem wyznacza jego kierunek
const DOWN_TURN_T := 0.3                     ## s: obrót trafionego od tyłu ku źródłu w pierwszej fazie upadku (klip pada na plecy)
const RAG_FALL_X := [0.45, 0.9]              ## m od stóp w stronę upadku: tu musi być podpora (bez uskoku), inaczej pada w drugą stronę
const RAG_GEAR := ["backpack", "gear", "canteen", "medbag", "pouch_L", "pouch_R"]   ## siatki bez otoczki skóry (= corpse3d.gd GEAR)
var ragdoll_on := true                       ## false = sam klip upadku (porównania, testy)
var rag_space: Ragdoll.Space                 ## wspólna przestrzeń ciał widoku 3D (view3d.gd): kafle mapy i zwłoki; null — sam grunt
var _rag: Ragdoll
var _rag_t := 0.0                            ## s od początku ragdolla (harmonogram napędu)
var _rag_w := 0.0                            ## 0..1 udział ragdolla w pozie
var _rag_land := INF                         ## s: tułów oparł się o zwłoki albo pomost ponad gruntem (wcześniej niż w klipie)
var _rag_edge := INF                         ## s: środek tułowia nad uskokiem
var _rag_lift := 0.0                         ## m: otoczka skóry nad gruntem — przesunięcie całego szkieletu (w górę od razu, w dół jak spadek)
var _rag_drop_v := 0.0                       ## m/s
var _rag_hull: SkinHull
var _rag_snap := []                          ## [kość, pozycja, obrót] po ułożeniu uśpionego ciała: kolejne klatki tylko je powtarzają
var _rag_hull_key := ""
var _was_down := false
var _down_turn := 1.0                        ## −1: trafiony od tyłu (albo nad uskokiem) pada odwrócony — `_face` idzie do px_flip × to
const KNEE_BENT := Vector2(0.01, 0.035)      ## sin zgięcia kolana (0,6°…2°): poniżej oś zawiasu z przodu kolana, powyżej z ugięcia (`_align_knees`)
const KNEE_SWIVEL := 20.0                    ## °: kolano najdalej tyle od przodu (miednica i stopa) wokół linii biodro–kostka
const KNEE_FOOT := 0.5                       ## udział stopy w przodzie kolana (reszta — miednica): stopa na gruncie prowadzi kolano nad palce
const RAG_KNEE_SWIVEL := 30.0                ## °: to samo w ragdollu, względem samej miednicy (enemy_ragdoll.gd `knee_swivel`) — leżący rozkłada kolana
const ANKLE_TWIST := 25.0                    ## °: stopa najdalej tyle skręcona względem goleni (klipy mają do 50°, prawa stopa stale ok. 35°)
const RAG_ANKLE_SLACK := 10.0                ## °: ragdoll — palce na cząstce trzyma fizyka (enemy_ragdoll.gd `knee_ankle`), kość stopy dostaje tyle zapasu
const ARM_SWAP_T := 0.25                     ## s: ręce przy upadku i wstawaniu przechodzą z ostatniej pozy (chwyt broni ↔ klip) zamiast skoku
const ARM_SWAP_BONES := ["Shoulder", "Arm", "ForeArm", "Hand"]
var _hold_was := false
var _arm_last := {}                          ## kość ręki → obrót lokalny z ostatniej klatki (przed ragdollem); dłoń — względem klatki piersiowej
var _arm_snap := {}                          ## … zapamiętany w chwili zmiany (początek przejścia)
var _arm_snap_t := -1.0                      ## s od zmiany, <0 = brak przejścia
var _hit_side := 0.0                         ## ostatnie trafienie: strona świata (`hit`)
var _hit_kind := ""
var _hit_t := INF                            ## s od ostatniego trafienia
## Klipy animacji (char_clips.gd): drzewo daje ruch ciała w stanach, które mają klip (bieg); IK rąk i stóp liczymy na wierzchu.
var clips_on := true                         ## false = same pozy z kodu (porównania w tools/shot_anim3d.gd)
var clips_raw := false                       ## true = klipy bez tłumienia tułowia (ustaw przed setup; tylko do porównań)
var _clips: AnimationTree
var _clip_w := 0.0                           ## 0..1 łączna waga klipów w tej klatce (0 = poza z kodu)
var _clip_k := 0.0                           ## 0..1 udział klipu w stanach, które go mają (1 = cały stan z klipu; maleje przy upadku)
var _kneel_t := 0.0                          ## s od wejścia w stan „revive" (czas klipu klęczenia)
var _work_t := 0.0                           ## s od wejścia w stan „work" (praca rąk na stojąco: barykada, stempel, taśma w ścianie)
var _clip_arms := 0.0                        ## 0..1 waga stanu, w którym ręce idą z klipu, a broń jest schowana (klęczenie przy rannym)
var _rise_w := 0.0                           ## 0..1 wstawanie: klip „getup" zamiast klipu upadku granego wstecz
var _clip_down := 0.0                        ## 0..1 udział klipu upadku (zastępuje upadek z kodu, gdy klip jest)
var _clip_prog := {}                         ## stan → postęp 0..1 klipów jednorazowych (wejście dla CharClips.drive)
var _clip_knee := {}                         ## strona → kierunek kolana w klipie (biegun IK nogi), pusty wektor = brak
var _clip_bounce := 0.0                      ## m: poprawka pionu bioder zdejmująca część kołysania klipu (CharClips.bounce_fix)
var _clip_ws := {}                           ## stan → waga klipu w tej klatce (wejście dla CharClips.drive)
var _clip_foot := {}                         ## strona → Transform3D stopy z klipu (przestrzeń szkieletu), zanim ruszą ją nakładki
## Teren pod stopami (zbocza i schody wykopane w strefach wydobycia, krawędzie). Ciało 2D to prostokąt stojący na najwyższym punkcie
## pod sobą i bez przyciągania do podłoża: na schodach wykopu i zboczu 45° w biegu zeskakuje z każdej krawędzi i leci średnio 0,4 m,
## najwyżej 0,9 m nad gruntem (spada z grawitacją, ląduje, znów spada). Model nie może więc stać na ciele 2D, tylko na terenie:
##  - biodra jadą po linii terenu — średnim gruncie w oknie ±1 m wokół ciała (na schodach linia przez środki stopni), liczonej
##    w układzie świata z sondy gruntu, więc podskoki ciała 2D ich nie ruszają; na postoju biodra schodzą do niższej stopy jak dawniej;
##  - w biegu stopa w podporze stoi na gruncie, na który wylądowała (wysokość zablokowana do oderwania — nie spada z krawędzi stopnia,
##    gdy czubek ją minie), a stopa w locie leci z wysokości oderwania na grunt przewidzianego lądowania (faza i tor stopy klipu
##    z `_stride_of`, prędkość postaci), nigdy pod grunt pod sobą;
##  - biodra schodzą niżej, gdy stopa w podporze (albo tuż przed lądowaniem) nie sięga gruntu wyprostowaną nogą — długi krok sprintu
##    w dół skosu 45° ląduje ponad pół metra niżej niż biodra nad linią terenu.
## Sonda (player.gd `_foot_probe`) sięga 28 px w dół i 16 px w górę od stóp ciała; poza zasięgiem — NAN.
const TERRAIN_DOWN := 2.2                    ## m: najniżej stawiana stopa względem stóp ciała (ciało nad schodami + stopień w dół)
const TERRAIN_UP := 1.2                      ## m: najwyżej (stopa na wyższym stopniu za plecami, stok w górę)
const HIP_TERRAIN_MAX := 0.45                ## m: na postoju biodra obniżone najwyżej o tyle — dalej niższa stopa sięga wyprostowaną nogą
const HIP_LINE_MAX := 1.6                    ## m: w ruchu biodra najwyżej tyle pod stopami ciała (linia terenu pod podskakującym ciałem 2D)
const FOOT_HEEL := -0.07                     ## m: pięta względem kostki wzdłuż stopy (sonda gruntu)
const FOOT_TOE := 0.17                       ## m: czubek stopy
const FOOT_TILT_MAX := 24.0                  ## °: najmocniejsze nachylenie stopy do skosu gruntu
const FOOT_GROUND_RATE := 24.0               ## 1/s: wygładzenie gruntu pod stopą na postoju (krawędź stopnia pod stopą)
const HIP_TERRAIN_RATE := 10.0               ## 1/s: wygładzenie obniżenia bioder na postoju
const LINE_HALF := 12.0                      ## px: pół okna linii terenu (1 m) — na schodach wykopu (8 px) i żwiru (4 px) wielokrotność stopnia
const LINE_SAMPLES := 13                     ## próbek gruntu w oknie linii terenu (co 2 px, średnia trapezami: na schodach 4, 8 i 12 px linia
                                             ## bez tętnienia przy przechodzeniu próbek przez krawędzie stopni)
const LINE_STEP := 8.5                       ## px: zapas progu ściany / przepaści na jeden stopień wykopu (podstopień jest pionowy)
const LINE_SLOPE := 1.05                    ## najstromiej liczony teren w oknie linii (zbocza i schody gry mają ≤ 45°): wyżej — ściana, pomijana;
                                             ## niżej — przepaść, liczona jak skos 45° (zejście biodrami zaczyna się przy krawędzi, nie wcześniej)
const BIG_STEP := 10.0                       ## px: podstopień wyższy niż tyle w oknie linii to duży stopień (schodki terenu 16 px, krawędź pomostu) —
                                             ## model jedzie wtedy z ciałem 2D (zeskok z biegu), a nie po linii terenu jak na drobnych schodach
const DIP_K := 0.35                          ## amortyzacja lądowania z zeskoku: prędkość ugięcia bioder (m/s) na 1 m/s prędkości spadania ciała
const DIP_W := 16.0                          ## rad/s: sprężyna ugięcia bioder po lądowaniu (ok. 0,2 s ugięcie i powrót)
const DIP_Z := 0.75                          ## tłumienie sprężyny ugięcia
const DIP_MAX := 0.30                        ## m: najgłębsze ugięcie bioder
const BIG_FALL_VY := 30.0                    ## px/s: ciało 2D spada szybciej — zeskok z dużego stopnia (stopy w locie, nie w podporze)
const ROOT_FEET := 0.30                      ## m: linia terenu najwyżej tyle poniżej / powyżej gruntu pod środkiem ciała
const LINE_RATE := 20.0                      ## 1/s: wygładzenie linii terenu (krawędź wejścia na schody)
const LAND_MARGIN := 0.05                    ## m: zapas długości stopy przy lądowaniu (pięta tuż za krawędzią stopnia nie wchodzi w jego narożnik)
const LAND_RATE := 30.0                      ## 1/s: wygładzenie gruntu przewidzianego lądowania (przewidywany punkt przechodzi przez krawędź stopnia)
const REACH_RATE := 5.0                     ## 1/s: wygładzenie zejścia bioder po sięgnięcie stopy
const REACH_SLACK := 0.97                    ## noga sięga gruntu prawie wyprostowana (zapas na zgięcie kolana)
const LIFT_ABOVE := 0.30                     ## m: stopa w podporze za biodrami tyle nad linią terenu odrywa się wcześniej (zbieganie)
const REACH_MAX := 0.35                      ## m: biodra schodzą po stopę najwyżej tyle (dalej stopa zostaje nad gruntem, zamiast składać postać)
const STEEP_CADENCE := 0.7                   ## na skosie 45° tempo kroku × (1 + tyle): krótszy krok, jak przy zbieganiu ze stromego zbocza
const STEEP_STRIDE := 0.3                    ## na skosie 45° najkrótszy krok × (1 − tyle) względem płaskiego
const STEEP_RATE := 5.0                      ## 1/s: wygładzenie stromizny (wejście na schody i zejście z nich)
var _probe := Callable()                     ## (dx px w świecie) → px w górę względem stóp ciała albo NAN; pusta = płaska podłoga (w powietrzu)
var _body_y := NAN                           ## px: y stóp ciała 2D w świecie (układ świata dla wygładzania)
var _terrain_w := 0.0                        ## 0..1 udział dopasowania do terenu (zanika w powietrzu, przy upadku i chwycie)
var _foot_abs := {}                          ## strona → px: wygładzony y gruntu pod stopą na postoju (świat)
var _hip_abs := NAN                          ## px: wygładzony y, na który schodzą biodra na postoju (świat)
var _line_abs := NAN                         ## px: wygładzony y linii terenu pod biodrami (świat)
var _reach_drop := 0.0                       ## m: dodatkowe zejście bioder, żeby stopa w podporze sięgnęła gruntu
var _line_slope := 0.0                       ## nachylenie linii terenu w tej klatce (px w górę na px w prawo świata)
var terrain_steep := 0.0                     ## 0..1 wygładzona stromizna terenu pod postacią w ruchu (1 = skos 45°): krótszy, szybszy krok
var _ft := {"Left": {}, "Right": {}}         ## strona → stan stopy w kroku: lock (px świata, grunt podpory), from (grunt oderwania), to (lądowania), c (w podporze)
var _v_skel := 0.0                           ## m/s: prędkość postaci wzdłuż osi x szkieletu (+ przód; bieg tyłem ujemna)
var _cyc_rate := 0.0                         ## cykle kroku na sekundę w tej klatce (ze znakiem: bieg tyłem cofa fazę); 0 poza stanami kroku
var _foot_g := {"Left": 0.0, "Right": 0.0}   ## strona → m: grunt pod stopą względem stóp ciała (+ w górę) w tej klatce
var _foot_tilt := {"Left": 0.0, "Right": 0.0}   ## strona → rad: nachylenie stopy do gruntu (+ czubek w górę)
var hip_terrain := 0.0                       ## m: przesunięcie bioder do terenu w tej klatce (− w dół; test)
var _line_riser := 0.0                       ## px: najwyższy podstopień w oknie linii terenu w tej klatce
var _big_w := 0.0                            ## 0..1 udział trybu dużych stopni (model z ciałem 2D, zeskok z biegu)
var _body_vy := 0.0                          ## px/s: prędkość ciała 2D w pionie (+ w dół), do wykrycia lądowania
var _body_prev := NAN                        ## px: y ciała 2D w poprzedniej klatce
var _dip := 0.0                              ## m: ugięcie bioder po lądowaniu z zeskoku (≤ 0)
var _dip_v := 0.0                            ## m/s
var terrain_step_w := 0.0                    ## 0..1 udział kroku (linia terenu, blokada stopy) w tej klatce (test)

## Wyniki ostatniej klatki, w pikselach świata względem stóp (z uwzględnieniem odbicia) — dla efektów.
var muzzle_px := Vector2.ZERO
var px_flip := 1.0                           ## +1 postać patrzy w prawo, −1 w lewo (znak, z jakim policzono muzzle_px / grip_px)
var grip_px := Vector2.ZERO
var ready_ok := false

## Plik modelu dla kodu wyglądu: np. "male_scav", "female_hazmat" (Look.gender_id + Look.outfit_id; „scavenger” → „scav”).
static func char_name_for(gender: String, outfit: String) -> String:
	return "%s_%s" % [gender, "scav" if outfit == "scavenger" else outfit]

## Niska jakość (--char3d-lq lub słaby sprzęt): mniejsza rozdzielczość renderu, bez MSAA, normalnych, cieni i rim light.
static func set_low_quality(on: bool) -> void:
	ss = 2 if on else 4
	msaa = not on
	normals = not on
	braid_spring = not on
	gear_spring = not on
	shadows = not on
	rim = not on
	ss_auto = not on
	forced_low = on

## Cienie własne postaci (kierunkowe, mała ramka) i światło kontrujące (rim) — wg poziomu jakości.
static var shadows := true
static var rim := true
static var ss_cap := 8                       ## górna granica `ss` z poziomu jakości
static var forced_low := false               ## --char3d-lq: poziom jakości z ustawień jest ignorowany
static var quality_now := 2
static var quality_rev := 0
## Poziom z ustawienia „Effects quality” (Settings.quality_idx): 0 LOW (ss ≤ 4, bez MSAA / normalnych / cieni / rim),
## 1 MEDIUM (ss ≤ 6, MSAA, normalne, rim), 2 HIGH (ss ≤ 8, + cienie własne).
static func set_quality(q: int) -> void:
	if forced_low:
		return
	q = clampi(q, 0, 2)
	if q == quality_now:
		return
	quality_now = q
	quality_rev += 1                         # żywe postacie dopasują się przy najbliższym apply_view
	ss_cap = [4, 6, 8][q]
	msaa = q >= 1
	normals = q >= 1
	rim = q >= 1
	braid_spring = q >= 1                    # nowe modele (set_look); już wczytane zostają do zmiany wyglądu
	gear_spring = q >= 1
	shadows = q >= 2

## Czy `ss` ma nadążać za zoomem kamery i rozmiarem okna (wyłącza je tryb niskiej jakości).
static var ss_auto := true

## Ile pikseli renderu na piksel świata daje ostry obraz przy danym zoomie kamery i wysokości okna (baza 640×360).
static func ss_for_view(zoom: float, win_h: float) -> int:
	return clampi(int(ceil(zoom * win_h / 360.0)), 3, ss_cap)

static func available() -> bool:
	return (DisplayServer.get_name() != "headless" or "--char3dheadless" in OS.get_cmdline_user_args()) and ResourceLoader.exists(DIR + DEFAULT_CHAR + ".glb")

var _ss_now := 0

## Dopasowuje rozdzielczość renderu do widoku: zoom kamery × rozmiar okna. Woła gracz przy starcie, zmianie zoomu i rozmiaru okna.
func apply_view(zoom: float, win_h: float) -> void:
	_last_zoom = zoom
	_last_h = win_h
	if preview:
		return
	if _vp != null and _rev != quality_rev:
		_rev = quality_rev
		apply_quality()                                        # woła apply_view ponownie z nowym limitem ss
		return
	if not ss_auto or _vp == null:
		return
	var n := ss_for_view(zoom, win_h)
	if n == _ss_now:
		return
	_ss_now = n
	ss = n                                                # nowe postacie startują od razu w dobrej jakości
	_vp.size = Vector2i(int(FRAME_WP.x) * n, int(FRAME_WP.y) * n)
	if _vpn != null:
		_vpn.size = _vp.size
	_sprite.scale = Vector2.ONE / float(n)
	(_sprite.material as ShaderMaterial).set_shader_parameter("width", 0.5 * n)

## Zwolnienie postaci (też przy zamknięciu gry): sprite i CanvasTexture puszczają tekstury viewportów, zanim Godot usunie SubViewporty.
## Bez tego podgląd z szafki (MSAA, cienie) zostawiał przy wyjściu „Attempted to free invalid ID” w RenderingDevice.
func _notification(what: int) -> void:
	if what == NOTIFICATION_PREDELETE:
		if _sprite != null:
			_sprite.texture = null
		if _canvas_tex != null:
			_canvas_tex.diffuse_texture = null
			_canvas_tex.normal_texture = null

func setup(char_name := DEFAULT_CHAR, gun_key := DEFAULT_GUN) -> bool:
	_ss_now = _q_ss()
	_vp = SubViewport.new()
	_vp.name = "Vp"
	_vp.size = Vector2i(int(FRAME_WP.x) * _ss_now, int(FRAME_WP.y) * _ss_now)
	_vp.transparent_bg = true
	_vp.own_world_3d = true
	_vp.msaa_3d = Viewport.MSAA_2X if _q_msaa() else Viewport.MSAA_DISABLED
	_vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	add_child(_vp)
	_root3d = Node3D.new()
	_vp.add_child(_root3d)
	_cam = Camera3D.new()
	_cam.projection = Camera3D.PROJECTION_ORTHOGONAL
	_cam.keep_aspect = Camera3D.KEEP_HEIGHT
	_cam.size = FRAME_WP.y / WP_PER_M
	_cam.near = 0.5
	_cam.far = 20.0
	_cam.cull_mask = 1
	var env := Environment.new()
	env.background_mode = Environment.BG_CLEAR_COLOR
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.62, 0.64, 0.72)
	env.ambient_light_energy = 0.7
	_cam.environment = env
	_root3d.add_child(_cam)
	_sun = DirectionalLight3D.new()
	_sun.basis = Basis.looking_at(Vector3(-0.35, -0.75, -0.55), Vector3.UP)
	_sun.light_energy = 1.05
	_sun.light_color = Color(1.0, 0.96, 0.9)
	_sun.shadow_enabled = _q_shadows()
	_sun.shadow_bias = 0.03
	_sun.shadow_normal_bias = 1.0
	_sun.directional_shadow_mode = DirectionalLight3D.SHADOW_ORTHOGONAL
	_sun.directional_shadow_max_distance = 10.0
	_root3d.add_child(_sun)
	_rim = DirectionalLight3D.new()                           # kontra zza postaci i z góry: chłodny obrys sylwetki odcina ją od tła
	_rim.basis = Basis.looking_at(Vector3(0.15, -0.35, 0.93), Vector3.UP)
	_rim.light_energy = 0.55
	_rim.light_color = Color(0.75, 0.85, 1.0)
	_rim.visible = _q_rim()
	_root3d.add_child(_rim)
	var fill := DirectionalLight3D.new()
	fill.basis = Basis.looking_at(Vector3(0.7, -0.2, -0.4), Vector3.UP)
	fill.light_energy = 0.28
	fill.light_color = Color(0.6, 0.7, 1.0)
	_root3d.add_child(fill)

	_sprite = Sprite2D.new()
	_sprite.name = "Body3D"
	_build_normal_pass()                                     # zawsze zbudowany; poziom jakości tylko go włącza / wyłącza (apply_quality)
	_canvas_tex = CanvasTexture.new()
	_canvas_tex.diffuse_texture = _vp.get_texture()
	_canvas_tex.normal_texture = _vpn.get_texture() if _q_normals() else null
	_sprite.texture = _canvas_tex
	_vpn.render_target_update_mode = SubViewport.UPDATE_ALWAYS if _q_normals() else SubViewport.UPDATE_DISABLED
	_sprite.scale = Vector2.ONE / float(_ss_now)
	_sprite.position = Vector2(0.0, -CAM_Y * WP_PER_M)
	_sprite.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	var sh := Shader.new()
	sh.code = OUTLINE_SHADER
	var mat := ShaderMaterial.new()
	mat.shader = sh
	mat.set_shader_parameter("width", 0.5 * _ss_now)      # obrys 0,5 piksela świata niezależnie od ss
	if not preview:
		_sprite.material = mat                             # podgląd w karcie (szafka) bez obrysu — w powiększeniu był grubą obwódką
	add_child(_sprite)
	# poza ekranem nie renderujemy viewportu (koszt rośnie z liczbą postaci, a zdalni gracze bywają daleko)
	_notifier = VisibleOnScreenNotifier2D.new()
	_notifier.rect = Rect2(-FRAME_WP.x * 0.5, -CAM_Y * WP_PER_M - FRAME_WP.y * 0.5, FRAME_WP.x, FRAME_WP.y)
	_notifier.screen_entered.connect(func(): _set_on_screen(true))
	_notifier.screen_exited.connect(func(): _set_on_screen(false))
	add_child(_notifier)

	if not set_look(char_name):
		return false
	set_gun(gun_key)
	ready_ok = true
	return true

func _q_msaa() -> bool:
	return true if preview else msaa

func _q_normals() -> bool:
	return false if preview else normals

func _q_shadows() -> bool:
	return true if preview else shadows

func _q_rim() -> bool:
	return true if preview else rim

func _q_ss() -> int:
	return preview_ss if preview else ss

## Obrót kamery wokół postaci (stopnie); w grze stały VIEW_YAW_DEG, w podglądzie ciągły.
func set_view_yaw(deg: float) -> void:
	view_yaw = deg
	if _cam != null:
		_place_cameras()

func _set_on_screen(v: bool) -> void:
	_on_screen = v
	if _gear_sim != null:
		_gear_sim.active = v                                      # poza ekranem sprężyny ekwipunku nie liczą
	if _braid_sim != null:
		_braid_sim.active = v                                     # poza ekranem warkocz też nie liczy
	var mode := SubViewport.UPDATE_ALWAYS if v else SubViewport.UPDATE_DISABLED
	_vp.render_target_update_mode = mode
	if _vpn != null:
		_vpn.render_target_update_mode = mode if _q_normals() else SubViewport.UPDATE_DISABLED

## Przełącza elementy zależne od poziomu jakości na działającej postaci (MSAA, mapa normalnych dla świateł 2D, cienie, rim) i
## przelicza rozdzielczość renderu z nowym limitem `ss`.
func apply_quality() -> void:
	if _vp == null:
		return
	if preview:
		return                                                 # podgląd ma stałą, pełną jakość
	var m := Viewport.MSAA_2X if msaa else Viewport.MSAA_DISABLED
	_vp.msaa_3d = m
	if _vpn != null:
		_vpn.msaa_3d = m
		_vpn.render_target_update_mode = SubViewport.UPDATE_ALWAYS if (normals and _on_screen) else SubViewport.UPDATE_DISABLED
	_canvas_tex.normal_texture = _vpn.get_texture() if (normals and _vpn != null) else null
	_sun.shadow_enabled = shadows
	_rim.visible = rim
	_ss_now = 0
	apply_view(_last_zoom, _last_h)

## Drugi SubViewport z tym samym światem 3D i kamerą na warstwie 2: widzi tylko kopie siatek z materiałem wypisującym normalne.
## Kopie współdzielą szkielet z oryginałem, więc poza liczymy raz.
func _build_normal_pass() -> void:
	_vpn = SubViewport.new()
	_vpn.name = "VpN"
	_vpn.size = _vp.size
	_vpn.transparent_bg = true
	_vpn.msaa_3d = _vp.msaa_3d
	_vpn.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	add_child(_vpn)
	_vpn.world_3d = _vp.find_world_3d()
	_camn = Camera3D.new()
	_camn.projection = Camera3D.PROJECTION_ORTHOGONAL
	_camn.keep_aspect = Camera3D.KEEP_HEIGHT
	_camn.size = _cam.size
	_camn.near = _cam.near
	_camn.far = _cam.far
	_camn.cull_mask = 2
	_vpn.add_child(_camn)
	var sh := Shader.new()
	sh.code = "shader_type spatial;
render_mode unshaded, cull_back;
uniform sampler2D nm : hint_normal, filter_linear_mipmap, repeat_enable;
uniform bool has_nm = false;
uniform bool to_linear = false;         // Forward+: obraz 3D jest kodowany do sRGB na wyjściu — kodujemy odwrotnie, żeby w teksturze zostały surowe normalne
void fragment() {
	vec3 n = NORMAL;
	if (has_nm) {
		// mapa normalnych z modelu (tangent space) → normalne widokowe: relief widzą światła 2D (latarka, flara)
		vec3 t = texture(nm, UV).xyz * 2.0 - 1.0;
		n = normalize(TANGENT * t.x + BINORMAL * t.y + NORMAL * t.z);
	}
	vec3 e = n * 0.5 + vec3(0.5);
	ALBEDO = to_linear ? mix(e / 12.92, pow((e + 0.055) / 1.055, vec3(2.4)), step(vec3(0.04045), e)) : e;
}
"
	_normal_mat = ShaderMaterial.new()
	_normal_mat.shader = sh
	_normal_mat.set_shader_parameter("to_linear", RenderingServer.get_current_rendering_method() != "gl_compatibility")

## Materiał normalnych dla siatki: wspólny, a gdy model ma mapę normalnych — kopia ze wskazaną teksturą.
func _normal_material_for(mi: MeshInstance3D) -> Material:
	if mi.mesh == null or mi.mesh.get_surface_count() == 0:
		return _normal_mat
	var src := mi.mesh.surface_get_material(0)
	if src is BaseMaterial3D and (src as BaseMaterial3D).normal_texture != null:
		var m := _normal_mat.duplicate() as ShaderMaterial
		m.set_shader_parameter("nm", (src as BaseMaterial3D).normal_texture)
		m.set_shader_parameter("has_nm", true)
		return m
	return _normal_mat

## Materiały modelu pod światła gry i paletę kolorów: shader z kolorem, normalnymi, roughness i AO z modelu, bez metaliczności
## (bez sondy odbić metal byłby czarny). Obiekty bez StandardMaterial3D zostają, jak były.
func _prepare_materials(root: Node) -> void:
	_pal_mats.clear()
	_skin_mats.clear()
	_hair_mats.clear()
	# skóra ciała ma ten sam shader co strój. Do 1.7.844 miała `SSS_STRENGTH` (Q5), a jeden taki materiał każe Godotowi skompilować drugi
	# wariant potoków każdego materiału w grze: wczytywanie trwało dwa razy dłużej. Efektu nie było widać — postacie rysują viewporty
	# z przezroczystym tłem, w których silnik SSS wyłącza (FIRST_LAUNCH_PLAN.md E1; strażnik: tools/test_pipeline_features.gd)
	var shaders := palette_shaders()
	for n in root.find_children("*", "MeshInstance3D", true, false):
		var mi := n as MeshInstance3D
		if mi.mesh == null:
			continue
		for i in mi.mesh.get_surface_count():
			var src := mi.mesh.surface_get_material(i) as StandardMaterial3D
			var sm := palette_material(src, shaders, mi.name)
			if sm != null:
				mi.set_surface_override_material(i, sm)
				_pal_mats.append(sm)
				var role := material_role(String(src.resource_name), mi.name)
				if role == 1:
					_skin_mats.append([sm, src.albedo_texture])
				elif role == 3 and not mi.name.to_lower().begins_with("eyelash"):
					_hair_mats.append([sm, src.albedo_color])
	_apply_palette()
	_apply_face()
	_apply_damage()
	_apply_wounds()
	_apply_env_fx()

## Shadery palety: [strój i skóra, karty włosów / brwi / rzęs]. Karty (w GLB przycinanie alfa) mają ten sam shader z odrzucaniem
## przezroczystych tekseli i obie strony karty. `code` — kod shadera palety: Enemy3D dokleja do niego sygnały wroga przebranego Mimika
## (ENEMY_POLISH_PLAN.md E2), więc przebrany rysuje się tą samą drogą co postać gracza.
static func palette_shaders(code: String = PALETTE_SHADER) -> Array:
	var sh := Shader.new()
	sh.code = code
	var sh_cut := Shader.new()
	var cut_code := code.replace("render_mode diffuse_burley, specular_schlick_ggx;", "render_mode diffuse_burley, specular_schlick_ggx, cull_disabled;")
	if cut_code == code:
		cut_code = code.replace("shader_type spatial;", "shader_type spatial;\nrender_mode cull_disabled;")
	sh_cut.code = cut_code.replace("\tALBEDO = c;", "\tALBEDO = c;\n\tALPHA = texture(albedo_tex, UV).a;\n\tALPHA_SCISSOR_THRESHOLD = 0.5;")
	return [sh, sh_cut]

## Rola powierzchni modelu gracza (0 = strój/ekwipunek, 1 = skóra, 2 = oczy, 3 = włosy/warkocz, 4 = szkło wizjera).
static func material_role(mat_name: String, mesh_name: String = "") -> int:
	var s := (mat_name + " " + mesh_name).to_lower()
	if "low-poly" in s or "eye_ball" in s or "cornea" in s:
		return 2
	if "visor" in s or "lens" in s or "goggle_glass" in s:
		return 4
	if "braid" in s or "eyebrow" in s or "eyelash" in s or "ponytail" in s or "short0" in s or "hair" in s:
		return 3
	if "body" in s or "skin" in s:
		return 1
	return 0

## Materiał palety powierzchni modelu z jej StandardMaterial3D z GLB: kolor, normalne, roughness, AO i metaliczność, zużycie stroju
## (`grime`, dev `--noactorgrime`). null — powierzchnia bez StandardMaterial3D zostaje, jak była. `shaders` z `palette_shaders`.
static func palette_material(m: Material, shaders: Array, mesh_name: String = "") -> ShaderMaterial:
	var src := m as StandardMaterial3D
	if src == null:
		return null
	var sm := ShaderMaterial.new()
	sm.shader = shaders[1] if src.transparency == BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR else shaders[0]
	var role := material_role(String(src.resource_name), mesh_name)
	sm.set_shader_parameter("mat_role", role)
	sm.set_shader_parameter("albedo_tex", src.albedo_texture)
	sm.set_shader_parameter("albedo_mul", src.albedo_color)
	sm.set_shader_parameter("grime", 0.0 if "--noactorgrime" in OS.get_cmdline_user_args() else GRIME)
	sm.set_shader_parameter("metallic_mul", src.metallic)
	if src.normal_texture != null:
		sm.set_shader_parameter("normal_tex", src.normal_texture)
		sm.set_shader_parameter("has_normal", true)
	var orm: Texture2D = src.roughness_texture if src.roughness_texture != null else src.ao_texture
	if orm != null:
		sm.set_shader_parameter("orm_tex", orm)
		sm.set_shader_parameter("has_orm", true)
	return sm

## Paleta kolorów stroju (Look.palette_of): obrót barwy / nasycenie / jasność dla nasyconych pikseli stroju (skóra, oczy i włosy nietknięte).
func set_palette(p: int) -> void:
	if p == _palette:
		return
	_palette = p
	_apply_palette()

## Karnacja / twarz operatora (Look.face_of): niezależna od stroju — podmienia teksturę skóry (`mat_role=1`) oraz przyciemnia bazowe
## włosy/warkocz/brwi (`mat_role=3`, bez rzęs). Dla twarzy 0 (fair) wraca do tekstury bazowej wbudowanej w GLB.
func set_face(f: int) -> void:
	var nf := clampi(f, 0, Look.FACES.size() - 1)
	if nf == _face_id:
		return
	_face_id = nf
	_apply_face()

func _apply_face() -> void:
	if _skin_mats.is_empty() and _hair_mats.is_empty():
		return
	var fd: Dictionary = Look.FACES[clampi(_face_id, 0, Look.FACES.size() - 1)]
	var sex := "female" if _char_name.begins_with("female") else "male"
	var fid := String(fd["id"])
	var cpath := "res://art/char3d/faces/skin_%s_%s.webp" % [_char_name, fid]
	var fpath := cpath if ResourceLoader.exists(cpath) else ("res://art/char3d/faces/skin_%s_%s.webp" % [sex, fid])
	var ftex: Texture2D = load(fpath) as Texture2D if (_face_id > 0 and ResourceLoader.exists(fpath)) else null
	for entry in _skin_mats:
		var sm := entry[0] as ShaderMaterial
		if is_instance_valid(sm):
			sm.set_shader_parameter("albedo_tex", ftex if ftex != null else entry[1])
	var hmul: Color = fd["hair"]
	for entry in _hair_mats:
		var sm := entry[0] as ShaderMaterial
		if is_instance_valid(sm):
			var base: Color = entry[1]
			sm.set_shader_parameter("albedo_mul", Color(base.r * hmul.r, base.g * hmul.g, base.b * hmul.b, base.a))

var _soil := 0.0
var _soil_col := Color(0.36, 0.29, 0.21)
var _rain_wet := 0.0
var _wade_wet := 0.0
var _gun_wear := 0.0                         ## 0..1 zabrudzenie/zużycie trzymanej broni (Profile.condition / edge_of)
var _gun_mats: Array = []                    ## [StandardMaterial3D, base_rough, base_albedo, base_metal] — osobne kopie na gracza

func _all_shader_mats() -> Array:
	return _pal_mats if _acc_mats.is_empty() else (_pal_mats + _acc_mats)

## Urobek na stroju po kopaniu (player.gd `soil`, kopanie P2e): s 0..1, col — kolor pyłu materiału.
func set_soil(s: float, col: Color) -> void:
	_soil = clampf(s, 0.0, 1.0)
	_soil_col = col
	for m in _all_shader_mats():
		var sm := m as ShaderMaterial
		if is_instance_valid(sm):
			sm.set_shader_parameter("soil", _soil)
			sm.set_shader_parameter("soil_col", Vector3(col.r, col.g, col.b))
	_sync_gun_surface()

## Przemoczenie stroju deszczem (view3d.gd `_sync_wet`, WEATHER_PLAN.md W6): 0..1, lokalnie — pod niebem moknie, pod dachem schnie.
func set_rain_wet(w: float) -> void:
	_rain_wet = clampf(w, 0.0, 1.0)
	for m in _all_shader_mats():
		if is_instance_valid(m):
			(m as ShaderMaterial).set_shader_parameter("rain_wet", _rain_wet)
	_sync_gun_surface()

## Zamoczenie butów i nogawek od brodzenia w wodzie / bagnie (view3d.gd `_sync_rigs`): 0..1.
func set_wade_wet(w: float) -> void:
	var nw := clampf(w, 0.0, 1.0)
	if absf(nw - _wade_wet) < 0.005 and not (nw == 0.0 and _wade_wet > 0.0):
		return
	_wade_wet = nw
	for m in _all_shader_mats():
		if is_instance_valid(m):
			(m as ShaderMaterial).set_shader_parameter("wade_wet", _wade_wet)

## Zabrudzenie / zużycie trzymanej broni od strzelania i walki (player.gd: 1 - condition/100): 0 = czysta, 1 = mocno okopcona.
func set_gun_wear(w: float) -> void:
	var nw := clampf(w, 0.0, 1.0)
	if absf(nw - _gun_wear) < 0.01 and not (nw == 0.0 and _gun_wear > 0.0):
		return
	_gun_wear = nw
	_sync_gun_surface()

func _apply_env_fx() -> void:
	for m in _all_shader_mats():
		var sm := m as ShaderMaterial
		if not is_instance_valid(sm):
			continue
		sm.set_shader_parameter("soil", _soil)
		sm.set_shader_parameter("soil_col", Vector3(_soil_col.r, _soil_col.g, _soil_col.b))
		sm.set_shader_parameter("rain_wet", _rain_wet)
		sm.set_shader_parameter("wade_wet", _wade_wet)

static var _gun_wear_tex: ImageTexture

static func _get_gun_wear_tex() -> ImageTexture:
	if _gun_wear_tex != null:
		return _gun_wear_tex
	var im := Image.create(128, 128, false, Image.FORMAT_RGBA8)
	for y in 128:
		for x in 128:
			# Drobne kierunkowe rysy szczotkowanej oksydy i przetarcia kaburowe (subtelna ciemna stal — koniec białego „dalmatyńczyka”!)
			var h1 := fposmod(sin(float(x) * 12.9898 + float(y) * 78.233) * 43758.5453, 1.0)
			var brush := pow(maxf(0.0, sin(float(y) * 0.85 + float(x) * 0.06 + h1 * 0.9)), 14.0)
			var rub := pow(maxf(0.0, sin(float(x) * 0.09) * cos(float(y) * 0.28 + 0.7)), 6.0)
			var v := clampf(0.02 + 0.13 * brush + 0.06 * rub, 0.0, 0.17)
			im.set_pixel(x, y, Color(v * 0.96, v * 0.98, v * 1.04, 1.0))
	_gun_wear_tex = ImageTexture.create_from_image(im)
	return _gun_wear_tex

func _sync_gun_surface() -> void:
	for entry in _gun_mats:
		var sm: StandardMaterial3D = entry[0]
		if not is_instance_valid(sm):
			continue
		var base_r: float = float(entry[1])
		var base_c: Color = entry[2]
		var base_m: float = float(entry[3]) if entry.size() > 3 else 1.0
		var r := clampf(base_r + 0.45 * _gun_wear, 0.08, 1.0)
		r = lerpf(r, r * 0.62, _rain_wet)
		r = lerpf(r, minf(1.0, r + 0.18), _soil * (1.0 - 0.5 * _rain_wet))
		sm.roughness = r
		sm.metallic = lerpf(base_m, base_m * 0.18, _gun_wear)
		sm.metallic_specular = lerpf(lerpf(0.60, 0.08, _gun_wear), 0.80, _rain_wet)
		var c := base_c.lerp(Color(0.24, 0.21, 0.18, base_c.a), _gun_wear * 0.60)
		c = c.lerp(Color(c.r * 0.78, c.g * 0.78, c.b * 0.78, c.a), _rain_wet * 0.4)
		c = c.lerp(Color(_soil_col.r, _soil_col.g, _soil_col.b, c.a), _soil * 0.30)
		sm.albedo_color = c
		# Metaliczne przetarcia oksydy WYŁĄCZNIE na powierzchniach metalowych (drewno/bakelit bez białych plam!)
		if _gun_wear > 0.35 and base_m > 0.4:
			sm.detail_enabled = true
			sm.detail_blend_mode = BaseMaterial3D.BLEND_MODE_ADD
			sm.detail_albedo = _get_gun_wear_tex()
		else:
			sm.detail_enabled = false

## Krew na stroju (player.gd): d 0..1 — od lekkich plam do przesiąknięcia; seed rozmieszcza plamy inaczej u każdego gracza.
## Wyleczenie do pełnego zdrowia (d ≤ 0,001) czyści również punktowe plamy po trafieniach (`_wounds`).
func set_damage(d: float, seed: float) -> void:
	_damage = clampf(d, 0.0, 1.0)
	_blood_seed = seed
	_apply_damage()
	if _damage <= 0.001 and not _wounds.is_empty():
		_wounds.clear()
		_apply_wounds()

func _apply_damage() -> void:
	for m in _all_shader_mats():
		var sm := m as ShaderMaterial
		if is_instance_valid(sm):
			sm.set_shader_parameter("damage", _damage)
			sm.set_shader_parameter("blood_seed", _blood_seed)

## Rejestruje kierunkową plamę krwi z wysokości i strony trafienia (działa na wszystkich peerach przez replikowane `hit_from`/`hit_kind`).
func _add_wound(from_side: float, kind: String) -> void:
	_wound_seq += 1
	var rel := signf(from_side) * px_flip
	var x := rel * 0.13 if absf(rel) > 0.1 else 0.0
	var h_scale := 0.94 if _char_name.begins_with("female") else 1.0
	var y := 1.24
	var rad := 0.12
	var side_s := 1.0 if ((_wound_seq + int(life_seed)) % 2 == 0) else -1.0
	var z := side_s * 0.11
	match kind:
		"melee":
			# bark, żebra, zewnętrzna strona uda albo górna klatka — nigdy krocze ani manierka u pasa
			var spots := [[1.36, 0.13], [1.18, -0.11], [0.68, 0.12], [1.30, 0.08]]
			var sp: Array = spots[_wound_seq % spots.size()]
			y = float(sp[0])
			z = float(sp[1]) * side_s
			rad = 0.145
		"bullet", "ff":
			y = 1.28 + sin(float(_wound_seq) * 2.1) * 0.10
			z = side_s * (0.07 + 0.06 * absf(cos(float(_wound_seq) * 1.7)))
			rad = 0.125
		"pellet":
			y = 1.22 + sin(float(_wound_seq) * 1.7) * 0.10
			z = side_s * 0.09
			rad = 0.155
		"blast":
			y = 1.16
			z = side_s * 0.08
			rad = 0.18
		"grab":
			y = 1.34
			z = side_s * 0.12
			rad = 0.14
		"chip":
			y = 0.50
			z = side_s * 0.10
			rad = 0.125
	_wounds.append(Vector4(x, y * h_scale, z, rad))
	if _wounds.size() > 4:
		_wounds.remove_at(0)
	_apply_wounds()

func _apply_wounds() -> void:
	for m in _all_shader_mats():
		var sm := m as ShaderMaterial
		if not is_instance_valid(sm):
			continue
		for i in 4:
			sm.set_shader_parameter("wound_%d" % i, _wounds[i] if i < _wounds.size() else Vector4.ZERO)

func _apply_palette() -> void:
	var d: Dictionary = Look.PALETTES[clampi(_palette, 0, Look.PALETTES.size() - 1)]
	for m in _all_shader_mats():
		var sm := m as ShaderMaterial
		if not is_instance_valid(sm):
			continue
		sm.set_shader_parameter("hue_target", float(d["hue"]))
		sm.set_shader_parameter("sat_mul", float(d["sat"]))
		sm.set_shader_parameter("val_mul", float(d["val"]))

## Dokładnie zmierzone punkty i skale 3D mocowań dodatków HEADS (względem kości Head) i BACKS (względem kości Spine2) per model:
## `h_off` = środek czaszy hełmu/kaptura, `h_sc` = dopasowanie 3D do szerokości i długości skorupy (zero odstających „rogów” pasków!),
## `back_x`/`mid_x`/`side_z`/`back_y` = tylna ściana i boki plecaka/butli (zero lewitującej latarni i zero kolizji z zaworami!).
const ACC_FIT := {
	"male_scav":     {"h_off": Vector3(-0.087, 0.144, 0.0), "h_sc": Vector3(1.16, 0.96, 0.90), "back_x": -0.310, "mid_x": -0.212, "side_z": 0.224, "back_y": -0.02},
	"female_scav":   {"h_off": Vector3(-0.040, 0.144, 0.0), "h_sc": Vector3(1.11, 0.94, 1.02), "back_x": -0.274, "mid_x": -0.184, "side_z": 0.206, "back_y": -0.06},
	"male_hazmat":   {"h_off": Vector3(-0.042, 0.140, 0.0), "h_sc": Vector3(1.12, 0.92, 0.86), "back_x": -0.317, "mid_x": -0.225, "side_z": 0.156, "back_y": -0.09},
	"female_hazmat": {"h_off": Vector3(-0.018, 0.138, 0.0), "h_sc": Vector3(0.96, 0.88, 0.84), "back_x": -0.265, "mid_x": -0.180, "side_z": 0.142, "back_y": -0.11},
	"male_medic":    {"h_off": Vector3(-0.086, 0.150, 0.0), "h_sc": Vector3(1.04, 0.96, 1.00), "back_x": -0.278, "mid_x": -0.210, "side_z": 0.236, "back_y": -0.07},
	"female_medic":  {"h_off": Vector3(-0.054, 0.148, 0.0), "h_sc": Vector3(0.96, 0.92, 0.90), "back_x": -0.244, "mid_x": -0.180, "side_z": 0.214, "back_y": -0.10},
}

## Dodatki kosmetyczne 3D (Look.head_of, Look.back_of): gogle/lampa/NVG na głowie oraz radio/flary/latarnia na plecaku.
func set_accessories(head_i: int, back_i: int) -> void:
	var nh := clampi(head_i, 0, Look.HEADS.size() - 1)
	var nb := clampi(back_i, 0, Look.BACKS.size() - 1)
	if nh == _head_acc and nb == _back_acc and (_sk == null or (nh == 0 or _acc_head_node != null) and (nb == 0 or _acc_back_node != null)):
		return
	_head_acc = nh
	_back_acc = nb
	_rebuild_accessories()

## Zeruje nadpisane materiały powierzchni przed queue_free(), żeby w headless (dummy renderer Godota 4.7.2) wyczyszczenie
## tablic referencji (_gun_mats/_acc_mats/_pal_mats) w tej samej klatce nie zostawiało osieroconego RID materiału.
static func _clear_surface_overrides(node: Node) -> void:
	if node == null or not is_instance_valid(node):
		return
	if node is MeshInstance3D:
		var mi := node as MeshInstance3D
		if mi.mesh != null:
			for i in mi.mesh.get_surface_count():
				mi.set_surface_override_material(i, null)
	for n in node.find_children("*", "MeshInstance3D", true, false):
		var mi := n as MeshInstance3D
		if mi.mesh != null:
			for i in mi.mesh.get_surface_count():
				mi.set_surface_override_material(i, null)

func _clear_accessories() -> void:
	for n in [_acc_head_node, _acc_back_node, _acc_head_n, _acc_back_n]:
		if n != null and is_instance_valid(n):
			_clear_surface_overrides(n)
			n.queue_free()
	_acc_head_node = null
	_acc_back_node = null
	_acc_head_n = null
	_acc_back_n = null
	_acc_mats.clear()

func _spawn_acc(path: String, shaders: Array) -> Array:
	if path == "" or not ResourceLoader.exists(path) or _sk == null:
		return [null, null]
	var inst := (load(path) as PackedScene).instantiate() as Node3D
	if inst == null:
		return [null, null]
	var holder := Node3D.new()
	holder.add_child(inst)
	_sk.add_child(holder)
	for n in inst.find_children("*", "MeshInstance3D", true, false):
		var mi := n as MeshInstance3D
		if mi.mesh == null:
			continue
		for i in mi.mesh.get_surface_count():
			var sm := palette_material(mi.mesh.surface_get_material(i), shaders, mi.name)
			if sm != null:
				mi.set_surface_override_material(i, sm)
				_acc_mats.append(sm)
	var norm_h: Node3D = null
	if _camn != null:
		norm_h = Node3D.new()
		var inst_n := (load(path) as PackedScene).instantiate() as Node3D
		if inst_n != null:
			norm_h.add_child(inst_n)
			for n in inst_n.find_children("*", "MeshInstance3D", true, false):
				var mi := n as MeshInstance3D
				mi.layers = 2
				mi.material_override = _normal_mat
			_sk.add_child(norm_h)
	return [holder, norm_h]

func _rebuild_accessories() -> void:
	_clear_accessories()
	if _sk == null:
		return
	var shaders := palette_shaders()
	var h_pair := _spawn_acc(Look.head_model_path(_head_acc), shaders)
	_acc_head_node = h_pair[0]
	_acc_head_n = h_pair[1]
	var b_pair := _spawn_acc(Look.back_model_path(_back_acc), shaders)
	_acc_back_node = b_pair[0]
	_acc_back_n = b_pair[1]
	_apply_palette()
	_apply_damage()
	_apply_wounds()
	_apply_env_fx()
	_pose_accessories()

func _pose_accessories() -> void:
	if _sk == null:
		return
	var fit: Dictionary = ACC_FIT.get(_char_name, ACC_FIT["male_scav"])
	var is_haz := _char_name.ends_with("hazmat")
	var is_med := _char_name.ends_with("medic")
	if _acc_head_node != null and is_instance_valid(_acc_head_node) and _b.has("Head"):
		var gp := _gp(_b["Head"])
		var b := gp.basis.orthonormalized() * _acc_head_inv
		var sc: Vector3 = fit["h_sc"] as Vector3
		var off: Vector3 = fit["h_off"] as Vector3
		if is_haz:
			# Na kapturze hazmata osprzęt na czole kaptura NAD okularami GP-5; NVG z taktycznym wspornikiem pod kątem +8° (koniec „oczu ślimaka”!)
			if _head_acc == 1:
				off += Vector3(0.010, 0.014, 0.0)
				b = b * Basis(Vector3.BACK, deg_to_rad(14.0))
			elif _head_acc == 3:
				off += Vector3(0.014, 0.012, 0.0)
				b = b * Basis(Vector3.BACK, deg_to_rad(8.0))
			else:
				off += Vector3(0.020, 0.002, 0.0)
				b = b * Basis(Vector3.BACK, deg_to_rad(8.0))
		elif is_med:
			# Na hełmie medyka lampa / NVG wysunięte wyraźnie PONAD górne ramię czerwonego krzyża (100% czytelności znaku!)
			if _head_acc == 3:
				off += Vector3(0.006, 0.024, 0.0)
				b = b * Basis(Vector3.BACK, deg_to_rad(14.0))
			elif _head_acc == 2:
				off += Vector3(0.014, 0.046, 0.0)
				b = b * Basis(Vector3.BACK, deg_to_rad(8.0))
		elif _head_acc == 3:
			off += Vector3(0.0, 0.012, 0.0)
			b = b * Basis(Vector3.BACK, deg_to_rad(14.0))
		var xf := Transform3D(b.scaled(sc), gp.origin + b * off)
		_acc_head_node.transform = xf
		if _acc_head_n != null and is_instance_valid(_acc_head_n):
			_acc_head_n.transform = xf
	if _acc_back_node != null and is_instance_valid(_acc_back_node) and _b.has("Spine2"):
		var gp := _gp(_b["Spine2"])
		var b := gp.basis.orthonormalized() * _acc_back_inv
		var bx: float = float(fit["back_x"])
		var mx: float = float(fit["mid_x"])
		var sz: float = float(fit["side_z"])
		var by: float = float(fit["back_y"])
		var bsc := 0.90 if _char_name.begins_with("female") else 0.96
		var boff := Vector3(bx, by, 0.0)
		if _back_acc == 1:
			# Radio R-107 przypięte 2 taśmami z tyłu dolnej/środkowej sekcji plecaka/butli (omija zawory O2 i krzyż medyka!)
			boff = Vector3(bx + 0.008, by - (0.04 if is_med else 0.02), -0.02 if is_med else 0.0)
		elif _back_acc == 2:
			# Flary przypięte 2 taśmami do lewej ścianki bocznej plecaka / lewej butli (ciasno na kieszeni bocznej!)
			boff = Vector3(mx - 0.018, by + 0.055, -sz + (0.024 if is_med else 0.012))
		elif _back_acc == 3:
			# Latarnia na karabińczyku i D-ringu: na Hazmacie wyraźnie na zewnętrznej bocznej obejmie prawej butli (P1-5: 100% widoczna z tyłu!)
			if is_haz:
				boff = Vector3(bx + 0.045, by + 0.045, sz + 0.032)
			else:
				boff = Vector3(mx - 0.008, by + 0.065, sz - (0.018 if is_med else 0.010))
		var xf := Transform3D(b.scaled(Vector3(bsc, bsc, bsc)), gp.origin + b * boff)
		_acc_back_node.transform = xf
		if _acc_back_n != null and is_instance_valid(_acc_back_n):
			_acc_back_n.transform = xf

## Kopie siatek sceny na warstwie 2 z materiałem normalnych. skinned: kopie dzielą szkielet z oryginałem (są jego dziećmi).
func _normal_clones(root: Node, skinned: bool) -> void:
	for n in root.find_children("*", "MeshInstance3D", true, false):
		var mi := n as MeshInstance3D
		var c := MeshInstance3D.new()
		c.mesh = mi.mesh
		c.layers = 2
		c.material_override = _normal_material_for(mi)
		c.transform = mi.transform
		mi.add_sibling(c)
		if skinned and mi.skin != null:
			c.skin = mi.skin
			c.skeleton = c.get_path_to(mi.get_parent())


## Zestaw modeli: "mpfb" = art/char3d/mpfb/ (realistyczne, MPFB2, tools/char_mpfb.py — domyślny), "tripo" = art/char3d/ (stylizowane
## modele Tripo sprzed 1.7.220, --charset=tripo). Brak modelu w zestawie → art/char3d/.
static var charset := "mpfb"

## Kości bez rodzica poza biodrami (MPFB: `neutral_bone` w female_scav — 2 wierzchołki kamizelki) zostają w spoczynku, gdy poza obraca
## ciało od bioder: w leżeniu ciągnęły trójkąt kamizelki na wysokość stojącej głowy (1,7 m). Przepina je pod `to` (Spine2) z zachowaniem
## spoczynku globalnego — wiązania skóry się nie zmieniają, a wierzchołki idą z tułowiem (MIMIC_PLAN.md M9: powalony gracz i Mimik-powalony).
static func pin_stray_roots(sk: Skeleton3D, to: String = PRE + "Spine2") -> void:
	var parent := sk.find_bone(to)
	var hips := sk.find_bone(PRE + "Hips")
	if parent < 0 or hips < 0:
		return
	for i in sk.get_bone_count():
		if i == hips or sk.get_bone_parent(i) >= 0 or sk.get_bone_children(i).size() > 0:
			continue
		var local := sk.get_bone_global_rest(parent).affine_inverse() * sk.get_bone_global_rest(i)
		sk.set_bone_parent(i, parent)
		sk.set_bone_rest(i, local)
		sk.set_bone_pose(i, local)

## Wymiana modelu postaci (wygląd z warsztatu, replikowany `player.look`). Zwraca false, gdy brak pliku.
func set_look(char_name: String) -> bool:
	if char_name == _char_name and _sk != null:
		return true
	var path := DIR + char_name + ".glb"
	if charset != "" and charset != "tripo" and ResourceLoader.exists(DIR + charset + "/" + char_name + ".glb"):
		path = DIR + charset + "/" + char_name + ".glb"
	if not ResourceLoader.exists(path):
		return false
	var scene: Node = (load(path) as PackedScene).instantiate()
	var sk: Skeleton3D = scene.find_child("Skeleton3D", true, false)
	if sk == null:
		scene.free()
		return false
	if _char_node != null:
		_clear_surface_overrides(_char_node)
		_char_node.queue_free()
	_char_node = scene
	_acc_head_node = null
	_acc_back_node = null
	_acc_head_n = null
	_acc_back_n = null
	_acc_mats.clear()
	_rag = null                                                     # nowy szkielet: ragdoll i otoczka od nowa (leżący — bez pchnięcia)
	_char_name = char_name
	_grip_depth_offset = 0.0
	_sk = sk
	pin_stray_roots(sk)
	_prepare_materials(scene)
	_root3d.add_child(scene)
	_b.clear()
	for n in ["Hips", "Spine", "Spine1", "Spine2", "Neck", "Head", "LeftUpLeg", "LeftLeg", "LeftFoot", "RightUpLeg", "RightLeg", "RightFoot",
			"LeftShoulder", "LeftArm", "LeftForeArm", "LeftHand", "RightShoulder", "RightArm", "RightForeArm", "RightHand"]:
		_b[n] = _sk.find_bone(PRE + n)
	for n in ["LeftForeArmTwist", "RightForeArmTwist", "LeftArmTwist", "RightArmTwist"]:
		_b[n] = _sk.find_bone(PRE + n)                             # −1 w modelach bez kości skrętu
	_arm_hinge.clear()
	_leg_hinge.clear()
	_stand_foot.clear()
	_leg_toe.clear()
	var pelvis := Ragdoll.pelvis(_sk.get_bone_global_rest(_b["Hips"]).origin, _sk.get_bone_global_rest(_b["Spine1"]).origin,
			_sk.get_bone_global_rest(_b["LeftUpLeg"]).origin, _sk.get_bone_global_rest(_b["RightUpLeg"]).origin)
	for side in ["Left", "Right"]:
		_leg_len[side] = [_rest_dist(side + "UpLeg", side + "Leg"), _rest_dist(side + "Leg", side + "Foot")]
		var thigh := _sk.get_bone_global_rest(_b[side + "UpLeg"])
		var shin := _sk.get_bone_global_rest(_b[side + "Leg"])
		var foot := _sk.get_bone_global_rest(_b[side + "Foot"])
		var knee_axis := (shin.origin - thigh.origin).cross(foot.origin - shin.origin)
		if knee_axis.length() < 0.0001:
			knee_axis = Vector3.RIGHT.cross(foot.origin - thigh.origin)
		knee_axis = knee_axis.normalized()
		_leg_hinge[side] = [thigh.basis.orthonormalized().inverse() * knee_axis, shin.basis.orthonormalized().inverse() * knee_axis]
		var line := (foot.origin - thigh.origin).normalized()
		var front := line.cross(knee_axis).normalized()          # kolano od linii biodro–kostka (przód)
		_knee_rest[side] = [pelvis.inverse() * front, pelvis.inverse() * line]
		_foot_front[side] = foot.basis.orthonormalized().inverse() * front
		_foot_rel[side] = shin.basis.orthonormalized().inverse() * foot.basis.orthonormalized()
		_shin_ax[side] = (shin.basis.orthonormalized().inverse() * (foot.origin - shin.origin)).normalized()
		var length: float = _leg_len[side][0] + _leg_len[side][1]
		var outward := -1.0 if side == "Left" else 1.0
		var yaw := -outward * deg_to_rad(6.0)
		var centre := _sk.get_bone_global_rest(_b["Hips"]).origin.x
		# Stopy wysunięte pod kolana (+5,0 cm → pionowe golenie 1°–2° w profilu `aaa_02`!) i rozstaw ≥0,255 m (kontrakt `test_standing_legs`)
		var z_off := 0.036 if _char_name.begins_with("female") else 0.030
		var support := Vector3(centre + 0.050 - outward * 0.020 * length, foot.origin.y, thigh.origin.z + outward * z_off * length)
		_stand_foot[side] = Transform3D(Basis(Vector3.UP, yaw) * foot.basis.orthonormalized(), support)
		_leg_toe[side] = _sk.find_bone(PRE + side + "ToeBase")
		_arm_len[side] = [_rest_dist(side + "Arm", side + "ForeArm"), _rest_dist(side + "ForeArm", side + "Hand")]
		# oś zgięcia łokcia: w spoczynku ręka jest lekko ugięta — normalna tej płaszczyzny, zapisana w układach obu kości, mówi, w którą stronę zgina się łokieć
		var ga := _sk.get_bone_global_rest(_b[side + "Arm"])
		var gf := _sk.get_bone_global_rest(_b[side + "ForeArm"])
		var gh := _sk.get_bone_global_rest(_b[side + "Hand"])
		var hinge := (gf.origin - ga.origin).cross(gh.origin - gf.origin)
		if hinge.length() > 0.08 * float(_arm_len[side][0]) * float(_arm_len[side][1]):           # zgięcie w spoczynku ≥ ok. 5°
			hinge = hinge.normalized()
			_arm_hinge[side] = [ga.basis.orthonormalized().inverse() * hinge, gf.basis.orthonormalized().inverse() * hinge]
		_hand_rel[side] = gf.basis.orthonormalized().inverse() * gh.basis.orthonormalized()
	_stance.clear()
	_stride_c.clear()
	_posed = false
	_measure_hands(scene)
	_measure_fingers()
	_add_braid_spring()
	_add_gear_springs()
	_clips = CharClips.build(_sk, char_name, clips_raw)
	if _clips != null:
		_sk.get_parent().add_child(_clips)
	_clip_w = 0.0
	_origin_x = _sk.get_bone_global_rest(_b["Hips"]).origin.x
	_ankle_y = _sk.get_bone_global_rest(_b["RightFoot"]).origin.y
	_place_cameras()
	if _camn != null:
		_normal_clones(scene, true)
	_acc_head_inv = _sk.get_bone_global_rest(_b["Head"]).basis.orthonormalized().inverse() if _b.has("Head") and int(_b["Head"]) >= 0 else Basis.IDENTITY
	_acc_back_inv = _sk.get_bone_global_rest(_b["Spine2"]).basis.orthonormalized().inverse() if _b.has("Spine2") and int(_b["Spine2"]) >= 0 else Basis.IDENTITY
	_setup_face(scene)
	_rebuild_accessories()
	return true

## Mimika P2: indeksy 6 kluczy kształtu (ciało, brwi, rzęsy + kopie normalnych) oraz lokalne osie obrotu kości gałek ocznych (`eye_L`/`eye_R`).
func _setup_face(scene: Node) -> void:
	_face_meshes.clear()
	_eye_rest.clear()
	for n in scene.find_children("*", "MeshInstance3D", true, false):
		var mi := n as MeshInstance3D
		if mi.mesh == null or mi.get_blend_shape_count() <= 0:
			continue
		var idx := {}
		for k in ["blink", "scream", "pain", "squint", "breath", "brow_furrow"]:
			var bi := mi.find_blend_shape_by_name(k)
			if bi >= 0:
				idx[k] = bi
		if not idx.is_empty():
			_face_meshes.append([mi, idx])
	if _sk != null:
		for bn in ["eye_L", "eye_R"]:
			var bi := _sk.find_bone(bn)
			if bi < 0:
				continue
			var inv := _sk.get_bone_global_rest(bi).basis.orthonormalized().inverse()
			# układ szkieletu: +X przód, +Y góra, +Z prawo gracza; +yaw wokół +Y (w lewo), +pitch wokół +Z (w górę)
			_eye_rest[bn] = [bi, _sk.get_bone_rest(bi).basis.get_rotation_quaternion(), (inv * Vector3.UP).normalized(), (inv * Vector3.BACK).normalized()]
	_blink_cd = 2.6 + fmod(absf(float(life_seed) * 0.137), 2.1)
	_blink_t = -1.0
	_saccade_cd = 1.4 + fmod(absf(float(life_seed) * 0.271), 1.2)
	_eye_off = Vector2.ZERO
	_eye_cur = Vector2.ZERO

## Animacja twarzy i oczu (P2): naturalne mruganie, grymas bólu, krzyk, mrużenie przy celowaniu, oddech w wysiłku i spojrzenie za celem.
func _pose_face(delta: float, theta: float) -> void:
	if _face_meshes.is_empty() and _eye_rest.is_empty():
		return
	var dt := minf(delta, 0.1)
	if not face_override.is_empty():
		for entry in _face_meshes:
			var mi := entry[0] as MeshInstance3D
			if not is_instance_valid(mi):
				continue
			var idx: Dictionary = entry[1]
			for k in idx:
				mi.set_blend_shape_value(int(idx[k]), clampf(float(face_override.get(k, 0.0)), 0.0, 1.0))
		var oy := float(face_override.get("eye_yaw", 0.0))
		var op := float(face_override.get("eye_pitch", 0.0))
		for bn in _eye_rest:
			var e: Array = _eye_rest[bn]
			_sk.set_bone_pose_rotation(int(e[0]), (e[1] as Quaternion) * Quaternion(e[2] as Vector3, oy) * Quaternion(e[3] as Vector3, op))
		return
	# mruganie (co 2,6..4,9 s, deterministycznie z czasu i life_seed; wstrzymane w szczycie krzyku)
	var blink_target := 0.0
	if _blink_t >= 0.0:
		_blink_t += dt
		if _blink_t >= 0.15:
			_blink_t = -1.0
		else:
			blink_target = sin(PI * (_blink_t / 0.15))
	else:
		_blink_cd -= dt
		if _blink_cd <= 0.0 and scream_t < 0.35 and _down < 0.5:
			_blink_t = 0.0
			var h := absf(sin(float(life_seed) * 1.13 + _time * 2.37))
			_blink_cd = 2.6 + h * 2.3
	var hit_pain := smoothstep(0.42, 0.05, _hit_t) if _hit_t < 0.45 else 0.0
	var down_w := smoothstep(0.25, 0.85, _down)
	var scream_w := clampf(scream_t, 0.0, 1.0)
	var pain_target := clampf(maxf(hit_pain, down_w * 0.65), 0.0, 1.0)
	if dying > 0.25:
		blink_target = maxf(blink_target, smoothstep(0.25, 0.85, dying) * 0.92)
		pain_target = lerpf(pain_target, 0.35, smoothstep(0.35, 0.95, dying))
	elif down_w > 0.1:
		blink_target = maxf(blink_target, down_w * 0.45)
	var focus := clampf(maxf(_weld_w * 0.85, combat_w), 0.0, 1.0) * (1.0 - down_w) * (1.0 - scream_w * 0.8)
	var squint_target := focus * 0.42
	var brow_target := clampf(focus * 0.48 + hit_pain * 0.65 + (0.45 if push_strain else 0.0), 0.0, 1.0) * (1.0 - scream_w * 0.85)
	var breath_cycle := 0.5 + 0.5 * sin(_time * (4.6 if breath_w > 0.4 else 2.1) + float(life_seed) * 0.31)
	var breath_target := clampf((breath_w * 0.72 + down_w * 0.35) * breath_cycle, 0.0, 1.0) * (1.0 - scream_w)
	var goals := {"blink": blink_target, "scream": scream_w, "pain": pain_target, "squint": squint_target, "breath": breath_target, "brow_furrow": brow_target}
	for k in goals:
		var spd := 28.0 if k == "blink" else (18.0 if k in ["scream", "pain"] else 9.0)
		_face_w[k] = move_toward(float(_face_w[k]), float(goals[k]), dt * spd)
	for entry in _face_meshes:
		var mi := entry[0] as MeshInstance3D
		if not is_instance_valid(mi):
			continue
		var idx: Dictionary = entry[1]
		for k in idx:
			mi.set_blend_shape_value(int(idx[k]), float(_face_w[k]))
	# ruch gałek ocznych: podążanie za pionem celowania (+ pozostałe ~28% kąta po obrocie głowy) i drobne mikro-sakady
	if not _eye_rest.is_empty():
		_saccade_cd -= dt
		if _saccade_cd <= 0.0:
			var s1 := sin(float(life_seed) * 3.17 + _time * 4.91)
			var s2 := cos(float(life_seed) * 1.73 + _time * 3.29)
			_eye_off = Vector2(s1 * deg_to_rad(5.5), s2 * deg_to_rad(3.0)) * (1.0 - focus * 0.65)
			_saccade_cd = 1.2 + absf(s2) * 1.7
		var pitch_goal := clampf(theta * 0.28 + _eye_off.y, deg_to_rad(-16.0), deg_to_rad(16.0)) * (1.0 - down_w * 0.8)
		var yaw_goal := clampf(_eye_off.x, deg_to_rad(-12.0), deg_to_rad(12.0)) * (1.0 - down_w * 0.8)
		var eye_rate := 1.0 - exp(-dt * 14.0)
		_eye_cur = _eye_cur.lerp(Vector2(yaw_goal, pitch_goal), eye_rate)
		for bn in _eye_rest:
			var e: Array = _eye_rest[bn]
			_sk.set_bone_pose_rotation(int(e[0]), (e[1] as Quaternion) * Quaternion(e[2] as Vector3, _eye_cur.x) * Quaternion(e[3] as Vector3, _eye_cur.y))

## Sprężyna warkocza: łańcuch braid_1 → braid_3 (+ przedłużenie do końca pędzelka) goni pozę z modelu, grawitacja w dół, bezwładność
## w świecie — w biegu warkocz odchyla się do tyłu, przy zwrocie i lądowaniu się kołysze. Sztywność trzyma go przy plecach, bo
## sprężyny nie zderzają się z plecakiem. Model bez kości `braid_1` (mężczyźni, hazmat) — nic.
var _braid_sim: SpringBoneSimulator3D

func _add_braid_spring() -> void:
	_braid_sim = null
	if not braid_spring or _sk.find_bone(BRAID_ROOT) < 0 or _sk.find_bone(BRAID_END) < 0:
		return
	var sim := SpringBoneSimulator3D.new()
	sim.name = "BraidSpring"
	sim.set_setting_count(1)
	sim.set_root_bone_name(0, BRAID_ROOT)
	sim.set_end_bone_name(0, BRAID_END)
	sim.set_extend_end_bone(0, true)
	sim.set_end_bone_direction(0, SkeletonModifier3D.BONE_DIRECTION_FROM_PARENT)
	sim.set_end_bone_length(0, 0.1)
	sim.set_radius(0, 0.02)
	sim.set_stiffness(0, 1.3)                    # luźniej niż na początku (2,0): ruch warkocza w biegu i przy zwrocie przyciąga wzrok
	sim.set_drag(0, 0.35)
	sim.set_gravity(0, 1.0)
	sim.set_gravity_direction(0, Vector3.DOWN)
	sim.active = _on_screen
	_sk.add_child(sim)
	_braid_sim = sim

var _gear_sim: SpringBoneSimulator3D

## Sprężyny ekwipunku: każda kość `gear_*` to łańcuch z jednej kości przedłużony wzdłuż jej osi +Y (od zaczepu w dół elementu),
## goni pozę z bezwładnością w świecie — maska odchyla się w biegu i kołysze przy zwrocie i lądowaniu. Ciało zastępuje pionowa kapsuła
## na osi kości rodzica (biodra, klatka) o promieniu takim, że koniec łańcucha w spoczynku ledwie jej dotyka: element odchyla się na zewnątrz
## i na boki, ale nie wchodzi w tułów (bez niej maska wchodziła w udo na 7 cm). Każdy łańcuch zderza się tylko ze swoją kapsułą — torba
## na plecach i stetoskop na piersi leżą w innej odległości od osi. Model bez tych kości — nic.
func _add_gear_springs() -> void:
	_gear_sim = null
	if not gear_spring:
		return
	var found: Array = []
	for n: String in GEAR_SPRINGS:
		if _sk.find_bone(n) >= 0:
			found.append(n)
	if found.is_empty():
		return
	var sim := SpringBoneSimulator3D.new()
	sim.name = "GearSprings"
	sim.set_setting_count(found.size())
	for i in found.size():
		var conf: Array = GEAR_SPRINGS[found[i]]
		sim.set_root_bone_name(i, found[i])
		sim.set_end_bone_name(i, found[i])
		sim.set_extend_end_bone(i, true)
		sim.set_end_bone_direction(i, SkeletonModifier3D.BONE_DIRECTION_PLUS_Y)
		sim.set_end_bone_length(i, float(conf[3]))
		sim.set_stiffness(i, float(conf[0]))
		sim.set_drag(i, float(conf[1]))
		sim.set_gravity(i, float(conf[2]))
		sim.set_gravity_direction(i, Vector3.DOWN)
		var b := _sk.find_bone(found[i])
		var par := _sk.get_bone_parent(b)
		var end: Vector3 = (_sk.get_bone_global_rest(par).affine_inverse() * _sk.get_bone_global_rest(b)) * Vector3(0.0, float(conf[3]), 0.0)
		var cap := SpringBoneCollisionCapsule3D.new()
		cap.name = "Body_" + found[i]
		cap.set_bone_name(_sk.get_bone_name(par))
		cap.set_radius(maxf(0.02, Vector2(end.x, end.z).length() - GEAR_SPRING_R - GEAR_SPRING_GAP))
		cap.set_height(4.0 * float(conf[3]))
		cap.set_position_offset(Vector3(0.0, end.y, 0.0))
		sim.add_child(cap)
		sim.set_enable_all_child_collisions(i, false)
		sim.set_collision_count(i, 1)
		sim.set_collision_path(i, 0, NodePath(cap.name))
		sim.set_radius(i, GEAR_SPRING_R)
	sim.active = _on_screen
	_sk.add_child(sim)
	_gear_sim = sim

## Kamery (kolor i normalne) krążą wokół postaci o VIEW_YAW_DEG: widok 3/4 bez zmian w pozach IK i w broni.
func _place_cameras() -> void:
	var y := deg_to_rad(view_yaw)
	var centre := Vector3(_origin_x, CAM_Y, 0.0)
	var pos := centre + Vector3(sin(y), 0.0, cos(y)) * 6.0
	var xf := Transform3D(Basis(Vector3.UP, y), pos)
	_cam.transform = xf
	if _camn != null:
		_camn.transform = xf

## Wymiana broni (klucz z weapon_def: m83, p64, maczeta…). Brak modelu → karabin M-83.
## Broń w dłoniach: klucz i kod zamontowanych części (`fit`, parts.gd) — części z modelem są widoczne (gun_model.gd), a wylot pocisku
## i błysku liczy się z założonej lufy i tłumika.
func set_gun(key: String, fit := 0, notch := 0) -> void:
	if key == _gun_key and fit == _gun_fit and notch == _gun_notch and _gun != null:
		return
	var path := DIR + "gun_%s.glb" % key
	if not ResourceLoader.exists(path):
		key = DEFAULT_GUN
		path = DIR + "gun_%s.glb" % key
		fit = 0
		notch = 0
		if key == _gun_key and fit == _gun_fit and notch == _gun_notch and _gun != null:
			return
	if _gun != null:
		_clear_surface_overrides(_gun)
		_gun.queue_free()
	if _gun_n != null:
		_clear_surface_overrides(_gun_n)
		_gun_n.queue_free()
		_gun_n = null
	var ids := Parts.decode(key, fit)
	var base_muzzle: Vector3 = gun_info(key)["muzzle"]
	_gun = GunModel.build(key, ids, base_muzzle, notch % 16, notch / 16)
	_gun.visible = false                                     # do pierwszej pozy (update ustawia transformację i widoczność) — bez błysku w zerze świata
	_root3d.add_child(_gun)
	_gun_mats.clear()
	_tune_gun_materials(_gun, true)
	if _camn != null:                                        # kopia broni na warstwie 2 (osobny egzemplarz sceny, ta sama transformacja)
		_gun_n = GunModel.build(key, ids, base_muzzle, notch % 16, notch / 16)
		_gun_n.visible = false
		_root3d.add_child(_gun_n)
		for mi in _gun_n.find_children("*", "MeshInstance3D", true, false):
			(mi as MeshInstance3D).layers = 2
			(mi as MeshInstance3D).material_override = _normal_mat
	_gun_key = key
	_grip_depth_offset = 0.0
	_gun_fit = fit
	_gun_notch = notch
	_gun_info = info_with(key, ids)
	_hands = int(_gun_info["hands"])
	_gun_len = float(_gun_info["length"])
	_parts_pose = PartsPose.new()
	_parts_pose.bind(_gun)
	_parts_pose_n = null
	if _gun_n != null:
		_parts_pose_n = PartsPose.new()
		_parts_pose_n.bind(_gun_n)

## Narzędzie na plecach (BARRIER_FIX_PLAN.md B1): kilof nosi każdy, więc wisi ukosem na plecach, dopóki nie trafi do dłoni (cios kilofem).
## `key` = klucz modelu (weapon_def), "" — bez narzędzia (wrogi dwunożne, strzelnica).
func set_back_tool(key: String) -> void:
	if key == _tool_key:
		return
	for n in [_tool, _tool_n]:
		if n != null:
			_clear_surface_overrides(n)
			n.queue_free()
	_tool = null
	_tool_n = null
	_tool_key = key
	if key == "" or not ResourceLoader.exists(DIR + "gun_%s.glb" % key):
		_tool_key = ""
		return
	var muzzle: Vector3 = gun_info(key)["muzzle"]
	_tool = GunModel.build(key, [], muzzle)
	_tool.visible = false
	_root3d.add_child(_tool)
	_tune_gun_materials(_tool)
	if _camn != null:
		_tool_n = GunModel.build(key, [], muzzle)
		_tool_n.visible = false
		_root3d.add_child(_tool_n)
		for mi in _tool_n.find_children("*", "MeshInstance3D", true, false):
			(mi as MeshInstance3D).layers = 2
			(mi as MeshInstance3D).material_override = _normal_mat

## Kilof na plecach: trzonek ukosem od lewego biodra do prawego barku, obuch nad barkiem, ostrza płasko przy plecach (model: x wzdłuż trzonka,
## y wzdłuż ostrzy, z — grubość). Układ liczony z kości (biodra → szyja, bark → bark, stopa → palce), więc idzie za każdą pozą i klipem.
func _place_back_tool() -> void:
	if _tool == null:
		return
	var show := _gun_key != _tool_key
	_tool.visible = show
	if _tool_n != null:
		_tool_n.visible = show
	if not show:
		return
	var hips := _gp(_b["Hips"]).origin
	var up := (_gp(_b["Neck"]).origin - hips).normalized()
	var right := _gp(_b["RightArm"]).origin - _gp(_b["LeftArm"]).origin
	right = (right - up * right.dot(up)).normalized()
	var fwd := up.cross(right)
	var toe: int = _leg_toe.get("Right", -1)
	if toe >= 0 and fwd.dot(_gp(toe).origin - _gp(_b["RightFoot"]).origin) < 0.0:
		fwd = -fwd
	var dir := (up * 0.86 + right * 0.5).normalized()
	var z := -fwd
	var y := z.cross(dir).normalized()
	var head := _gp(_b["Neck"]).origin + up * 0.07 + right * 0.12 - fwd * BACK_TOOL_DEPTH     # obuch nad prawym barkiem, obok hełmu
	var xf := Transform3D(Basis(dir, y, dir.cross(y)), head - dir * 0.5)      # obuch modelu na x ≈ 0,5 m, trzonek w dół do lewego biodra
	_tool.transform = xf
	if _tool_n != null:
		_tool_n.transform = xf

## Materiały broni z GLB (albedo + normalne + ORM + opcjonalnie emisja): pełna metaliczność z tekstury — stal odbija „niebo odbić" warstwy graczy
## (view3d.gd, `_actor_reflection_sky`) i światła sceny; reszta modeli ma metaliczność wyzerowaną w shaderach. Emisja (cewki, kontrolki) wzmocniona
## dla bloomu.
func _tune_gun_materials(root: Node, track_surface := false) -> void:
	for n in root.find_children("*", "MeshInstance3D", true, false):
		var mi := n as MeshInstance3D
		if mi.mesh == null:
			continue
		for i in mi.mesh.get_surface_count():
			var m := mi.mesh.surface_get_material(i)
			if m is StandardMaterial3D:
				var sm: StandardMaterial3D = (m as StandardMaterial3D).duplicate() if track_surface else (m as StandardMaterial3D)
				sm.metallic = 1.0
				sm.metallic_specular = 0.5
				if sm.emission_enabled:
					sm.emission_energy_multiplier = 1.8
				if track_surface:
					mi.set_surface_override_material(i, sm)
					_gun_mats.append([sm, sm.roughness, sm.albedo_color, sm.metallic])
	if track_surface:
		_sync_gun_surface()

## Dane broni z `gun_<klucz>.json` w układzie Godota (x wzdłuż lufy, y w górę, z ku prawej stronie postaci), raz na sesję: rear = początek układu modelu,
## grip = środek chwytu (dłoń tylna), hold = spód łoża (dłoń przednia; hold_v = chwyt przedni pionowy), fore = stary punkt dłoni przedniej, muzzle = wylot.
## Dane broni z częściami `ids`: jak gun_info, ale wylot z założonej lufy i tłumika (GunModel.muzzle).
static func info_with(key: String, ids: Array) -> Dictionary:
	var o := gun_info(key)
	if ids.is_empty():
		return o
	o = o.duplicate()
	o["muzzle"] = GunModel.muzzle(o["muzzle"], ids)
	return o

static func gun_info(key: String) -> Dictionary:
	if _gun_infos.has(key):
		return _gun_infos[key]
	var o := {"rear": Vector3.ZERO, "fore": Vector3(0.4, 0.03, 0.0), "muzzle": Vector3(0.9, 0.08, 0.0), "hands": 2, "length": 1.2, "hold_v": false}
	var path := DIR + "gun_%s.json" % key
	if FileAccess.file_exists(path):
		var d: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(path))
		for k in ["rear", "fore", "muzzle", "grip", "hold", "trigger", "sight_rear", "sight_front"]:          # trigger — nasada języka spustu (strzelnica FPP, fp_rig.gd)
			if d.has(k):
				var a: Array = d[k]
				o[k] = Vector3(float(a[0]), float(a[2]), -float(a[1]))      # Blender (x, y, z) → Godot (x, z, −y)
		o["hands"] = int(d.get("hands", 2))
		o["length"] = float(d.get("length", 1.2))
		o["hold_v"] = bool(d.get("hold_v", false))
		if d.has("slide"):
			o["slide"] = float(d["slide"])                                 # skok zamka / suwadła (m)
		if d.has("sight_optic"):
			o["sight_optic"] = String(d["sight_optic"])                    # optyka na linii przyrządów: "dot" kolimator, "nv" noktowizor (strzelnica FPP)
	o["butt"] = (o["muzzle"] as Vector3).x - float(o["length"])        # stopka kolby wzdłuż lufy względem początku układu (info_with zmienia wylot, nie stopkę)
	if not o.has("grip"):                                         # stary plik bez punktów chwytu: przybliżenie z punktów nadgarstków
		o["grip"] = (o["rear"] as Vector3) + Vector3(0.0, 0.06, 0.0)
	if not o.has("hold"):
		o["hold"] = (o["fore"] as Vector3) + Vector3(0.0, 0.09, 0.0)
	_gun_infos[key] = o
	return o

func _rest_dist(a: String, b: String) -> float:
	return _sk.get_bone_global_rest(_sk.find_bone(PRE + a)).origin.distance_to(_sk.get_bone_global_rest(_sk.find_bone(PRE + b)).origin)

# ---------------------------------------------------------------- narzędzia kostne

func _gp(i: int) -> Transform3D:
	return _sk.get_bone_global_pose(i)

func _set_global_basis(i: int, gb: Basis) -> void:
	var p := _sk.get_bone_parent(i)
	var pb := _gp(p).basis if p >= 0 else Basis.IDENTITY
	_sk.set_bone_pose_rotation(i, (pb.inverse() * gb).orthonormalized().get_rotation_quaternion())

## Przesuwa kość o wektor w przestrzeni szkieletu (świata modelu). Osie lokalne kości Mixamo są obrócone (w biodrach „góra" to lokalne Z),
## więc przesunięcie w pozie trzeba przeliczyć przez bazę rodzica — samo dodanie wektora do lokalnej pozycji ruszało biodra w bok.
## Dodaje do bieżącej pozy (po `reset_bone_poses` to spoczynek, z klipem — poza klipu); wołać raz na kość w klatce.
func _move_global(i: int, delta: Vector3) -> void:
	var p := _sk.get_bone_parent(i)
	var pb := _gp(p).basis if p >= 0 else Basis.IDENTITY
	_sk.set_bone_pose_position(i, _sk.get_bone_pose_position(i) + pb.inverse() * delta)

## Obraca kość (i całe jej poddrzewo) wokół jej własnego początku o kąt wokół osi świata.
func _rot_world(i: int, axis: Vector3, ang: float) -> void:
	_set_global_basis(i, Basis(axis, ang) * _gp(i).basis)

## Kość i kieruje się na punkt target (jej dziecko child leży na osi kości).
func _point_bone(i: int, child: int, target: Vector3) -> void:
	var g := _gp(i)
	var from := (_gp(child).origin - g.origin).normalized()
	var to := (target - g.origin).normalized()
	if from.dot(to) > 0.99999:
		return
	_set_global_basis(i, Basis(Quaternion(from, to)) * g.basis)

## Dwukostkowe IK: staw środkowy tak, by koniec sięgał celu; pole = kierunek wygięcia (łokieć / kolano).
func _two_bone(a: int, m: int, e: int, la: float, lb: float, target: Vector3, pole: Vector3, hinge: Array = [], roll_weight := 0.0, max_ext := 0.999) -> void:
	var s := _gp(a).origin
	var d := target - s
	var dist := clampf(d.length(), absf(la - lb) + 0.001, (la + lb) * max_ext)
	var dn := d.normalized()
	var x := (la * la - lb * lb + dist * dist) / (2.0 * dist)
	var h := sqrt(maxf(la * la - x * x, 0.0))
	var pv := pole - dn * pole.dot(dn)
	pv = pv.normalized() if pv.length() > 0.0001 else Vector3.UP
	var mid := s + dn * x + pv * h
	var tip := s + dn * dist
	var bend := (mid - s).cross(tip - mid)
	var roll := roll_weight > 0.001 and not hinge.is_empty() and bend.length() > 0.02 * la * lb
	_point_bone(a, m, mid)
	if roll:
		_roll_to(a, (mid - s).normalized(), hinge[0], bend, roll_weight)
	_point_bone(m, e, tip)
	if roll:
		_roll_to(m, (tip - mid).normalized(), hinge[1], bend, roll_weight)

## IK ręki: jak `_two_bone`, ale ramię i przedramię są jeszcze obracane wokół własnej osi tak, żeby łokieć zginał się w swojej anatomicznej osi
## (z pozy spoczynkowej). Bez tego obrót wokół osi kości jest przypadkowy (najkrótszy łuk od poprzedniej pozy) i siatka łokcia łamie się w bok.
func _arm_ik(side: String, target: Vector3, pole: Vector3) -> void:
	var a: int = _b[side + "Arm"]
	var m: int = _b[side + "ForeArm"]
	var e: int = _b[side + "Hand"]
	var la: float = _arm_len[side][0]
	var lb: float = _arm_len[side][1]
	var s := _gp(a).origin
	var d := target - s
	var dist := clampf(d.length(), absf(la - lb) + 0.001, (la + lb) * 0.999)
	var dn := d.normalized()
	var x := (la * la - lb * lb + dist * dist) / (2.0 * dist)
	var h := sqrt(maxf(la * la - x * x, 0.0))
	var pv := pole - dn * pole.dot(dn)
	pv = pv.normalized() if pv.length() > 0.0001 else Vector3.UP
	var mid := s + dn * x + pv * h
	var tip := s + dn * dist
	var hl: Array = _arm_hinge.get(side, [])
	var bend := (mid - s).cross(tip - mid)
	var roll := not hl.is_empty() and bend.length() > 0.02 * la * lb
	_point_bone(a, m, mid)
	if roll:
		_roll_to(a, (mid - s).normalized(), hl[0], bend)
	_point_bone(m, e, tip)
	if roll:
		_roll_to(m, (tip - mid).normalized(), hl[1], bend)

## Chwyt wymaga zasięgu barku i łokcia prowadzącego przedramię ku palcom, zamiast wyginać nadgarstek do tyłu.
func _grip_shoulder(side: String, target: Vector3, pistol: bool) -> Array:
	var reach: float = float(_arm_len[side][0]) + float(_arm_len[side][1])
	var start := _gp(_b[side + "Arm"]).origin
	var stretch := target.distance_to(start) / reach
	var blend := 1.0 if pistol else smoothstep(0.80, 0.97, stretch)
	var follow := lerpf(0.22, PISTOL_CLAVICLE_FOLLOW, blend)
	var max_deg := lerpf(16.0, PISTOL_CLAVICLE_MAX, blend)
	var clavicle: int = _b[side + "Shoulder"]
	if clavicle < 0:
		return [start, follow, max_deg]
	var c := _gp(clavicle).origin
	var cur := start - c
	var to := target - c
	var axis := cur.cross(to)
	if cur.length() > 0.001 and to.length() > 0.001 and axis.length() > 0.0001:
		# wygładzenie przy celu blisko stawu albo prawie naprzeciw obojczyka (np. kucanie ze srut8, dot≈-0,99): bez niego `cur.cross(to)` obraca się o 180° między klatkami
		var safe := smoothstep(0.03, 0.08, to.length()) * smoothstep(-0.98, -0.78, cur.normalized().dot(to.normalized()))
		var ang := minf(cur.angle_to(to) * follow * safe, deg_to_rad(max_deg) * safe)
		if ang > 0.0001:
			start = c + Basis(axis.normalized(), ang) * cur
	return [start, follow, max_deg]

func _grip_arm(side: String, hand: Transform3D, pole: Vector3, pistol := false) -> void:
	var shoulder := _grip_shoulder(side, hand.origin, pistol)
	_reach_clavicle(side, hand.origin, shoulder[1], shoulder[2])
	_arm_ik(side, hand.origin, _grip_pole(side, hand, pole))

func _grip_pole(side: String, hand: Transform3D, pole: Vector3) -> Vector3:
	var s := _gp(_b[side + "Arm"]).origin
	var la: float = _arm_len[side][0]
	var lb: float = _arm_len[side][1]
	var d := hand.origin - s
	var dist := clampf(d.length(), absf(la - lb) + 0.001, (la + lb) * 0.999)
	var dn := d.normalized()
	var x := (la * la - lb * lb + dist * dist) / (2.0 * dist)
	var h := sqrt(maxf(la * la - x * x, 0.0))
	var forward := (hand.basis * (_hand[side]["fix"] as Basis).inverse()).x.normalized()
	var normal := (pole - dn * pole.dot(dn)).normalized()
	var best := -forward + dn * forward.dot(dn)
	if best.length() < 0.001:
		return pole
	best = best.normalized()
	var sp2 := _gp(_b["Spine2"]).origin
	var out_sgn := 1.0 if side == "Right" else -1.0
	# osłona żeber i kamizelki przy celowaniu poziomym (biegu/postoju) — skalowana do rzeczywistej szerokości barku,
	# żeby prawy łokieć i przedramię nie wpadały w kamizelkę taktyczną ani szelki (przy celowaniu stromo w górę łokieć idzie swobodnie)
	var rib_w := 1.0 - smoothstep(0.30, 0.65, forward.y)
	var sh_out := maxf(0.12, (s.z - sp2.z) * out_sgn)
	var min_out := (maxf(0.155, sh_out * 0.96) if side == "Right" else 0.072) * rib_w
	var out_vec := Vector3(0.0, 0.0, out_sgn)
	var out_plane := out_vec - dn * out_vec.dot(dn)
	if rib_w > 0.001 and out_plane.length() > 0.01:
		out_plane = out_plane.normalized()
		# gdy rzut bazowego kierunku `pole` na płaszczyznę ⊥ dn wpycha łokieć w klatkę (wąskie kobiece barki w biegu z bronią),
		# odchylamy bazowy wektor płynnie na zewnątrz ściany tułowia
		var base_clear: float = ((s + dn * x + normal * h).z - sp2.z) * out_sgn
		if base_clear < min_out:
			var max_clear: float = ((s + dn * x + out_plane * h).z - sp2.z) * out_sgn
			if max_clear > base_clear + 0.001:
				var need := clampf((min_out - base_clear) / (max_clear - base_clear), 0.0, 1.0)
				normal = normal.slerp(out_plane, need).normalized()
	var wrist_ang := func(t: float) -> float: return (dn * (dist - x) - normal.slerp(best, t) * h).angle_to(forward)
	var out_clear := func(t: float) -> float: return ((s + dn * x + normal.slerp(best, t) * h).z - sp2.z) * out_sgn
	# maks. t, przy którym łokieć zostaje poza żebrami (na wąskich kobiecych barkach w biegu łokieć potrafił wejść w klatkę)
	var t_wall := 1.0
	if rib_w > 0.001 and out_clear.call(0.0) >= min_out - 0.001 and out_clear.call(1.0) < min_out:
		var lo_w := 0.0
		var hi_w := 1.0
		for _jw in 8:
			var mid_w := (lo_w + hi_w) * 0.5
			if out_clear.call(mid_w) >= min_out:
				lo_w = mid_w
			else:
				hi_w = mid_w
		t_wall = lo_w
	# przy celowaniu poziomym prostujemy nadgarstek do ~54°; przy stromych kątach (góra/dół) łagodnie wracamy do 65°, żeby łokieć nie cofał się za głowę i nie przeskakiwał
	var limit := deg_to_rad(lerpf(54.0, 65.0, smoothstep(0.10, 0.58, absf(forward.y))))
	var w0: float = wrist_ang.call(0.0)
	if w0 <= limit:
		return normal
	# najmniejszy obrót łokcia ku `best`, przy którym przedramię mieści się w `limit` od dłoni (z blokadą ściany tułowia)
	for i in range(1, 9):
		var t := minf(float(i) / 8.0, t_wall)
		if wrist_ang.call(t) <= limit:
			var lo := maxf(0.0, float(i - 1) / 8.0)
			for _j in 6:
				var mid := (lo + t) * 0.5
				if wrist_ang.call(mid) <= limit:
					t = mid
				else:
					lo = mid
			return normal.slerp(best, t)
		if t >= t_wall:
			break
	# przy ścianie tułowia: przy celowaniu poziomym prawa ręka nie wchodzi w klatkę/kamizelkę (zgięcie nadgarstka domyka `_set_hand` ≤ 85°);
	# przejście między ścianą tułowia a otwartym kątem przy celowaniu stromo w górę jest w pełni gładkie (zero skoku `elbow_frame_step_m`)
	var hard := deg_to_rad(84.0)
	var wall_ramp := smoothstep(limit, limit + deg_to_rad(18.0), w0)
	var t_lim := t_wall * wall_ramp
	if t_wall < 1.0:
		if wrist_ang.call(t_wall) <= hard:
			return normal.slerp(best, t_lim)
		var wall_keep := smoothstep(0.14, 0.62, rib_w) if side == "Right" else 0.0
		var t_open := wall_ramp
		if wrist_ang.call(1.0) <= hard:
			var lo_h := t_wall
			var hi_h := 1.0
			for _jh in 7:
				var mid_h := (lo_h + hi_h) * 0.5
				if wrist_ang.call(mid_h) <= hard:
					hi_h = mid_h
				else:
					lo_h = mid_h
			t_open = lerpf(t_lim, hi_h, wall_ramp)
		return normal.slerp(best, lerpf(t_open, t_lim, wall_keep))
	return normal.slerp(best, wall_ramp)

## Obraca kość wokół jej osi tak, żeby kierunek `local_ref` (w układzie kości) wskazywał `want` (rzut na płaszczyznę prostopadłą do osi).
func _roll_to(i: int, axis: Vector3, local_ref: Vector3, want: Vector3, weight := 1.0) -> void:
	var g := _gp(i).basis
	var cur := g.orthonormalized() * local_ref
	cur -= axis * cur.dot(axis)
	want -= axis * want.dot(axis)
	if cur.length() < 0.01 or want.length() < 0.0001:
		return
	_set_global_basis(i, Basis(axis, cur.normalized().signed_angle_to(want.normalized(), axis) * weight) * g)

## Ustawia orientację dłoni (w przestrzeni szkieletu) i oddaje część skrętu nadgarstka przedramieniu — model nie ma kości skrętu, więc cały skręt
## w jednym stawie zwijał rękaw jak cukierek. w < 1 miesza orientację z tą, którą dłoń ma sama z siebie (przedłużenie przedramienia).
func _set_hand(side: String, gb: Basis, w := 1.0, share := 0.55) -> void:
	var f: int = _b[side + "ForeArm"]
	var hnd: int = _b[side + "Hand"]
	var gf := _gp(f).basis.orthonormalized()
	var follow: Basis = gf * (_hand_rel[side] as Basis)              # dłoń sztywno za przedramieniem, jak w spoczynku
	gb = gb.orthonormalized()
	if w < 1.0:
		gb = follow.slerp(gb, w)
	var axis := (_gp(hnd).origin - _gp(f).origin).normalized()
	# miękki limit nadgarstka: gdy łokieć nie może poprowadzić przedramienia bliżej palców (np. bieg z widmo1 w dół, twarzą w lewo — do 94°),
	# dłoń odchyla się o nadmiar wokół nadgarstka; wnętrze dłoni schodzi z chwytu najwyżej o kilka milimetrów
	var fingers := (gb * (_hand[side]["fix"] as Basis).inverse()).x.normalized()
	var flex := axis.angle_to(fingers)
	var bend_axis := fingers.cross(axis)
	if flex > deg_to_rad(WRIST_FLEX_MAX) and bend_axis.length() > 0.0001:
		gb = Basis(bend_axis.normalized(), flex - deg_to_rad(WRIST_FLEX_MAX)) * gb
	var q := (gb * follow.inverse()).get_rotation_quaternion()
	var tw := wrapf(2.0 * atan2(Vector3(q.x, q.y, q.z).dot(axis), q.w), -PI, PI)
	var elbow := clampf(tw * share, -1.5, 1.5)
	if _twist_on():                                               # z kośćmi skrętu łokieć bierze tylko nadmiar ponad dwa odcinki — resztę rozkłada `_apply_twist`
		var seg := deg_to_rad(TWIST_SEG_MAX)
		elbow = signf(tw) * maxf(0.0, absf(tw) - 2.0 * seg) if twist >= 1.0 else tw * share * (1.0 - twist)
	if elbow != 0.0:
		_set_global_basis(f, Basis(axis, elbow) * _gp(f).basis)
	_set_global_basis(hnd, gb)

func _twist_on() -> bool:
	return twist > 0.0 and int(_b.get("LeftForeArmTwist", -1)) >= 0 and int(_b.get("RightForeArmTwist", -1)) >= 0

## Skręt wokół osi Y kości (oś Mixamo wzdłuż kości) obrotu lokalnego `bone` względem spoczynku: w układzie rodzica (`in_parent`, obrót
## spoczynek → poza widziany z rodzica, np. pronacja dłoni wokół osi przedramienia) albo w układzie spoczynkowym samej kości.
func _bone_twist(bone: int, in_parent: bool) -> float:
	var r := _sk.get_bone_rest(bone).basis.get_rotation_quaternion()
	var p := _sk.get_bone_pose_rotation(bone)
	var q := p * r.inverse() if in_parent else r.inverse() * p
	return wrapf(2.0 * atan2(q.y, q.w), -PI, PI)

## Kości skrętu po ułożeniu całej pozy (klip, IK, dłonie): ForeArmTwist bierze część skrętu dłoni względem przedramienia, ArmTwist cofa część
## skrętu ramienia. Obie to liście — reszta szkieletu i chwyt broni bez zmian.
func _apply_twist() -> void:
	if not _twist_on():
		return
	for side in ["Left", "Right"]:
		var ft: int = _b[side + "ForeArmTwist"]
		_sk.set_bone_pose_rotation(ft, Quaternion(Vector3.UP, _bone_twist(_b[side + "Hand"], true) * TWIST_FOREARM * twist))
		var at: int = _b.get(side + "ArmTwist", -1)
		if at >= 0:
			_sk.set_bone_pose_rotation(at, Quaternion(Vector3.UP, -_bone_twist(_b[side + "Arm"], false) * TWIST_ARM * twist))

## Obojczyki wracają do pozy spoczynkowej: klipy z biblioteki cofają prawy bark o kilkanaście centymetrów (ręce zwisają tam swobodnie), a od barku
## liczymy położenie broni — karabin lądował przez to na środku piersi, pod brodą. Gdy ręce prowadzi IK, obojczykiem rusza tylko `_reach_clavicle`.
func _rest_clavicles() -> void:
	for side in ["Left", "Right"]:
		var c: int = _b[side + "Shoulder"]
		if c >= 0:
			_sk.set_bone_pose_rotation(c, _sk.get_bone_rest(c).basis.get_rotation_quaternion())

## Obojczyk podąża za ręką: bark przesuwa się ku celowi dłoni o ułamek `w` kąta (najwyżej `max_deg`). Wołać przed IK ręki.
func _reach_clavicle(side: String, target: Vector3, w: float, max_deg := 16.0) -> void:
	var c: int = _b[side + "Shoulder"]
	if c < 0:
		return
	var o := _gp(c).origin
	var cur_v := _gp(_b[side + "Arm"]).origin - o
	var to_v := target - o
	if cur_v.length() < 0.001 or to_v.length() < 0.001:
		return
	var cur := cur_v.normalized()
	var to := to_v.normalized()
	var axis := cur.cross(to)
	if axis.length() < 0.001:
		return
	var safe := smoothstep(0.03, 0.08, to_v.length()) * smoothstep(-0.98, -0.78, cur.dot(to))
	var ang := minf(cur.angle_to(to) * w * safe, deg_to_rad(max_deg) * safe)
	if ang > 0.0001:
		_rot_world(c, axis.normalized(), ang)

## Układ anatomiczny dłoni z siatki i kości palców modelu: zbiera wierzchołki całej dłoni WRAZ Z PALCAMI (`Hand` + 15 kości `Hand*1..3`,
## dzięki czemu długość dłoni `len` nie jest ucięta do śródręcza!). Gdy szkielet ma kości palców Mixamo, kierunek śródręcza `fwd` i płaszczyznę
## grzbietu `back` wyznacza anatomiczny trójkąt kości `(Hand → Middle1, Index1 − Pinky1)` bez przechyłu od kciuka (zero „połamanych nadgarstków”).
func _measure_hands(scene: Node) -> void:
	if _hand_cache.has(_char_name):
		_hand = _hand_cache[_char_name]
		return
	var out := {}
	for side in ["Left", "Right"]:
		var hb: int = _b[side + "Hand"]
		var rest := _sk.get_bone_global_rest(hb)
		var wrist := rest.origin
		var pts := PackedVector3Array()
		var hand_prefix: String = PRE + String(side) + "Hand"
		for n in scene.find_children("*", "MeshInstance3D", true, false):
			var mi := n as MeshInstance3D
			if mi.skin == null or mi.mesh == null or mi.layers == 2:
				continue
			var hand_binds := {}
			for j in mi.skin.get_bind_count():
				var bn := String(mi.skin.get_bind_name(j))
				if bn == "":
					var bi := mi.skin.get_bind_bone(j)
					if bi >= 0:
						bn = _sk.get_bone_name(bi)
				if bn == _sk.get_bone_name(hb) or bn.begins_with(hand_prefix):
					hand_binds[j] = true
			if hand_binds.is_empty():
				continue
			var xf := _xf_under(_sk, scene).affine_inverse() * _xf_under(mi, scene)
			for si in mi.mesh.get_surface_count():
				var arr := mi.mesh.surface_get_arrays(si)
				var vs: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
				if arr[Mesh.ARRAY_BONES] == null or vs.is_empty():
					continue
				var bs: PackedInt32Array = arr[Mesh.ARRAY_BONES]
				var ws: PackedFloat32Array = arr[Mesh.ARRAY_WEIGHTS]
				var per := bs.size() / vs.size()
				for v in vs.size():
					var wsum := 0.0
					for k in per:
						if hand_binds.has(bs[v * per + k]):
							wsum += ws[v * per + k]
					if wsum > 0.5:
						pts.append(xf * vs[v])
		var fwd := (wrist - _sk.get_bone_global_rest(_b[side + "ForeArm"]).origin).normalized()      # zapas: dłoń jako przedłużenie przedramienia
		var back := Vector3.UP
		var length := 0.18
		var thick := 0.03
		var i_m1 := _sk.find_bone(hand_prefix + "Middle1")
		var i_i1 := _sk.find_bone(hand_prefix + "Index1")
		var i_p1 := _sk.find_bone(hand_prefix + "Pinky1")
		var has_bone_frame := i_m1 >= 0 and i_i1 >= 0 and i_p1 >= 0
		if has_bone_frame:
			var m1 := _sk.get_bone_global_rest(i_m1).origin
			var i1 := _sk.get_bone_global_rest(i_i1).origin
			var p1 := _sk.get_bone_global_rest(i_p1).origin
			var bf := m1 - wrist
			var lat := i1 - p1
			if bf.length() > 0.01 and lat.length() > 0.01:
				fwd = bf.normalized()
				lat = (lat - fwd * lat.dot(fwd)).normalized()
				back = (fwd.cross(lat) if side == "Right" else lat.cross(fwd)).normalized()
				var th_chk := back.cross(fwd) if side == "Right" else fwd.cross(back)
				if th_chk.dot(lat) < 0.0:
					back = -back
			else:
				has_bone_frame = false
		if pts.size() >= 12:
			var c := Vector3.ZERO
			for q in pts:
				c += q
			c /= float(pts.size())
			if not has_bone_frame:
				var thin := _thin_axis(pts, c)
				var f := (c - wrist) - thin * (c - wrist).dot(thin)
				if f.length() > 0.01:
					fwd = f.normalized()
					back = thin
			var lo := 0.0
			var hi := 0.0
			length = 0.0
			for q in pts:
				length = maxf(length, (q - wrist).dot(fwd))
				var db := (q - c).dot(back)
				lo = minf(lo, db)
				hi = maxf(hi, db)
			thick = clampf((hi - lo) * 0.30, 0.015, 0.034)
		back = (back - fwd * back.dot(fwd)).normalized()
		if not has_bone_frame:
			var thumb := back.cross(fwd) if side == "Right" else fwd.cross(back)
			if thumb.x < 0.0:
				back = -back
		out[side] = {"fix": Basis(fwd, back, fwd.cross(back)).inverse() * rest.basis.orthonormalized(), "len": length, "thick": thick, "n": pts.size(), "f": fwd, "b": back}
	_hand_cache[_char_name] = out
	_hand = out

## Kości palców (modele MPFB/Meshy mają po trzy człony na palec i kciuk): 4 palce zginają się ku wnętrzu dłoni (`-back`),
## a kciuk w naturalnym przeciwstawieniu — w skos przez dłoń ku palcom (`-back` + `-lat`), zamiast kłaść się płasko w bok.
func _measure_fingers() -> void:
	_fing.clear()
	for side in ["Left", "Right"]:
		var list: Array = []
		if _hand.has(side):
			var fwd: Vector3 = _hand[side]["f"]
			var back: Vector3 = _hand[side]["b"]
			var lat := (back.cross(fwd) if side == "Right" else fwd.cross(back)).normalized()
			var i_i1 := _sk.find_bone(PRE + side + "HandIndex1")
			var i_p1 := _sk.find_bone(PRE + side + "HandPinky1")
			if i_i1 >= 0 and i_p1 >= 0:
				var lv := _sk.get_bone_global_rest(i_i1).origin - _sk.get_bone_global_rest(i_p1).origin
				lv = lv - fwd * lv.dot(fwd)
				if lv.length() > 0.01:
					lat = lv.normalized()
			var names_all := FINGERS + ["Thumb"]
			for fi in names_all.size():
				var f: String = names_all[fi]
				var prev := -1
				for seg in [1, 2, 3]:
					var i := _sk.find_bone(PRE + side + "Hand" + f + str(seg))
					if i < 0:
						break
					var g := _sk.get_bone_global_rest(i)
					var nxt := _sk.find_bone(PRE + side + "Hand" + f + str(seg + 1))
					var dir := Vector3.ZERO
					if nxt >= 0:
						dir = _sk.get_bone_global_rest(nxt).origin - g.origin
					elif prev >= 0:
						dir = g.origin - _sk.get_bone_global_rest(prev).origin       # człon końcowy: kierunek jak poprzedni
					var ax := dir.cross((-back * 0.65 - lat * 0.76).normalized()) if f == "Thumb" else back.cross(fwd)
					if dir.length() < 0.001 or ax.length() < 0.0001:
						prev = i
						continue
					var axb := (g.basis.orthonormalized().inverse() * ax.normalized()).normalized()
					list.append([i, _sk.get_bone_rest(i).basis.get_rotation_quaternion(), axb, seg, f == "Thumb", f == "Index", fi])
					prev = i
		_fing[side] = list

## Zgięcie palców wg `_curl`: 4 palce zginają się harmonijnie razem (bez rozrywania sąsiednich krawędzi rękawic), kciuk w przeciwstawieniu;
## przy chwycie broni palnej prawy palec wskazujący sięga głębiej do kabłąka spustu (Index1 ≈ 53° > 50°, Index2/3 otwarte na język spustowy).
func _apply_fingers() -> void:
	const CASCADE := [
		[0.98, 0.96, 0.94], # Index (chwyt łoża / broni białej)
		[1.00, 1.00, 1.00], # Middle
		[1.01, 1.02, 1.01], # Ring
		[1.02, 1.03, 1.02], # Pinky
		[1.00, 1.00, 1.00], # Thumb
	]
	const TRIGGER_DEG := [68.0, 82.0, 56.0]
	var firearm := _armed_now and _gun_key != "maczeta" and _gun_key != "kilof" and reload_t < 0.0
	for side in _fing:
		var k: float = clampf(float(_curl.get(side, CURL_RELAX)), 0.0, 1.0)
		for e in _fing[side]:
			var seg_i: int = int(e[3]) - 1
			var fi: int = int(e[6])
			var deg: float
			if firearm and side == "Right" and bool(e[5]) and k > 0.85:
				deg = float(TRIGGER_DEG[seg_i])
			else:
				deg = (THUMB_CURL if bool(e[4]) else FINGER_CURL)[seg_i] * float(CASCADE[fi][seg_i])
			_sk.set_bone_pose_rotation(int(e[0]), (e[1] as Quaternion) * Quaternion(e[2] as Vector3, deg_to_rad(deg) * (k * 0.12 if side == "Right" and bool(e[5]) and reload_t >= 0.0 else k)))

## Transformacja węzła względem przodka `top` (bez drzewa sceny — model bywa mierzony, zanim do niego trafi).
static func _xf_under(n: Node, top: Node) -> Transform3D:
	var xf := Transform3D.IDENTITY
	while n != null and n != top:
		if n is Node3D:
			xf = (n as Node3D).transform * xf
		n = n.get_parent()
	return xf

## Najcieńszy wymiar chmury punktów (oś o najmniejszej wariancji): dwie największe osie metodą potęgową, trzecia z iloczynu wektorowego.
static func _thin_axis(pts: PackedVector3Array, c: Vector3) -> Vector3:
	var r0 := Vector3.ZERO
	var r1 := Vector3.ZERO
	var r2 := Vector3.ZERO
	for q in pts:
		var d := q - c
		r0 += d * d.x
		r1 += d * d.y
		r2 += d * d.z
	var v1 := Vector3(0.6, 0.5, 0.62).normalized()
	for i in 48:
		v1 = Vector3(r0.dot(v1), r1.dot(v1), r2.dot(v1)).normalized()
	var l1 := v1.dot(Vector3(r0.dot(v1), r1.dot(v1), r2.dot(v1)))
	var v2 := v1.cross(Vector3(0.3, -0.8, 0.52)).normalized()
	for i in 48:
		v2 = Vector3(r0.dot(v2), r1.dot(v2), r2.dot(v2)) - v1 * (l1 * v1.dot(v2))
		v2 = (v2 - v1 * v2.dot(v1)).normalized()
	return v1.cross(v2).normalized()

## Cel dłoni (orientacja kości i pozycja nadgarstka w przestrzeni szkieletu), gdy środek dłoni ma leżeć w punkcie `point` broni: `f` = kierunek palców,
## `back` = strona grzbietu dłoni (oba w układzie broni), `off` = odstęp wnętrza dłoni od punktu (pół grubości tego, co trzyma).
func _hand_target(side: String, gx: Transform3D, point: Vector3, f: Vector3, back: Vector3, off: float) -> Transform3D:
	var hd: Dictionary = _hand[side]
	var fw := (gx.basis * f).normalized()
	var bw := gx.basis * back
	bw = (bw - fw * bw.dot(fw)).normalized()
	return Transform3D(Basis(fw, bw, fw.cross(bw)) * (hd["fix"] as Basis), gx * point - fw * (float(hd["len"]) * PALM_AT) + bw * (float(hd["thick"]) + off))

## Kierunek palców dłoni na chwycie / rękojeści w układzie broni (kąt `wrist` z WEAPON_POSE).
static func _wrist_dir(wp: Dictionary) -> Vector3:
	var a := deg_to_rad(float(wp.get("wrist", 12.0)))
	return Vector3(cos(a), sin(a), 0.0)

## Cel dłoni przedniej w chwycie: pod łożem, na chwycie pionowym albo wokół dłoni trzymającej pistolet.
func _left_hold(gx: Transform3D, info: Dictionary, wp: Dictionary) -> Transform3D:
	if String(wp.get("reload", "")) == "pistol":
		# P1-6: Chwyt „thumbs-forward” P-64 wysoko na rękojeści, lewa dłoń ciasno owija palce prawej bez prześwitów powietrza i bez opadania poniżej magazynka!
		var point := (info["grip"] as Vector3) + Vector3(0.014, float(wp.get("grip_dy", 0.0)) - 0.002, 0.0)
		return _hand_target("Left", gx, point, _wrist_dir(wp), Vector3.FORWARD, 0.018)
	if bool(info.get("hold_v", false)):
		return _hand_target("Left", gx, info["hold"], _wrist_dir(wp), Vector3.FORWARD, GRIP_HALF)
	var hold_pt: Vector3 = info["hold"] as Vector3
	if String(wp.get("reload", "")) == "mag":
		# R12 P1-3: Lewa dłoń centralnie na drewnianym dolnym łożu AK-74 (x≈0,24 m — 6+ cm za blokiem gazowym i gołą lufą, czysto nad magazynkiem!)
		hold_pt += Vector3(-0.088, -0.006, 0.0)
		return _hand_target("Left", gx, hold_pt, Vector3(0.08, 0.48, 0.87).normalized(), Vector3.DOWN, 0.0)
	return _hand_target("Left", gx, hold_pt, Vector3(0.42, 0.22, 0.88), Vector3.DOWN, 0.0)

## Początek układu broni dla barków sr / sl: na promieniu `radial` od prawego barku wzdłuż kierunku `hd`, opuszczony o `perp`; broń trzymana oburącz jest
## wsuwana ku ciału, dopóki dłoń przednia nie sięga swojego chwytu. Wspólne dla pozy (barki z animacji) i punktów celowania rozgrywki (barki nominalne).
## cam: strona kamery (+1 / −1, `_cam_c`) — celując w dół broń wysuwa się ku niej, żeby nie schować się za tułowiem.
func _gun_origin(sr: Vector3, sl: Vector3, hd: float, gun_b: Basis, radial: float, perp: float, info: Dictionary, wp: Dictionary, two: bool, cam := 1.0) -> Vector3:
	var reach_l: float = (float(_arm_len["Left"][0]) + float(_arm_len["Left"][1])) * 0.97
	var is_mag := String(wp.get("reload", "")) == "mag"
	var is_fem := _char_name.begins_with("female")
	if bool(wp.get("shoulder", false)):
		# Q6 + R11: w poziomym celowaniu karabinkiem (`mag`) kolba w dołku barkowym; strzelba `srut8` zachowuje bazowe SHOULDER_PERP (0 błędów `srut8 sweep`!)
		radial = maxf(radial, -float(info.get("butt", (info["muzzle"] as Vector3).x - float(info["length"]))) + SHOULDER_POCKET)
		var perp_steep := SHOULDER_PERP - (0.010 if is_fem else 0.0)
		if is_mag:
			var horiz := 1.0 - smoothstep(0.18, 0.58, absf(sin(hd)))
			perp = lerpf(perp_steep, 0.024, horiz)
		else:
			perp = perp_steep
	var side_z := float(wp.get("side", -0.13))
	if bool(wp.get("shoulder", false)):
		# R11 P1-5: węższe barki kobiet wymagają mniejszego odsunięcia do środka dla karabinków `mag`, żeby kolba leżała w dołku barkowym zamiast wbijać się w szyję!
		if is_fem and is_mag:
			side_z = -0.056
		# gładkie zejście kolby ku osi ciała przy stromym celowaniu w górę lub w dół (zero skoku `elbow_frame_step_m` w sweepie!)
		side_z = lerpf(side_z, -0.13, smoothstep(0.18, 0.80, absf(sin(hd))))
	# celowanie w dół: broń wysuwa się ku kamerze, żeby nie chować się za tułowiem (z=+ to bliższa strona)
	# celowanie w górę: broń odsuwa się od barku, żeby ręce nie zasłaniały twarzy
	var at := func(rad: float) -> Vector3:
		return sr + Vector3(cos(hd), sin(hd), 0.0) * (rad + UP_REACH * maxf(0.0, sin(hd))) - Vector3(-sin(hd), cos(hd), 0.0) * perp \
				+ Vector3(0.0, 0.0, side_z + 0.28 * maxf(0.0, -sin(hd)))
	var fits := func(rad: float) -> bool:
		var gx := Transform3D(gun_b, at.call(rad))
		var reach: Vector3
		if String(wp.get("reload", "")) == "pistol":
			# Zachowujemy dotychczasowy punkt zasięgu broni: zmiana wizualnego chwytu nie przesuwa toru pocisku
			# ani nie wysuwa pistoletu poza zasięg prawej ręki.
			reach = _hand_target("Left", gx, (info["grip"] as Vector3) + Vector3(-0.01, -0.105, 0.0), Vector3(0.42, 0.22, 0.88), Vector3.DOWN, 0.0).origin
		else:
			reach = _left_hold(gx, info, wp).origin
		return reach.distance_to(sl) <= reach_l
	if two and not fits.call(radial):
		# lewa dłoń nie sięga: broń cofa się ku barkowi co 3,5 cm (najwyżej 7 kroków), potem połowienie ostatniego kroku — bez tego broń
		# i ręce skakały o cały krok, gdy kąt celowania przechodził przez próg (np. kucanie przy 5° i −15°)
		var lo := radial
		for k in 7:
			lo -= 0.035
			if fits.call(lo):
				var hi := lo + 0.035
				for j in 6:
					var mid := (lo + hi) * 0.5
					if fits.call(mid):
						lo = mid
					else:
						hi = mid
				break
		radial = lo
	var rear: Vector3 = at.call(radial)
	rear.z += 0.28 * maxf(0.0, -sin(hd)) * (cam - 1.0)        # ku kamerze po drugiej stronie dopiero na końcu: wsunięcie broni nie zależy od strony, więc wylot w obie strony jest lustrzany
	return rear

## Pochylenie jednej kości kręgosłupa za celowaniem (rad): stały ułamek kąta, a w górę jeszcze odchylenie do tyłu.
static func _spine_pitch(theta: float) -> float:
	return theta * SPINE_AIM + theta * SPINE_AIM_UP * maxf(0.0, sin(theta))

## Kąt celowania w górę od poziomu (rad) z kierunku na ekranie (y w dół); lustro załatwia odbicie postaci.
static func _aim_theta(aim: Vector2) -> float:
	var ax := absf(aim.x)
	var theta := atan2(-aim.y, maxf(ax, 0.0001))
	if ax < 0.05:
		theta = PI * 0.5 * signf(-aim.y)
	return clampf(theta, deg_to_rad(-80.0), deg_to_rad(85.0))

## Punkty postawy do pozy nominalnej: biodra, trzy kości kręgosłupa i oba barki tam, gdzie stawia je klip postoju / kucania tego modelu (chwila 0,
## bez nakładek z kodu), a bez klipów — w pozie spoczynkowej. Liczone raz na model i postawę; poza szkieletu po pomiarze wraca na miejsce.
func _stance_pts(crouching: bool) -> Dictionary:
	if _stance.has(crouching):
		return _stance[crouching]
	var st := "crouch" if crouching else "idle"
	var clip := _clips != null and clips_on and CharClips.enabled and CharClips.has(st)
	if clip and not _posed:
		clip = false                                              # przed pierwszą klatką drzewo klipów jeszcze nie liczy — tymczasem poza spoczynkowa (bez zapamiętania)
	var keep: Array = []
	if clip:
		for i in _sk.get_bone_count():
			keep.append([_sk.get_bone_pose_position(i), _sk.get_bone_pose_rotation(i)])
		_sk.reset_bone_poses()
		CharClips.drive(_clips, {st: 1.0}, 0.0, 0.0, {})
		_rest_clavicles()
	var o := {"clip": clip, "S": []}
	for n in ["Hips", "Spine", "Spine1", "Spine2", "RightArm", "LeftArm"]:
		var q := _gp(_b[n]).origin if clip else _sk.get_bone_global_rest(_b[n]).origin
		if n.begins_with("Spine"):
			(o["S"] as Array).append(q)
		else:
			o[n] = q
	if clip:
		for i in _sk.get_bone_count():
			_sk.set_bone_pose_position(i, keep[i][0])
			_sk.set_bone_pose_rotation(i, keep[i][1])
	if clip or _posed or _clips == null:
		_stance[crouching] = o
	return o

## Barki (prawy, lewy) w pozie nominalnej: sama postawa (stoi / kuca), pochylenie od broni i celowanie tułowiem — bez kroku, kołysania, odrzutu,
## trafień i lądowań. Te same obroty co w `_pose_body`, policzone na punktach postawy (`_stance_pts`).
## cam: znak zwrotu tułowia ku kamerze (`_cam_c`); rozgrywka liczy zawsze z +1.
func _nominal_shoulders(theta: float, crouching: bool, wp: Dictionary, cam := 1.0) -> Array:
	var sp := _stance_pts(crouching)
	var clip := bool(sp["clip"])
	var st := "crouch" if crouching else "idle"
	# z klipem pochylenie i przysiad niesie klip (z kodu zostaje `drop` z tabeli klipów), bez klipu — poza z kodu
	var lean := deg_to_rad((0.0 if clip else (6.0 if crouching else 4.0)) + float(wp.get("lean", 0.0)))
	var drop := CharClips.param(st, "drop", 0.0) if clip else (CROUCH_DROP if crouching else 0.0)
	var h: Vector3 = sp["Hips"]
	var ss: Array = sp["S"]
	var p: Array = [ss[0], ss[1], ss[2], sp["RightArm"], sp["LeftArm"]]
	var tilt := Basis(Vector3.BACK, -lean)
	for i in 5:
		p[i] = h + Vector3(0.0, -drop, 0.0) + tilt * ((p[i] as Vector3) - h)
	var yaw_w := [0.40, 0.35, 0.25]
	for j in 3:
		var yj := Basis(Vector3.UP, deg_to_rad(BODY_YAW * float(yaw_w[j])) * cam)
		for i in range(j + 1, 5):
			p[i] = (p[j] as Vector3) + yj * ((p[i] as Vector3) - (p[j] as Vector3))
	var pitch := Basis(Vector3.BACK, _spine_pitch(theta) + lean * 0.12)
	for j in 3:
		for i in range(j + 1, 5):
			p[i] = (p[j] as Vector3) + pitch * ((p[i] as Vector3) - (p[j] as Vector3))
	return [p[3], p[4]]

## Punkty celowania dla ROZGRYWKI: [chwyt, wylot lufy] w pikselach świata względem stóp, dla kierunku celowania `aim` (y w dół), strony `side` (±1),
## postawy i broni `gun_key`. Liczone z pozy nominalnej, więc nie zależą od klatki animacji: bieg, odrzut, trafienie, przeładowanie ani obrót modelu
## nie przesuwają toru pocisków, a każdy peer dostaje ten sam wynik dla tego samego stanu. Strona jest od razu docelowa — obrót modelu
## (TURN_TIME) jest samym widokiem. Do efektów (błysk, wiązka) służą `muzzle_px` / `grip_px`.
func aim_points(aim: Vector2, side: float, crouching: bool, gun_key: String, fit := 0) -> Array:
	if not ResourceLoader.exists(DIR + "gun_%s.glb" % gun_key):
		gun_key = DEFAULT_GUN
		fit = 0
	var info := info_with(gun_key, Parts.decode(gun_key, fit))
	var wp: Dictionary = WEAPON_POSE.get(gun_key, {})
	var theta := _aim_theta(aim)
	var sh := _nominal_shoulders(theta, crouching, wp)
	var gun_b := Basis(Vector3.BACK, theta)
	var two := int(info["hands"]) == 2 or String(wp.get("reload", "")) == "pistol"
	var rear := _gun_origin(sh[0], sh[1], theta, gun_b, float(wp.get("radial", 0.30)), float(wp.get("perp", 0.11)), info, wp, two, -1.0 if side < 0.0 else 1.0)
	var fl := -1.0 if side < 0.0 else 1.0
	return [_to_px_side(rear, fl), _to_px_side(Transform3D(gun_b, rear) * (info["muzzle"] as Vector3), fl)]

# ---------------------------------------------------------------- klatka

## Strzał broni postaci (weapon_view `_on_shot`, przed klatką widoku): w najbliższym `update` obrót modelu przy zwrocie kończy się od razu,
## żeby błysk i smuga z widocznej lufy (`muzzle_px`) wyszły tam, skąd leci pocisk (z pozy nominalnej po stronie patrzenia).
func shot_fired() -> void:
	_snap_turn = true
	_acc_turn_t = -1.0                                            # A4: wybieg tułowia po zwrocie nie odciąga broni od linii strzału
	_acc_turning = false

## Zwrot na postoju (ANIM_QUALITY_PLAN.md A3a): model obraca się o 180° w TURN_TIME (`model_yaw`), a stopy w tym czasie stoją w świecie
## w miejscu z chwili zwrotu (piętą / palcami obracają się z ciałem) — bez tego sunęły razem z modelem o ok. 8 px. Po obrocie stopy wracają
## do pozy postoju krokiem w miejscu: najpierw ta dalej od swojej pozy, potem druga (TURN_STEP_T, uniesienie TURN_LIFT). Strzał kończy
## obrót od razu (`shot_fired`), więc kroki zaczynają się wtedy od razu. Zwrot w biegu zostaje przy fazie kroku (stopy z klipu biegu).
## Mocap 100STYLE (TR1) ma tylko nawroty w marszu (1,1–1,7 s, 0,65 m drogi): ściśnięty do 0,16 s bez drogi ślizgał stopy o 8–14 px.
func _turn_step(delta: float, anim: String, speed: float, flipped: bool) -> void:
	var standing := anim == "idle" and speed < 10.0 and _posed and delta < 0.1 and _down < 0.01 and _grab_w < 0.01 and not _climbing() \
			and climb_t < 0.0 and work == 0.0
	if flipped and standing:
		_turn_on = true
		_turn_tail = 0.0
		_turn_w = 1.0
		var far := -1.0
		for side in _foot_tgt:
			var p: Vector3 = _foot_tgt[side]
			_turn_feet[side] = Vector3(p.x * cos(model_yaw) + p.z * sin(model_yaw), p.y, -p.x * sin(model_yaw) + p.z * cos(model_yaw))
			var held := _turn_held(side, model_yaw + (PI if px_flip < 0.0 else -PI))
			var d := held.distance_to(p)
			if d > far:
				far = d
				_turn_first = side
	elif flipped:
		_turn_on = false
	if not _turn_on:
		_turn_w = 0.0
		return
	if not standing:
		_turn_w = move_toward(_turn_w, 0.0, delta / 0.08)          # ruszył albo kucnął w trakcie zwrotu: stopy płynnie do pozy stanu
		if _turn_w <= 0.0:
			_turn_on = false
		return
	if absf(_face - px_flip) < 0.001:
		_turn_tail += delta
		if _turn_tail >= TURN_STEP_T * 2.0:
			_turn_on = false
			_turn_w = 0.0

## Stopa zwrotu w osi szkieletu przy obrocie `yaw`: punkt w świecie z chwili zwrotu.
func _turn_held(side: String, yaw: float) -> Vector3:
	var w: Vector3 = _turn_feet[side]
	return Vector3(w.x * cos(yaw) - w.z * sin(yaw), w.y, w.x * sin(yaw) + w.z * cos(yaw))

## Cel stopy w trakcie zwrotu: przytrzymana w świecie, potem krok do celu stanu `target` (pierwsza stopa w pierwszej połowie dostawiania).
func _turn_foot(side: String, target: Vector3) -> Vector3:
	if not _turn_on or _turn_w <= 0.0 or not _turn_feet.has(side):
		return target
	var held := _turn_held(side, model_yaw)
	held.y = target.y
	var t0 := 0.0 if side == _turn_first else TURN_STEP_T
	var u := clampf((_turn_tail - t0) / TURN_STEP_T, 0.0, 1.0)
	var p := held.lerp(target, smoothstep(0.0, 1.0, u))
	if u > 0.0 and u < 1.0:
		p.y += TURN_LIFT * sin(PI * u) * minf(held.distance_to(target) / 0.08, 1.0)
	return target.lerp(p, _turn_w)

## anim: idle | run | jump | fall | crouch | crouch_walk | revive | push | work | down. „revive" to klęk z pracą rąk (ranny, zwłoki, sejf,
## apteczka…), „work" — praca rąk na stojąco (barykada, stempel, taśma w ścianie, drezyna). aim: kierunek celowania na ekranie (y w dół).
## speed: |prędkość pozioma| w px/s (tempo kroku). armed=false chowa broń (leżenie).
func update(delta: float, anim: String, facing: float, aim: Vector2, speed := 0.0, armed := true, tint := Color.WHITE) -> void:
	if not ready_ok:
		return
	_time += delta
	_pose_dt = delta
	_armed_now = armed
	_sprite.flip_h = facing < 0.0
	var flip_was := px_flip
	px_flip = -1.0 if _sprite.flip_h else 1.0
	# blokada stopy przy zatrzymaniu (`_plant_foot`): droga postaci w osi szkieletu, dostawianie, zwrot kasuje blokadę
	_anim_key = anim
	_v_skel = (-1.0 if back_run else 1.0) * speed / WP_PER_M
	_travel += _v_skel * delta
	# hamowanie: postać jeszcze w stanie kroku, ale zwalnia ku zatrzymaniu (gra hamuje z 95 px/s w ok. 4 klatki) — krok klipu nie nadąża
	_braking = (anim == "run" or anim == "crouch_walk") and speed < _speed_was - 0.1 and speed < PLANT_BRAKE_V
	_accent_motion(delta, anim, speed)
	_ride_lean = move_toward(_ride_lean, ride_lean, RIDE_LEAN_RATE * delta) if delta < 0.1 else ride_lean
	_start_stop_motion(delta, anim, speed)
	_speed_was = speed
	for side in _plant_u:
		if px_flip != flip_was or delta >= 0.1:
			_plant[side] = NAN
			_plant_u[side] = -1.0
		elif float(_plant_u[side]) >= 0.0:
			_plant_u[side] = float(_plant_u[side]) + delta / PLANT_STEP_T
			if float(_plant_u[side]) >= 1.0:
				_plant[side] = NAN
				_plant_u[side] = -1.0
	# obrót zamiast lustra: zwrot dochodzi do kierunku patrzenia w TURN_TIME (sinus: rusza i hamuje łagodnie), przez pozę przodem do kamery;
	# strzał w trakcie zwrotu kończy obrót od razu — widoczna lufa w klatce strzału na linii pocisku (ANIM_QUALITY_PLAN.md A3a)
	if _snap_turn:
		_snap_turn = false
		_face = px_flip
	_rag_start(anim, delta)
	var face_to := px_flip * _down_turn
	_face = move_toward(_face, face_to, delta * 2.0 / (DOWN_TURN_T if anim == "down" else TURN_TIME)) if _posed and delta < 0.1 else face_to
	if is_finite(drag_turn):
		_face = drag_turn
		_drag_turned = true
	elif _drag_turned:                                            # puszczony: leży dalej tak, jak go puścił
		_drag_turned = false
		_face = signf(_face)
		_down_turn = _face * px_flip
	_turn_step(delta, anim, speed, px_flip != flip_was)
	if absf(_face - px_flip) > 0.001:
		_acc_turning = true
		_acc_turn_t = -1.0
	elif _acc_turning:
		_acc_turning = false
		_acc_turn_t = 0.0                                         # A4: obrót modelu skończony — tułów biegnie dalej i wraca
	elif _acc_turn_t >= 0.0:
		_acc_turn_t += delta
		if _acc_turn_t >= ACC_TURN_T:
			_acc_turn_t = -1.0
	_cam_c = sin(PI * 0.5 * _face)
	model_yaw = (PI * 0.5 - PI * 0.5 * _cam_c) if is_finite(drag_turn) else (-PI * 0.5 + PI * 0.5 * _cam_c)
	_work_w = move_toward(_work_w, work, delta / WORK_TIME) if delta < 0.1 else work
	var wk := smoothstep(0.0, 1.0, _work_w)
	if wk > 0.0:
		model_yaw += px_flip * WORK_YAW * wk                       # półbokiem do ściany (ku stołowi za płaszczyzną gry)
	_pump_w = move_toward(_pump_w, pump, delta / PUMP_TIME) if delta < 0.1 else pump
	var pw := smoothstep(0.0, 1.0, _pump_w)
	_pump_z_m = move_toward(_pump_z_m, pump_z * pw, delta * 1.2) if delta < 0.1 else pump_z * pw     # drugi pompujący przy rączce: krok w bok
	work_z_m = work_z * wk + _pump_z_m
	if _sprite.material != null:                              # podgląd w karcie nie ma materiału obrysu
		(_sprite.material as ShaderMaterial).set_shader_parameter("flip_n", _sprite.flip_h)
	_sprite.modulate = tint
	if not _on_screen:
		return                                                    # poza ekranem nic nie rysujemy (viewport wyłączony), pozę nadrobi pierwsza klatka po wejściu
	_sk.reset_bone_poses()
	var theta := _aim_theta(aim)
	_hit_step(minf(delta, 0.1))
	if land_t >= 0.0:
		land_t += delta / 0.34
		if land_t >= 1.0:
			land_t = -1.0
	_grab_w = move_toward(_grab_w, 1.0 if (grabbed and _down < 0.2) else 0.0, delta / 0.18)
	var sinking := grabbed and grab_ground and _down < 0.2
	_sink = move_toward(_sink, GROUND_SINK if sinking else 0.0, delta * GROUND_SINK / (GROUND_SINK_S if sinking else 0.2))
	if climb_t >= 0.0:
		climb_t += delta / 0.40
		if climb_t >= 1.0:
			climb_t = -1.0
	_mantle_step(delta)
	var airborne := anim == "jump" or anim == "fall"
	if airborne and _air_t == 0.0:
		# odbicie: prowadzi stopa, która za AIR_LEAD_AHEAD byłaby z przodu — faza kroku w locie stoi, więc po lądowaniu bieg idzie dalej
		# tą samą nogą; bieg tyłem bez rozkroku
		var ahead := _feet_x + (_feet_x - _feet_was) * (AIR_LEAD_AHEAD / maxf(delta, 0.001))
		_air_lead = -1.0 if ahead.x - ahead.y < -0.02 else 1.0
		_air_run = 0.0 if back_run else smoothstep(AIR_RUN_PX.x, AIR_RUN_PX.y, speed)
	elif airborne:
		_air_run = move_toward(_air_run, 0.0 if back_run else smoothstep(AIR_RUN_PX.x, AIR_RUN_PX.y, speed), delta / 0.25)
	_air_t = _air_t + delta if airborne else 0.0
	var fall_s := 1.0 if (clips_on and CharClips.has("down")) else 0.75      # klip upadku jest dłuższy niż upadek z kodu
	_down = move_toward(_down, 1.0 if anim == "down" else 0.0, delta / (fall_s if anim == "down" else 0.95))
	_rise_w = move_toward(_rise_w, 0.0 if anim == "down" else 1.0, delta / 0.2)
	_drag_lift_w = move_toward(_drag_lift_w, drag_lift if anim == "down" else 0.0, delta / 0.3)
	_mc = {}
	if swing_t >= 0.0 and _down < 0.2:
		_mc = _melee_curve(swing_t, "chop" if _gun_key == "kilof" else "slash")
	sink_m = 0.45 * smoothstep(0.0, 1.0, dying)
	_combat_clip = _combat_action() if armed and _down < 0.2 else ""
	var weld_on := armed and _down < 0.2 and reload_t < 0.0 and swing_t < 0.0 and throw_t < 0.0 \
			and bool((WEAPON_POSE.get(_gun_key, {}) as Dictionary).get("shoulder", false))
	_weld_w = move_toward(_weld_w, 1.0 if weld_on else 0.0, delta / 0.15)
	var body_theta := _reload_pose_theta(theta) if armed and _down < 0.2 else theta
	if not _mc.is_empty():
		body_theta = lerpf(theta, clampf(theta, deg_to_rad(-40.0), deg_to_rad(45.0)), sin(PI * swing_t))
	_pose_body(delta, anim, speed, body_theta)
	if not _posed:
		_posed = true
		_stance.clear()
		for k in 5:                                               # pomiar kroku klipów od razu (ok. 20 ms raz na model), nie w chwili pierwszego biegu
			_stride_run(k * JOG_MIX_STEP)
		_stride_of("run_back")
		_stride_of("crouch_walk")
	var holding := armed and _down < 0.2 and throw_t < 0.0 and _clip_arms < 0.5
	# bezwładność broni: kąt broni modelu goni kąt celowania sprężyną lekko niedotłumioną (obrót o 45° trwa ok. 0,1 s i kończy się drobnym wybiegiem);
	# strzał dociąga broń na linię celowania od razu, żeby błysk wylotowy nie rozjechał się z torem pocisku
	if not is_finite(_vis_aim) or not is_finite(_vis_vel) or not holding or recoil_px > _last_recoil + 0.05 or delta > 0.1:
		_vis_aim = theta
		_vis_vel = 0.0
	else:
		# podkroki: krok Eulera tej sprężyny jest stabilny tylko do ok. 29 ms — przy niższym FPS (np. 4K, ciężka scena) wahania rosły,
		# broń wirowała w dłoniach i kończyło się na NaN w pozie rąk; krok ≤ 1/120 s jest stabilny przy każdej długości klatki
		var steps := ceili(delta / AIM_STEP)
		var h := delta / float(maxi(steps, 1))
		for i in steps:
			_vis_vel += ((theta - _vis_aim) * AIM_SPRING * AIM_SPRING - _vis_vel * 2.0 * 0.78 * AIM_SPRING) * h
			_vis_aim += _vis_vel * h
	_last_recoil = recoil_px
	if armed and _down < 0.2 and _clip_arms < 0.5:
		_rest_clavicles()
	_curl["Left"] = CURL_RELAX
	_curl["Right"] = CURL_RELAX
	if throw_t >= 0.0 and armed and _down < 0.2:
		_pose_throw(theta)
	elif holding:
		_pose_arms(_vis_aim)
	else:
		_pose_arms_relaxed(_clip_down < 0.5 and _clip_arms < 0.5)   # z klipem upadku albo klęczenia ręce zostają z klipu
		if _push_w > 0.01:
			_pose_push_hands()
		elif _work_w > 0.01 and work_hand.y > 0.0:
			_pose_work_hands()
		elif _pump_w > 0.01:
			_pose_pump_hands()
	_arm_swap(holding, anim, delta)
	_align_knees()
	_rag_apply(anim, delta)
	_align_knees(true)
	_drag_sit_step(delta)
	_apply_fingers()
	_apply_twist()
	_pose_face(delta, theta)
	_pose_accessories()
	if holding and _parts_pose != null:
		var hand := _gp(_b["LeftHand"])
		var axes := hand.basis * (_hand["Left"]["fix"] as Basis).inverse()
		var palm := hand.origin + axes.x * float(_hand["Left"]["len"]) * PALM_AT
		var kind := String((WEAPON_POSE.get(_gun_key, {}) as Dictionary).get("reload", ""))
		_parts_pose.pose(hand, palm, kind, reload_t, cycle_t, fire_t, _gun_info, reload_variant)
		if _parts_pose_n != null:
			_parts_pose_n.pose(hand, palm, kind, reload_t, cycle_t, fire_t, _gun_info, reload_variant)
	if _gun != null:
		_gun.visible = holding
		if _gun_n != null:
			_gun_n.visible = holding
	_place_back_tool()
	_feet_was = _feet_x
	_feet_x = Vector2(_gp(_b["RightFoot"]).origin.x, _gp(_b["LeftFoot"]).origin.x)     # oś szkieletu: +x = przód (noga prowadząca w skoku)
	# model przesunięty do linii terenu (`ground_m`): wylot i chwyt dla efektów tam, gdzie widać broń; własny podgląd Char3D schodzi z modelem
	muzzle_px.y -= ground_m * WP_PER_M
	grip_px.y -= ground_m * WP_PER_M
	_sprite.position.y = -(CAM_Y + ground_m) * WP_PER_M

## Parametry pozy bazowej (przed mieszaniem wagami): pochylenie tułowia (°), zapadnięcie bioder (m), kołysanie (m).
func _body_state(a: String) -> Dictionary:
	var lean := 4.0
	var drop := 0.0
	var bob := 0.0
	var clip := _clip_k if CharClips.has(a) else 0.0              # udział klipu: pochylenie i kołysanie niesie klip, z kodu zostaje reszta
	match a:
		"idle":
			lean = 4.0 + 0.8 * sin(_time * 2.4)
			bob = -0.006 * sin(_time * 2.4)
		"run":
			lean = 13.0
			bob = -0.035 * absf(sin(_phase))
		"jump", "fall":
			var ap := _air_params()
			lean = lerpf(8.0, 2.0, float(ap["fl"])) + 6.0 * float(ap["tk"])       # odbicie: wyprost z lekkim pochyleniem, spadanie: tułów pionowo
			lean += AIR_RUN_LEAN * _air_run                                         # z biegu tułów zostaje pochylony (bez prostowania w locie)
			drop = -0.05 * float(ap["tk"]) + 0.05 * float(ap["tuck"])             # wyprost przy odbiciu, w apeksie biodra niżej względem podciągniętych nóg
		"crouch", "revive":                                       # „revive" bez klipu to zwykły przysiad
			lean = 6.0                                                # przysiad: tułów prawie pionowo, kolana do przodu
			drop = CROUCH_DROP                                               # głęboki przysiad: sylwetka ok. 0,65 wysokości stojącej, jak hitbox kucania
		"push":                                                   # bez klipu: pochylenie w stronę skrzyni, biodra niżej
			lean = 24.0
			drop = 0.08
			bob = -0.012 * absf(sin(_phase))
		"crouch_walk":
			lean = 6.0
			drop = CROUCH_DROP
			bob = 0.012 * sin(_phase * 2.0)
	if clip > 0.0:
		lean *= 1.0 - clip
		bob *= 1.0 - clip
		drop = lerpf(drop, CharClips.param(a, "drop", 0.0), clip)
	return {"lean": lean, "drop": drop, "bob": bob}

## Długość kroku klipu stanu (m na cykl) i środek toru każdej stopy w osi x szkieletu: prędkość stopy w podporze (najniżej, w pasie 2 cm nad 10. percentylem)
## względem bioder przez tempo cyklu — przy tempie = prędkość / długość stopa w podporze stoi na ziemi. Klip grany sam, w pozie spoczynkowej
## modelu, jak w `_stance_pts`; poza szkieletu wraca na miejsce. Raz na model i plik klipu (`_strides`), w instancji kopia w `_stride_c`.
func _stride_of(st: String, jog := -1.0) -> Array:
	var ws := {st: 1.0}
	var name := st
	if jog >= 0.0:                                                # mieszanka sprintu i truchtu: zmieszane klipy mają inny tor stopy niż każdy z osobna
		ws = {"run": 1.0 - jog, "run_jog": jog} if jog > 0.0 else {"run": 1.0}
		name = "run~%.2f" % jog
	if _stride_c.has(name):
		return _stride_c[name]
	if _clips == null or not clips_on or not CharClips.enabled or not _posed:
		return []
	var key := _char_name
	for w in ws:
		if not CharClips.has(w):
			return []
		key += "|%s=%.2f" % [CharClips.file_key(w), float(ws[w])]
	if not _strides.has(key):
		var keep: Array = []
		for i in _sk.get_bone_count():
			keep.append([_sk.get_bone_pose_position(i), _sk.get_bone_pose_rotation(i)])
		var tr := {"Left": [], "Right": []}
		for k in STRIDE_SAMPLES:
			_sk.reset_bone_poses()
			CharClips.drive(_clips, ws, float(k) / STRIDE_SAMPLES, 0.0, {})
			for side in tr:
				(tr[side] as Array).append(_gp(_b[side + "Foot"]).origin)
		for i in _sk.get_bone_count():
			_sk.set_bone_pose_position(i, keep[i][0])
			_sk.set_bone_pose_rotation(i, keep[i][1])
		var speeds := 0.0
		var n := 0
		var mid := {}
		for side in tr:
			var pts: Array = tr[side]
			var lo_x := INF
			var hi_x := -INF
			var ys: Array = []
			for q: Vector3 in pts:
				ys.append(q.y)
				lo_x = minf(lo_x, q.x)
				hi_x = maxf(hi_x, q.x)
			ys.sort()
			var low: float = ys[STRIDE_SAMPLES / 10]                     # podłoże kroku: 10. percentyl (krótki dołek przy lądowaniu nie zawęża podpory)
			mid[side] = (lo_x + hi_x) * 0.5
			for k in STRIDE_SAMPLES:
				var a: Vector3 = pts[k]
				var b: Vector3 = pts[(k + 1) % STRIDE_SAMPLES]
				if a.y <= low + 0.02 and b.y <= low + 0.02:
					speeds += absf(b.x - a.x) * STRIDE_SAMPLES
					n += 1
		_strides[key] = [speeds / n, mid["Left"], mid["Right"]] if n > 0 else []
		_gait_ev[key] = _contact_events(tr)
	_stride_c[name] = _strides[key]
	_gait_ev_c[name] = _gait_ev.get(key, {})
	return _stride_c[name]

## Podpora każdej stopy w cyklu klipu kroku (tor stopy z `_stride_of`, próbki co 1/STRIDE_SAMPLES fazy): najdłuższy ciągły odcinek,
## w którym stopa stoi przy podłożu kroku. Strona → [faza początku, faza końca (po podporze), x stopy na początku, x na końcu] albo {}.
static func _contact_events(tr: Dictionary) -> Dictionary:
	var out := {}
	for side in tr:
		var pts: Array = tr[side]
		var n := pts.size()
		var ys: Array = []
		for q: Vector3 in pts:
			ys.append(q.y)
		ys.sort()
		var low: float = ys[n / 10]
		var on: Array = []
		for q: Vector3 in pts:
			on.append(q.y <= low + 0.03)
		var best := 0
		var best_a := -1
		for a in n:
			if not on[a] or on[(a - 1 + n) % n]:
				continue                                          # początek odcinka podpory: stoi, a chwilę wcześniej nie stała
			var k := 0
			while k < n and on[(a + k) % n]:
				k += 1
			if k > best:
				best = k
				best_a = a
		if best_a < 0 or best >= n:
			return {}
		var b := (best_a + best) % n
		out[side] = [float(best_a) / n, float(b) / n, (pts[best_a] as Vector3).x, (pts[(b - 1 + n) % n] as Vector3).x]
	return out

## Zdarzenia podpory obecnej mieszanki kroku (`_contact_events`): przeważający stan kroku, w biegu najbliższy pomiar mieszanki truchtu.
func _events_now() -> Dictionary:
	var wr := 0.0
	for st in ["run", "run_jog", "run_back"]:
		wr += float(_clip_ws.get(st, 0.0))
	var name := "crouch_walk"
	if wr >= float(_clip_ws.get("crouch_walk", 0.0)):
		if _back_w > 0.5 and CharClips.has("run_back"):
			name = "run_back"
		elif CharClips.has("run_jog"):
			name = "run~%.2f" % (roundf(clampf(_jog_w, 0.0, 1.0) / JOG_MIX_STEP) * JOG_MIX_STEP)
		else:
			name = "run"
	return _gait_ev_c.get(name, {})

## Długość kroku i środki torów stóp dla mieszanki sprintu i truchtu (udział truchtu 0..1): liniowo między pomiarami co `JOG_MIX_STEP`.
func _stride_run(jog: float) -> Array:
	if not CharClips.has("run_jog"):
		return _stride_of("run")
	var lo := floorf(clampf(jog, 0.0, 1.0) / JOG_MIX_STEP) * JOG_MIX_STEP
	var hi := minf(lo + JOG_MIX_STEP, 1.0)
	var a := _stride_of("run", lo)
	var b := _stride_of("run", hi)
	if a.is_empty() or b.is_empty():
		return []
	var t := clampf((jog - lo) / maxf(hi - lo, 0.0001), 0.0, 1.0)
	return _lerp_arr(a, b, t)

## Tempo kroku (cykle/s) dla stanu kroku i prędkości (px/s) wg `GAIT`; przy okazji ustawia `_stride_k`. Bez klipów — tempo jak dawniej.
func _step_rate(delta: float, anim: String, speed: float) -> float:
	var old := clampf(speed / 95.0, 0.4, 1.4) * 2.0
	var g: Array = GAIT.get(anim, [])
	if g.is_empty():
		return old
	# długość kroku stanu: w biegu mieszanka sprintu i truchtu (zmierzona razem) i biegu tyłem z wagami jak w `_split_run`
	var sd := _gait_stride(anim)
	if sd.is_empty() or float(sd[0]) < 0.05:
		_stride_k = move_toward(_stride_k, 1.0, delta * STRIDE_RATE)
		return old
	var stride := float(sd[0])
	var v := speed / WP_PER_M
	var back := GAIT_BACK if back_run else 1.0
	var steep := 1.0 + STEEP_CADENCE * terrain_steep            # stromy teren (char3d `_terrain_pose`): krótszy krok w szybszym tempie
	var c := clampf(float(g[0]) + float(g[1]) * v, float(g[2]), float(g[3])) * back * steep
	var k_min := float(g[4]) * (1.0 - STEEP_STRIDE * terrain_steep)
	var k := clampf(v / maxf(c * stride, 0.001), k_min, float(g[5]))
	c = clampf(v / (stride * k), float(g[2]), float(g[3]) * back * steep)
	_stride_k = lerpf(_stride_k, k, 1.0 - exp(-STRIDE_RATE * delta))
	return c

## Środek toru stopy (x szkieletu) w stanach kroku z wagami klipów tej klatki i ich udział w całej wadze klipów — wokół niego `_pose_legs`
## rozsuwa albo zsuwa krok (`_stride_k`). [środek x, udział].
func _stride_mid(side: String) -> Array:
	var x := 0.0
	var w := 0.0
	var i := 1 if side == "Left" else 2
	var wr := 0.0
	for st in ["run", "run_jog", "run_back"]:
		wr += float(_clip_ws.get(st, 0.0))
	var wc := float(_clip_ws.get("crouch_walk", 0.0))
	for pw in [["run", wr], ["crouch_walk", wc]]:
		if float(pw[1]) <= 0.0:
			continue
		var sd := _gait_stride(String(pw[0]))
		if sd.is_empty():
			continue
		x += float(pw[1]) * float(sd[i])
		w += float(pw[1])
	return [x / w if w > 0.0 else 0.0, w / maxf(_clip_w, 0.0001) if _clip_w > 0.0 else 0.0]

## Długość kroku i środki torów stóp stanu kroku przy obecnych wagach: bieg = mieszanka sprint + trucht (`_jog_w`) i bieg tyłem (`_back_w`).
func _gait_stride(st: String) -> Array:
	if st != "run":
		return _stride_of(st)
	var fwd := _stride_run(_jog_w)
	var wb := _back_w if CharClips.has("run_back") else 0.0
	if wb <= 0.0 or fwd.is_empty():
		return fwd
	var bk := _stride_of("run_back")
	if bk.is_empty():
		return fwd
	return _lerp_arr(fwd, bk, wb)

static func _lerp_arr(a: Array, b: Array, t: float) -> Array:
	var out := []
	for i in a.size():
		out.append(lerpf(float(a[i]), float(b[i]), t))
	return out

## Stopa w podporze przy ruszaniu i zatrzymaniu: gra hamuje z biegu w ok. 4 klatki i rusza w ok. 5, a pozy mieszają się 80–250 ms —
## bez blokady stopy sunęły po ziemi do rozkroku postoju albo do pozy biegu (zatrzymanie 3–10 px, ruszanie 2–9 px). Stopa, która przy
## hamowaniu, w przejściu do postoju / kucania albo przy ruszaniu stoi na ziemi, zostaje w miejscu świata (`_travel` liczy drogę postaci);
## gdy klip ją unosi, oddala się o `PLANT_MAX` albo klip kroku wygaśnie, dostawia się krótkim krokiem (`PLANT_STEP_T`, uniesienie `PLANT_LIFT`).
func _plant_foot(side: String, target: Vector3, sum: float) -> Vector3:
	var w_step := (float(_aw.get("run", 0.0)) + float(_aw.get("crouch_walk", 0.0))) / maxf(sum, 0.0001)
	# ruszanie: póz postoju jeszcze sporo w mieszance — stojąca stopa odpycha się z miejsca, zamiast sunąć z ciałem do pozy biegu
	var stepping := _anim_key == "run" or _anim_key == "crouch_walk"
	var to_plant := _anim_key == "idle" or _anim_key == "crouch" or _braking or (stepping and w_step < PLANT_START_W)
	if is_nan(float(_plant[side])):
		if to_plant and w_step > 0.03 and float(_plant_u[side]) < 0.0 and _climb_free() and target.y <= _ankle_y + PLANT_UP:
			_plant[side] = target.x + _travel                         # stopa właśnie stanęła (albo stała) — od teraz nie sunie do pozy postoju
			_plant_u[side] = -1.0
		return target
	var lx := float(_plant[side]) - _travel
	if float(_plant_u[side]) < 0.0:
		# w stanie kroku stopa klipu, która odrywa się od ziemi, idzie dalej krokiem (w postoju klip stopy nie unosi); za daleko od klipu — też
		var lifts := stepping and (target.y > _ankle_y + 2.0 * PLANT_UP or absf(target.x - lx) > PLANT_MAX)
		if to_plant and w_step >= (0.03 if stepping else PLANT_END_W) and _climb_free() and not lifts:
			target.x = lx
			return target
		_plant_u[side] = 0.0                                          # klip kroku wygasł albo postać ruszyła: dostawienie stopy
	var u := clampf(float(_plant_u[side]), 0.0, 1.0)
	var gap := absf(target.x - lx)
	target.x = lerpf(lx, target.x, smoothstep(0.0, 1.0, u))
	if gap > 0.03:
		target.y += PLANT_LIFT * minf(gap / 0.15, 1.0) * sin(PI * u)
	return target

func _climb_free() -> bool:
	return _down < 0.01 and _grab_w < 0.01 and not _climbing() and climb_t < 0.0

## Waga klipu biegu rozdzielona na sprint („run”), trucht („run_jog”) i bieg tyłem („run_back”); brak pliku truchtu → cały sprint.
func _split_run(wc: float) -> void:
	var wb := wc * _back_w if CharClips.has("run_back") else 0.0
	var wj := (wc - wb) * _jog_w if CharClips.has("run_jog") else 0.0
	for st in [["run", wc - wb - wj], ["run_jog", wj], ["run_back", wb]]:
		if float(st[1]) > 0.002:
			_clip_ws[st[0]] = float(st[1])

func _pose_body(delta: float, anim: String, speed: float, theta: float) -> void:
	var hips := _b["Hips"] as int
	var key := "idle" if anim == "down" else anim
	if not AW_STATES.has(key):
		key = "idle"
	if _aw.is_empty():
		_aw[key] = 1.0
	var kk := 1.0 - exp(-AW_RATE * delta)
	var sum := 0.0
	# nowy cel w trakcie przejścia (wagi jeszcze w drodze) → sprężyna z prędkością wag; świeże przejście z pozy w spoczynku zostaje
	# wykładnicze, bo zaczyna od razu — wtedy poza często już się rusza (hamowanie, A3b) i powolny start sprężyny dawał szarpnięcie
	var moving := false
	for n in AW_STATES:
		var wn := float(_aw.get(n, 0.0))
		if wn > 0.02 and wn < 0.98:
			moving = true
	if key != _aw_key and moving and not _aw_key.is_empty() and _aw_key_t >= INERTIA_MIN_T:
		_aw_spring = true
	elif not moving:
		_aw_spring = false
	_aw_key_t = 0.0 if key != _aw_key else _aw_key_t + delta
	_aw_key = key
	var spring := _aw_spring and inertia > 0.0 and INERTIA_STATES.has(key) and delta < 0.1
	if spring:
		for n in AW_STATES:                                       # z lotu, pchania albo reanimacji — dalej wykładniczo
			if not INERTIA_STATES.has(n) and float(_aw.get(n, 0.0)) > 0.01:
				spring = false
	for n in AW_STATES:
		var w0 := float(_aw.get(n, 0.0))
		var tgt := 1.0 if n == key else 0.0
		var w := w0
		var v := float(_aw_v.get(n, 0.0))
		if spring:
			var om := INERTIA_OMEGA / maxf(inertia, 0.05)
			var steps := ceili(delta / AIM_STEP)
			var h := delta / float(maxi(steps, 1))
			for i in steps:
				v += ((tgt - w) * om * om - 2.0 * om * v) * h
				w += v * h
			if w < 0.0 or w > 1.0:
				w = clampf(w, 0.0, 1.0)
				v = 0.0
		else:
			w = lerpf(w0, tgt, kk)
			v = (w - w0) / maxf(delta, 0.001)
		_aw[n] = w
		_aw_v[n] = v
		sum += w
	_stand_w = float(_aw["idle"]) / maxf(sum, 0.0001) * (1.0 - smoothstep(0.0, 0.12, _down)) * (1.0 - _grab_w) if not _climbing() else 0.0
	var stand_offset := Vector3.ZERO
	_cyc_rate = 0.0
	if anim == "run" or anim == "crouch_walk":
		_cyc_rate = (-1.0 if back_run else 1.0) * _step_rate(delta, anim, speed)
		_phase += delta * _cyc_rate * TAU
	elif anim == "push":
		# krok w tempie skrzyni; napór bez ruchu dochodzi krokiem (tylko w przód) do rozkroku PUSH_HOLD_PHASE i tam stoi
		var adv := delta * TAU * PUSH_CYCLES
		if speed > 1.0:
			_phase += adv * clampf(speed / PUSH_SPEED_PX, 0.4, 1.4)
		else:
			var to_hold := fposmod(PUSH_HOLD_PHASE * TAU - _phase, TAU)
			if to_hold < TAU * 0.98:
				_phase += minf(adv, to_hold)
	_strain_w = move_toward(_strain_w, 1.0 if (anim == "push" and push_strain) else 0.0, delta / 0.25)
	_back_w = move_toward(_back_w, 1.0 if back_run else 0.0, delta / RUN_BLEND_TIME)
	if anim == "run":
		_jog_w = move_toward(_jog_w, 1.0 - smoothstep(JOG_SPEED[0], JOG_SPEED[1], speed), delta / RUN_BLEND_TIME)
	_push_w = float(_aw["push"]) / maxf(sum, 0.0001) * (1.0 - smoothstep(0.0, 0.12, _down))
	# klipy: drzewo ustawia biodra, tułów, głowę i nogi w stanach, które mają klip; zapamiętujemy stopy i kolana z klipu, zanim nakładki ruszą biodra.
	# Upadek: klip „down" przejmuje całą pozę (postęp = _down, wstawanie gra go wstecz); bez niego udział klipów znika i upadek liczy kod.
	_clip_w = 0.0
	_clip_bounce = 0.0
	_clip_arms = 0.0
	if anim == "revive":
		_kneel_t += delta
	elif float(_aw["revive"]) < 0.01 * sum:
		_kneel_t = 0.0
	if anim == "work":
		_work_t += delta
	elif float(_aw["work"]) < 0.01 * sum:
		_work_t = 0.0
	var usable := _clips != null and clips_on and CharClips.enabled
	var fall_clip := usable and CharClips.has("down")
	_clip_down = smoothstep(0.0, 0.12, _down) if fall_clip else 0.0
	_clip_k = (1.0 if fall_clip else 1.0 - smoothstep(0.0, 1.0, _down)) if usable else 0.0
	if _clip_k > 0.0:
		_clip_ws.clear()
		for n in AW_STATES:
			var wc := float(_aw[n]) / maxf(sum, 0.0001) * _clip_k * (1.0 - _clip_down)
			if wc > 0.002 and CharClips.has(n):
				if n == "run":
					_split_run(wc)
				else:
					_clip_ws[n] = wc
				_clip_w += wc
				if CharClips.param(n, "arms", 0.0) > 0.0:
					_clip_arms += wc
		_clip_prog["revive"] = _kneel_t
		_clip_prog["work"] = _work_t
		if _clip_down > 0.002:
			# upadek gra klip „down" postępem _down; wstawanie po reanimacji — klip „getup" (bez niego „down" wstecz)
			var w_up := _clip_down * _rise_w if CharClips.has("getup") else 0.0
			if _clip_down - w_up > 0.002:
				_clip_ws["down"] = _clip_down - w_up
				_clip_prog["down"] = _down
			if w_up > 0.002:
				_clip_ws["getup"] = w_up
				_clip_prog["getup"] = 1.0 - _down
			_clip_w += _clip_down
		if _clip_w > 0.0:
			CharClips.drive(_clips, _clip_ws, _phase / TAU, _time, _clip_prog)
			# Biblioteczny postój ma głęboki wykrok i obniżone biodra. Przy krótszym podparciu
			# wracają nad stopy; zapis przed nakładką zachowuje ruch bioder z ciosu i odrzutu.
			stand_offset = (_sk.get_bone_global_rest(hips).origin - _gp(hips).origin) * _stand_w
			for side in ["Left", "Right"]:
				var cf := _gp(_b[side + "Foot"])
				_clip_foot[side] = cf
				_clip_knee[side] = _gp(_b[side + "Leg"]).origin - (_gp(_b[side + "UpLeg"]).origin + cf.origin) * 0.5
			_clip_bounce = CharClips.bounce_fix(_clips, _clip_ws, _gp(hips).origin.y - _sk.get_bone_global_rest(hips).origin.y)
		if not _combat_clip.is_empty():
			# Cele stóp pochodzą z lokomocji przed nakładką bioder; inaczej nogi unosiły się z ciałem.
			_clip_ws[_combat_clip] = 1.0 - _clip_down
			_clip_prog[_combat_clip] = swing_t if not _mc.is_empty() else (reload_t if reload_t >= 0.0 else clampf(fire_t / 0.30, 0.0, 1.0))
			CharClips.drive(_clips, _clip_ws, _phase / TAU, _time, _clip_prog)
	_move_global(hips, stand_offset)
	# poza bazowa = mieszanka stanów wg wag (faza kroku ciągła, więc bez przeskoków przy zmianie stanu)
	var lean := 0.0
	var drop := 0.0
	var bob := 0.0
	for n in AW_STATES:
		var w := float(_aw[n]) / maxf(sum, 0.0001)
		if w < 0.002:
			continue
		var st := _body_state(n)
		lean += w * float(st["lean"])
		drop += w * float(st["drop"])
		bob += w * float(st["bob"])
	if _clip_down > 0.0:                                          # klip upadku niesie całą pozę: z póz bazowych z kodu nie zostaje nic
		lean *= 1.0 - _clip_down
		drop = drop * (1.0 - _clip_down) + CharClips.param("down", "drop", 0.0) * _clip_down
		bob *= 1.0 - _clip_down
	var w_idle := float(_aw["idle"]) / maxf(sum, 0.0001)
	var w_run := (float(_aw["run"]) + float(_aw["crouch_walk"])) / maxf(sum, 0.0001)
	var horiz_aim := 1.0 - smoothstep(0.20, 0.60, absf(sin(theta)))
	var steady_aim := (1.0 - (clampf(sin(PI * clampf(land_t, 0.0, 1.0)) * land_str, 0.0, 1.0) if land_t >= 0.0 else 0.0)) \
			* (1.0 - (clampf(sin(PI * clampf(_stop_t, 0.0, 1.0)) * _stop_k, 0.0, 1.0) if _stop_t >= 0.0 else 0.0)) \
			* (1.0 - (clampf(_start_drive() * _start_k, 0.0, 1.0) if _start_t >= 0.0 else 0.0))
	lean += 6.5 * w_idle * _weld_w * horiz_aim * (1.0 - _clip_down) * steady_aim   # naturalny strzelecki skłon tułowia przy celowaniu z kolby w poziomie (P1-4)
	lean -= 9.0 * w_run * _back_w                                     # bieg tyłem: tułów odchylony do tyłu
	lean += PUSH_STRAIN_LEAN * _strain_w * float(_aw["push"]) / maxf(sum, 0.0001)     # zaparcie się o stojącą skrzynię
	var lunge := 0.0
	if not _mc.is_empty() and _combat_clip.is_empty():             # fallback bez klipów: wypad bioder, pochylenie i ugięcie wg krzywej ruchu
		lunge = float(_mc["step"]) * 0.45
		lean += float(_mc["lean"])
		drop += float(_mc["drop"])
	elif swing_t < 0.0 and _gun_key != "maczeta" and _gun_key != "kilof":
		var wpb: Dictionary = WEAPON_POSE.get(_gun_key, {})
		lean += float(wpb.get("lean", 0.0))                       # postawa zależna od broni (wyrzutnia na ramieniu, szyna z odchyleniem)
		var bk := float(wpb.get("body", 1.0))
		if not _combat_clip.begins_with("combat_fire"):
			lunge -= minf(_recoil_offset().x * 0.25 * bk, 0.025)               # strzał: biodra cofają się, tułów odchyla się
			lean -= minf(rad_to_deg(_recoil_offset().y) * 0.3 * bk, 3.0)
		lean -= 5.0 * charge_t                                    # ładowanie szyny: zaparcie się
	lean += 7.0 * clampf((_damage - 0.55) / 0.45, 0.0, 1.0)         # ciężko ranny: tułów zgarbiony do przodu
	lean += work_lean * smoothstep(0.0, 1.0, _work_w)             # praca przy stole (R2): pochylenie nad blatem
	var pw := smoothstep(0.0, 1.0, _pump_w)
	if pw > 0.0:                                                  # pompowanie (E2): w dolnym położeniu drążka pochylenie i ugięcie kolan
		var low := clampf((PUMP_H.x - pump_hand.y) / (PUMP_H.x - PUMP_H.y), 0.0, 1.0)
		lean += lerpf(PUMP_LEAN.x, PUMP_LEAN.y, low) * pw
		drop += lerpf(PUMP_DROP.x, PUMP_DROP.y, low) * pw
	var head_hit := _hr_x.y                                       # trafienie (A1): szarpnięcie głowy, ugięcie i biodra od źródła ze sprężyny
	drop += _hr_x.z
	lunge += _hr_x.w
	if land_t >= 0.0:                                             # lądowanie: amortyzacja kolanami ze sprężynowym odbiciem
		var kl := (sin(PI * land_t) - 0.22 * sin(TAU * land_t) * land_t) * land_str
		drop += 0.24 * kl
		lean += 10.0 * kl
	# przesadzenie póz (A4): osobno, bo ruch barków z niego wybierają w strzale ręce (`_acc_dsr`)
	var acc_lean := 0.0
	var acc_drop := 0.0
	if accent > 0.0:
		var w_air := (float(_aw["jump"]) + float(_aw["fall"])) / maxf(sum, 0.0001)
		if w_air > 0.002:
			var ap := _air_params()
			# wybicie: biodra i pierś w górę od pierwszej klatki lotu (waga stanu „jump” dopiero rośnie, więc bez niej)
			var k0 := 1.0 - smoothstep(0.0, ACC_LAUNCH_T, _air_t) if _air_t > 0.0 else 0.0
			acc_lean += ACC_LAUNCH_LEAN * k0
			acc_drop += -ACC_LAUNCH_RISE * k0 + 0.03 * float(ap["tuck"]) * w_air
		if land_t >= 0.0:
			var kl := (sin(PI * land_t) - 0.22 * sin(TAU * land_t) * land_t) * land_str
			var follow := sin(PI * clampf((land_t - 0.12) / 0.55, 0.0, 1.0)) - 0.35 * sin(PI * clampf((land_t - 0.67) / 0.33, 0.0, 1.0))
			acc_drop += 0.24 * kl * ACC_LAND_DROP
			acc_lean += 10.0 * kl * ACC_LAND_LEAN + ACC_LAND_FOLLOW * follow * land_str
		if fire_t >= 0.0 and fire_t < 0.3 and _heavy_gun() and swing_t < 0.0:
			acc_lean -= ACC_HEAVY_LEAN * sin(PI * fire_t / 0.3)    # odrzut ciężkiej broni: barki w tył
		acc_lean = acc_lean * accent + _acc_lean                 # sprężyna hamowania ma już siłę w sobie
		acc_drop *= accent
	if _stop_t >= 0.0 or _start_t >= 0.0:                         # A3b: wypad przy ruszaniu, przysiad i wybieg po zatrzymaniu
		var ss := _start_stop_pose() * (1.0 - _clip_down)
		acc_lean += ss.x
		acc_drop += ss.y
	lean += acc_lean + _ride_lean
	drop += acc_drop
	var jit := Vector3.ZERO
	if _grab_w > 0.001 and grab_ground:                           # chwycony spod ziemi: nogi w gruncie, tułów szarpie się w górę, by wyrwać nogę
		lean += 9.0 * _grab_w + 5.0 * maxf(0.0, sin(_time * 6.0)) * _grab_w
		jit = Vector3(0.025 * sin(_time * 13.0) * _grab_w, 0.0, 0.0)
		head_hit += 9.0 * sin(_time * 12.0) * _grab_w
	elif _grab_w > 0.001:                                         # chwycony: tułów zgięty, szarpie się na boki, biodra uniesione (nogi dyndają)
		lean += 14.0 * _grab_w
		drop -= 0.10 * _grab_w
		jit = Vector3(0.035 * sin(_time * 17.0) * _grab_w, 0.0, 0.0)
		head_hit += 12.0 * sin(_time * 14.0) * _grab_w
	drop += _sink
	if climb_t >= 0.0:                                            # podciągnięcie na platformę: pochylenie i ugięcie nad krawędzią
		var cw := sin(PI * climb_t)
		lean += 15.0 * cw
		drop += 0.07 * cw
	lean += 14.0 * _mantle_legs()                                 # podciąganie na pomost: tułów nad krawędzią przy wypchnięciu
	# upadek (po zdjęciu zdrowia) i wstawanie po reanimacji: ten sam ruch w drugą stronę
	var stand := 1.0 - smoothstep(0.0, 1.0, _down)
	var e := 0.0 if fall_clip else 1.0 - stand                    # upadek z kodu tylko wtedy, gdy nie ma klipu upadku
	if e > 0.001:
		drop = lerpf(drop, 0.62, e)
		lean = lerpf(lean, 0.0, e)
	var w_still := (w_idle + 0.6 * float(_aw["crouch"]) / maxf(sum, 0.0001)) * stand * (1.0 - pw)     # przy pompowaniu głowa patrzy przed siebie
	if w_still > 0.01 and e < 0.5:
		# oddech klatki i głowa „szuka”, co kilka sekund rozejrzenie się (tylko kręgosłup i głowa; broń bierze połowę ruchu barku)
		if _life == null:
			if life_seed < 0:
				_life_count += 1
			_life = IdleLife.new(life_seed if life_seed >= 0 else (_life_count * 7919) & 0x7fffffff, LIFE_PROFILE)
		_life.step(delta, false, w_idle > 0.5 and not hit_active())
		var br: float = _life.breath() - 0.5
		_rot_world(_b["Spine2"], Vector3.BACK, deg_to_rad(BREATH_CHEST) * br * w_still)
		_rot_world(_b["Spine1"], Vector3.BACK, deg_to_rad(BREATH_CHEST * 0.5) * br * w_still)
		var look: float = _life.tic_k * _life.tic_sign if (_life.tic == "look" and not _armed_now) else 0.0
		if not _armed_now:
			_rot_world(_b["Head"], Vector3.UP, deg_to_rad(2.5 * sin(_time * 0.43) + 1.2 * sin(_time * 1.1) + LOOK_YAW * look) * w_still)
	var fall_rot := -PI * 0.5 * pow(e, 1.3)                       # ciało przewraca się wokół bioder (opóźnione względem opadania bioder)
	_move_global(hips, Vector3(lunge, -drop + bob + _clip_bounce, 0.0) + jit)                     # kucając biodra cofnięte za stopy
	_rot_world(hips, Vector3.BACK, -deg_to_rad(lean) + fall_rot)
	# A4: ruch barków od przesadzenia (obrót bioder o acc_lean i ugięcie acc_drop) — w strzale odejmuje go `_pose_arms`
	_acc_dsr = Vector3.ZERO
	_acc_dsl = Vector3.ZERO
	if acc_lean != 0.0 or acc_drop != 0.0:
		var hp := _gp(hips).origin
		var undo := Basis(Vector3.BACK, deg_to_rad(acc_lean) * (1.0 - e))
		var pivot := hp + Vector3(0.0, acc_drop * (1.0 - e), 0.0)
		var sr_a := _gp(_b["RightArm"]).origin
		var sl_a := _gp(_b["LeftArm"]).origin
		_acc_dsr = sr_a - (pivot + undo * (sr_a - hp))
		_acc_dsl = sl_a - (pivot + undo * (sl_a - hp))
	if _grab_w > 0.001:
		_rot_world(hips, Vector3.UP, deg_to_rad(7.0) * sin(_time * 11.0) * _grab_w)
	if dying > 0.0:                                               # ostatnie sekundy: drgawki całego ciała, coraz słabsze przy zapadaniu
		var tw := sin(_time * 47.0) * sin(_time * 13.0) * (1.0 - dying * 0.6)
		_rot_world(hips, Vector3.UP, deg_to_rad(5.0) * tw)
		_rot_world(_b["Head"], Vector3.BACK, deg_to_rad(9.0) * sin(_time * 31.0) * (1.0 - dying * 0.5))
		for side in ["Left", "Right"]:
			_rot_world(_b[side + "Arm"], Vector3.BACK, deg_to_rad(14.0) * sin(_time * 38.0 + (0.0 if side == "Left" else 1.7)))
			_rot_world(_b[side + "UpLeg"], Vector3.BACK, deg_to_rad(10.0) * sin(_time * 29.0 + (0.0 if side == "Left" else 2.3)))
	# tułów zwraca się ku kamerze (płynnie rozłożony na 3 kręgi — bez ostrego załamania w pasie w biegu; bez broni postawa wyprostowana)
	var aim_k := stand * (1.0 - _clip_arms)                       # klęczenie przy rannym: tułów nie celuje
	var yaw_total := deg_to_rad(BODY_YAW) * aim_k * _cam_c * (1.0 - pw) * (1.0 if _armed_now else 0.25)
	_rot_world(_b["Spine"], Vector3.UP, yaw_total * 0.40)
	_rot_world(_b["Spine1"], Vector3.UP, yaw_total * 0.35)
	_rot_world(_b["Spine2"], Vector3.UP, yaw_total * 0.25)
	if _acc_turn_t >= 0.0:                                        # A4: wybieg tułowia po zwrocie (dalej w stronę obrotu i z powrotem)
		_rot_world(_b["Spine"], Vector3.UP, px_flip * deg_to_rad(ACC_TURN_YAW) * accent * _acc_turn_curve() * aim_k)
	# P1-1 & P2-4 & P2-5: W postoju bez broni (warsztat/podgląd/obrót): płynne wygładzenie zgarbionego klipu UAL w 85% do czystej,
	# wyprostowanej, pionowej sylwetki spoczynkowej (koniec garbu „goryla” mężczyzn w `aaa_02 R4` i idealnie poziomy wzrok `male_medic` w R2C1!)
	var idle_k := w_idle * stand * (1.0 - pw) * (0.0 if _armed_now else 1.0)
	if idle_k > 0.001:
		var rest_blend := 0.88 * idle_k
		for bn in ["Hips", "Spine", "Spine1", "Spine2", "Neck", "Head"]:
			var bi: int = _b[bn]
			if bi >= 0:
				var rq := _sk.get_bone_rest(bi).basis.get_rotation_quaternion()
				_sk.set_bone_pose_rotation(bi, _sk.get_bone_pose_rotation(bi).slerp(rq, rest_blend))
		# Idealnie pozioma głowa w postoju (0° — zero zadierania brody i zero patrzenia w sufit w `wrist_neck R2C1`!)
		if _char_name == "male_medic":
			_rot_world(_b["Head"], Vector3.BACK, -deg_to_rad(1.0) * idle_k)
		elif _char_name.begins_with("female"):
			_rot_world(_b["Head"], Vector3.BACK, -deg_to_rad(1.8) * idle_k)
		else:
			_rot_world(_b["Head"], Vector3.BACK, -deg_to_rad(0.8) * idle_k)
	for n in ["Spine", "Spine1", "Spine2"]:
		# przesadzenie (A4) pochyla tylko biodra: z kręgosłupem rósłby ruch barków, który w strzale wybierają ręce
		_rot_world(_b[n], Vector3.BACK, (_spine_pitch(theta) + deg_to_rad(lean - acc_lean) * 0.12 - gun_extra * 0.06) * aim_k)
	# trafienie (A1): tułów ze sprężyny na Spine1 / Spine2 i barkach; przesunięcie barków od reakcji (z ugięciem i biodrami) zapisane dla `_pose_arms`
	var sr0 := _gp(_b["RightArm"]).origin
	var sl0 := _gp(_b["LeftArm"]).origin
	if _hr_x.x != 0.0:
		var tr := -deg_to_rad(_hr_x.x) * stand
		_rot_world(_b["Spine1"], Vector3.BACK, tr * 0.5)
		_rot_world(_b["Spine2"], Vector3.BACK, tr * 0.5)
		for side in ["Left", "Right"]:
			_rot_world(_b[side + "Shoulder"], Vector3.BACK, tr * 0.15)
	var dhip := Vector3(_hr_x.w, -_hr_x.z, 0.0)
	_hr_dsr = _gp(_b["RightArm"]).origin - sr0 + dhip
	_hr_dsl = _gp(_b["LeftArm"]).origin - sl0 + dhip
	# przy stromym celowaniu w górę (>30°..72°), silnym odrzucie po trafieniu (`_hr_x.x`), twardym lądowaniu lub hamowaniu policzek naturalnie odrywa się od kolby (trzyma głowę w strefie trafień!)
	var steep_up := smoothstep(deg_to_rad(30.0), deg_to_rad(72.0), theta)
	var hit_lift := clampf(absf(_hr_x.x) / 12.0, 0.0, 1.0)
	var land_lift := clampf(0.75 * sin(PI * clampf(land_t, 0.0, 1.0)) * land_str, 0.0, 1.0) if land_t >= 0.0 else 0.0
	var stop_lift := clampf(0.55 * sin(PI * clampf(_stop_t, 0.0, 1.0)) * _stop_k, 0.0, 1.0) if _stop_t >= 0.0 else 0.0
	var start_lift := clampf(0.55 * _start_drive() * _start_k, 0.0, 1.0) if _start_t >= 0.0 else 0.0
	var cw := _weld_w * (1.0 - 0.88 * steep_up) * (1.0 - maxf(maxf(hit_lift, land_lift), maxf(stop_lift, start_lift)))
	if cw > 0.001:                                                # Q6: policzek przy kolbie — szyja opuszcza policzek, głowa prostuje wzrok na 0° w oś przyrządów!
		_rot_world(_b["Neck"], Vector3.BACK, -deg_to_rad(CHEEK_NECK) * cw * aim_k)
		_rot_world(_b["Head"], Vector3.BACK, (theta * CHEEK_FOLLOW - deg_to_rad(CHEEK_HEAD)) * cw * aim_k)
		_rot_world(_b["Head"], Vector3.RIGHT, -deg_to_rad(CHEEK_ROLL) * cw * aim_k)
	# wzrok za celem: bez kolby (pistolet, broń biała, stromy kąt w górę) głowa idzie mocniej za kątem, z kolbą oddaje odchylenie
	# kręgosłupa przy celowaniu w górę (`SPINE_AIM_UP` — trzy kości), inaczej oko uciekało ponad lufę.
	var gaze := HEAD_FOLLOW_FREE * theta * (1.0 - cw) - 3.0 * SPINE_AIM_UP * theta * maxf(0.0, sin(theta)) * cw
	_rot_world(_b["Head"], Vector3.BACK, (theta * 0.2 + gaze - deg_to_rad(lean) * 0.5) * aim_k + deg_to_rad(head_hit))
	if aim_k > 0.01 and _armed_now:
		# Dokładne wyzerowanie odchylenia YAW głowy po wszystkich obrotach tułowia/klipu → wzrok 0.0° prosto wzdłuż lufy i muszki!
		var hd_fwd := _gp(_b["Head"]).basis.z
		var yaw_err := atan2(hd_fwd.z, maxf(hd_fwd.x, 0.1))
		_rot_world(_b["Neck"], Vector3.UP, yaw_err * 0.42 * aim_k)
		_rot_world(_b["Head"], Vector3.UP, yaw_err * 0.58 * aim_k)
	_terrain_pose(delta)
	_ground_hips()
	_pose_legs(e)
	if _drag_lift_w > 0.001:                                      # ciągnięty za kostki (po IK stóp): całe nogi w górę wokół bioder (oś poziomo w poprzek nogi)
		for side in ["Left", "Right"]:
			var up_leg: int = _b[side + "UpLeg"]
			var v := _gp(_b[side + "Foot"]).origin - _gp(up_leg).origin
			var h := Vector3(v.x, 0.0, v.z)
			if h.length() > 0.05:
				_rot_world(up_leg, h.normalized().cross(Vector3.UP), deg_to_rad(DRAG_LEG_LIFT) * smoothstep(0.0, 1.0, _drag_lift_w))

## Kostki w świecie 3D (chwyt Żercy, view3d.gd `_drag_feet`): [lewa, prawa].
func ankles() -> Array:
	var to := _sk.global_transform
	return [to * _gp(_b["LeftFoot"]).origin, to * _gp(_b["RightFoot"]).origin]

## Skóra ciągniętego nad podłogą (raport Zerca-AAA etap 2, O4): poza „down” leży w gruncie, a ragdoll, który ją podnosił, przy ciągnięciu nie działa.
## Najniższy punkt otoczki w układzie aktora — pochylenie ciała (`player.gd` `drag_tilt`) go nie zmienia.
func _drag_sit_step(delta: float) -> void:
	var want := 0.0
	var actor := _rag_actor() if _drag_lift_w > 0.0 else null
	if actor != null:
		prepare_rag_hull()
		if _rag_hull != null:
			_rag_hull.tick(delta)
			var low := _rag_hull.lowest_in(_sk, actor.global_transform.affine_inverse() * _sk.global_transform, true)
			want = clampf(0.003 - low, 0.0, DRAG_SIT_MAX) if is_finite(low) else 0.0
	drag_sit = move_toward(drag_sit, want, delta * DRAG_SIT_V)

## Odrodzony po porwaniu (`player.gd` `_drag_reset`): bez uniesionych nóg i podniesienia, od razu.
func drag_snap() -> void:
	_drag_lift_w = 0.0
	drag_lift = 0.0
	drag_sit = 0.0

## Ręce przy upadku i wstawaniu (PLAYER_RAGDOLL_PLAN.md G3): przy `_down` 0,2 broń znika, a ręce przechodziły w jednej klatce z chwytu
## do pozy klipu (dłonie o ok. 0,45 m, przy wstawaniu do 0,9 m). Teraz ręce przechodzą z ostatniej klatki w ARM_SWAP_T. Z kośćmi skrętu
## `_set_hand` oddaje część skrętu dłoni przedramieniu, więc przejście nie może zależeć od tego podziału (test_twist_bones.gd): przedramię
## przechodzi osobno kierunkiem i skrętem wokół własnej osi, a dłoń — obrotem względem klatki piersiowej (rodzica obojczyka).
func _arm_swap(holding: bool, anim: String, delta: float) -> void:
	var near_down := anim == "down" or _down > 0.0
	if holding != _hold_was and near_down and _posed and delta < 0.1 and not _arm_last.is_empty():
		_arm_snap = _arm_last.duplicate()
		_arm_snap_t = 0.0
	_hold_was = holding
	if _arm_snap_t >= 0.0:
		_arm_snap_t += delta
		var k := smoothstep(0.0, ARM_SWAP_T, _arm_snap_t)
		if k >= 1.0 or delta >= 0.1 or _arm_snap.is_empty():
			_arm_snap_t = -1.0
		else:
			for side in ["Left", "Right"]:
				var sh: int = _b[side + "Shoulder"]
				var f: int = _b[side + "ForeArm"]
				var hnd: int = _b[side + "Hand"]
				var hand_to := _arm_hand(side)                           # cel dłoni, zanim ruszą kości wyżej
				for b: int in [sh, _b[side + "Arm"]]:
					if b >= 0:
						_sk.set_bone_pose_rotation(b, (_arm_snap[b] as Quaternion).slerp(_sk.get_bone_pose_rotation(b), k))
				var ax := _sk.get_bone_rest(hnd).origin.normalized()   # oś przedramienia w jego układzie (ku nadgarstkowi)
				var fa := _swing_twist(_arm_snap[f], ax)
				var fb := _swing_twist(_sk.get_bone_pose_rotation(f), ax)
				_sk.set_bone_pose_rotation(f, (fa[0] as Quaternion).slerp(fb[0], k) * (fa[1] as Quaternion).slerp(fb[1], k))
				var up := _arm_hand(side, false)
				_sk.set_bone_pose_rotation(hnd, (up.inverse() * (_arm_snap[hnd] as Quaternion).slerp(hand_to, k)).normalized())
	if not near_down:
		_arm_last.clear()                                           # przejście tylko przy upadku i wstawaniu — poza nimi bez zapisu
		return
	for side in ["Left", "Right"]:
		for part in ARM_SWAP_BONES:
			var b: int = _b[side + part]
			if b >= 0:
				_arm_last[b] = _arm_hand(side) if part == "Hand" else _sk.get_bone_pose_rotation(b)

## Obrót dłoni (`hand` = false: przedramienia) względem klatki piersiowej — rodzica obojczyka — złożony z obrotów lokalnych łańcucha
## ręki, bez przeliczania póz globalnych szkieletu.
func _arm_hand(side: String, hand := true) -> Quaternion:
	var q := Quaternion.IDENTITY
	for part in ARM_SWAP_BONES:
		if part == "Hand" and not hand:
			break
		var b: int = _b[side + part]
		if b >= 0:
			q = q * _sk.get_bone_pose_rotation(b)
	return q

## Rozkład obrotu na wychylenie i skręt wokół osi `ax` (q = wychylenie × skręt): skręt kości wokół własnej osi nie zmienia jej kierunku.
static func _swing_twist(q: Quaternion, ax: Vector3) -> Array:
	var p := Vector3(q.x, q.y, q.z).dot(ax) * ax
	var t := Quaternion(p.x, p.y, p.z, q.w)
	t = t.normalized() if t.length_squared() > 1e-9 else Quaternion.IDENTITY
	return [q * t.inverse(), t]

## Kolano to zawias: zgina się tylko do przodu, w swojej osi, a stopa niewiele skręca się względem goleni. Klipy (także surowe) zginają
## prawie prostą nogę w bok, a biegun IK z kolana klipu powiększa to przy innym celu stopy (bieg: kolano 50–70° w bok, przeprost 27°);
## klip upadku i ragdoll dokładały przeprost 10–16° i skręt kolana do 50°. Obrót samych kości do płaszczyzny zgięcia przenosił ten
## skręt do kostki (do 120° w biegu). Dlatego: (1) kolano obraca się wokół linii biodro–kostka (biodro, kostka i długości bez zmian)
## najdalej KNEE_SWIVEL od przodu z miednicy i stopy — przeprost i wygięcie w bok wracają na przód; (2) udo i goleń obracają się wokół
## własnych osi tak, żeby anatomiczna oś kolana (`_leg_hinge`) leżała w osi zgięcia (prawie prosta noga — w osi z przodu); (3) stopa
## skręcona względem goleni ponad ANKLE_TWIST wraca do granicy (obrót wokół osi goleni). Najpierw na pozie animowanej (cel ragdolla),
## potem `rag` = true po ragdollu: cząstki trzyma już zawias w fizyce (enemy_ragdoll.gd `_solve_knees`), więc kolano zostaje na
## cząstce, a stopa bez własnego skrętu względem goleni celuje w cząstkę palców — z wagą ragdolla.
func _static_unarmed_idle() -> bool:
	return (not _armed_now) and _pump_w < 0.001 and _work_w < 0.001 and _down < 0.01 and _grab_w < 0.01 and not _climbing() and not hit_active() and float(_aw.get("crouch", 0.0)) < 0.01 and float(_aw.get("revive", 0.0)) < 0.01


func _align_knees(rag := false) -> void:
	# R12 P2-1: W statycznym podglądzie bez broni zostawiamy delikatne wyprostowanie kolan z `_pose_legs` (kompensacja krzywizny spodni Meshy; wyłączone przy pompowaniu/pracy/kucaniu)
	if not rag and _static_unarmed_idle() and _stand_w > 0.5:
		return
	var w := smoothstep(0.0, 1.0, _rag_w) if rag and _rag != null else 0.0
	if (rag and w <= 0.0) or _knee_rest.size() < 2 or int(_b.get("Spine1", -1)) < 0:
		return
	var pel := Ragdoll.pelvis(_gp(_b["Hips"]).origin, _gp(_b["Spine1"]).origin, _gp(_b["LeftUpLeg"]).origin, _gp(_b["RightUpLeg"]).origin)
	for side in ["Left", "Right"]:
		var up: int = _b[side + "UpLeg"]
		var kn: int = _b[side + "Leg"]
		var ft: int = _b[side + "Foot"]
		var toe: int = _leg_toe[side]
		var h := _gp(up).origin
		var k := _gp(kn).origin
		var a := _gp(ft).origin
		var foot_g := _gp(ft).basis.orthonormalized()
		var toe_p := _gp(toe).origin if toe >= 0 else a
		var line := (a - h).normalized()
		var rest: Array = _knee_rest[side]
		var front := Ragdoll.hip_front(pel, a - h, rest[0], rest[1])
		var limit := lerpf(180.0, RAG_KNEE_SWIVEL + 5.0, w)
		if not rag:
			var ff: Vector3 = foot_g * (_foot_front[side] as Vector3)   # przód, w który stopa kieruje kolano
			ff -= line * ff.dot(line)
			var fw := KNEE_FOOT * smoothstep(0.2, 0.5, ff.length())     # stopa prawie w linii nogi nie wskazuje przodu
			var mix := front * (1.0 - fw) + ff.normalized() * fw
			front = mix.normalized() if mix.length() > 0.1 else front
			limit = KNEE_SWIVEL
		var k2 := Ragdoll.swivel_knee(h, k, a, front, deg_to_rad(limit))
		if k2.distance_squared_to(k) > 1e-10:
			_point_bone(up, kn, k2)
			k = _gp(kn).origin                                      # `_point_bone` pomija obroty poniżej ok. 0,3°
		var thigh := (k - h).normalized()
		var bend := thigh.cross((a - k).normalized())
		var s := smoothstep(KNEE_BENT.x, KNEE_BENT.y, bend.length())
		var want := bend.normalized() * s + front.cross(line).normalized() * (1.0 - s)
		_roll_to(up, thigh, _leg_hinge[side][0], want)
		_point_bone(kn, ft, a)                                      # obrót uda niesie goleń — z powrotem na kostkę
		_roll_to(kn, (a - k).normalized(), _leg_hinge[side][1], want)
		var shin_b := _gp(kn).basis.orthonormalized()
		var foot := _clamp_ankle(side, shin_b, foot_g)
		if w > 0.0:
			_set_global_basis(ft, shin_b * (_foot_rel[side] as Basis))
			if toe >= 0:
				_point_bone(ft, toe, toe_p)                         # palce na cząstce, stopa bez skrętu względem goleni
			# granicę palców trzyma fizyka (miara z kierunku palców); kość mierzy cały obrót stopy — zapas na różnicę miar
			foot = foot.slerp(_clamp_ankle(side, shin_b, _gp(ft).basis.orthonormalized(), ANKLE_TWIST + RAG_ANKLE_SLACK), w)
		_set_global_basis(ft, foot)

## Stopa (`foot`, przestrzeń szkieletu) skręcona względem goleni (`shin_b`) najwyżej o `limit` (°): skręt to obrót stopy względem
## spoczynku w układzie goleni rozłożony na skręt wokół osi goleni i wychylenie (zgięcie w kostce zostaje).
func _clamp_ankle(side: String, shin_b: Basis, foot: Basis, limit := ANKLE_TWIST) -> Basis:
	var q := ((shin_b.inverse() * foot) * (_foot_rel[side] as Basis).inverse()).get_rotation_quaternion()
	var ax: Vector3 = _shin_ax[side]
	var tw := wrapf(2.0 * atan2(Vector3(q.x, q.y, q.z).dot(ax), q.w), -PI, PI)
	var lim := deg_to_rad(limit)
	var c := clampf(tw, -lim, lim)
	return foot if absf(c - tw) < 1e-5 else Basis((shin_b * ax).normalized(), c - tw) * foot

## Trafienie bez reakcji sprężyny (player.gd: trafienie, które powaliło — `dead` już ustawione — albo trafienie leżącego): strona i rodzaj
## dla kierunku upadku ragdolla (`_rag_start`), a leżącego pchnięcie z dala od źródła. `hit` woła to samo przed reakcją.
func down_hit(from_side: float, kind: String) -> void:
	_hit_side = from_side
	_hit_kind = kind
	_hit_t = 0.0
	_add_wound(from_side, kind)
	if _rag != null and _was_down and from_side != 0.0:
		var actor := _rag_actor()
		if actor != null:                                         # ragdoll w układzie aktora
			_rag.push(actor.global_transform.basis.inverse() * Vector3(-signf(from_side) * RAG_HIT_KICK * _kick_k(kind), 0.15, 0.0))

## Węzeł 3D, pod którym wisi model (view3d.gd `Actor_*` na stopach postaci; w podglądzie — świat Char3D): układ gruntu ragdolla.
func _rag_actor() -> Node3D:
	if _char_node == null or not is_instance_valid(_char_node) or _sk == null:
		return null
	var actor := _char_node.get_parent() as Node3D
	return actor if actor != null and actor.is_inside_tree() else null

## Siła pchnięcia trafienia wg rodzaju (wybuch rzuca mocniej).
static func _kick_k(kind: String) -> float:
	return 2.0 if kind == "blast" else (0.6 if kind == "chip" or kind == "grab" else 1.0)

## Początek upadku (PLAYER_RAGDOLL_PLAN.md G1–G2): ragdoll z pozy klipu i strona, na którą postać pada. Klip „down” pada na plecy, więc
## trafiony od tyłu w pierwszej fazie upadku obraca się ku źródłu (DOWN_TURN_T) i leci z dala od niego. Strona z uskokiem (krawędź pomostu,
## stopień w dół) przegrywa ze stroną z podporą: ciało 2D zostaje na pomoście i tam podnoszą je koledzy. Po porwaniu przez Żercę albo
## wymianie modelu ragdoll rusza od nowa z pozy leżącej — bez pchnięcia, od razu rozluźniony.
func _rag_start(anim: String, delta: float) -> void:
	_hit_t += delta
	var down := anim == "down"
	var fresh := down and not _was_down
	_was_down = down
	if fresh:
		_rag = null
		var rel := signf(_hit_side) * px_flip if _hit_t < RAG_HIT_T else 0.0
		_down_turn = -1.0 if rel < 0.0 else 1.0
	if not down or fresh:
		_hauled = false
	if not down:
		if _down < 0.01:
			_down_turn = 1.0
		return
	_hauled = _hauled or drag_lift > 0.0
	if _rag != null or not ragdoll_on or drag_lift > 0.0 or _drag_lift_w > 0.0:
		return
	var actor := _rag_actor()
	if actor == null:
		return
	var rag := Ragdoll.new("player", _sk, Vector3.ZERO, CHAR_H_M, rag_space)
	if not rag.valid():
		return
	_rag = rag
	_rag.tether = RAG_TETHER
	_rag.limb_k = RAG_LIMB_K
	_rag.tether_drop = RAG_HANG
	var zeta := PackedFloat32Array()
	zeta.resize(_rag.bones.size())
	for i in _rag.bones.size():
		var bn := String(_sk.get_bone_name(_rag.bones[i]))
		zeta[i] = RAG_LEG_ZETA if _rag.parent[i] >= 0 and (bn.contains("Leg") or bn.contains("Foot") or bn.contains("Toe")) else 0.0
	_rag.limb_zeta = zeta
	# kolana jako zawiasy w fizyce (enemy_ragdoll.gd `_solve_knees`): ten sam przód kolana co `_align_knees`
	var at := {}
	for i in _rag.bones.size():
		at[_rag.bones[i]] = i
	var pel := PackedInt32Array()
	for n in ["Hips", "Spine1", "LeftUpLeg", "RightUpLeg"]:
		pel.append(int(at.get(_b[n], -1)))
	var legs := PackedInt32Array()
	var rest := PackedVector3Array()
	for side in ["Left", "Right"]:
		for n in ["UpLeg", "Leg", "Foot"]:
			legs.append(int(at.get(_b[side + n], -1)))
		legs.append(int(at.get(_leg_toe[side], -1)))
		rest.append_array(PackedVector3Array(_knee_rest[side]))
	if not legs.has(-1) and not pel.has(-1):
		_rag.knee_legs = legs
		_rag.knee_rest = rest
		_rag.knee_pelvis = pel
		_rag.knee_swivel = deg_to_rad(RAG_KNEE_SWIVEL)
		_rag.knee_ankle = deg_to_rad(ANKLE_TWIST)
	_rag_snap.clear()
	_rag.solid = false                       # zwłoki nie leżą na powalonym: po jego wstaniu zostałyby w powietrzu (zastygają)
	var lying := not fresh and _down > 0.5
	_rag_t = RAG_CONTACT + RAG_RELAX + RAG_FADE if lying else 0.0
	if _hauled:
		_rag.warm = RAG_WARM
		_rag.alone = true
	_rag_w = 0.0
	_rag_land = INF
	_rag_edge = INF
	_rag_lift = 0.0
	_rag_drop_v = 0.0
	_rag.place((rag_space.plane if rag_space != null else Transform3D.IDENTITY) * actor.global_transform)
	if fresh:
		var back := -px_flip * _down_turn                         # x świata, w którą stronę leci głowa
		if _fall_drop(back) > Ragdoll.DROP_EDGE and _fall_drop(-back) <= Ragdoll.DROP_EDGE:
			_down_turn = -_down_turn
		var rel_end := signf(_hit_side) * px_flip * _down_turn if _hit_t < RAG_HIT_T else 0.0
		_rag.impulse = Vector3(-rel_end * RAG_KICK * _kick_k(_hit_kind), 0.32 if rel_end != 0.0 else 0.0, 0.0)
	prepare_rag_hull()                           # zwykle gotowa od budowy aktora (view3d.gd) — tu tylko gdy nikt jej nie przygotował (testy)
	_rag_hull.reset()
	var to := actor.global_transform.affine_inverse() * _sk.global_transform
	var pm := _rag_hull.points_in(_sk, to)
	var skip := PackedByteArray()
	skip.resize(_sk.get_bone_count())
	for b in _sk.get_bone_count():
		var n := String(_sk.get_bone_name(b))
		skip[b] = 1 if n.begins_with("braid") or n.begins_with("gear_") else 0     # warkocz i ekwipunek na sprężynach — bez wpływu na promienie
	_rag.fit_skin(_sk, to, pm[0], pm[1], skip)

## Otoczka skóry ragdolla powalonego (`_rag_start`) — raz na model i wygląd. view3d.gd woła to przy budowie aktora i po zmianie wyglądu,
## jak enemy3d.gd `_prepare_hull` przy budowie modelu: budowa z 54–67 tys. wierzchołków skóry trwa ok. 40–55 ms (w oknie dłużej — siatki
## czytane z karty), więc przy pierwszym powaleniu gracza przycinała grę do ok. 150 ms.
func prepare_rag_hull() -> void:
	if _char_node == null or not is_instance_valid(_char_node) or _sk == null:
		return
	var key := _char_node.scene_file_path + "/" + _char_name
	if _rag_hull != null and _rag_hull_key == key:
		return
	var skip_mesh := PackedStringArray(RAG_GEAR)
	for mi in _char_node.find_children("*", "MeshInstance3D", true, false):
		if (mi as MeshInstance3D).layers == 2:
			skip_mesh.append(String(mi.name))                 # kopie z przebiegu normalnych (`_normal_clones`), także plecaka
	_rag_hull = SkinHull.new(SkinHull.build(_char_node as Node3D, _sk, skip_mesh, 2, "char3d:" + key))
	_rag_hull_key = key
	_rag_hull.mains(_sk)

## Największy uskok pod linią upadku (m): podpora w RAG_FALL_X od stóp w stronę `dir` (x świata).
func _fall_drop(dir: float) -> float:
	var worst := 0.0
	for d in RAG_FALL_X:
		worst = maxf(worst, _rag.drop_at(dir * float(d)))
	return worst

## Ragdoll na pozie upadku (po pozie ciała i rąk): napęd tułowia jak u zwłok (enemy3d.gd `_apply_ragdoll`) do kontaktu, potem tylko obrót
## i napięcie RAG_TONE; otoczka skóry nad gruntem. Wstawanie i porwanie przez Żercę: napęd znów pełny (ragdoll dogania klip),
## a udział schodzi do zera w RAG_OUT.
func _rag_apply(anim: String, delta: float) -> void:
	if _rag == null:
		return
	var actor := _rag_actor()
	if actor == null:
		return
	_rag_t += delta
	var leaving := anim != "down" or drag_lift > 0.0 or not ragdoll_on
	_rag_w = move_toward(_rag_w, 0.0 if leaving else 1.0, delta / (RAG_OUT if leaving else RAG_IN))
	if leaving and _rag_w <= 0.0:
		_rag = null
		return
	var contact := minf(RAG_CONTACT, minf(_rag_land, _rag_edge))
	var hold := _rag_land < RAG_CONTACT and not leaving
	var free := 0.0 if leaving else smoothstep(contact, contact + RAG_RELAX, _rag_t)
	var limb := 1.0 if leaving else lerpf(1.0, RAG_TONE, smoothstep(contact + RAG_RELAX, contact + RAG_RELAX + RAG_FADE, _rag_t))
	var torso_k := lerpf(RAG_TORSO_K.x, RAG_TORSO_K.y, free) * limb
	var w := smoothstep(0.0, 1.0, _rag_w)
	# uśpione ciało (leży, nic go nie rusza) tylko powtarza ułożenie: bez kroku fizyki i otoczki skóry (ok. 1 ms na klatkę mniej);
	# budzi je trafienie (`push`), drgawki wykrwawiania, wstawanie i porwanie
	var idle := _rag.asleep and not leaving and dying <= 0.0 and w >= 1.0
	if idle and not _rag_snap.is_empty():
		for s in _rag_snap:
			_sk.set_bone_pose_position(s[0], s[1])
			_sk.set_bone_pose_rotation(s[0], s[2])
		return
	_rag_snap.clear()
	_rag.apply(actor, _sk, null, Transform3D.IDENTITY, 0.0 if idle else delta, w, w, false, torso_k, free, limb, hold, self)
	if _rag.supported:
		_rag_land = minf(_rag_land, _rag_t)
	if _rag.over_drop:
		_rag_edge = minf(_rag_edge, _rag_t)
	# Resztę skóry pod gruntem (poza punktami skóry z fizyki) wyrównuje otoczka: w górę od razu, w dół nie szybciej niż swobodny spadek;
	# na zwłokach, pomoście i nad uskokiem — tylko w górę (enemy3d.gd `_apply_ragdoll`).
	var to := actor.global_transform.affine_inverse() * _sk.global_transform
	_rag_hull.tick(delta)
	var low := INF if idle else _rag_hull.lowest_in(_sk, to, true, _rag if _rag.edge else null)
	if is_finite(low):
		var want := 0.003 - low
		if _rag.supported or (_rag.edge and low > RAG_PULL):
			want = maxf(want, 0.0)
		_rag_drop_v = _rag_drop_v + 9.81 * delta if want < _rag_lift else 0.0
		_rag_lift = maxf(want, _rag_lift - _rag_drop_v * delta)
	# puszczony przez Żercę: aktora podnosi jeszcze malejące `drag_sit`, więc otoczka dokłada tylko resztę — oba naraz unosiły ciało dwa razy
	var up := _rag_lift - drag_sit if _hauled and not leaving else _rag_lift * w
	Ragdoll.move_roots(_sk, Transform3D(Basis.IDENTITY, to.basis.inverse() * Vector3(0.0, up, 0.0)))
	if idle:
		# poza klipu pod uśpionym ciałem stoi (koniec klipu), więc lokalne pozy kości ragdolla wystarczy powtarzać
		var moved := {}
		for b in _sk.get_bone_count():
			if _sk.get_bone_parent(b) < 0:
				moved[b] = true
		for b in _rag.joints:
			moved[b] = true
		for b: int in moved:
			_rag_snap.append([b, _sk.get_bone_pose_position(b), _sk.get_bone_pose_rotation(b)])

## Reakcja na trafienie (A1) — z player.gd po zmianie replikowanego `hit_seq`. `from_side`: −1 / +1 strona świata, z której przyszło
## trafienie (0 = z góry albo z miejsca: tylko ugięcie i głowa w dół), `kind`: jeden z HIT_KINDS. Impuls dodaje się do trwającego ruchu.
func hit(from_side: float, kind: String) -> void:
	down_hit(from_side, kind)
	var r: Dictionary = HIT_REACT.get(kind, HIT_REACT["bullet"])
	var rel := signf(from_side) * px_flip                          # +1 z przodu, −1 z tyłu (oś szkieletu: +x = przód)
	var dir_t := -rel if rel != 0.0 else 0.3                       # z przodu tułów w tył, z tyłu do przodu; z góry lekko do przodu
	var dir_h := 1.0 if rel > 0.0 else -1.0                        # z przodu głowa w tył, z tyłu i z góry w dół
	var amp := Vector4(float(r.get("torso", 0.0)) * dir_t, float(r.get("head", 0.0)) * dir_h,
		float(r.get("drop", 0.0)), float(r.get("sway", 0.0)) * -rel)
	_hr_v += amp * (HIT_OMEGA / _hit_peak_k())
	_hr_keep = float(r.get("keep", 1.0))
	hit_count += 1
	var st := float(r.get("step", 0.0))
	if st > 0.0 and rel != 0.0 and _down < 0.01 and _grab_w < 0.01 and not _climbing():
		# krok ratunkowy: stopa po stronie pchnięcia (z przodu — tylna) cofa się pod przesunięte ciało, druga stoi
		var lx := _gp(_b["LeftFoot"]).origin.x
		var rx := _gp(_b["RightFoot"]).origin.x
		_hr_step = st * -rel
		_hr_step_side = ("Left" if lx < rx else "Right") if rel > 0.0 else ("Left" if lx > rx else "Right")
		_hr_step_t = 0.0

## Szarpnięcie pasażera przy nagłym zatrzymaniu drezyny (HANDCAR_RIDE_PLAN.md E4): tułów rzuca w stronę `world_dir` (−1 / +1 świata),
## przednia stopa w tę stronę robi krok wyrównujący. Ta sama sprężyna i krok co reakcja na trafienie z przeciwnej strony (`hit`), bez
## licznika trafień. `k`: siła 0..1 (z różnicy prędkości).
func lurch(world_dir: float, k := 1.0) -> void:
	var fwd := signf(world_dir) * px_flip                          # +1: do przodu postaci
	if fwd == 0.0 or _down >= 0.01 or _grab_w >= 0.01 or _climbing():
		return
	_hr_v += Vector4(float(LURCH["torso"]) * fwd, -float(LURCH["head"]) * fwd, float(LURCH["drop"]), float(LURCH["sway"]) * fwd) * k * (HIT_OMEGA / _hit_peak_k())
	_hr_keep = 1.0
	var lx := _gp(_b["LeftFoot"]).origin.x
	var rx := _gp(_b["RightFoot"]).origin.x
	_hr_step = float(LURCH["step"]) * k * fwd
	_hr_step_side = ("Left" if lx > rx else "Right") if fwd > 0.0 else ("Left" if lx < rx else "Right")
	_hr_step_t = 0.0

## Szczyt odpowiedzi sprężyny reakcji na jednostkowy impuls prędkości × HIT_OMEGA (impuls ω / k daje szczyt równy amplitudzie).
static func _hit_peak_k() -> float:
	var wd := sqrt(1.0 - HIT_ZETA * HIT_ZETA)
	return exp(-HIT_ZETA / wd * atan2(wd, HIT_ZETA))

## Krok sprężyny reakcji (podkroki AIM_STEP), z limitami serii trafień.
func _hit_step(delta: float) -> void:
	if _hr_step_t >= 0.0:
		_hr_step_t += delta
		if _hr_step_t >= HIT_STEP_T.z:
			_hr_step_t = -1.0
	if _hr_x == Vector4.ZERO and _hr_v == Vector4.ZERO:
		return
	var n := maxi(1, ceili(delta / AIM_STEP))
	var h := delta / float(n)
	for i in n:
		_hr_v += (-HIT_OMEGA * HIT_OMEGA * _hr_x - 2.0 * HIT_ZETA * HIT_OMEGA * _hr_v) * h
		_hr_x += _hr_v * h
	var lim := Vector4(HIT_TORSO_MAX, HIT_HEAD_MAX, HIT_DROP_MAX, HIT_SWAY_MAX)
	for k in 4:
		if absf(_hr_x[k]) > lim[k]:
			_hr_x[k] = signf(_hr_x[k]) * lim[k]
			if signf(_hr_v[k]) == signf(_hr_x[k]):
				_hr_v[k] = 0.0
	if _hr_x.abs().dot(Vector4(1.0, 1.0, 100.0, 100.0)) < 0.01 and _hr_v.abs().dot(Vector4(1.0, 1.0, 100.0, 100.0)) < 0.05:
		_hr_x = Vector4.ZERO
		_hr_v = Vector4.ZERO

## Zeruje reakcję na trafienie (testy, nowy model).
func clear_hit() -> void:
	_hr_x = Vector4.ZERO
	_hr_v = Vector4.ZERO
	_hr_step_t = -1.0
	_hr_dsr = Vector3.ZERO
	_hr_dsl = Vector3.ZERO

## Trwa reakcja na trafienie (ruch sprężyny albo krok ratunkowy)?
func hit_active() -> bool:
	return _hr_x != Vector4.ZERO or _hr_v != Vector4.ZERO or _hr_step_t >= 0.0

## Przesunięcie stopy w kroku ratunkowym (oś szkieletu, m) — wychodzi, stoi, wraca z uniesieniem.
func _hit_step_off(side: String) -> Vector3:
	if _hr_step_t < 0.0 or side != _hr_step_side:
		return Vector3.ZERO
	var t := _hr_step_t
	var k := 0.0
	var lift := 0.0
	if t < HIT_STEP_T.x:
		var u := t / HIT_STEP_T.x
		k = smoothstep(0.0, 1.0, u)
		lift = sin(PI * u)
	elif t < HIT_STEP_T.y:
		k = 1.0
	else:
		var u := (t - HIT_STEP_T.y) / (HIT_STEP_T.z - HIT_STEP_T.y)
		k = 1.0 - smoothstep(0.0, 1.0, u)
		lift = sin(PI * u)
	return Vector3(_hr_step * k, HIT_STEP_LIFT * lift, 0.0)

## Przesadzenie (A4) co klatkę, przed pozą: hamowanie (spadek prędkości) napina sprężynę odchylenia tułowia — po zatrzymaniu wraca
## z lekkim wybiegiem do przodu; strzał z ciężkiej broni na postoju odsuwa tylną stopę o pół kroku, po ~0,36 s wraca.
func _accent_motion(delta: float, anim: String, speed: float) -> void:
	if delta >= 0.1 or accent <= 0.0 or not _posed:
		_acc_brake = 0.0
		_acc_lean = 0.0
		_acc_lean_v = 0.0
		_acc_step = 0.0
		return
	var decel := (_speed_was - speed) / maxf(delta, 0.001)
	if _speed_was > 30.0 and decel > 0.0 and anim != "jump" and anim != "fall" and anim != "down":
		_acc_brake = maxf(_acc_brake, clampf(decel / ACC_BRAKE_DECEL, 0.0, 1.0))
	_acc_brake = move_toward(_acc_brake, 0.0, delta / 0.12)
	var target := -ACC_BRAKE_LEAN * accent * _acc_brake
	var steps := ceili(delta / AIM_STEP)
	var h := delta / float(maxi(steps, 1))
	for i in steps:
		_acc_lean_v += ((target - _acc_lean) * ACC_SPRING.x * ACC_SPRING.x - _acc_lean_v * 2.0 * ACC_SPRING.y * ACC_SPRING.x) * h
		_acc_lean += _acc_lean_v * h
	var heavy := fire_t >= 0.0 and fire_t < 0.36 and _heavy_gun() and anim == "idle" and speed < 10.0 and _down < 0.01 \
			and _grab_w < 0.01 and not _turn_on and work == 0.0
	if heavy and _acc_step <= 0.0 and _foot_tgt.has("Left") and _foot_tgt.has("Right"):
		_acc_step_side = "Left" if (_foot_tgt["Left"] as Vector3).x < (_foot_tgt["Right"] as Vector3).x else "Right"
	_acc_step = move_toward(_acc_step, 1.0 if heavy else 0.0, delta / (0.12 if heavy else 0.22))

## Ruszanie z miejsca i zatrzymanie z biegu (A3b): start krzywych z przejścia stanu, wygaszanie przy ponownej zmianie.
func _start_stop_motion(delta: float, anim: String, speed: float) -> void:
	var prev := _ss_prev
	_ss_prev = anim
	if delta >= 0.1 or transitions <= 0.0 or not _posed:
		_stop_t = -1.0
		_start_t = -1.0
		_ss_vmax = speed
		return
	var stepping := anim == "run" or anim == "crouch_walk"
	var was_stepping := prev == "run" or prev == "crouch_walk"
	var still := anim == "idle" or anim == "crouch"
	_ss_vmax = maxf(speed, _ss_vmax - delta * 120.0)              # hamowanie trwa ok. 4 klatki — siła ze szczytu sprzed niego
	if not _climb_free():
		_stop_k = 0.0
		_start_k = 0.0
	elif was_stepping and still and _ss_vmax > 30.0:
		_stop_t = 0.0
		var crouch := anim == "crouch"
		_stop_k = clampf(_ss_vmax / (SS_FULL_V_CROUCH if crouch else SS_FULL_V), 0.0, 1.0) * (SS_CROUCH if crouch else 1.0)
		if _start_t >= 0.0:                                        # zatrzymanie w trakcie wypadu: ciało już pochylone — mniej przysiadu,
			_stop_k *= 1.0 - _start_drive() * _start_k              # żeby obie krzywe nie złożyły się w skok pozy
	elif stepping and (prev == "idle" or prev == "crouch") and _speed_was < 15.0:
		_start_t = 0.0
		_start_k = SS_CROUCH if anim == "crouch_walk" else 1.0
	if _stop_t >= 0.0:
		_stop_t += delta / STOP_T
		if not still:
			_stop_k = move_toward(_stop_k, 0.0, delta / 0.1)        # znów rusza (albo skok) w trakcie przysiadu
		if _stop_t >= 1.0 or _stop_k <= 0.0:
			_stop_t = -1.0
	if _start_t >= 0.0:
		_start_t += delta / START_T
		if not stepping:
			_start_k = move_toward(_start_k, 0.0, delta / 0.1)
		if _start_t >= 1.0 or _start_k <= 0.0:
			_start_t = -1.0

## Krzywe A3b: [pochylenie °, ugięcie m] w tej klatce (0 poza oknami; ciągłe na początku i końcu).
func _start_stop_pose() -> Vector2:
	var out := Vector2.ZERO
	if _stop_t >= 0.0:
		var dip := sin(PI * pow(clampf(_stop_t / 0.75, 0.0, 1.0), 0.6))
		var fol := sin(PI * pow(clampf(_stop_t / 0.7, 0.0, 1.0), 0.7)) - 0.25 * sin(PI * clampf((_stop_t - 0.7) / 0.3, 0.0, 1.0))
		out += Vector2(STOP_LEAN * fol, STOP_DROP * dip) * _stop_k
	if _start_t >= 0.0:
		out += Vector2(START_LEAN, START_DROP) * _start_drive() * _start_k
	return out * transitions


## 0..1 krzywej wypadu: płynne wejście do szczytu w 30% okna (ok. 0,09 s — gra rozpędza postać w ok. 0,08 s; ostrzejsze wejście
## dokładało ok. 5° tułowia w pierwszej klatce) i łagodne zejście.
func _start_drive() -> float:
	var t := clampf(_start_t, 0.0, 1.0)
	return smoothstep(0.0, 0.3, t) if t < 0.3 else 0.5 + 0.5 * cos(PI * (t - 0.3) / 0.7)

## Broń z ciężkim odrzutem (klip `combat_fire_heavy`: strzelby, granatnik, szyna).
func _heavy_gun() -> bool:
	return Motion.fire_clip(_gun_key) == "combat_fire_heavy"

## Pół kroku tylnej stopy przy strzale z ciężkiej broni (oś szkieletu, m): w tył z uniesieniem w ruchu, stoi, wraca.
func _acc_step_off(side: String) -> Vector3:
	if _acc_step <= 0.0 or side != _acc_step_side:
		return Vector3.ZERO
	return Vector3(-ACC_HEAVY_STEP * accent * smoothstep(0.0, 1.0, _acc_step), ACC_HEAVY_LIFT * accent * sin(PI * _acc_step), 0.0)

## Wybieg tułowia po zwrocie: szybko dalej w stronę obrotu, wolniej z powrotem z małym odbiciem (0 na początku i końcu, ułamek ACC_TURN_YAW).
func _acc_turn_curve() -> float:
	if _acc_turn_t < 0.0:
		return 0.0
	var u := clampf(_acc_turn_t / ACC_TURN_T, 0.0, 1.0)
	return sin(1.8 * PI * u) * exp(-2.2 * u) * (1.0 - u)

## Wejście z player.gd co klatkę przed update(): y stóp ciała 2D (px, świat) i sonda gruntu (pusta = w powietrzu, upadek).
func terrain(body_y_px: float, probe: Callable) -> void:
	_body_y = body_y_px
	_probe = probe

## Kostka stopy w osi x szkieletu (+x = przód) — ta sama mieszanka co cel stopy w `_pose_legs`, przed IK.
func _foot_x(side: String) -> float:
	var rest_x := _sk.get_bone_global_rest(_b[side + "Foot"]).origin.x
	var x := _origin_x + ((_leg_mix(side)[0]) as Vector3).x
	if _clip_w > 0.0:
		x += ((_clip_foot[side] as Transform3D).origin.x - rest_x) + _clip_w * (rest_x - _origin_x)
		x = _stretch_x(side, x)
	if _stand_w > 0.001:
		x = lerpf(x, (_stand_foot[side] as Transform3D).origin.x, _stand_w)
	if _clip_w > 0.0 and not is_nan(float(_plant[side])):           # przytrzymana stopa (`_plant_foot`): grunt pod nią, nie pod pozą
		var lx := float(_plant[side]) - _travel
		x = lx if float(_plant_u[side]) < 0.0 else lerpf(lx, x, smoothstep(0.0, 1.0, clampf(float(_plant_u[side]), 0.0, 1.0)))
	return x

## x celu stopy z klipu po rozsunięciu / zsunięciu kroku wokół środka toru stopy (`_stride_k`, `_step_rate`) — ten sam w `_pose_legs`
## i w sondzie gruntu (`_foot_x`), żeby stopa stawała tam, gdzie sonda sprawdziła grunt.
func _stretch_x(side: String, x: float) -> float:
	if absf(_stride_k - 1.0) <= 0.001:
		return x
	var sm := _stride_mid(side)
	return x + (x - float(sm[0])) * (_stride_k - 1.0) * float(sm[1])

## Grunt pod stopą o kostce w `x` (oś szkieletu) z sondy: [px w górę względem stóp ciała albo NAN, nachylenie (rad, + czubek w górę)].
## Stopa opiera się na wyższym z punktów pod piętą i czubkiem.
## `margin` (m) wydłuża stopę w obie strony — przy lądowaniu tuż za krawędzią stopnia stopa staje na wyższym, czubkiem nad krawędzią.
func _ground_at(x: float, z: float, margin := 0.0) -> Array:
	var heel := float(_probe.call(_to_px(Vector3(x + FOOT_HEEL - margin, 0.0, z)).x))
	var toe := float(_probe.call(_to_px(Vector3(x + FOOT_TOE + margin, 0.0, z)).x))
	var g := NAN
	if not is_nan(heel) or not is_nan(toe):
		g = maxf(heel if not is_nan(heel) else -INF, toe if not is_nan(toe) else -INF)
	var tilt := 0.0
	if not is_nan(heel) and not is_nan(toe):
		# czubek stopy patrzy w stronę `_to_px` dodatniego x szkieletu — nachylenie liczone wzdłuż stopy w jej własnym kierunku
		var run := absf(_to_px(Vector3(FOOT_TOE - FOOT_HEEL, 0.0, 0.0)).x) / WP_PER_M
		if run > 0.05:
			tilt = clampf(atan2((toe - heel) / WP_PER_M, run), -deg_to_rad(FOOT_TILT_MAX), deg_to_rad(FOOT_TILT_MAX))
	return [g, tilt]

## Linia terenu pod biodrami (px świata, y w dół): średni grunt w oknie ±LINE_HALF wokół ciała. Na schodach wypada przez środki stopni,
## na skosie leży na nim; nie zależy od wysokości ciała 2D (podskoki przy zejściu z krawędzi), bo sonda mierzy grunt świata.
func _terrain_line() -> float:
	var c := float(_probe.call(0.0))
	var total := 0.0
	var n := 0
	var sxg := 0.0
	var sxx := 0.0
	var sx := 0.0
	var n_w := 0.0
	var prev := NAN
	_line_riser = 0.0
	for i in LINE_SAMPLES:
		var dx := lerpf(-LINE_HALF, LINE_HALF, float(i) / float(LINE_SAMPLES - 1))
		var g := float(_probe.call(dx))
		if not is_nan(g) and not is_nan(prev):
			_line_riser = maxf(_line_riser, absf(g - prev))
		prev = g
		if not is_nan(c):
			var lim := absf(dx) * LINE_SLOPE + LINE_STEP
			if not is_nan(g) and g > c + lim:
				continue                                              # ściana obok (sonda trafia w wierzch kafla nad podłogą)
			g = c - lim if is_nan(g) else maxf(g, c - lim)
		if is_nan(g):
			continue
		var wt := 0.5 if i == 0 or i == LINE_SAMPLES - 1 else 1.0
		total += g * wt
		n_w += wt
		n += 1
		sxg += dx * g * wt
		sxx += dx * dx * wt
		sx += dx * wt
	if n == 0:
		_line_slope = 0.0
		return _body_y - (c if not is_nan(c) else 0.0)
	var den := sxx - sx * sx / n_w
	_line_slope = (sxg - sx * total / n_w) / den if den > 1.0 else 0.0    # nachylenie (px w górę na px w prawo świata), regresja liniowa
	return _body_y - total / n_w

## Grunt stopy w kroku (px w górę względem stóp ciała, nachylenie): w podporze wysokość z chwili lądowania (stopa nie spada z krawędzi
## stopnia, gdy ciało przejdzie dalej), w locie z wysokości oderwania na grunt przewidzianego lądowania — faza lądowania i x stopy
## z klipu (`_contact_events`), droga postaci do tej chwili — nie niżej niż grunt pod stopą. Ustawia `_ft[side]` (też waga „w” do sięgania).
## `free`: zeskok z dużego stopnia — ciało 2D w powietrzu, żadna stopa nie stoi (stopa w podporze klipu leci do lądowania).
func _step_ground(side: String, x: float, z: float, under: Array, ev: Dictionary, delta: float, free := false) -> Array:
	var e: Array = ev.get(side, [])
	var st: Dictionary = _ft[side]
	var under_abs := _body_y - float(under[0]) if not is_nan(float(under[0])) else NAN
	if e.is_empty():
		_ft[side] = {}
		return [float(under[0]) if not is_nan(float(under[0])) else 0.0, float(under[1])]
	var dir := signf(_cyc_rate)
	var u := fposmod(_phase / TAU, 1.0)
	var td := float(e[0]) if dir > 0.0 else float(e[1])           # początek podpory w kierunku biegu fazy
	var lo := float(e[1]) if dir > 0.0 else float(e[0])
	var x_td := _stretch_x(side, float(e[2]) if dir > 0.0 else float(e[3]))
	var span := fposmod((lo - td) * dir, 1.0)                    # długość podpory (część cyklu)
	var since := fposmod((u - td) * dir, 1.0)                    # od lądowania
	var g_abs := NAN
	var tilt := 0.0
	var early := free
	if not early and _big_w < 0.5 and since < span and bool(st.get("c", false)) and not is_nan(_line_abs) and not is_nan(float(st.get("lock", NAN))):
		# zbieganie: stopa za biodrami wysoko nad linią terenu odrywa się, zanim klip skończy podporę (dalej leci jak w locie)
		var behind := (_foot_x(side) - _gp(_b["Hips"]).origin.x) * signf(_v_skel) < 0.0
		early = behind and (_line_abs - float(st["lock"])) / WP_PER_M > LIFT_ABOVE
	if since < span and not early and not bool(st.get("up", false)):
		if not bool(st.get("c", false)) or is_nan(float(st.get("lock", NAN))):
			var land := float(st.get("to", NAN))                  # właśnie wylądowała: na przewidzianym gruncie, chyba że pod stopą jest wyżej
			var near: Array = _ground_at(x, z, LAND_MARGIN)
			if not is_nan(float(near[0])):
				under_abs = _body_y - float(near[0])
			if is_nan(land):
				land = under_abs
			elif not is_nan(under_abs):
				land = minf(land, under_abs)
			st["lock"] = land if not is_nan(land) else _body_y
			st["c"] = true
			st["to"] = NAN
			st.erase("s0")
		g_abs = float(st["lock"])
		tilt = float(under[1])
		st["w"] = 1.0
	else:
		if since < span:
			st["up"] = true                                          # oderwana wcześniej: do końca tej podpory klipu w locie
		if bool(st.get("c", false)) or not st.has("from"):
			var from := float(st.get("lock", NAN))
			st["from"] = from if not is_nan(from) else (under_abs if not is_nan(under_abs) else _body_y)
			st["c"] = false
			st["lock"] = NAN
		if free:
			st["from"] = maxf(float(st["from"]), _body_y)            # zeskok: stopa oderwana od stopnia idzie w dół z ciałem, nie podkurcza się pod nim
		if since >= span:
			st["up"] = false
			if not st.has("s0"):
				st["s0"] = since
		elif not st.has("s0"):
			st["s0"] = since                                         # początek lotu (wczesne oderwanie — jeszcze w podporze klipu)
		var s0 := float(st["s0"])
		var s := clampf(fposmod(since - s0, 1.0) / maxf(fposmod(1.0 - s0, 1.0), 0.01), 0.0, 1.0)
		var t_to := (1.0 - since) / maxf(absf(_cyc_rate), 0.05)    # s do lądowania
		var land := _ground_at(x_td + _v_skel * t_to, z, LAND_MARGIN)
		var land_abs := _body_y - float(land[0]) if not is_nan(float(land[0])) else float(st.get("to", NAN))
		if is_nan(land_abs):
			land_abs = float(st["from"])
		var to := float(st.get("to", NAN))
		st["to"] = land_abs if is_nan(to) else lerpf(to, land_abs, 1.0 - exp(-LAND_RATE * delta))
		var k := smoothstep(0.0, 1.0, s)
		g_abs = lerpf(float(st["from"]), float(st["to"]), k)
		var near: Array = _ground_at(x, z, LAND_MARGIN)              # nad gruntem pod sobą (krawędź stopnia pod stopą w locie, z zapasem na narożnik)
		if not is_nan(float(near[0])):
			g_abs = minf(g_abs, _body_y - float(near[0]))
		tilt = float(land[1]) * k
		st["w"] = smoothstep(0.7, 1.0, s)                           # tuż przed lądowaniem stopa też musi sięgnąć
	_ft[side] = st
	return [_body_y - g_abs, tilt]

## Teren pod postacią (sonda player.gd): stopy na gruncie, biodra na linii terenu w ruchu, nad niższą stopą na postoju.
func _terrain_pose(delta: float) -> void:
	_dip_step(delta)
	var sum := 0.0
	for v in _aw.values():
		sum += float(v)
	var air := (float(_aw.get("jump", 0.0)) + float(_aw.get("fall", 0.0))) / maxf(sum, 0.0001)
	var on := _probe.is_valid() and not is_nan(_body_y) and _down < 0.01 and _grab_w < 0.01 and not _climbing()
	_terrain_w = move_toward(_terrain_w, (1.0 - air) if on else 0.0, delta / 0.12)
	if not on or _terrain_w <= 0.001:
		_foot_abs.clear()
		_hip_abs = _body_y
		_line_abs = NAN
		_reach_drop = 0.0
		terrain_step_w = 0.0
		for side in ["Left", "Right"]:
			_foot_g[side] = 0.0
			_foot_tilt[side] = 0.0
			_ft[side] = {}
		hip_terrain = 0.0
		ground_m = 0.0
		_big_w = move_toward(_big_w, 0.0, delta / 0.6)
		terrain_steep = move_toward(terrain_steep, 0.0, delta * STEEP_RATE)
		return
	# krok: stany kroku z klipem i zmierzoną podporą; poza nimi (postój, kucanie, pchanie) — grunt pod stopą jak dawniej
	var ev := _events_now() if _clip_w > 0.0 else {}
	var stepping := absf(_cyc_rate) > 0.05 and not ev.is_empty()
	var w_target := (float(_aw.get("run", 0.0)) + float(_aw.get("crouch_walk", 0.0))) / maxf(sum, 0.0001) if stepping else 0.0
	terrain_step_w = move_toward(terrain_step_w, w_target, delta / 0.15)
	var kf := 1.0 - exp(-FOOT_GROUND_RATE * delta)
	var lowest := 0.0
	for side in ["Left", "Right"]:
		var x := _foot_x(side)
		var z := _sk.get_bone_global_rest(_b[side + "Foot"]).origin.z
		var under := _ground_at(x, z)
		var g := float(under[0]) if not is_nan(float(under[0])) else 0.0   # brak gruntu w zasięgu sondy: stopa na wysokości ciała
		var target_abs := _body_y - g
		_foot_abs[side] = target_abs if not _foot_abs.has(side) else lerpf(float(_foot_abs[side]), target_abs, kf)
		var g_px := _body_y - float(_foot_abs[side])
		var tilt := float(under[1])
		if stepping and terrain_step_w > 0.001:
			var gs := _step_ground(side, x, z, under, ev, delta, _big_w > 0.5 and _body_vy > BIG_FALL_VY)
			g_px = lerpf(g_px, float(gs[0]), terrain_step_w)
			tilt = lerpf(tilt, float(gs[1]), terrain_step_w)
		else:
			_ft[side] = {}
		_foot_g[side] = clampf(g_px / WP_PER_M, -TERRAIN_DOWN, TERRAIN_UP)
		_foot_tilt[side] = lerpf(float(_foot_tilt[side]), tilt, kf)
		lowest = minf(lowest, (_body_y - float(_foot_abs[side])) / WP_PER_M)
	# postój: biodra schodzą tyle, żeby niższa stopa sięgnęła
	var want_abs := _body_y - maxf(lowest, -HIP_TERRAIN_MAX) * WP_PER_M
	_hip_abs = want_abs if is_nan(_hip_abs) else lerpf(_hip_abs, want_abs, 1.0 - exp(-HIP_TERRAIN_RATE * delta))
	var shift := clampf((_body_y - _hip_abs) / WP_PER_M, -HIP_TERRAIN_MAX, TERRAIN_UP)
	var root := 0.0
	if terrain_step_w > 0.001:
		# ruch: biodra na linii terenu (świat), niżej, gdy stopa w podporze nie sięga gruntu
		# linia nie dalej od gruntu niż ROOT_FEET: przepaść albo ściana w oknie obok równego gruntu (bieg od krawędzi dołu) nie zapada modelu
		# — względem gruntu pod środkiem ciała: na dużym stopniu (schodki terenu, 1,3 m) model schodzi, dopiero gdy środek ciała minie krawędź,
		# zamiast kucać przy niej; na drobnych schodach (±0,33 m od linii) ograniczenie prawie nie działa
		var line := _terrain_line()
		# duży stopień w oknie (schodki terenu 16 px): linia terenu zjeżdżałaby po skosie przez krawędź, zanim ciało ją minie —
		# model jedzie wtedy z ciałem 2D (zeskok w biegu), a lądowanie amortyzują biodra (`_dip_step`); szybko wchodzi, wolno gaśnie
		# (między krawędziami stopni okno ich nie widzi)
		var big_t := 1.0 if _line_riser > BIG_STEP else 0.0
		_big_w = move_toward(_big_w, big_t, delta / (0.08 if big_t > _big_w else 0.6))
		var under_c := float(_probe.call(0.0))
		if not is_nan(under_c):
			line = clampf(line, _body_y - under_c - ROOT_FEET * WP_PER_M, _body_y - under_c + ROOT_FEET * WP_PER_M)
		_line_abs = line if is_nan(_line_abs) else lerpf(_line_abs, line, 1.0 - exp(-LINE_RATE * delta))
		terrain_steep = lerpf(terrain_steep, clampf(absf(_line_slope), 0.0, 1.0) * terrain_step_w, 1.0 - exp(-STEEP_RATE * delta))
		var line_shift := (_body_y - _line_abs) / WP_PER_M * (1.0 - _big_w)
		var need := 0.0
		for side in ["Left", "Right"]:
			var w := float((_ft[side] as Dictionary).get("w", 0.0))
			if w <= 0.0:
				continue
			var start := _gp(_b[side + "UpLeg"]).origin + Vector3.UP * line_shift
			var fy := ((_clip_foot[side] as Transform3D).origin.y if _clip_w > 0.0 else _ankle_y) + float(_foot_g[side])   # oba względem stóp ciała
			var reach: float = (float(_leg_len[side][0]) + float(_leg_len[side][1])) * REACH_SLACK
			var dx := _foot_x(side) - start.x
			var dz := _sk.get_bone_global_rest(_b[side + "Foot"]).origin.z - start.z
			var h := sqrt(maxf(reach * reach - dx * dx - dz * dz, 0.0))
			need = maxf(need, (start.y - fy - h) * w)
		_reach_drop = lerpf(_reach_drop, minf(need, REACH_MAX), 1.0 - exp(-REACH_RATE * delta))
		root = clampf(line_shift, -HIP_LINE_MAX, TERRAIN_UP) * terrain_step_w
		shift = lerpf(shift, root / maxf(terrain_step_w, 0.0001) - _reach_drop, terrain_step_w)
	else:
		_line_abs = NAN
		_reach_drop = 0.0
		_big_w = move_toward(_big_w, 0.0, delta / 0.6)
		terrain_steep = move_toward(terrain_steep, 0.0, delta * STEEP_RATE)
	# w ruchu cały model schodzi na linię terenu (`ground_m`: aktor w view3d.gd, razem z bronią — barki nominalne broni są w układzie modelu);
	# grunt stóp i biodra liczone są dalej względem przesuniętego modelu
	ground_m = root * _terrain_w
	for side in ["Left", "Right"]:
		_foot_g[side] = float(_foot_g[side]) - ground_m
	hip_terrain = (shift + _dip) * _terrain_w
	_move_global(_b["Hips"], Vector3.UP * (hip_terrain - ground_m))

## Prędkość ciała 2D w pionie i sprężyste ugięcie bioder po lądowaniu z zeskoku z dużego stopnia (bieg dalej, bez pozy lotu i przysiadu):
## lądowanie z prędkością v daje ugięcie z prędkością DIP_K·v, sprężyna DIP_W / DIP_Z wraca w ok. 0,2 s. Teleport (skok y) się nie liczy.
func _dip_step(delta: float) -> void:
	var vy := 0.0
	if delta > 0.0 and not is_nan(_body_y) and not is_nan(_body_prev):
		vy = (_body_y - _body_prev) / delta
	_body_prev = _body_y
	if _big_w > 0.1 and _body_vy > BIG_FALL_VY * 2.0 and _body_vy < 600.0 and vy < _body_vy * 0.3:
		_dip_v -= DIP_K * (_body_vy - maxf(vy, 0.0)) / WP_PER_M * _big_w
	_body_vy = vy
	var a := -DIP_W * DIP_W * _dip - 2.0 * DIP_Z * DIP_W * _dip_v
	_dip_v += a * delta
	_dip += _dip_v * delta
	if _dip < -DIP_MAX:
		_dip = -DIP_MAX
		_dip_v = maxf(_dip_v, 0.0)
	elif _dip > 0.0:
		_dip = 0.0
		_dip_v = minf(_dip_v, 0.0)

## Ciało amortyzuje na kolanach, zamiast podciągać stopę, gdy animacja przekroczy długość nogi.
func _ground_hips() -> void:
	var sum := 0.0
	for value in _aw.values():
		sum += float(value)
	var planted := (float(_aw.get("idle", 0.0)) + float(_aw.get("crouch", 0.0))) / maxf(sum, 0.0001)
	if (planted <= 0.995 and _stand_w < 0.001) or _down >= 0.12 or _grab_w >= 0.01 or _climbing():
		return
	var unarmed_idle := _static_unarmed_idle()
	var drop := -INF if unarmed_idle else 0.0
	for side in ["Left", "Right"]:
		var start := _gp(_b[side + "UpLeg"]).origin
		var target := (_clip_foot[side] as Transform3D).origin if _clip_w > 0.0 else Vector3(_origin_x, _ankle_y, _sk.get_bone_global_rest(_b[side + "Foot"]).origin.z)
		var stand_tgt := (_stand_foot[side] as Transform3D).origin
		if unarmed_idle:
			stand_tgt.x = _origin_x + (0.006 if side == "Left" else -0.008)
		target = target.lerp(stand_tgt, _stand_w)
		target.y = lerpf(target.y, _ankle_y, planted) + float(_foot_g[side]) * _terrain_w
		var la: float = _leg_len[side][0]
		var lb: float = _leg_len[side][1]
		# Bez broni (warsztat/podgląd): kompensacja wbudowanego wygięcia spodni Meshy (mężczyźni i hazmat 4,5°, kobiety scav/medic 9,5° — wszystkie 6 profili w `aaa_02` stoją idealnie pionowo!). Z bronią i przy pompowaniu: 12,1° (`test_standing_legs`, `test_pump_pose`)
		var fem_straight := _char_name == "female_scav" or _char_name == "female_medic"
		var bend_deg := (9.5 if fem_straight else 4.5) if unarmed_idle else 12.1
		var reach := lerpf((la + lb) * 0.995, sqrt(la * la + lb * lb + 2.0 * la * lb * cos(deg_to_rad(bend_deg))), _stand_w)
		var horizontal := Vector2(target.x - start.x, target.z - start.z).length_squared()
		var height := sqrt(maxf(reach * reach - horizontal, 0.0))
		drop = maxf(drop, start.y - target.y - height)
	if (not unarmed_idle and drop > 0.0) or (unarmed_idle and is_finite(drop)):
		var weight := (1.0 if planted > 0.995 else _stand_w) * (1.0 - smoothstep(0.0, 0.12, _down))
		_move_global(_b["Hips"], Vector3.DOWN * drop * weight)

## Pomocnicze parametry lotu z prędkości pionowej i czasu w powietrzu: tk — wyprost tuż po odbiciu, tuck — podciągnięte kolana (najmocniej w apeksie),
## ext — nogi sięgają w dół przed lądowaniem, fl — jak szybko spada (0..1).
func _air_params() -> Dictionary:
	var rise := clampf(-air_vy / 275.0, 0.0, 1.0)
	var fl := clampf(air_vy / 380.0, 0.0, 1.0)
	var tk := 1.0 - smoothstep(0.0, 0.16, _air_t)
	var tuck := smoothstep(0.08, 0.40, _air_t) * clampf(1.0 - fl * 1.6, 0.0, 1.0) * (0.55 + 0.45 * (1.0 - rise))
	var ext := smoothstep(0.25, 0.85, fl)
	return {"tk": tk, "tuck": tuck, "ext": ext, "fl": fl}

## Stan nogi (offset kostki względem pozycji spoczynkowej, odchylenie stopy) dla jednej pozy bazowej.
func _leg_state(a: String, side: String) -> Array:
	var sgn := 1.0 if side == "Right" else -1.0
	var off := Vector3.ZERO
	var tilt := 0.0
	var ph := _phase + (0.0 if side == "Right" else PI)
	var own := 1.0 - (_clip_k if CharClips.has(a) else 0.0)        # z klipem tor stopy pochodzi z klipu (_pose_legs), z kodu zostaje reszta
	match a:
		"idle":
			off = Vector3(0.12 * sgn * 0.8, 0.0, 0.0)
		"run":
			var stride := 0.34 * (0.8 if back_run else 1.0)
			off = Vector3(stride * sin(ph), 0.17 * maxf(0.0, cos(ph)), 0.0)
			tilt = deg_to_rad(-14.0) * maxf(0.0, cos(ph))
		"jump", "fall":
			# ciągła poza lotu z prędkości: wyprost przy odbiciu → kolana podciągnięte w apeksie → nogi sięgają w dół przed lądowaniem
			var ap := _air_params()
			var front := (sgn > 0.0) == (_air_lead > 0.0)                     # prowadząca noga z odbicia zostaje z przodu
			var base := Vector3(0.14 if front else -0.08, 0.14 if front else 0.20, 0.0)
			var tucked := Vector3(0.30 if front else -0.14, 0.34 if front else 0.22, 0.0) \
					+ Vector3(ACC_TUCK.x * (1.0 if front else 0.5), ACC_TUCK.y, 0.0) * accent    # A4: kolana wyżej w apeksie
			var reach := Vector3(0.12 if front else -0.10, 0.05, 0.0)
			var launch := Vector3(-0.04 if front else -0.14, 0.0, 0.0)
			# skok z biegu: odbicie z rozkroku ostatniego kroku zamiast obunóż, w locie rozkrok częściowo przechodzi w podkurczenie,
			# przed lądowaniem nogi sięgają do ziemi (prowadząca dalej z przodu)
			var split: Vector3 = AIR_STRIDE[0 if front else 1]
			var keep := _air_run * lerpf(1.0, AIR_STRIDE_APEX, smoothstep(0.08, 0.40, _air_t)) * (1.0 - 0.5 * float(ap["ext"]))
			launch = launch.lerp(split, _air_run)
			off = base.lerp(tucked, float(ap["tuck"])).lerp(reach, float(ap["ext"])).lerp(split, keep).lerp(launch, float(ap["tk"]))
			tilt = deg_to_rad(-14.0) * (1.0 - float(ap["ext"])) + deg_to_rad(12.0 + ACC_LAUNCH_TOE * accent) * float(ap["tk"])
		"crouch", "revive":
			off = Vector3(0.10 if sgn > 0 else -0.10, 0.0, 0.0)
		"push":                                                   # bez klipu: krótki krok, stopy za biodrami (ciało pochylone nad skrzynią)
			off = Vector3(0.16 * sin(ph) - 0.14, 0.09 * maxf(0.0, cos(ph)), 0.0)
		"crouch_walk":
			off = Vector3(0.13 * sin(ph) + (0.06 if sgn > 0 else -0.06), 0.07 * maxf(0.0, cos(ph)), 0.0)
	return [off * own, tilt * own]

## Offset kostki i odchylenie stopy z mieszanki póz bazowych (wagi `_aw`), przed nakładkami chwytu, wspinaczki i ciosu.
func _leg_mix(side: String) -> Array:
	var sum := 0.0
	for n in AW_STATES:
		sum += float(_aw.get(n, 0.0))
	var off := Vector3.ZERO
	var tilt := 0.0
	for n in AW_STATES:
		var w := float(_aw.get(n, 0.0)) / maxf(sum, 0.0001)
		if w < 0.002:
			continue
		var ls := _leg_state(n, side)
		off += w * (ls[0] as Vector3)
		tilt += w * float(ls[1])
	return [off * (1.0 - _clip_down), tilt * (1.0 - _clip_down)]

func _pose_legs(e: float) -> void:
	var sum := 0.0
	for n in AW_STATES:
		sum += float(_aw.get(n, 0.0))
	for side in ["Left", "Right"]:
		var mix := _leg_mix(side)
		var off: Vector3 = mix[0]
		var tilt: float = mix[1]
		off.y -= _sink                                            # chwycony spod ziemi: stopy w gruncie razem z ciałem
		if _grab_w > 0.001 and grab_ground:                       # szarpie nogą, której nie może wyrwać
			off.x += 0.04 * sin(_time * 7.0 + (0.0 if side == "Right" else PI)) * _grab_w
		elif _grab_w > 0.001:                                     # chwycony: nogi nad ziemią, kopią naprzemiennie
			var kp := _time * 9.0 + (0.0 if side == "Right" else PI)
			off.y += (0.12 + 0.22 * maxf(0.0, sin(kp))) * _grab_w
			off.x += 0.12 * sin(kp) * _grab_w
		if climb_t >= 0.0:                                        # podciągnięcie: oba kolana wysoko, noga bliższa kamery z przodu
			var cw2 := sin(PI * climb_t)
			off.y += 0.22 * cw2
			off.x += (0.10 if side == "Right" else -0.04) * cw2
		var mlw := _mantle_legs()
		if mlw > 0.001:                                           # podciąganie na pomost: kolana pod brzuch, noga bliższa kamery wyżej (wejdzie pierwsza)
			off.y += (0.34 if side == "Right" else 0.24) * mlw
			off.x += (0.12 if side == "Right" else 0.02) * mlw
		if not _mc.is_empty() and _combat_clip.is_empty():         # fallback: stopa bliższa kamery wysuwa się do przodu, druga zostaje i dociąża
			var st := float(_mc["step"])
			off.x += st if side == "Right" else -0.4 * st
		var foot: int = _b[side + "Foot"]
		var rest_foot := _sk.get_bone_global_rest(foot).origin
		var base := Vector3(_origin_x, _ankle_y, rest_foot.z)
		var target := base + off
		var rest_gb := _sk.get_bone_global_rest(foot).basis
		var pole := Vector3(1.0, 0.0, 0.0)                            # kolano do przodu
		if _clip_w > 0.0:
			# stopa z klipu: jej odchylenie od spoczynku już niesie wagę klipu (drzewo miesza klip z pozą spoczynkową); przy pełnej wadze cel = stopa klipu
			var cf: Transform3D = _clip_foot[side]
			target += (cf.origin - rest_foot) + _clip_w * (rest_foot - base)
			target.x = _stretch_x(side, target.x)                       # krok rozsunięty / zsunięty wokół środka toru stopy (`_step_rate`)
			rest_gb = cf.basis
			# kolano tam, gdzie w klipie (leżenie na plecach, przyklęk): bez tego IK wyginałoby je zawsze do przodu
			var ck: Vector3 = _clip_knee[side]
			if ck.length() > 0.02:
				pole = pole.lerp(ck.normalized(), _clip_w)
				if pole.length() < 0.05:
					pole = ck
		var planted := (float(_aw.get("idle", 0.0)) + float(_aw.get("crouch", 0.0))) / maxf(sum, 0.0001)
		if planted > 0.995 and _down < 0.01 and _grab_w < 0.01 and not _climbing():
			target.y = _ankle_y # statyczna postawa: podparcie na ziemi, bez pionowego pływania klipu
		if _stand_w > 0.001:
			var support: Transform3D = _stand_foot[side]
			var sup_pos := support.origin
			if _static_unarmed_idle():
				sup_pos.x = _origin_x + (0.006 if side == "Left" else -0.008)  # R11 P2-1: stopy pionowo pod biodrami, proste kolana w profilu bocznym `aaa_02`!
			target = target.lerp(sup_pos, _stand_w)
			rest_gb = rest_gb.orthonormalized().slerp(support.basis, _stand_w)
			var outward := -1.0 if side == "Left" else 1.0
			pole = pole.lerp(Basis(Vector3.UP, -outward * deg_to_rad(3.0)) * Vector3.RIGHT, _stand_w)
		if _clip_w > 0.0:
			target = _plant_foot(side, target, sum)                     # po pozie postoju: przytrzymana stopa nie sunie do rozkroku postoju
		target = _turn_foot(side, target)                           # zwrot na postoju (A3a): stopy stoją w świecie, potem krok w miejscu
		_foot_tgt[side] = target
		target += _hit_step_off(side) * planted                     # krok ratunkowy po ciosie (A1) — tylko w postoju; druga stopa stoi
		target += _acc_step_off(side) * planted                     # pół kroku tylnej stopy przy strzale z ciężkiej broni (A4)
		if _terrain_w > 0.001:                                    # stopa na gruncie pod sobą (zbocze, stopień) z nachyleniem do skosu
			target.y += float(_foot_g[side]) * _terrain_w
			tilt += float(_foot_tilt[side]) * _terrain_w
		if e > 0.001:
			# upadek: stopy zostają na ziemi, dopóki biodra opadają (kolana się uginają), potem nogi podążają sztywno za ciałem
			var rigid := _gp(foot).origin
			target = target.lerp(rigid, smoothstep(0.5, 0.9, e))
		# R12 P2-1: W statycznym podglądzie bez broni lekko cofamy oś kolana (−pole, bez obrotu `roll_weight`),
		# co znosi naturalne +4..+7 cm wygięcie spodni w spoczynku Meshy — wszystkie 6 profili bocznych w `aaa_02` stoją prosto i wysoko!
		var straight_unarmed := _static_unarmed_idle() and _stand_w > 0.5 and e < 0.001
		if straight_unarmed:
			_two_bone(_b[side + "UpLeg"], _b[side + "Leg"], foot, _leg_len[side][0], _leg_len[side][1], target, -pole, [], 0.0, 0.99998)
		else:
			_two_bone(_b[side + "UpLeg"], _b[side + "Leg"], foot, _leg_len[side][0], _leg_len[side][1], target, pole, _leg_hinge[side], _stand_w)
		# stopa płasko (z lekkim obrotem czubka); przy upadku obraca się razem z ciałem
		var flat := Basis(Vector3.BACK, tilt) * rest_gb
		if e > 0.001:
			flat = _gp(foot).basis.orthonormalized().slerp(flat.orthonormalized(), 1.0 - smoothstep(0.3, 0.8, e))
		_set_global_basis(foot, flat)
		var toe: int = _leg_toe[side]
		if toe >= 0 and _stand_w > 0.001:
			_sk.set_bone_pose_rotation(toe, _sk.get_bone_pose_rotation(toe).slerp(_sk.get_bone_rest(toe).basis.get_rotation_quaternion(), _stand_w))

## Podczas przeładowania tułów i broń schodzą ku dłoniom; skrajne celowanie nie chowa chwytu za plecami.
func _reload_pose_theta(theta: float) -> float:
	return lerpf(theta, 0.0, sin(PI * clampf(reload_t, 0.0, 1.0))) if reload_t >= 0.0 else theta

func _combat_action() -> String:
	if not clips_on or _clips == null or not CharClips.enabled:
		return ""
	var key := ""
	if not _mc.is_empty():
		key = "combat_chop" if _gun_key == "kilof" else "combat_slash"
	elif reload_t >= 0.0:
		key = "combat_reload"
	elif fire_t >= 0.0 and fire_t <= 0.30:
		key = Motion.fire_clip(_gun_key)
	return key if CharClips.has(key) else ""

func _recoil_offset() -> Vector2:
	if gun_recoil_m >= 0.0 and gun_recoil_rad >= 0.0:
		return Vector2(gun_recoil_m, gun_recoil_rad)
	# Narzędzia podglądu nadal przyjmują px; nawet tu nie cofamy strzelby o 34 cm.
	var p: Array = Motion.RECOIL.get(_gun_key, [0.025, 1.2, 0.18])
	var strength := clampf(maxf(recoil_px, gun_kick_px) / 3.0, 0.0, 1.0)
	return Vector2(float(p[0]), deg_to_rad(float(p[1]))) * strength

## W oknie kontaktu głowica przechodzi przez linię celowania, a niski cios nie schodzi pod stopy.
## Zasięg i obrażenia nadal bierze Combat; korekta dotyczy tylko widocznego narzędzia.
func _pickaxe_strike(gx: Transform3D, theta: float) -> Transform3D:
	var weight := smoothstep(0.28, 0.45, swing_t) * (1.0 - smoothstep(0.45, 0.74, swing_t))
	var head := gx * (_gun_info["muzzle"] as Vector3)
	var center := Vector3(0.0, 9.0 / WP_PER_M, head.z)
	var projected := Vector2(head.x - center.x, head.y - center.y)
	var correction := wrapf(theta - projected.angle(), -PI, PI) * weight
	var rotation := Basis(Vector3.BACK, correction)
	gx.origin = center + rotation * (gx.origin - center)
	gx.basis = rotation * gx.basis
	head = gx * (_gun_info["muzzle"] as Vector3)
	gx.origin.y += maxf(0.035 - head.y, 0.0)
	return gx

## Broń wokół barku: dłoń tylna obejmuje chwyt (grzbietem do kamery, palce wzdłuż broni), przednia podchodzi pod łoże (broń dwuręczna), sięga po
## magazynek przy przeładowaniu, przy pistolecie dokłada się do chwytu, a przy broni białej zwisa. Gdy łoże jest za daleko, broń jest wsuwana ku ciału.
## Ustawia też `muzzle_px` / `grip_px` — punkty MODELU dla efektów; rozgrywka liczy swoje z `aim_points`.
func _pose_arms(theta: float) -> void:
	theta = _reload_pose_theta(theta)
	var sr := _gp(_b["RightArm"]).origin
	var sl := _gp(_b["LeftArm"]).origin
	var swinging := not _mc.is_empty()
	var wp: Dictionary = WEAPON_POSE.get(_gun_key, {})
	var wpa: Dictionary = {} if swinging else wp
	var pistol := String(wp.get("reload", "")) == "pistol"
	# broń biała w spoczynku: garda — ostrze uniesione, dłoń przed piersią; cios wychodzi z gardy i do niej wraca (bez gardy ostrze sterczało poziomo spod brody)
	var guard := 0.0
	if _hands == 1 and not pistol:
		guard = 1.0 - smoothstep(0.0, 0.14, swing_t) + smoothstep(0.8, 1.0, swing_t) if swinging else 1.0
	var aim_t := theta - (float(_mc["ang"]) if swinging else gun_extra) + MELEE_GUARD * guard
	if not swinging:
		if reload_t >= 0.0 and wpa.has("reload"):
			var u := clampf(reload_t, 0.0, 1.0)
			aim_t = theta - _reload_tilt("bolt" if reload_variant == Motion.CLEAR else String(wpa["reload"]), u)   # pochylenie broni wg rodzaju przeładowania (zamiast jednej sinusoidy)
		aim_t += _recoil_offset().y       # wznos lufy po strzale
	var gun_b := Basis(Vector3.BACK, aim_t)
	var radial := lerpf(float(_mc["rad"]) if swinging else float(wpa.get("radial", 0.30)), 0.25, guard)
	var perp := lerpf(0.11 if swinging else float(wpa.get("perp", 0.11)), 0.30, guard)
	var two := (_hands == 2 or pistol) and not swinging
	var hd := lerpf(aim_t, theta, guard) if swinging else theta    # przy ciosie dłoń wędruje po łuku wokół barku (razem z ostrzem)
	if reload_t >= 0.0:
		hd = aim_t
		radial = lerpf(radial, 0.45 if pistol else 0.35, sin(PI * clampf(reload_t, 0.0, 1.0)))
	# broń palna trzyma się pozy nominalnej (tej, z której rozgrywka liczy wylot), a ruch barku z animacji — krok, kołysanie, odrzut ciała, trafienie —
	# przechodzi na nią tylko w części: ciało pracuje pod bronią, ręce to wybierają, a lufa zostaje przy torze pocisku
	var anchor := sr
	var anchor_l := sl
	if _hands == 2 or pistol:
		var wsum := 0.0
		for n in AW_STATES:
			wsum += float(_aw.get(n, 0.0))
		var wc := (float(_aw.get("crouch", 0.0)) + float(_aw.get("crouch_walk", 0.0))) / maxf(wsum, 0.0001)
		var base: Array = _nominal_shoulders(theta, false, wp)             # barki, z których rozgrywka liczy wylot (zwrot jak w prawo)
		var now: Array = _nominal_shoulders(theta, false, wp, _cam_c)      # barki nominalne przy obecnym zwrocie tułowia
		if wc > 0.001:
			var bc := _nominal_shoulders(theta, true, wp)
			var nc := _nominal_shoulders(theta, true, wp, _cam_c)
			for k in 2:
				base[k] = (base[k] as Vector3).lerp(bc[k], wc)
				now[k] = (now[k] as Vector3).lerp(nc[k], wc)
		# stałe przesunięcie barków od zwrotu tułowia wybierają ręce (broń zostaje przy wylocie rozgrywki); z ruchu animacji broń bierze część
		var fol := float(wp.get("follow", GUN_FOLLOW))
		# w biegu z karabinkiem w dołku barkowym bark idzie do przodu o ~15 cm — zwiększenie `follow` przy poziomym celowaniu
		# trzyma kolbę w barku zamiast wbijać zamek pod brodę i łamać prawy nadgarstek do 85°!
		if not swinging and bool(wpa.get("shoulder", false)):
			var w_rsum_f := 0.0
			for n in AW_STATES:
				w_rsum_f += float(_aw.get(n, 0.0))
			var wrun_f := float(_aw.get("run", 0.0)) / maxf(w_rsum_f, 0.0001)
			var w_horiz_f := 1.0 - smoothstep(0.25, 0.65, absf(sin(theta)))
			fol = lerpf(fol, 0.94, wrun_f * w_horiz_f)
		# strzał (przegląd animacji 2026-12-08, P5): w klatce strzału i tuż po niej cały ruch barku wybierają ręce — w biegu bark buja się
		# z krokiem, a połowa tego ruchu na broni dawała w klatce strzału lufę 1,5–2,2 px od wylotu pocisku (P-64 przy wyciągniętych rękach do 3,4 px).
		# Przy serii broń trzyma tor pocisku, ciało pracuje pod nią; po serii w SHOT_STEADY wraca do zwykłego `follow`.
		if fire_t >= 0.0:
			fol *= smoothstep(SHOT_STEADY.x, SHOT_STEADY.y, fire_t)
		# ruch barku od trafienia (A1) wybierają ręce: w strzale broń zostaje przy torze pocisku; poza strzałem wybuch szarpie bronią (`keep`)
		var keep := 1.0 if (fire_t >= 0.0 and fire_t < 0.5) else _hr_keep
		# przesadzenie póz (A4): w strzale broń zostaje na linii pocisku, poza nim idzie z barkami
		var acc_k := 1.0 - smoothstep(0.35, 0.5, fire_t) if fire_t >= 0.0 else 0.0
		anchor = (base[0] as Vector3) + (sr - _hr_dsr * keep - _acc_dsr * acc_k - (now[0] as Vector3)) * fol
		anchor_l = (base[1] as Vector3) + (sl - _hr_dsl * keep - _acc_dsl * acc_k - (now[1] as Vector3)) * fol
	# W przeładowaniu lewa dłoń opuszcza łoże: nominalny test tego chwytu cofał pistolet w tułów.
	var rear := _gun_origin(anchor, anchor_l, hd, gun_b, radial, perp, _gun_info, wpa, two, _cam_c)
	if reload_t >= 0.0:
		var free_rear := _gun_origin(anchor, anchor_l, hd, gun_b, radial, perp, _gun_info, wpa, false, _cam_c)
		rear = rear.lerp(free_rear, sin(PI * clampf(reload_t, 0.0, 1.0)))
	rear -= gun_b.x * (_recoil_offset().x + minf(gun_kick_px, 0.0) / WP_PER_M * 0.6)
	if charge_t > 0.0:                                            # ładowanie szyny: drżenie trzymanej broni
		rear += Vector3(randf() - 0.5, randf() - 0.5, 0.0) * 0.018 * charge_t
	var gx := Transform3D(gun_b, rear)
	if not swinging and bool(wpa.get("shoulder", false)):
		# R11 P1-5: W biegu przy celowaniu poziomym przesuń karabinek lekko w przód, w dół i NA ZEWNĄTRZ do dołka prawego barku — kolba i zamek NIGDY nie wchodzą w szyję ani obojczyk!
		var w_rsum := 0.0
		for n in AW_STATES:
			w_rsum += float(_aw.get(n, 0.0))
		var wrun := float(_aw.get("run", 0.0)) / maxf(w_rsum, 0.0001)
		var w_horiz := 1.0 - smoothstep(0.25, 0.65, absf(sin(theta)))
		if wrun > 0.01 and w_horiz > 0.01 and reload_t < 0.0:
			var w_clr := wrun * w_horiz
			var is_fem_r := _char_name.begins_with("female")
			var is_mag_r := String(wpa.get("reload", "")) == "mag"
			# R12 P1-5: W biegu karabinek (`mag`) niżej i dalej w przód — komora zamkowa całkowicie mija brodę, a kolba siedzi w dołku barkowym poniżej obojczyka! (`srut8` bez zmian!)
			var run_fwd := (0.068 if is_fem_r else 0.048) if is_mag_r else 0.038
			var run_dy := (-0.046 if is_fem_r else -0.028) if is_mag_r else -0.018
			var run_out := ((0.044 if is_fem_r else 0.024) if is_mag_r else (0.036 if is_fem_r else 0.020)) * _cam_c
			gx.origin += gun_b.x * (run_fwd * w_clr) + Vector3(0.0, run_dy, run_out) * w_clr
	if swinging and _gun_key == "kilof":
		gx = _pickaxe_strike(gx, theta)
	gx = _fit_weapon_grips(gx, wp, pistol, two)
	if _gun != null:
		_gun.transform = gx
		if _gun_n != null:
			_gun_n.transform = gx
	var rh := _right_weapon_hand(gx, wp)
	# łokcie pod bronią w jej układzie i do przodu: przy celowaniu w górę kierunek wygięcia obraca się razem z lufą i wychodzi przed tułów —
	# ze stałym „w dół i do tyłu” łokieć przy stromym kącie przeskakiwał za głowę (prawy od ok. 65°, lewy od ok. 50°); w dół bez zmian
	var up := maxf(theta, 0.0)
	var elbow_b := Basis(Vector3.BACK, up)
	var elbow_fwd := Vector3(ELBOW_AIM_FWD * sin(up), 0.0, 0.0)
	var pole_r := Vector3(-0.22, -0.90, 0.78).lerp(Vector3(-0.36, -1.0, 0.65), smoothstep(0.55, 0.92, sin(up)))
	_grip_arm("Right", rh, elbow_b * pole_r + elbow_fwd, pistol)
	_set_hand("Right", rh.basis)
	_curl["Right"] = 1.0                                          # dłoń tylna obejmuje chwyt / rękojeść
	if swinging or _gun_key == "kilof":
		_pose_left_melee(gx, "chop" if _gun_key == "kilof" else "slash")
	elif two:
		var left_pose := _left_weapon_pose(gx, wp, pistol)
		var lh: Transform3D = left_pose[0]
		var keep: float = left_pose[1]
		var pole_l := Vector3(-0.22, -0.95, -0.58) if pistol else Vector3(0.20, -0.88, -0.84)
		_grip_arm("Left", lh, elbow_b * pole_l + elbow_fwd, pistol)
		_set_hand("Left", lh.basis, keep)
		_curl["Left"] = lerpf(0.45, 0.98 if pistol else CURL_HOLD, keep)
	else:
		_pose_left_relaxed()
	muzzle_px = _to_px(gx * (_gun_info["muzzle"] as Vector3))
	grip_px = _to_px(gx.origin)

# ---------------------------------------------------------------- podciąganie na pomost (STEPS_PLAN.md S3)

## Wskakując od dołu przez pomost `-`, gracz w symulacji przechodzi przez deski (kładka jednokierunkowa) — obraz pokazuje podciągnięcie
## przed przednią krawędzią: model wysuwa się ku kamerze (`mantle_z`), zanim głowa dojdzie pod pomost, wolna dłoń sięga do krawędzi
## i wypycha ciało, kolana idą pod brzuch; gdy stopy miną wierzch, model w MANTLE_OUT wraca nad pokład. Symulacja i skok bez zmian.
func _mantle_step(delta: float) -> void:
	if is_nan(mantle_h) or _down > 0.1 or _grab_w > 0.1:
		_m_over = -1.0
		mantle_z = move_toward(mantle_z, 0.0, delta * MANTLE_Z / 0.1)
		_mw = move_toward(_mw, 0.0, delta / 0.12)
		return
	_m_h = mantle_h
	if _m_over < 0.0 and mantle_h <= 0.0:
		_m_over = 0.0
	elif _m_over >= 0.0:
		_m_over += delta
	if _m_over >= 0.0:
		mantle_z = minf(mantle_z, MANTLE_Z * (1.0 - smoothstep(0.0, MANTLE_OUT, _m_over)))
	else:                                                 # spadając z powrotem pod pomost model nie wchodzi w deski — wraca dopiero na ziemi
		mantle_z = maxf(mantle_z, MANTLE_Z * (1.0 - smoothstep(MANTLE_IN.x, MANTLE_IN.y, mantle_h)))
	_mw = move_toward(_mw, 1.0, delta / 0.03)

func _climbing() -> bool:
	return climb_t >= 0.0 or _mw > 0.001

## Waga dłoni na krawędzi: od sięgnięcia do chwili tuż po minięciu wierzchu (potem dłoń puszcza i wraca do broni).
func _mantle_hand_w() -> float:
	return _mw * (1.0 - smoothstep(0.06, 0.16, maxf(_m_over, 0.0)))

## Waga podkurczonych nóg i pochylenia: gdy wierzch jest niżej niż ok. 1,7 m nad stopami, do lądowania na pokładzie.
func _mantle_legs() -> float:
	return _mw * (1.0 - smoothstep(0.9, 1.7, _m_h)) * (1.0 - smoothstep(0.14, 0.28, maxf(_m_over, 0.0)))

## Cel wolnej dłoni: przednia krawędź pomostu (wierzch `_m_h` nad stopami, MANTLE_EDGE_Z w świecie → układ modelu obróconego o `model_yaw`),
## nieco przed osią ciała. Poza zasięgiem dłoń zostaje na wysokości krawędzi i ustępuje w głębi (ręka w poprzek ciała, gdy krawędź jest
## za plecami: z kamery tego nie widać); gdy i to nie wystarcza — ręka wyciągnięta ku krawędzi (z dołu w górę, przy wypchnięciu w dół).
func _mantle_hand(sl: Vector3, reach: float) -> Vector3:
	var wz := MANTLE_EDGE_Z - mantle_z
	var t := Vector3(_origin_x + 0.3 - wz * sin(model_yaw), _m_h, wz * cos(model_yaw))
	var r := reach * 0.97
	var d := t - sl
	if d.length() <= r:
		return t
	var rest := r * r - d.x * d.x - d.y * d.y
	if rest > 0.0:
		t.z = sl.z + signf(d.z) * sqrt(rest)
		return t
	return sl + d.normalized() * r

## Punkt lewej dłoni dla chwytu, przeładowania i cyklu; pas pozostaje w układzie ciała.
func _left_weapon_pose(gx: Transform3D, wp: Dictionary, pistol: bool) -> Array:
	var sl := _gp(_b["LeftArm"]).origin
	var gun_b := gx.basis
	var lh := _left_hold(gx, _gun_info, wp)
	var keep := 1.0                                           # ile orientacji chwytu zostaje dłoni (w drodze po magazynek dłoń idzie za przedramieniem)
	var reach_l: float = float(_arm_len["Left"][0]) + float(_arm_len["Left"][1])
	var mhw := _mantle_hand_w()
	if mhw > 0.001 and not pistol:                            # podciąganie na pomost: wolna dłoń na przedniej krawędzi
		lh.origin = lh.origin.lerp(_mantle_hand(sl, reach_l), mhw)
		keep = 1.0 - mhw
	elif climb_t >= 0.0 and not pistol:                         # podciągnięcie: wolna ręka podpiera się o krawędź platformy
		var cw := sin(PI * climb_t)
		lh.origin = lh.origin.lerp(sl + Vector3(0.20, -reach_l * 0.97, 0.08), cw)
		keep = 1.0 - cw
	elif reload_t >= 0.0:
		var u := clampf(reload_t, 0.0, 1.0)
		keep = 1.0 - 0.85 * sin(PI * u)
		if reload_variant == Motion.CLEAR:
			lh.origin += gx * _left_path("bolt", u, _gun_info["hold"] as Vector3) - gx * (_gun_info["hold"] as Vector3)
		elif pistol:
			# pistolet: lewa dłoń schodzi po magazynek do pasa, wsuwa go od dołu w chwyt i wraca do chwytu oburącz
			var belt := sl + Vector3(-0.06, -reach_l * 0.95, 0.04)
			var well := gx * ((_gun_info["grip"] as Vector3) + Vector3(-0.02, -0.14, -0.04))
			if u < 0.35:
				lh.origin = lh.origin.lerp(belt, smoothstep(0.0, 0.35, u))
			elif u < 0.75:
				lh.origin = belt.lerp(well, smoothstep(0.35, 0.75, u))
			else:
				lh.origin = well.lerp(lh.origin, smoothstep(0.75, 1.0, u))
		else:                                                 # przeładowanie wg rodzaju broni: środek lewej dłoni po torze (magazynek, naboje, ogniwo, zamek)
			var belt := sl + Vector3(-0.06, -reach_l * 0.88, 0.04)
			var belt_palm := gx.affine_inverse() * (belt + gx * (_gun_info["hold"] as Vector3) - lh.origin)
			var palm := _left_path(String(wp.get("reload", "mag")), u, _gun_info["hold"] as Vector3, belt_palm)
			lh.origin += gx * palm - gx * (_gun_info["hold"] as Vector3)
	elif cycle_t >= 0.0 and String(wp.get("cycle", "")) != "":   # cykl po strzale: pompka (dłoń po łożu tam i z powrotem) / zamek
		if String(wp["cycle"]) == "pump":
			lh.origin += gun_b.x * (-0.17 * sin(clampf((cycle_t - 0.12) / 0.6, 0.0, 1.0) * PI))
		else:
			lh.origin += gx * _left_path("bolt", clampf(cycle_t / 0.9, 0.0, 1.0), _gun_info["hold"] as Vector3) - gx * (_gun_info["hold"] as Vector3)
	return [lh, keep]

## Dopasowanie widocznej broni do obu rąk bez rozciągania kości. Rozgrywka nadal korzysta z nominalnego `_gun_origin`.
func _grip_shift(side: String, hand: Transform3D, pistol: bool) -> Vector3:
	var start: Vector3 = _grip_shoulder(side, hand.origin, pistol)[0]
	var la: float = _arm_len[side][0]
	var lb: float = _arm_len[side][1]
	var delta := hand.origin - start
	var minimum := sqrt(la * la + lb * lb + 2.0 * la * lb * cos(deg_to_rad(145.0)))
	var distance := clampf(delta.length(), minimum, (la + lb) * 0.985)
	var shift := delta.normalized() * distance - delta
	if _gun_key == "kilof":
		# Na końcu niskiego rąbnięcia sam zasięg nie wystarcza: rękojeść może odginać nadgarstek do tyłu.
		var forward := (hand.basis * (_hand[side]["fix"] as Basis).inverse()).x.normalized()
		var dn := delta.normalized()
		var x := (la * la - lb * lb + distance * distance) / (2.0 * distance)
		var h := sqrt(maxf(la * la - x * x, 0.0))
		var perpendicular := (forward - dn * forward.dot(dn)).normalized()
		var best_forearm := (dn * (distance - x) + perpendicular * h).normalized()
		shift += forward * maxf(cos(deg_to_rad(80.0)) - best_forearm.dot(forward), 0.0) * lb * 0.4
	return shift

func _weapon_hand(side: String, gx: Transform3D, wp: Dictionary, pistol: bool) -> Transform3D:
	if side == "Right":
		return _right_weapon_hand(gx, wp)
	return _pickaxe_hand(gx) if _gun_key == "kilof" else _left_weapon_pose(gx, wp, pistol)[0]

func _grip_cost(gx: Transform3D, wp: Dictionary, pistol: bool, sides: Array) -> float:
	var cost := 0.0
	for side in sides:
		cost += _grip_shift(side, _weapon_hand(side, gx, wp, pistol), pistol).length_squared()
	return cost

func _fit_weapon_grips(gx: Transform3D, wp: Dictionary, pistol: bool, two: bool) -> Transform3D:
	var sides: Array = ["Right", "Left"] if two or _gun_key == "kilof" else ["Right"]
	if absf(_grip_depth_offset) < 0.0001 and _grip_cost(gx, wp, pistol, sides) < 0.00000001:
		return gx
	# Najpierw dobieramy głębokość: po zakończonym zwrocie nie przesuwa ona lufy na ekranie.
	var original := gx.origin
	var reference := original.z + _grip_depth_offset * 0.9
	var best := gx
	var score := _grip_cost(gx, wp, pistol, sides) + pow(gx.origin.z - reference, 2.0) * 0.001
	# siatka zaczyna się od głębokości ciągłości (1.7.738): wyśrodkowana na `original` co 5 cm omijała wąski obszar, w którym ręce sięgają,
	# blisko `reference` i przerzucała broń na dalsze rozwiązanie (HKM-9 przy przeciąganiu celownika: korekta 0,097 → 0,061 m, łokieć 5,8 cm)
	var center := reference
	var span := 0.4
	for pass_index in 3:
		for i in 17:
			var candidate := gx
			candidate.origin.z = center + span * (float(i) / 8.0 - 1.0)
			var cost := _grip_cost(candidate, wp, pistol, sides) + pow(candidate.origin.z - reference, 2.0) * 0.001
			if cost < score:
				score = cost
				best = candidate
		center = best.origin.z
		span /= 8.0
	# w trakcie obrotu modelu korekta głębokości zmienia się najwyżej z prędkością GRIP_DEPTH_SPEED (1.7.738): w połowie zwrotu bark
	# cofał się tak, że dłoni brakowało 1 cm, a tani koszt głębokości (×0,001) przerzucał broń od razu o 6–12 cm w głąb (test_weapon_grips
	# „turn”); resztę niedosięgu wyrównują przesunięcia rąk poniżej. Poza zwrotem bez limitu — przy przeciąganiu celownika szybka zmiana
	# głębokości trzyma łokieć przed głową (limit dawał łokieć za głową i skok 0,47 m przy PELLET-8). Przeskok czasu — bez limitu.
	var off := best.origin.z - original.z
	if absf(_face - px_flip) > 0.001 and _pose_dt > 0.0 and _pose_dt < 0.1:
		var lim := GRIP_DEPTH_SPEED * _pose_dt
		off = clampf(off, _grip_depth_offset - lim, _grip_depth_offset + lim)
	gx = best
	gx.origin.z = original.z + off
	# Pozostałą korektę rozdzielamy między obie ręce; długości kości pozostają stałe.
	for iteration in 32:
		var moved := false
		for side in sides:
			var shift := _grip_shift(side, _weapon_hand(side, gx, wp, pistol), pistol)
			if shift.length() > 0.0001:
				gx.origin += shift
				moved = true
		if not moved:
			break
	_grip_depth_offset = gx.origin.z - original.z
	return gx

func _right_weapon_hand(gx: Transform3D, wp: Dictionary) -> Transform3D:
	var off_r := 0.009 if String(wp.get("reload", "")) == "mag" else GRIP_HALF
	var pt := (_gun_info["grip"] as Vector3) + Vector3(float(wp.get("grip_dx", 0.0)), float(wp.get("grip_dy", 0.0)), 0.0)
	return _hand_target("Right", gx, pt, _wrist_dir(wp), Vector3.BACK, off_r)

func _pickaxe_hand(gx: Transform3D) -> Transform3D:
	return _hand_target("Left", gx, (_gun_info["grip"] as Vector3) + Vector3(float(_mc.get("slide", 0.20)), 0.0, 0.0), _wrist_dir(WEAPON_POSE.get(_gun_key, {})), Vector3.FORWARD, GRIP_HALF)

## Rzut: prawa ręka zamach z tyłu nad głową → wyprost w przód i w dół (zwolnienie ok. 60% czasu), lewa ręka swobodnie.
func _pose_throw(theta: float) -> void:
	var t := clampf(throw_t, 0.0, 1.0)
	var ang := lerpf(deg_to_rad(160.0), deg_to_rad(-15.0) + theta * 0.6, ease(t, 0.7))
	var sr := _gp(_b["RightArm"]).origin
	var reach: float = (_arm_len["Right"][0] + _arm_len["Right"][1]) * 0.92
	var target := sr + Vector3(cos(ang), sin(ang), 0.0) * reach + Vector3(0.0, 0.0, 0.06)
	_arm_ik("Right", target, Vector3(-0.3, -0.6, 0.6))
	_pose_left_relaxed()
	muzzle_px = _to_px(target)
	grip_px = muzzle_px

## Pochylenie broni (rad, + = lufa w dół względem celowania) w trakcie przeładowania: lewa ręka bywa zasłonięta tułowiem, więc rodzaj przeładowania
## widać głównie po ruchu samej broni. mag — opuszcza się, szarpnięcie przy wsunięciu magazynka i klepnięcie zamka; shell — nachylona, kołysze się
## przy każdym naboju; cell / rail — lufa w górę (ogniwo od góry); bolt — lekko w dół, odciągnięcie zamka; pistol — przechylony ku drugiej ręce.
func _reload_tilt(kind: String, u: float) -> float:
	var env := smoothstep(0.0, 0.18, u) * (1.0 - smoothstep(0.82, 1.0, u))
	match kind:
		"shell":
			return 0.28 * env + 0.04 * sin(TAU * u) * env
		"cell":
			return -0.30 * env + 0.05 * sin(TAU * 2.0 * u) * env
		"rail":
			return -0.42 * env + 0.04 * sin(TAU * 7.0 * u) * env
		"bolt":
			return 0.22 * env - 0.10 * sin(PI * clampf((u - 0.45) / 0.3, 0.0, 1.0)) * env
		"pistol":
			return 0.55 * sin(PI * u)
		_:
			var jolt := 0.10 * sin(PI * clampf((u - 0.64) / 0.12, 0.0, 1.0))
			var slap := -0.09 * sin(PI * clampf((u - 0.84) / 0.08, 0.0, 1.0))
			return 0.55 * env + jolt + slap

## Tor środka lewej dłoni przy przeładowaniu w układzie broni (względem początku układu modelu); u ∈ 0..1 to postęp przeładowania, fore_l = punkt chwytu łoża.
## mag — wysuń magazynek, weź nowy z pasa, wsuń, przeładuj zamek; shell — kilka razy: nabój z pasa do gniazda; cell — ogniwo z góry; rail — jak cell, wolniej;
## bolt — odciągnięcie i dosunięcie zamka. Pozycje zależne od długości broni.
func _left_path(kind: String, u: float, fore_l: Vector3, belt := Vector3(-0.08, -0.50, 0.0)) -> Vector3:
	var L := _gun_len
	var P: Array = []
	match kind:
		"shell":
			var v := u                                            # jeden nabój = jeden cykl kontrolera
			P = [[0.0, fore_l], [0.25, belt], [0.55, Vector3(L * 0.16, -0.02, 0.0)], [0.72, Vector3(L * 0.16, -0.02, 0.0)], [1.0, fore_l]]
			return _path_eval(P, v)
		"cell", "rail":
			P = [[0.0, fore_l], [0.18, Vector3(L * 0.08, 0.14, 0.0)], [0.38, Vector3(L * 0.08, 0.36, 0.0)], [0.55, belt - Vector3(0.0, 0.1, 0.0)],
				[0.72, Vector3(L * 0.08, 0.32, 0.0)], [0.86, Vector3(L * 0.08, 0.10, 0.0)], [1.0, fore_l]]
		"bolt":
			P = [[0.0, fore_l], [0.25, Vector3(L * 0.16, 0.07, 0.0)], [0.45, Vector3(L * 0.16, 0.07, 0.0)], [0.6, Vector3(L * 0.04, 0.07, 0.0)],
				[0.8, Vector3(L * 0.16, 0.07, 0.0)], [1.0, fore_l]]
		_:
			P = [[0.0, fore_l], [0.18, Vector3(L * 0.10, -0.22, 0.0)], [0.34, Vector3(L * 0.10, -0.46, 0.0)], [0.48, belt - Vector3(0.0, 0.1, 0.0)],
				[0.64, Vector3(L * 0.10, -0.30, 0.0)], [0.74, Vector3(L * 0.10, -0.12, 0.0)], [0.84, fore_l if reload_variant == Motion.TACTICAL else Vector3(L * 0.14, 0.05, 0.0)], [1.0, fore_l]]
	for i in range(1, P.size() - 1):                              # punkty pośrednie opisywały nadgarstek dłoni sięgającej w górę — środek dłoni leży 0,1 m wyżej
		P[i][1] = (P[i][1] as Vector3) + Vector3(0.0, 0.1, 0.0)
	return _path_eval(P, u)

func _path_eval(P: Array, u: float) -> Vector3:
	for i in range(P.size() - 1):
		var a: Array = P[i]
		var b: Array = P[i + 1]
		if u <= float(b[0]):
			var t := (u - float(a[0])) / maxf(float(b[0]) - float(a[0]), 0.0001)
			return (a[1] as Vector3).lerp(b[1], t * t * (3.0 - 2.0 * t))
	return P[P.size() - 1][1]

## Cios bronią białą: krzywe ruchu (kąt zamachu względem celowania w rad, + = ostrze w dół; promień ręki od barku w m; pochylenie tułowia w °,
## zapadnięcie bioder w m; krok w m). Trafienie liczy gra w 45% czasu ciosu (`MELEE_HIT_AT`), więc uderzenie jest w u = 0,45.
## slash (maczeta): zamach do tyłu i w górę, cięcie przez łuk z wyprostem ręki, wybieg; chop (kilof): wzniesienie nad głowę, rąbnięcie, przytrzymanie, powrót.
func _melee_curve(u: float, style: String) -> Dictionary:
	var K: Dictionary
	if style == "chop":
		K = {
			"ang": [[0.0, 0.0], [0.28, -2.05], [0.45, 1.05], [0.62, 1.25], [1.0, 0.0]],
			"rad": [[0.0, 0.30], [0.28, 0.15], [0.45, 0.40], [1.0, 0.30]],
			"lean": [[0.0, 0.0], [0.28, -12.0], [0.45, 12.0], [0.65, 8.0], [1.0, 0.0]],
			"drop": [[0.0, 0.0], [0.28, -0.04], [0.45, 0.045], [0.7, 0.025], [1.0, 0.0]],
			"step": [[0.0, 0.0], [0.28, 0.04], [0.45, 0.07], [0.75, 0.04], [1.0, 0.0]],
		}
	else:
		K = {
			"ang": [[0.0, 0.0], [0.18, -1.15], [0.45, 0.50], [0.62, 0.95], [1.0, 0.0]],
			"rad": [[0.0, 0.30], [0.18, 0.18], [0.45, 0.42], [0.7, 0.34], [1.0, 0.30]],
			"lean": [[0.0, 0.0], [0.18, -6.0], [0.45, 20.0], [0.65, 13.0], [1.0, 0.0]],
			"drop": [[0.0, 0.0], [0.18, -0.01], [0.45, 0.07], [0.7, 0.04], [1.0, 0.0]],
			"step": [[0.0, 0.0], [0.18, 0.0], [0.45, 0.22], [0.75, 0.14], [1.0, 0.0]],
		}
	var o := {"style": style}
	if _combat_motion.has(style):
		K.merge(_combat_motion[style], true)
	for k in K:
		o[k] = _keyframes(K[k], u)
	return o

## Interpolacja Hermite’a między kluczami [[u, v], …]: ciągła prędkość, bez przeskoku na klatce trafienia (u = 0,45).
func _keyframes(keys: Array, u: float) -> float:
	if u <= float(keys[0][0]):
		return float(keys[0][1])
	for i in range(keys.size() - 1):
		var a: Array = keys[i]
		var b: Array = keys[i + 1]
		if u <= float(b[0]):
			var t := (u - float(a[0])) / maxf(float(b[0]) - float(a[0]), 0.0001)
			var span := float(b[0]) - float(a[0])
			var m0 := _motion_tangent(keys, i) * span
			var m1 := _motion_tangent(keys, i + 1) * span
			var t2 := t * t
			var t3 := t2 * t
			return (2.0 * t3 - 3.0 * t2 + 1.0) * float(a[1]) + (t3 - 2.0 * t2 + t) * m0 + (-2.0 * t3 + 3.0 * t2) * float(b[1]) + (t3 - t2) * m1
	return float(keys[keys.size() - 1][1])

## Monotoniczna styczna Hermite'a: brak przeskoku prędkości na granicy faz i brak wybiegu poza klucze.
func _motion_tangent(keys: Array, i: int) -> float:
	if i == 0 or i == keys.size() - 1:
		return 0.0
	var left := (float(keys[i][1]) - float(keys[i - 1][1])) / (float(keys[i][0]) - float(keys[i - 1][0]))
	var right := (float(keys[i + 1][1]) - float(keys[i][1])) / (float(keys[i + 1][0]) - float(keys[i][0]))
	return 2.0 * left * right / (left + right) if left * right > 0.0 else 0.0

## Druga ręka przy ciosie: kilof — na trzonku (chwyt oburącz), maczeta — przeciwwaga: zamach w przeciwną stronę.
func _pose_left_melee(gx: Transform3D, style: String) -> void:
	if style == "chop":
		var lh := _pickaxe_hand(gx)
		_grip_arm("Left", lh, Vector3(-0.25, -1.0, -0.4))
		_set_hand("Left", lh.basis)
		_curl["Left"] = 1.0                                       # kilof oburącz: druga dłoń też obejmuje trzonek
		return
	var sl := _gp(_b["LeftArm"]).origin
	var reach: float = float(_arm_len["Left"][0]) + float(_arm_len["Left"][1])
	var counter := float(_mc["ang"])                           # ostrze w dół → lewa ręka odchodzi w tył i w górę
	_arm_ik("Left", sl + Vector3(-0.10 - 0.16 * clampf(counter, 0.0, 1.0), -reach * 0.78 + 0.20 * clampf(counter, 0.0, 1.0), 0.05), Vector3(-0.25, -1.0, -0.4))

func _pose_relaxed_arm(side: String) -> void:
	var sgn := 1.0 if side == "Right" else -1.0
	var s := _gp(_b[side + "Arm"]).origin
	var hips := _gp(_b["Hips"]).origin
	var leg_z := absf(_gp(_b[side + "UpLeg"]).origin.z)
	var reach: float = _arm_len[side][0] + _arm_len[side][1]
	# swobodny, naturalny zwis w osi ud (zero uciekania dłoni przed uda w profilach bocznych!)
	var want_z := maxf(absf(s.z) + 0.036, leg_z + 0.118) * sgn
	var want_x := s.x + 0.004
	var d_lat := Vector2(want_x - s.x, want_z - s.z).length()
	var drop_y := sqrt(maxf((reach * 0.955) * (reach * 0.955) - d_lat * d_lat, (reach * 0.75) * (reach * 0.75)))
	var tgt := Vector3(want_x, s.y - drop_y, want_z)
	var climbing := false
	if side == "Left":
		if climb_t >= 0.0:                                            # podciągnięcie: ręka wyciągnięta w dół i w przód, na krawędź
			tgt = tgt.lerp(s + Vector3(0.22, -reach * 0.98, 0.08), sin(PI * climb_t))
			climbing = true
		var mhw := _mantle_hand_w()
		if mhw > 0.001:                                               # podciąganie na pomost: dłoń na przedniej krawędzi
			tgt = tgt.lerp(_mantle_hand(s, reach), mhw)
			climbing = true
	_arm_ik(side, tgt, Vector3(-0.42, -0.78, 0.48 * sgn))
	if not climbing and _hand.has(side):
		var fw := Vector3(0.10, -0.990, 0.04 * sgn).normalized()
		var bw := Vector3(0.28, 0.04, 0.96 * sgn)
		bw = (bw - fw * bw.dot(fw)).normalized()
		_set_hand(side, Basis(fw, bw, fw.cross(bw)) * (_hand[side]["fix"] as Basis), 0.85)
		_curl[side] = 0.36

func _pose_left_relaxed() -> void:
	_pose_relaxed_arm("Left")

## Pchanie: obie dłonie na ścianie skrzyni (łokcie w dół i na zewnątrz). Klip Push_Loop trzyma ręce wyżej niż nasza skrzynia,
## więc dociągamy je IK-iem — z wagą stanu, żeby wejście i wyjście z pchania było płynne.
func _pose_push_hands() -> void:
	for side in ["Left", "Right"]:
		if not _hand.has(side):
			continue
		var sz := 1.0 if side == "Left" else -1.0
		var hd: Dictionary = _hand[side]
		var palm := Vector3(_origin_x + PUSH_FACE_X, PUSH_HAND_Y, PUSH_HAND_Z * sz)
		var fw := Vector3(0.15, 1.0, 0.25 * sz).normalized()        # palce w górę, lekko na zewnątrz
		var bw := Vector3(-1.0, 0.0, 0.0)
		bw = (bw - fw * bw.dot(fw)).normalized()                     # wierzch dłoni do gracza, wnętrze na deskach
		var wrist := palm - fw * (float(hd["len"]) * PALM_AT) + bw * float(hd["thick"])
		var hand := _gp(_b[side + "Hand"]).origin
		_arm_ik(side, hand.lerp(wrist, _push_w), Vector3(-0.35, -1.0, 0.45 * sz))
		_set_hand(side, Basis(fw, bw, fw.cross(bw)) * (hd["fix"] as Basis), _push_w)
		_curl[side] = lerpf(CURL_RELAX, 0.1, _push_w)                # palce rozłożone na deskach

## Dłonie na blacie (R2): przy przedniej krawędzi stołu, rozstawione wzdłuż niego, wnętrzem w dół, palce w głąb blatu. Cel liczony w osiach
## świata względem stóp (`work_hand`, z bezwzględne minus przesunięcie postaci w głąb) i obracany do układu szkieletu (`_to_px` na odwrót).
func _pose_work_hands() -> void:
	var w := smoothstep(0.0, 1.0, _work_w)
	var inv := Basis(Vector3.UP, -model_yaw)
	var into := inv * Vector3(0.0, 0.0, -1.0)                       # w głąb blatu (od kamery)
	var along := inv * Vector3(1.0, 0.0, 0.0)                        # wzdłuż stołu
	for side in ["Left", "Right"]:
		if not _hand.has(side):
			continue
		var hd: Dictionary = _hand[side]
		var sz := -1.0 if side == "Left" else 1.0                    # lewa dłoń bliżej końca stołu
		var rel := Vector3(work_hand.x + sz * WORK_SPREAD, work_hand.y + 0.015, work_hand.z - work_z_m - 0.06)
		var palm := inv * rel
		var fw := (into * 0.85 + along * 0.25 * sz).normalized()      # palce w głąb blatu, lekko na zewnątrz
		var bw := Vector3.UP                                          # wierzch dłoni do góry, wnętrze na blacie
		bw = (bw - fw * bw.dot(fw)).normalized()
		var wrist := palm - fw * (float(hd["len"]) * PALM_AT) + bw * float(hd["thick"])
		var hand := _gp(_b[side + "Hand"]).origin
		var low := clampf((PUMP_H.x - pump_hand.y) / (PUMP_H.x - PUMP_H.y), 0.0, 1.0)
		var pump_pole := Vector3(-0.35, lerpf(-0.15, -1.0, low), lerpf(0.95, 0.45, low) * (1.0 if side == "Left" else -1.0))
		_arm_ik(side, hand.lerp(wrist, w), pump_pole)     # łokcie w dół w dolnym położeniu, unoszą się na boki u góry suwu (naturalny nadgarstek < WRIST_FLEX_MAX) (jak przy pchaniu)
		_set_hand(side, Basis(fw, bw, fw.cross(bw)) * (hd["fix"] as Basis), w)
		_curl[side] = lerpf(CURL_RELAX, 0.25, w)

## Dłonie na drążku rączki (E2): nachwyt, wnętrzem dłoni na wierzchu drążka, palce nad nim w dół w stronę dźwigni, knykcie wzdłuż drążka
## (w poprzek toru). Cel w osiach świata względem stóp (`pump_hand`, w głębi minus przesunięcie postaci) obracany do układu szkieletu jak
## przy stole. Bliższa barkowi dłoń bierze bliższy punkt, więc po obrocie postaci ręce się nie krzyżują.
func _pose_pump_hands() -> void:
	var w := smoothstep(0.0, 1.0, _pump_w)
	var inv := Basis(Vector3.UP, -model_yaw)
	var ahead := signf(pump_hand.x) if absf(pump_hand.x) > 0.02 else px_flip      # od stóp ku drążkowi (wzdłuż toru)
	var fw := inv * Vector3(ahead * cos(PUMP_FINGERS), -sin(PUMP_FINGERS), 0.0)
	var bw := (inv * Vector3.UP - fw * (inv * Vector3.UP).dot(fw)).normalized()     # wierzch dłoni do góry, wnętrze na drążku
	var pts: Array = []
	for k in [-1.0, 1.0]:
		var z := clampf(k * PUMP_SPREAD, -_pump_z_m - PUMP_BAR_HALF, -_pump_z_m + PUMP_BAR_HALF)     # drążek: środek w z = −przesunięcie postaci
		pts.append(inv * Vector3(pump_hand.x, pump_hand.y, z))
	var sl := _gp(_b["LeftArm"]).origin
	var sr := _gp(_b["RightArm"]).origin
	if sl.distance_to(pts[1]) + sr.distance_to(pts[0]) < sl.distance_to(pts[0]) + sr.distance_to(pts[1]):
		pts.reverse()
	pump_grip.clear()
	for i in 2:
		var side := "Left" if i == 0 else "Right"
		if not _hand.has(side):
			continue
		var hd: Dictionary = _hand[side]
		var contact: Vector3 = pts[i] + bw * PUMP_BAR_R                             # wierzch drążka pod wnętrzem dłoni
		var wrist := contact - fw * (float(hd["len"]) * PALM_AT) + bw * float(hd["thick"])
		pump_grip[side] = [pts[i], wrist]
		var hand := _gp(_b[side + "Hand"]).origin
		var low := clampf((PUMP_H.x - pump_hand.y) / (PUMP_H.x - PUMP_H.y), 0.0, 1.0)
		var pump_pole := Vector3(-0.35, lerpf(-0.15, -1.0, low), lerpf(0.95, 0.45, low) * (1.0 if side == "Left" else -1.0))
		_arm_ik(side, hand.lerp(wrist, w), pump_pole)     # łokcie w dół w dolnym położeniu, unoszą się na boki u góry suwu (naturalny nadgarstek < WRIST_FLEX_MAX)
		_set_hand(side, Basis(fw, bw, fw.cross(bw)) * (hd["fix"] as Basis), w)
		_curl[side] = lerpf(CURL_RELAX, 1.0, w)                     # palce obejmują drążek

func _pose_arms_relaxed(both: bool) -> void:
	muzzle_px = Vector2(0.0, -10.0)
	grip_px = muzzle_px
	if both and not _b.is_empty():
		_pose_relaxed_arm("Right")
		_pose_relaxed_arm("Left")

## Punkt 3D (m, układ modelu) → piksele świata względem stóp, tak jak widać go w widoku 3D: aktor stoi w pozycji gracza i jest obrócony
## o `model_yaw` (kamera patrzy wzdłuż −Z, więc liczy się tylko składowa x po obrocie).
func _to_px(p: Vector3) -> Vector2:
	return Vector2((p.x * cos(model_yaw) + p.z * sin(model_yaw)) * WP_PER_M, -p.y * WP_PER_M)

## To samo dla postaci zwróconej na stałe w stronę `fl` (±1) — punkty celowania rozgrywki.
func _to_px_side(p: Vector3, fl: float) -> Vector2:
	return Vector2(fl * p.x * WP_PER_M, -p.y * WP_PER_M)
