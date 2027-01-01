extends Node2D
## Postać 3D (`--char3d`, patrz CHAR3D_SPIKE.md): model z rigiem Mixamo (art/char3d/<płeć>_<strój>.glb, tools/prep_char3d.py), poza i broń w dłoniach.
##
## W grze i na strzelnicy model stoi w widoku 3D (view3d.gd `_make_rig`, range3d/). Podglądy w kartach i narzędzia zrzutów rysują go same
## (`own_picture`): mały SubViewport z kamerą ortogonalną patrzącą z boku i zwykły Sprite2D (obrys robi shader, oświetlenie 2D robi gra).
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
## Kołysanie warkocza (CHARACTER_QUALITY_PLAN.md Q1): kości `braid_*` z tools/char_mpfb.py prowadzi `_step_braid`. Sam widok;
## w niskiej jakości wyłączone (warkocz sztywno za głową).
static var braid_spring := true
## Sprężyny wiszącego ekwipunku (ANIM_QUALITY_PLAN.md A5 pkt 2): kości `gear_*` z tools/glb_gear_springs.py (maska przy biodrze scava,
## torba i stetoskop medyka) prowadzi SpringBoneSimulator3D. Sam widok; w niskiej jakości i poza ekranem wyłączone,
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
const DEFAULT_CHAR := "male_scav"
const DEFAULT_GUN := "m83"

const Look := preload("res://scripts/look.gd")
const CharClips := preload("res://scripts/char_clips.gd")
const IdleLife := preload("res://scripts/idle_life.gd")
const Motion := preload("res://scripts/weapon_motion.gd")
const PartsPose := preload("res://scripts/weapon_parts_pose.gd")
const Props := preload("res://scripts/char_props.gd")
const HandRelease := preload("res://scripts/hand_release.gd")

## Części postaci poza modelem ciała: węzeł `_<nazwa>` powstaje w świecie Char3D, a widok (view3d.gd, range_others.gd) przepina go do aktora.
const RIG_SLOTS := ["gun", "tool", "stowed", "holster", "sidearm", "hand_prop"]
const CombatMotion := preload("res://art/char3d/anim/combat_motion.gd")
const Ragdoll := preload("res://scripts/enemy_ragdoll.gd")
const SkinHull := preload("res://scripts/skin_hull.gd")
const ModelData := preload("res://scripts/model_data.gd")
const PipeWarm := preload("res://scripts/pipe_warm.gd")
static var _combat_motion: Dictionary = CombatMotion.CURVES

## Materiał modelu z paletą kolorów (look.gd, PALETTES): kolor + normalne + ORM (AO z AO_LIGHT_AFFECT, szorstkość, metaliczność),
## jawna rola materiału (`mat_role`: 0 strój/ekwipunek, 1 skóra z wrap-diffuse, 2 oczy, 3 włosy, 4 szkło wizjera, 5 wnętrze ust) zamiast heurystyki HSV,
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
uniform int mat_role = 0;                 // 0 = strój/ekwipunek, 1 = skóra, 2 = oczy, 3 = włosy/warkocz, 4 = szkło wizjera, 5 = wnętrze ust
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
uniform float rain_wet = 0.0;             // 0..1: strój przemoczony deszczem (view3d_weather.gd `_sync_wet`, WEATHER_PLAN.md W6) — ciemniejszy i błyszczący
uniform float wade_wet = 0.0;             // 0..1: zamoczenie butów i nogawek od brodzenia w wodzie / bagnie (view3d.gd `_sync_rigs`)
uniform mat4 head_rest = mat4(1.0);       // układ szkieletu w pozie → poza spoczynkowa głowy (VERTEX jest już po skinningu)
uniform mat4 neck_rest = mat4(1.0);       // to samo dla szyi
uniform vec3 neck_pos = vec3(0.0);        // środek kości szyi w pozie spoczynkowej
uniform vec4 neck_fix = vec4(0.0);        // x > 0.5: czysta skóra szyi (yzw = liniowe RGB, usuwa wyciek UV kamuflażu na male_scav); x < -0.5: wysunięcie skóry szyi nad kołnierz (female_scav)
// wyspy UV ze skórą szyi na stroju male_scav (x0, y0, x1, y1), zmierzone na siatce modelu
const vec4 NECK_UV[12] = vec4[](vec4(0.279, 0.047, 0.328, 0.103), vec4(0.716, 0.608, 0.749, 0.652), vec4(0.322, 0.005, 0.343, 0.039),
	vec4(0.827, 0.974, 0.842, 0.997), vec4(0.159, 0.446, 0.175, 0.464), vec4(0.144, 0.639, 0.155, 0.651), vec4(0.002, 0.523, 0.012, 0.562),
	vec4(0.348, 0.615, 0.363, 0.648), vec4(0.111, 0.519, 0.126, 0.539), vec4(0.312, 0.614, 0.323, 0.627), vec4(0.204, 0.595, 0.217, 0.608),
	vec4(0.381, 0.776, 0.388, 0.789));
const vec4 COLLAR_UV = vec4(0.296, 0.138, 0.406, 0.195);      // górny brzeg kołnierza: skóra wypieczona na tkaninie
uniform float eye_open = 0.0;             // 0..1: krzyk male_scav — oko domalowane w miejscu gałki; tekstura ma tęczówkę w szparze nad nią, a tu biel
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
varying vec3 lpos;                        // pozycja wierzchołka w układzie szkieletu, w pozie (plamy krwi: `_place_wounds` prowadzi je za kością)
varying vec3 hpos;                        // pozycja w spoczynkowym układzie głowy
varying vec3 npos;                        // pozycja w spoczynkowym układzie szyi (skóra szyi)
void vertex() {
	hpos = (head_rest * vec4(VERTEX, 1.0)).xyz;
	if (mat_role == 1 && neck_fix.x < -0.5 && neck_pos.y > 0.1) {
		vec3 nd = (neck_rest * vec4(VERTEX, 1.0)).xyz - neck_pos;
		if (nd.y > -0.065 && nd.y < 0.075 && length(nd.xz) < 0.085) {
			float jaw = dot(hpos.xy - vec2(0.067, 1.4926), vec2(0.497, 0.868));      // m nad linią żuchwy female_scav (glb_mouth.py FACES)
			VERTEX += normalize(NORMAL) * 0.0036 * (1.0 - smoothstep(-0.030, -0.012, jaw));   // sama szyja: pod paskiem hełmu skóra zostaje na miejscu
		}
	}
	wy = (MODEL_MATRIX * vec4(VERTEX, 1.0)).y;
	ly = wy - MODEL_MATRIX[3].y;
	if (mat_role == 1 && neck_fix.x > 0.5 && hpos.y > 1.745) {
		// czubek głowy male_scav schowany pod hełm: przesunięcie w dół w układzie głowy
		VERTEX -= vec3(head_rest[0].y, head_rest[1].y, head_rest[2].y) * (hpos.y - 1.745) * 0.42;
	}
	npos = (neck_rest * vec4(VERTEX, 1.0)).xyz;
	lpos = VERTEX;
}
void fragment() {
	vec3 c = texture(albedo_tex, UV).rgb * albedo_mul.rgb;
	bool is_cloth = (mat_role == 0);
	bool is_skin = (mat_role == 1);
	bool is_eye = (mat_role == 2);
	bool is_hair = (mat_role == 3);
	bool is_glass = (mat_role == 4);
	bool is_mouth = (mat_role == 5);
	float neck_mask = 0.0;
	if (is_cloth && neck_fix.x > 0.5 && length(npos - neck_pos) < 0.18) {
		// skóra szyi stroju to kilkanaście małych wysp UV; koszulkę i kołnierz na ich brzegach odcina barwa (skóra: jaśniejsza, czerwień wyraźnie nad zielenią)
		float skin_px = smoothstep(0.075, 0.115, c.r) * smoothstep(1.32, 1.46, c.r / max(c.g, 0.001));
		for (int i = 0; i < 12; i++) {
			vec4 r = NECK_UV[i];
			if (UV.x > r.x && UV.y > r.y && UV.x < r.z && UV.y < r.w) {
				neck_mask = skin_px;
			}
		}
		if (UV.x > COLLAR_UV.x && UV.y > COLLAR_UV.y && UV.x < COLLAR_UV.z && UV.y < COLLAR_UV.w) {
			c = mix(c, vec3(0.062, 0.064, 0.044), skin_px);
		}
	}
	float eye_ball = 0.0;
	if (is_skin && eye_open > 0.001) {
		// UV → mm od środka oka (x na zewnątrz twarzy, y w górę), osobno dla obu oczu; `down` — krok UV o 1 mm w dół policzka
		bool left = UV.x > 0.5;
		vec2 e = left ? vec2(-687.47, -2953.93) + UV.x * vec2(-1232.3, 2043.3) + UV.y * vec2(2128.5, 1123.2)
			: vec2(408.89, 1104.30) + UV.x * vec2(-1850.8, 597.7) + UV.y * vec2(-597.5, -1808.9);
		vec2 down = left ? vec2(-0.000371, -0.000215) : vec2(-0.000161, 0.000500);
		float patch = 1.0 - smoothstep(0.86, 1.10, length((e + vec2(0.0, 0.8)) / vec2(16.5, 9.0)));
		if (patch > 0.0) {
			float gape = smoothstep(0.0, 0.8, eye_open);                      // dolna powieka schodzi ze szpary, a tęczówka za nią
			float arch = max(1.0 - e.x * e.x / 196.0, 0.0);
			float over = 6.0 * arch + 0.05 * e.x - e.y;                      // mm od brzegu górnej powieki i od brzegu dolnej
			float under = e.y - mix(6.0, -5.4, gape) * arch - 0.05 * e.x;
			float ring = length(e - vec2(0.0, mix(6.0, 0.2, gape)));
			vec3 ball = mix(vec3(0.056, 0.040, 0.023), vec3(0.010, 0.008, 0.007), smoothstep(3.2, 5.6, ring)) * smoothstep(1.9, 2.5, ring);
			ball = mix(ball, vec3(0.40, 0.34, 0.31) * (1.0 - 0.40 * smoothstep(7.0, 14.0, abs(e.x))), smoothstep(5.5, 6.2, ring));
			ball *= mix(0.42, 1.0, smoothstep(0.0, 3.6, over));               // cień górnej powieki
			vec3 lid = texture(albedo_tex, UV + down * (e.y + 11.5)).rgb;
			c = mix(c, lid, patch * gape * smoothstep(0.0, 1.2, over));
			eye_ball = smoothstep(0.0, 0.7, over) * smoothstep(0.0, 0.7, under);
			c = mix(c, ball, eye_ball);
		}
	}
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
			// plamy krwi: szum w UV (stały na ciele), próg spada z obrażeniami — przy 1 HP realistyczne lokalne zacieki (~30% stroju, bez zalewania maski gazowej)
			vec2 bp = UV * 9.0 + vec2(blood_seed, blood_seed * 0.63);
			float n = bn(bp) * 0.55 + bn(bp * 2.3 + 5.0) * 0.3 + bn(bp * 5.1 + 11.0) * 0.15;
			float zone = smoothstep(0.15, 1.1, wy);
			float thr = 1.0 - damage * 0.42 - 0.08 * zone;
			blood_all = smoothstep(thr, thr + 0.08, n) * (is_glass ? 0.22 : 1.0);
			core_all = smoothstep(thr + 0.08, thr + 0.22, n);
		}
		if (wound_0.w > 0.001 || wound_1.w > 0.001 || wound_2.w > 0.001 || wound_3.w > 0.001) {
			float wn = bn(UV * 16.0 + 19.0) * 0.60 + bn(UV * 44.0 + 3.0) * 0.40;
			float speck = bn(UV * 88.0 + 7.0);
			float gk = is_glass ? 0.35 : 1.0;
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
			// dwuwarstwowa krew AAA (TLOU2/RE4R): matowy wsiąknięty brzeg ciemny oxblood + ograniczone ciemno-karmazynowe jądro (zero błyszczącej polewy!)
			float weave_b = 0.82 + 0.34 * bn(UV * 195.0 + 17.0);
			float bm = clamp(blood_all * weave_b, 0.0, 1.0);
			vec3 dried = vec3(0.026, 0.0055, 0.0046);
			vec3 fresh = vec3(0.050, 0.0030, 0.0028);
			vec3 bcol = mix(dried, fresh, smoothstep(0.40, 0.88, core_all));
			vec3 soaked = mix(c * vec3(0.24, 0.040, 0.034), bcol, 0.72 + 0.22 * core_all);
			c = mix(c, is_cloth ? soaked : bcol, bm * 0.90);
			if (is_cloth) {
				blood_cloth = bm * (1.0 - 0.35 * smoothstep(0.55, 0.92, core_all));
				blood_fresh = bm * smoothstep(0.62, 0.94, core_all) * 0.55;
			} else {
				wet = bm * (0.10 + 0.22 * core_all);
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
		// naturalne, matowo-wilgotne podsiąkanie nogawek nad lustrem wody (bez plastikowego połysku i bez ostrej czarnej kreski!)
		float wn = bn(UV * 17.0 + 9.0) * 0.14;
		float low_w = (1.0 - smoothstep(0.36 + wn, 0.68 + wn, ly)) * wade_wet;
		c *= 1.0 - 0.32 * low_w;
		wet = max(wet, low_w * 0.42);
	}
	if (is_glass) {
		c = mix(c, vec3(0.085, 0.115, 0.105), 0.36);
	}
	if (neck_mask > 0.001) {
		float tone_nk = bn(UV * 160.0 + 7.0) * 0.5 + bn(UV * 480.0 + 19.0) * 0.5;
		vec3 nk_c = neck_fix.yzw * mix(vec3(0.95, 0.93, 0.91), vec3(1.04, 1.00, 0.96), tone_nk);
		// zarost schodzi z żuchwy na szyję: brzeg siatki głowy nie odcina się od niej barwą
		float jaw_y = dot(hpos.xy - vec2(0.029, 1.573), vec2(0.464, 0.886));
		nk_c *= mix(vec3(1.0), vec3(0.45, 0.55, 0.55), smoothstep(-0.045, -0.008, jaw_y) * smoothstep(-0.100, -0.065, hpos.x));
		c = mix(c, nk_c, neck_mask);
	}
	if (is_mouth) {
		// wnętrze ust (tools/glb_mouth.py): U wybiera tkankę (jama, dziąsło, język, ząb), V to światło, jakie wpada tam przez usta
		c = UV.x < 0.25 ? vec3(0.420, 0.085, 0.073) : (UV.x < 0.5 ? vec3(0.480, 0.145, 0.125) : (UV.x < 0.75 ? vec3(0.860, 0.300, 0.270) : vec3(0.370, 0.302, 0.210)));
		c *= UV.y;
		wet = 0.0;
	}
	if (is_skin) {
		// Organiczna wariacja tonu skóry, subtelny rumieniec i mikro-ziarno (koniec woskowej skóry w zbliżeniach!)
		float tone_n = bn(UV * 160.0 + 7.0) * 0.45 + bn(UV * 480.0 + 19.0) * 0.35 + bn(UV * 1100.0 + 31.0) * 0.20;
		c *= mix(vec3(0.93, 0.91, 0.89), vec3(1.05, 1.00, 0.96), tone_n);
	}
	ALBEDO = c;
	float skin_pore = 0.5;
	if (is_skin) {
		float p0 = bn(UV * 1350.0 + 11.0);
		float px = bn(UV * 1350.0 + vec2(11.35, 11.0));
		float py = bn(UV * 1350.0 + vec2(11.0, 11.35));
		skin_pore = p0 * 0.55 + bn(UV * 2600.0 + 3.0) * 0.45;
		vec3 nm = has_normal ? texture(normal_tex, UV).xyz : vec3(0.5, 0.5, 1.0);
		nm.xy = clamp(nm.xy + vec2(px - p0, py - p0) * 0.095, 0.0, 1.0);
		NORMAL_MAP = nm;
	} else if (is_cloth) {
		// Ostry mikro-splot tkaniny ripstop/brezentu w zbliżeniach (wyciszony na gładkiej skórze szyi!)
		float w0 = bn(UV * 420.0 + 3.0);
		float wx = bn(UV * 420.0 + vec2(3.45, 3.0));
		float wy_n = bn(UV * 420.0 + vec2(3.0, 3.45));
		vec3 nm = has_normal ? texture(normal_tex, UV).xyz : vec3(0.5, 0.5, 1.0);
		nm.xy = clamp(nm.xy + vec2(wx - w0, wy_n - w0) * 0.18 * (1.0 - neck_mask), 0.0, 1.0);
		NORMAL_MAP = mix(nm, vec3(0.5, 0.5, 1.0), neck_mask * 0.85);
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
		ROUGHNESS = is_eye ? 0.14 : (is_glass ? 0.06 : (is_mouth ? mix(0.80, 0.34, UV.y) : 0.85));
		met = is_glass ? 0.18 : 0.0;
	}
	ROUGHNESS = mix(ROUGHNESS, 0.10, eye_ball);
	float is_cornea = (is_skin && ROUGHNESS < 0.14) ? (1.0 - smoothstep(0.08, 0.14, ROUGHNESS)) : 0.0;
	if (is_skin && ROUGHNESS > 0.25) {
		ROUGHNESS = clamp(ROUGHNESS + (skin_pore - 0.5) * 0.08 + 0.07, 0.38, 0.96);
	}
	if (neck_mask > 0.001) {
		AO = mix(AO, 0.94, neck_mask);
		ROUGHNESS = mix(ROUGHNESS, 0.54, neck_mask);
	}
	if (is_glass) {
		ROUGHNESS = min(ROUGHNESS, 0.08);
		met = max(met, 0.28);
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
## Czy postać rysuje własny obrazek (`_vp`, przebieg normalnych, sprite): podglądy w kartach i narzędzia zrzutów. W grze jej model stoi w widoku
## 3D (view3d.gd `_make_rig`, range3d/), więc obrazka nikt by nie zobaczył. Do 1.7.1124 rysował się mimo to od pojawienia się gracza, aż świat
## stanął, i na nowym komputerze kompilował swoje shadery w środku klatki: plansza stała 7–8 s. Ustaw przed `setup`.
var own_picture := true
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
var _gear_bag_bone := -1
var _gear_bag_inv := Basis.IDENTITY
var _gear_bag_sp2_off := Vector3.ZERO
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
var _tool_low := PackedVector3Array()        ## skrajne punkty narzędzia (jego układ): leżącemu nie wchodzi w ziemię
var _stowed: Node3D                           ## broń długa na plecach (ta z ekwipunku, której nie ma w dłoniach)
var _stowed_key := ""
var _stowed_info := {}                       ## info_with broni na plecach
var _stowed_fit := 0
var _stowed_notch := 0
var _stowed_bolts := 0                       ## bełty w kuszy na plecach
var _stowed_box := AABB()                    ## wymiary broni na plecach w jej układzie
var _stowed_mats: Array = []
var _stowed_wear := 0.0
var _put_away := ""                          ## broń zdjęta z dłoni przy ostatniej zamianie: długa w drugiej fazie dobycia idzie jeszcze na plecy
var _swing := {}                             ## broń długa z pleców w ruchu przy dobyciu: {xf, k} z `_draw_hands`, puste = leży na plecaku
var _sidearm: Node3D                         ## P-64 w kaburze udowej
var _sidearm_fit := 0
var _sidearm_notch := 0
var _sidearm_mats: Array = []
var _sidearm_wear := 0.0
var _holster: Node3D                         ## kabura udowa: zostaje na udzie po dobyciu pistoletu
var _holster_look := ""                      ## postać, na której udo dopasowano opaski kabury
var _holster_pin := []                       ## miejsca na stroju, po których idzie pasek kabury: pas biodrowy i nogawka pod nim (`_strap_points`)
var _loop_out := Vector3.BACK                ## kierunek od pasa na zewnątrz w miejscu szlufki (osie jak w `_pinned`)
var _holster_leg_inv := Basis.IDENTITY       ## spoczynkowa baza `RightUpLeg` (mocowanie kabury do uda)
var _gun_box := AABB()                       ## wymiary trzymanej broni w jej układzie
var _gun_hold_xf := Transform3D.IDENTITY     ## ostatnie położenie broni w dłoniach
const NOD_SPEED := 240.0                     ## °/s: najszybszy ruch głowy do przeładowania i z powrotem
var _nod := Vector3.ZERO                     ## °: pochylenie szyi, głowy i zwrot głowy do przeładowywanej broni
var _gun_away := 0.0                         ## 0..1 broń z dłoni na plecach, gdy obie ręce są zajęte
var _slung_w := 0.0                          ## 0..1 to samo przy stanowisku warsztatu i przy dźwigni drezyny (`gun_slung`)
var _over_w := 0.0                           ## 0..1 broń z dłoni leży na plecach na wierzchu drugiej; 0 — prosto na plecaku
var _hand_prop: Node3D                       ## rekwizyt akcji (char_props.gd): w dłoniach i na ziemi obok postaci
var _hand_prop_key := ""
var _gear_y := 0.0                            ## sprężyna wtórnego podskoku ekwipunku na plecach (m)
var _gear_vy := 0.0
var _gear_sway := 0.0                         ## sprężyna przechyłu przy zwrocie / biegu (rad)
var _gear_vsway := 0.0
var _gear_hips_y := NAN
var _gear_yaw := NAN
var _normal_mat: ShaderMaterial
var _cam: Camera3D
var _sprite: Sprite2D
var _notifier: VisibleOnScreenNotifier2D
var _root3d: Node3D
var _char_node: Node
var _next: Fitting                           ## strój składany przed założeniem (`prepare_look`)
var _shed: Array = []                        ## węzły zdjętych modeli do zwolnienia, dzieci po rodzicach (`_drop_shed`)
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
var _hand := {}                              ## strona → {"fix": Basis, "len": m, "thick": m}: układ anatomiczny dłoni zmierzony z siatki (`hands_of`)
var _fing := {}                              ## strona → [[kość, obrót spoczynkowy, oś zgięcia w układzie kości, człon 1–3, kciuk?], …] (_measure_fingers)
var _thumb_out := 0.0                        ## 0..1: lewy kciuk wyprostowany i odwiedziony (THUMB_OUT)
var _curl := {"Left": 0.0, "Right": 0.0}     ## zacisk palców w tej klatce (0 = jak w spoczynku, 1 = pełny chwyt); ustawiają go pozy rąk
var _face := 1.0                             ## −1..1: zwrot w trakcie obrotu (1 = w prawo, −1 = w lewo); w połowie postać stoi przodem do kamery
var _turn_on := false                       ## zwrot na postoju w toku (A3a): stopy stoją w świecie, potem dostawiane po kolei
var _turn_tail := 0.0                       ## s od końca obrotu modelu (dostawianie stóp)
var _turn_w := 0.0                          ## udział stóp zwrotu w celu stopy (wygasa, gdy postać ruszy albo kucnie)
var _turn_feet := {}                        ## strona → stopa w świecie przy rozpoczęciu zwrotu (oś szkieletu obrócona o model_yaw)
var _turn_first := "Left"                   ## stopa dostawiana jako pierwsza (dalej od swojej pozy postoju)
var _foot_tgt := {"Left": Vector3.ZERO, "Right": Vector3.ZERO}   ## cel stopy z ostatniej klatki (oś szkieletu)
# wagi nakładek akcji (`_layer_step`): cele przychodzą z gry skokiem, a poza dochodzi do nich w ok. 0,1 s
const STOW_AT := 0.44                        ## faza `draw_t`, w której odkładana broń zmienia się w dobywaną
const LAYER_TIME := 0.10                     ## s: wejście i zejście nakładki
const SCAN_REST := 0.5                       ## s po strzale, po których dłoń może wrócić do skanera
const KNEEL_KINDS := ["heal_ally", "revive", "defib", "cleankit"]
var _shot_age := 9.0                         ## s od ostatniego strzału
var _fire_hold := 0.0                        ## 0..1 broń na linii strzału: 1 od razu przy strzale, gaśnie po ostatnim
var _scan_w := 0.0                           ## 0..1 lewa dłoń ze skanerem (pistolet, maczeta)
var _scream_w := 0.0                         ## 0..1 broń opuszczona przy krzyku
var _scream_body := 0.0                      ## 0..1 odchylenie tułowia i głowy przy krzyku
var _stun_s := 0.0                           ## `stun_w` bez skoku na początku
var _stun_a := 0.0                           ## to samo dla rąk: 0, gdy trwa przeładowanie, cios albo rzut
var _limp_a := 0.0                           ## 0..1 chwyt broni przy utykaniu
var _elbow_dir := {}                          ## strona -> kierunek łokcia z poprzedniej klatki (`_wrist_pole`)
var _pole_free := 0.0                        ## 0..1 łokieć dokładnie w podanym kierunku, bez dociągania do nadgarstka (dobycie, ogłuszenie)
var _act_kind := ""                          ## ostatnia praca rąk: trwa, dopóki klip pracy nie zejdzie (gra czyści `work_kind` od razu)
var _act_w := 0.0                            ## 0..1 waga pozy tej pracy
var _place_w := 0.0                          ## 0..1 waga podkładania i jego ostatnia faza
var _place_u := 0.0
var _throw_w := 0.0                          ## 0..1 waga rzutu i jego ostatnia faza
var _throw_u := 0.0
var _shift_w := 0.0                          ## 0..1 waga przenoszenia ciężaru w postoju
var _rl_was := -1.0
var _rl_ramp := 0.08                         ## ułamek przeładowania odpowiadający ok. 0,07 s (wejście i zejście okien ruchu dłoni)
var _curl_was := {"Left": 0.0, "Right": 0.0}
var _snap_turn := false                     ## strzał od ostatniej klatki (`shot_fired`): obrót modelu kończy się od razu
var _cam_c := 1.0                            ## −1..1: po której stronie modelu jest kamera (+1 = +Z, prawy bok); przy obrocie przechodzi płynnie przez 0
var _yaw_c := 1.0                            ## jak `_cam_c`, dla zwrotu tułowia: w lewo broń palna trzyma prawy bark z tyłu
var _grip_depth_offset := 0.0                ## poprzednia korekta głębokości: wybiera ciągłą gałąź rozwiązania IK
var _grip_turn_t := 0.0                      ## s wygaszania limitu głębokości tuż po końcu obrotu, strzału z kuszy i jej ładowania (bez przeskoku w klatce zakończenia)
var _still_t := 0.0                          ## s ciągłego postoju — opóźnia i łagodnie wprowadza `IdleLife.shift`
var _pose_dt := 0.0                           ## s ostatniego `update` (prędkość korekty głębokości chwytu, `_fit_weapon_grips`)
var model_yaw := 0.0                         ## rad: obrót modelu wokół pionu w widoku 3D (czyta view3d.gd zamiast odbicia lustrzanego)
var _vis_aim := NAN                          ## rad: kąt broni modelu (goni kąt celowania sprężyną — broń ma bezwładność); NAN = pierwsza klatka
var _vis_vel := 0.0                          ## rad/s
var _last_recoil := 0.0
var _stance := {}                            ## czy kuca → punkty postawy (biodra, kręgosłup, barki) do liczenia barków „nominalnych" (_stance_pts)
var _nominal := {}                           ## [cel, czy kuca, pochylenie, zwrot] → barki nominalne: klatka pyta o te same kilka razy (_nominal_shoulders)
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
var sidearm_away := false                    ## P-64 leży na stole (ława, konserwacja): kabura pusta
var tool_away := false                       ## kilof jest w imadle albo przy szlifierce: na plecach go nie ma
var gun_slung := false                       ## gdy ręce są puste (`armed` = false): broń z nich wisi na plecach, pistolet w kaburze; false — leży na stole
var draw_to := ""                            ## klucz dobywanej broni w pierwszej fazie dobycia
var draw_t := -1.0                           ## 0..1 dwufazowego dobycia broni (0..0.44 chowanie poprzedniej, 0.44..1.0 podnoszenie nowej)
var swing_t := -1.0                          ## 0..1 trwającego ciosu, <0 = brak
var throw_t := -1.0                          ## 0..1 trwającego rzutu (flara, granat), <0 = brak: warstwa `throw_overhand` + rekwizyt w dłoni
var place_t := -1.0                          ## 0..1 podkładania miny / ładunku na podłożu (`place_ground`), <0 = brak
var throw_prop := "flare"                    ## klucz modelu 3D w `art/items3d/<klucz>.glb` trzymanego przy rzucie / podkładaniu
var work_kind := ""                          ## rodzaj pracy rąk: self_heal | heal_ally | revive | defib | cleankit | barricade | generator | safe | tape | corpse
var work_dx := NAN                           ## m: odległość w przód do uruchamianego generatora (koniec linki rozrusznika), NAN = nieznana
var ground_front := true                     ## przed postacią (ku kamerze) jest podłoga; false przy korycie torów
var scan_on := false                         ## aktywny skaner „Sowa” — lewa dłoń trzyma `scanner.glb`
var stun_w := 0.0                            ## 0..1 ogłuszenie (fala krzyku Kapłana): zachwianie i zasłona głowy
var wade_depth := 0.0                        ## m zanurzenia stóp w wodzie / błocie (view3d.gd): wyższe unoszenie kolan i prześwit broni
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
var _back_ph := 0.0                          ## ciągła faza 0..1 dla klipów biegu tyłem (startuje z fazy biegu przodem — brak przeskoku stóp przy zwrocie)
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
const BACK_LOW_STRIDE := 2.1                 ## marsz tyłem w kucaniu: najdłuższe rozsunięcie kroku nagrania (idzie drobnym krokiem)
const GAIT_BACK := 1.1                       ## bieg tyłem: krótszy krok w szybszym tempie niż przodem
const STRIDE_RATE := 6.0                     ## 1/s: jak szybko długość kroku goni docelową (bez skoku przy zmianie prędkości)
const STAND_SPEED := 0.7                      ## klip grany wstecz: but stoi, gdy cofa się względem bioder co najmniej tą częścią prędkości podpory
const STRIDE_SAMPLES := 32                   ## chwil klipu przy pomiarze długości kroku
const JOG_MIX_STEP := 0.25                   ## co tyle udziału truchtu mierzona jest długość kroku mieszanki sprint + trucht
static var _strides := {}                    ## „model|plik klipu:rev” → [m na cykl, środek toru stopy x: lewa, prawa] albo [] (brak klipu)
var _stride_k := 1.0                         ## bieżący mnożnik długości kroku klipu (1 = jak w nagraniu)
var _stride_c := {}                          ## stan kroku → [m na cykl, środek x lewej, prawej] dla tego modelu (z `_strides`)
static var _gait_ev := {}                    ## ten sam klucz co `_strides` → strona → [faza początku podpory, faza końca, x stopy na początku, na końcu] albo {}
var _gait_ev_c := {}                         ## stan kroku (nazwa jak w `_stride_c`) → zdarzenia z `_gait_ev`
var _ev_back := false                        ## `_events_now` podało zdarzenia klipu tyłem: gra na własnej fazie `_back_ph`, a nie na `_phase`
var _edge_flat := false                       ## bieg tyłem: but na krawędzi stopnia leży płasko, a dwa stopnie z rzędu to nie zbocze (`_ground_at`)
## Stopa w podporze przy ruszaniu i zatrzymaniu (`_plant_foot`)
const PLANT_UP := 0.04                       ## m: stopa najwyżej tyle nad kostką postoju liczy się jako stojąca
const UPHILL_RATE := 4.0                     ## 1/s: jak szybko tempo kroku dochodzi do prędkości na skosie
const PLANT_BRAKE_V := 80.0                  ## px/s: poniżej tej prędkości zwalniający krok liczy się jako hamowanie (`_braking`)
const PLANT_START_W := 0.9                   ## przy ruszaniu stopa trzyma się ziemi, póki klip kroku ma mniej niż tyle wagi
const PLANT_END_W := 0.15                    ## przy zatrzymaniu stopa idzie krokiem, gdy klip kroku spadnie poniżej tyle wagi (krok kończy się ok. 0,3 s po zatrzymaniu, przed uspokojeniem postoju)
const PLANT_MAX := 0.3                       ## m: przytrzymana stopa najwyżej tyle od stopy klipu, potem idzie krokiem
const PLANTED_FROM := 0.55                   ## udział postoju i kucania w pozie, od którego stopy opadają z klipu na ziemię
const PLANT_STEP_T := 0.16                   ## s: dostawienie stopy
const PLANT_LIFT := 0.07                     ## m: uniesienie stopy przy dostawieniu (pełne od 15 cm odległości)
var _travel := 0.0                           ## m: droga postaci wzdłuż osi x szkieletu
var _plant := {"Left": NAN, "Right": NAN}    ## x świata (m, z `_travel`) stopy przytrzymanej w podporze albo NAN
var _plant_u := {"Left": -1.0, "Right": -1.0} ## postęp dostawienia przytrzymanej stopy 0..1, -1 = trzymana / brak
var _anim_key := "idle"                      ## stan, do którego idzie postać (argument `update`)
var uphill_k := 1.0                         ## ustawia właściciel: jaka część prędkości poziomej zostaje przy ruchu pod górę skosu (player.gd `uphill_factor`)
var _pace_k := 1.0                          ## `uphill_k` wygładzone (UPHILL_RATE), żeby tempo kroku nie skakało na załamaniu gruntu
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
var bow := PartsPose.Bow.new()                ## mechanizm CIĘGNO-6, trzymanej albo na plecach; `bow.rounds` podaje weapon_view.gd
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
var ground_x_m := 0.0                        ## m: cały model przesunięty w poziomie (świat), gdy środek ciała 2D stoi już za krawędzią wysokiego progu (czyta view3d.gd)
## Praca przy stole warsztatu (WORKSHOP_IMMERSION_PLAN.md R2, player.gd `station`): postać obraca się półbokiem do ściany, pochyla nad blatem
## i opiera dłonie na jego przedniej krawędzi; bez broni w dłoniach. Ustawia player.gd co klatkę; przejście trwa WORK_TIME.
var work := 0.0                              ## 0..1 — cel: pracuje przy stole
var work_hand := Vector3.ZERO                ## m: środek dłoni na blacie względem stóp, w osiach świata (z bezwzględne); y = 0 — dłonie luźno (szafka)
var work_lean := 0.0                         ## ° pochylenia tułowia nad blatem
var work_z := 0.0                            ## m: o ile postać podchodzi w głąb, ku stołowi (cel)
var work_z_m := 0.0                          ## m: bieżące przesunięcie w głąb (czyta view3d.gd, jak mantle_z)
var _work_w := 0.0                           ## 0..1 — bieżący udział pozy pracy
var waits := false                           ## czeka przy stanowisku na swoją kolej: stoi prosto (`_ground_hips`)
var _calm_w := 0.0                           ## 0..1 — bieżący udział postawy czekającego
var _care_w := 0.0                           ## 0..1 — klęczenie przy leżącym (`CARE_KINDS`)
var _care_up_w := 0.0                        ## 0..1 — opatrywany stoi: ratownik klęka przed nim
const CARE_KINDS := ["heal_ally", "revive", "defib"]
const CARE_Z := -0.46                        ## m: krok w głąb, za leżącego
const CARE_YAW := 0.62                       ## rad: obrót ku kamerze, nad leżącego
const CARE_TIME := 0.22                      ## s
const CARE_AHEAD := 0.36                     ## m: opatrywane miejsce tyle przed klęczącym
const CARE_AHEAD_UP := 0.56                  ## m: to samo przy stojącym (udo kolegi)
const CARE_STEP := 0.62                      ## m: o tyle ratownik przesuwa się (sam obraz) wzdłuż leżącego, ku jego klatce
var care_at := Vector3.INF                   ## m: opatrywane miejsce względem stóp ratownika, osie świata (`care_for`); INF = nikogo w zasięgu rąk
var care_solid := PackedVector2Array()       ## m: ciało i kilof leżącego z góry (x, z względem stóp ratownika, osie świata) — tu nie staną odłożone rzeczy
var care_legs := 1.0                         ## +1: nogi rannego są dalej w stronę patrzenia ratownika, −1: za nim (po tej stronie stoi apteczka)
var work_x_m := 0.0                          ## m: bieżące przesunięcie w poziomie do miejsca opatrywania (czyta view3d.gd, jak work_z_m)
## Rozruch generatora: postać stoi przed maszyną (bryła ±GEN_HALF, przód korpusu na głębi GEN_FRONT) i obraca się ku niej.
const GEN_YAW := 0.32                        ## rad
const GEN_HALF := 0.95                       ## m
const GEN_OUT := 0.20                        ## m: krok ku kamerze, żeby stopy i kolana były przed płozami i osłoną
const GEN_FRONT := -0.45                     ## m: view3d.gd ITEM_Z „generator” + 0,64 m bryły
var _gen_w := 0.0
const WORK_TIME := 0.35                      ## s: wejście w pozę pracy i wyjście z niej
const CALM_KNEE := 5.0                       ## ° zgięcia kolan, gdy gracz czeka przy stanowisku (`_ground_hips`)
const WORK_YAW := deg_to_rad(58.0)           ## obrót od boku ku ścianie (półbokiem do kamery — widać twarz z profilu i dłonie na blacie)
const WORK_SPREAD := 0.17                    ## m: dłonie na blacie od środka (wzdłuż stołu)
## Pompowanie drezyny (HANDCAR_RIDE_PLAN.md E2): obie dłonie nachwytem na poprzecznym drążku rączki dźwigni, tułów i kolana idą za drążkiem
## (w dole pochylenie i ugięcie, w górze wyprost), tułów przodem do dźwigni, broń na plecach albo w kaburze (`armed = false` z player.gd).
## Nakładka na postój jak praca przy stole; drążek co klatkę z handcar.gd `handle_rel` (kąt dźwigni to funkcja drogi, więc u każdego gracza
## ten sam).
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
	"m83": {"reload": "mag", "radial": 0.31, "perp": 0.11, "side": -0.106, "wrist": 22.0, "grip_dx": 0.022, "grip_dy": 0.010, "climb": 1.0, "body": 1.0, "shoulder": true},
	"sokol6": {"reload": "mag", "radial": 0.32, "perp": 0.11, "side": -0.106, "wrist": 22.0, "grip_dx": 0.022, "grip_dy": 0.010, "climb": 1.0, "body": 1.0, "shoulder": true},
	"p64": {"reload": "pistol", "follow": 0.8, "radial": 0.56, "perp": 0.16, "side": -0.21, "wrist": 10.0, "grip_dy": -0.010, "climb": 1.6, "body": 0.6},
	"spread12": {"reload": "mag", "radial": 0.31, "perp": 0.11, "side": -0.106, "wrist": 22.0, "grip_dx": 0.022, "grip_dy": 0.010, "climb": 1.2, "body": 1.3, "shoulder": true},      # od 1.7.313 półautomat na komorze AK z bębnem: chwyt pistoletowy, bez pompki
	"srut8": {"reload": "shell", "cycle": "pump", "radial": 0.28, "perp": 0.10, "side": -0.092, "climb": 1.4, "body": 1.7, "lean": -2.0, "wrist": -8.0, "shoulder": true},
	"lr7": {"reload": "cell", "radial": 0.30, "perp": 0.11, "climb": 0.5, "body": 0.5},
	"hkm9": {"reload": "cell", "radial": 0.34, "perp": 0.22, "side": -0.105, "wrist": 22.0, "grip_dx": 0.008, "grip_dy": -0.012, "climb": 0.3, "body": 0.5, "lean": 3.0},
	"gniew4": {"reload": "shell", "radial": 0.28, "perp": 0.035, "wrist": 22.0, "grip_dy": -0.024, "climb": 1.2, "body": 2.2, "lean": -6.0},
	"widmo1": {"reload": "rail", "radial": 0.34, "perp": 0.125, "wrist": 22.0, "grip_dy": -0.014, "climb": 1.0, "body": 2.4, "lean": -6.0},
	"ciegno6": {"reload": "bolt", "cycle": "bolt", "radial": 0.33, "perp": 0.11, "side": -0.088, "climb": 0.8, "body": 1.2, "wrist": -8.0, "shoulder": true},
	"maczeta": {"wrist": -50.0},
	"kilof": {"wrist": -50.0, "roll": 50.0},
}
## Kolba w barku (CHARACTER_QUALITY_PLAN.md Q6): broń z `shoulder` w WEAPON_POSE ma stopkę kolby w dołku strzeleckim barku.
const SHOULDER_POCKET := 0.064                ## m: stopka kolby w dołku barkowym; `mag` w poziomie ma własną wartość w `_gun_origin`
const SHOULDER_PERP := 0.042                  ## m: domyślny odstęp kolby w stromym celowaniu (gwarantuje 0 błędów `srut8 sweep` w `test_weapon_grips`)
const FAR_HOLD := ["spread12", "widmo1"]        ## łoże daleko przed barkiem: do dłoni przedniej dosięga też obojczyk
## Głowa przy broni z kolbą. Kto tylko trzyma karabin, patrzy w cel z głową prosto; policzek schodzi do kolby na czas strzelania (`_cheek_w`).
## Pary: mężczyzna, kobieta. Kobiecie broń wypada na wysokości twarzy, więc nie pochyla się do kolby, a z celem w górze odchyla głowę od lunety.
const CHEEK_TIME := Vector3(0.12, 0.90, 0.45)            ## s: policzek schodzi do kolby, zostaje przy niej po ostatnim strzale, wraca
const CHEEK_NECK := Vector2(28.0, 6.0)       ## °: skłon szyi, który opuszcza policzek na grzbiet kolby
const CHEEK_HEAD := -24.0                     ## °: ujemna wartość prostuje głowę do poziomu, żeby wzrok szedł wzdłuż przyrządów
const CHEEK_ROLL := Vector2(8.0, 0.0)        ## °: przechył czubka głowy ku kolbie
const ROLL_UP := Vector2(12.0, 27.0)         ## °: przechył czubka głowy od broni z celem w górze (narasta w ROLL_UP_AIM)
const ROLL_UP_AIM := Vector2(15.0, 50.0)     ## °: kąt celowania, od którego i do którego narasta ROLL_UP
const ROLL_RUN := 12.0                       ## °: to samo w biegu przodem, gdy tułów pochyla głowę nad kolbę
const HEAD_FOLLOW_FREE := 0.3                ## ułamek kąta celowania, o który głowa dodatkowo idzie za celem bez kolby przy policzku
const CHEEK_FOLLOW := 0.45                    ## ułamek kąta celowania, o który głowa dodatkowo idzie za lufą (oko na przyrządach)
var _weld_w := 0.0                           ## 0..1 wygładzona „kolba w barku” (broń z kolbą w rękach, bez przeładowania i ciosu)
var _cheek_w := 0.0                          ## 0..1 wygładzony „policzek przy kolbie”: strzela albo strzelał przed chwilą (CHEEK_TIME)
## Celowanie bronią palną (`_brace_back`, `_look_at_aim`): tułów, głowa i broń mieszczą się obok siebie, a rozgrywka liczy wylot po swojemu.
const HIPS_BACK := Vector2(0.09, 0.18)       ## m: cofnięcie bioder w marszu w kucki przodem / tyłem — klip niesie je 20–28 cm przed kucaniem w miejscu
const RUN_BACK := 0.05                       ## m: to samo w biegu przodem, żeby tułów mógł zostać pochylony
const HIPS_UP := Vector3(0.05, 0.015, 0.01)  ## m: o tyle wyżej biodra w marszu w kucki / w biegu przodem / tyłem; klipy schodzą 3–10 cm poniżej postawy w miejscu
const AIM_LEAD := 0.03                       ## m: najwyżej tyle przed miejscem z rozgrywki zostają barki w ruchu
const RUN_LEAN := 8.0                        ## °: z celem pionowo w górę tułów w ruchu odchyla się o tyle mniej niż w postoju, bo udo w kroku sięga trzonka kilofa na plecach
const KNEEL_BACK := 0.05                     ## m: cofnięcie barków w kucaniu w miejscu z bronią długą
const SEAT := Vector3(0.01, 0.06, 0.07)      ## m: x — stopka kolby tyle przed stawem barkowym; y — przy większej luce tułów już się nie cofa; z — najwyżej o tyle szuka jej obojczyk
const WADE_BACK := 0.20                       ## m: najwięcej tyle broń cofa się nad wodą wzdłuż lufy do dołka barkowego
const WADE_SEAT := 0.03                      ## m: brodząc, stopka kolby najwyżej tyle nad stawem barkowym
const POCKET_Z := Vector2(0.04, 0.01)        ## m: broń długa najwyżej tyle od stawu barkowego ku osi ciała; y — w masce, której pochłaniacz sięga dalej od twarzy
const GAZE_NECK := 0.42                      ## udział szyi w obrocie głowy ku celowi
const NECK_LEAN := Vector2(15.0, 30.0)       ## °: boczny przechył szyi, który odsuwa głowę od trzymanej broni (mężczyzna, kobieta)
const NECK_LEAN_CHEEK := Vector2(5.0, 38.0)  ## °: to samo przy strzale: mężczyzna zbliża się do kolby
const NECK_LEAN_TIGHT := 38.0                ## °: … w biegu przodem i z celem w górze, gdy broń przechodzi najbliżej twarzy
var _brace_w := 0.0                          ## 0..1 wygładzone „broń palna w rękach” dla powyższych
var _room := 0.0                             ## m: na tyle cofnięcia barków w `_brace_back` pozwala broń długa
var _knelt := 0.0                            ## m: o tyle `_brace_back` cofnęła barki w kucaniu; broń za nimi nie idzie
var _long_w := 0.0                           ## 0..1 jak `_brace_w`, tylko broń długa
var _seat_w := 0.0                           ## 0..1 kolba w dołku: prawym barkiem rządzi stopka, nie chwyt (tylko w `_pose_arms`)
var _armed_now := true                       ## czy w bieżącej klatce postać trzyma broń
var _free_w := 0.0                           ## 0..1 wygładzone „ręce bez broni”: tułów przechodzi w spokojną pozę i wraca do celowania, a nie przeskakuje
const PALM_AT := 0.45                        ## środek dłoni: ułamek długości dłoni od nadgarstka (tam leży chwyt)
const FINGERS := ["Index", "Middle", "Ring", "Pinky"]
const FINGER_CURL := [74.0, 84.0, 60.0]      ## ° zgięcia członów palca przy pełnym chwycie (ciasne objęcie chwytu pistoletowego i P-64 bez szpar!)
const THUMB_CURL := [48.0, 42.0, 28.0]       ## ° zgięcia członów kciuka (pewne objęcie grzbietu chwytu pistoletowego i łoża!)
const THUMB_ALONG := {"p64": 24.0, "srut8": 34.0}        ## ° przywiedzenia prawego kciuka: leży wzdłuż zamka i szyjki kolby, zamiast sterczeć nad nimi
const THUMB_OUT := 50.0                      ## ° odwiedzenia lewego kciuka przy pionowym chwycie niesionej broni: prosty kciuk leży obok drewna (`_thumb_out`)
const CURL_RELAX := 0.30                     ## luźna dłoń: palce naturalnie, lekko ugięte
const CURL_HOLD := 0.88                      ## dłoń przednia pod łożem: pewne, ścisłe objęcie drewnianego łoża AK-74 bez odstających palców
## Obojczyk przy dłoni na broni (`_grip_shoulder`): x — ułamek kąta ku dłoni, y — najwyżej tyle °. Więcej wysuwa się dopiero wtedy, gdy ręka
## inaczej nie sięga chwytu, i tylko o tyle, ile jej brakuje. Bark, który zawsze patrzył w dłoń (do 75°), wychodził przed klatkę piersiową.
const CLAVICLE_FREE := Vector2(0.22, 16.0)
const CLAVICLE_PISTOL := Vector2(0.30, 22.0)            ## pistolet oburącz: barki lekko wysunięte ku chwytowi
const CLAVICLE_SWING := Vector2(0.50, 36.0)  ## cios bronią białą: bark idzie z zamachem
const CLAVICLE_MAX := 75.0                   ## °: ostatnia rezerwa krótkiej ręki; dalej broń zmienia głębokość (`_fit_weapon_grips`)
const ARM_STRETCH := Vector2(0.84, 0.98)     ## ułamek długości ręki: od x bark pomaga łokciowi, a y ręka już nie przekracza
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
const MELEE_AIM := Vector2(0.8, 0.4)          ## część kąta celu, o którą obraca się tor prawej i lewej dłoni w ciosie (resztę bierze tułów)
const SLASH_POLE := Vector3(-0.3, 0.4, 1.0)  ## łokieć w cięciu: wysoko i na zewnątrz, więc przedramię schodzi razem z ostrzem, a nadgarstek nie opada
const MELEE_GUARD := 0.95                    ## rad: uniesienie ostrza w gardzie (broń biała w spoczynku)
const MELEE_HOLD := Vector3(0.30, -0.23, 0.06)      ## m: rękojeść w gardzie względem prawego barku — przed ładownicami kamizelki, a nie w nich
const MELEE_TWIST := Vector2(-240.0, 240.0)          ## °: zakres skrętu dłoni na broni białej (`_set_hand`): w zamachu skręt mija ±180, a przedramię ma iść dalej w tę samą stronę
const ELBOW_SPEED := 2.5                     ## m/s: najszybszy obieg łokcia wokół linii bark–dłoń (4 cm na klatkę przy 60 kl./s)
const ELBOW_WRIST_HARD := 0.105              ## cos 84°: dalej `_set_hand` odchyla dłoń od chwytu
const ELBOW_KEEP := 0.10                     ## koszt odejścia od łokcia z poprzedniej klatki: przy dwóch równie dobrych ustawieniach zostaje to samo
const GRIP_DEPTH_SPEED := 1.2                ## m/s: najszybsza zmiana korekty głębokości chwytu w trakcie zwrotu (`_fit_weapon_grips`) — bez przeskoku broni
const TURN_TIME := 0.16                      ## s: obrót postaci przy zmianie kierunku (przodem do kamery)
const TURN_STEP_T := 0.12                    ## s: krok jednej stopy po zwrocie na postoju (dwie stopy po kolei)
const TURN_LIFT := 0.05                      ## m: uniesienie stopy w tym kroku
const UP_REACH := 0.16                       ## m: o tyle dalej od barku jest broń przy celowaniu pionowo w górę
const CROUCH_DROP := 0.48                    ## m: o tyle niżej są biodra w przysiadzie (poza z kodu i barki nominalne)
const SPINE_AIM := 0.13                      ## ułamek kąta celowania, o który pochyla się każda z trzech kości kręgosłupa
const SPINE_AIM_UP := 0.060                    ## … i dodatkowo przy celowaniu w górę (rośnie z sinusem kąta): tułów odchyla się do tyłu, a głowa
                                             ## odsuwa się od rąk — bez tego przy celowaniu stromo w górę ręce zasłaniały twarz
const SPINE_AIM_FREE := 0.35                 ## bez broni palnej tułów bierze w górę tylko tę część obu ułamków: resztę robią uniesiona garda i głowa
const BODY_YAW := -22.0                      ## °: tułów zwrócony ku kamerze — w obie strony (znak z `_cam_c`, w lewo z bronią palną `_yaw_c`), więc po obrocie w lewo widać pierś,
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
var _draw_was := -1.0                        ## `draw_t` z poprzedniej klatki
var _arm_last := {}                          ## kość ręki → obrót lokalny z ostatniej klatki (przed ragdollem); dłoń — względem klatki piersiowej
var _arm_snap := {}                          ## … zapamiętany w chwili zmiany (początek przejścia)
var _arm_snap_t := -1.0                      ## s od zmiany, <0 = brak przejścia
var _arm_snap_len := ARM_SWAP_T              ## s przejścia: krócej, gdy postać stoi (broń schowana albo wyjęta)
const GUN_SNAP_T := 0.12                     ## s: szybki cios bronią białą zmienia model bez dobycia — ręce z nową bronią dochodzą z poprzedniego chwytu
const GUN_BACK_T := 0.12                     ## s: … powrót lewej dłoni na łoże broni długiej
const SNAP_ARC := 0.23                       ## m: o tyle lewa dłoń wracająca na łoże mija broń po zewnętrznej
var _gun_snap := false                       ## przejście po takiej zmianie: broń idzie za prawą dłonią
var _arm_gun := ""                           ## broń w dłoniach w poprzedniej klatce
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
##    w dół skosu 45° ląduje ponad pół metra niżej niż biodra nad linią terenu;
##  - stopa nie staje ponad biodrem: na stromym terenie krok skraca się ku ciału (`_foot_pull`), a z krawędzi stopnia stopa schodzi
##    w kilka klatek (`rise`), nie spada w jednej;
##  - na postoju model z bronią stoi na gruncie pod środkiem ciała (niski stopień), a za krawędzią wysokiego progu cofa się nad próg
##    (`ground_x_m`); stopa, pod którą jest wyższy albo niższy stopień, dostawia się bliżej ciała.
## Sonda (player.gd `_foot_probe`) sięga 28 px w dół i 16 px w górę od stóp ciała; poza zasięgiem — NAN.
const TERRAIN_DOWN := 2.2                    ## m: najniżej stawiana stopa względem stóp ciała (ciało nad schodami + stopień w dół)
const TERRAIN_UP := 1.2                      ## m: najwyżej (stopa na wyższym stopniu za plecami, stok w górę)
const HIP_TERRAIN_MAX := 0.45                ## m: na postoju biodra obniżone najwyżej o tyle — dalej niższa stopa sięga wyprostowaną nogą
const HIP_LINE_MAX := 1.6                    ## m: w ruchu biodra najwyżej tyle pod stopami ciała (linia terenu pod podskakującym ciałem 2D)
const FOOT_HEEL := -0.07                     ## m: pięta względem kostki wzdłuż stopy (sonda gruntu)
const FOOT_TOE := 0.17                       ## m: czubek stopy
const FOOT_TILT_MAX := 40.0                  ## °: najmocniejsze nachylenie stopy do skosu gruntu
const FOOT_UNDER_HIP := Vector2(0.25, 0.14)  ## m: kostka stopy w kroku najmniej tyle pod stawem biodrowym (bieg, marsz w kucaniu)
const FOOT_PULL_MAX := 0.6                   ## m: najdalsze skrócenie kroku ku ciału na stromym terenie
const FOOT_PULL_RATE := Vector2(7.0, 2.5)    ## m/s: skrócenie i powrót do kroku klipu
const FOOT_PULL_AHEAD := 0.09                ## s: stopa rusza ku ciału tyle wcześniej, bo na schodach w dół biodra zaraz będą niżej
const PROBE_DOWN := 28.0                     ## px: zasięg sondy w dół (player.gd `FOOT_PROBE_DOWN`)
const TELEPORT_PX := 48.0                    ## px: większy skok wysokości ciała w jednej klatce to przeniesienie, nie ruch
const BODY_TICK := 0.0165                    ## s: tuż poniżej kroku fizyki (60 Hz)
const PUSH_UP := Vector2(2.5, 60.0)          ## px + px/s: ciało stojące na ziemi podniesione w jednej klatce o więcej (osypisko, krok 4 px) — model staje od razu na nowym gruncie
const PUSH_UP_RUN := 10.0                    ## px: to samo w ruchu (mniejsze podniesienie to stopień schodów)
const LAND_EASE := 0.6                       ## wykładnik czasu ugięcia po lądowaniu (`_land_bend`): 1 = symetrycznie, mniej = szybsze ugięcie
const LAND_TOUCH := 0.5                      ## px: ciało dotyka gruntu, gdy najwyższy punkt pod nim jest najdalej tyle pod stopami — otarcie o krawędź w locie to nie lądowanie
const ROOT_UP_V := 5.0                       ## m/s: najszybciej tyle model podnosi się do dozwolonej głębokości pod stopniem po zatrzymaniu
const STEP_HOLD := 0.025                     ## s: krótsza przerwa w kroku (zwrot) nie oddaje stóp postojowi
const LAND_FAST := 60.0                      ## px/s: szybszy upadek dosuwa model do gruntu w tej samej klatce, w której zaczyna się ugięcie po lądowaniu
const LAND_FIT_T := 0.05                     ## s: po dotknięciu ziemi model schodzi z wysokości ciała 2D na grunt pod stopami (na skosie 40° o 0,34 m)
const ROOT_LAG := 0.20                       ## m: model na postoju najwyżej tyle pod gruntem, na którym ma stanąć
const GROUND_FADE := 4.0                     ## m/s: powrót modelu do wysokości ciała po oderwaniu od gruntu (skok, chwyt, śmierć na stopniu)
const EDGE_STEP := 2.0                       ## px: przed wysokim progiem stopa staje najwyżej tyle niżej niż ciało — schodzi dopiero razem z nim
const FOOT_RISE_T := 0.055                   ## s: schodzenie stopy z krawędzi stopnia (stała czasowa)
const FOOT_UP_V := 12.0                      ## m/s: najszybsze podnoszenie stopy w kroku względem terenu — na krawędź stopnia wchodzi ruchem, nie przeskokiem
const FOOT_UP_AHEAD := 0.06                  ## s: pod górę stopa podnosi się na stopień, do którego ciało dojdzie za tyle
const FOOT_OVER_LIM := 0.25                  ## m: stopa ściągana ku ciału podnosi się nad `_leg_lim` najwyżej tyle, zamiast sięgać nad biodro
const FOOT_RISE_V := 9.0                     ## m/s: najszybsze schodzenie względem ciała, które samo zbiega albo spada
const FOOT_BACK_V := 4.5                     ## m/s: ... w biegu tyłem, gdzie noga prostuje się za ciałem i spadek o stopień w jednej klatce widać najbardziej
const FOOT_UP_BACK_V := 4.0                  ## m/s: najszybsze podnoszenie stopy w biegu tyłem w dół (stopnie są za nią, nie przed nią)
const STAND_STEP := Vector2(0.42, 0.30)      ## m: na postoju stopa najwyżej tyle wyżej albo niżej niż grunt pod ciałem (stojąc, w kucaniu)
const STAND_RATE := 2.5                      ## m/s: cofnięcie modelu nad próg i powrót stopy pod ciało w locie
const FOOT_HALF := 1.9                       ## px: pół buta z zapasem — bliżej podstopnia model stoi na wyższym stopniu
const STAND_EDGE := 0.04                     ## m: zapas od krawędzi stopnia przy wyborze miejsca stopy na postoju — kołysanie ciała go nie zmienia
const STEP_RATE := 3.5                       ## m/s: przestawienie stopy na postoju
const EDGE_DROP := 6.5                       ## px: na postoju grunt pod stopą niżej o więcej to krawędź (stopień 8 px, próg), nie zbocze
const SLOPE_TOP := 0.10                      ## m: tyle pod stawem biodrowym kończy się najwyższy krok pod górę gładkiego zbocza (`_reach_slope`)
const FOOT_FOLLOW := 2.0                     ## px na klatkę: najwięcej o tyle stopa sunąca do pozy idzie za gruntem zbocza, reszta wygładzona
const LOWER_KEEP := 0.3                      ## model niżej o tę część stopnia zostaje po zatrzymaniu na dolnym, zamiast wchodzić na górny
const BOOT_EDGE := 0.10                      ## m: bryła buta sięga tyle poza `FOOT_HEEL` i `FOOT_TOE` (z zapasem od ściany stopnia)
const LOWER_FIT := 2.6                       ## px: bliżej podstopnia nawet złączone stopy nie mieszczą się na dolnym stopniu — model odsuwa się o brakującą część
const LOWER_REACH := 6.0                     ## px: na dolnym stopniu model odsuwa się od podstopnia najwyżej o tyle
const LEDGE_KEEP := 2.0                      ## px: tyle od krawędzi w dół model trzyma się na postoju, gdy środek ciała stoi jeszcze na stopniu
const LEDGE_IN := 1.0                        ## px: za krawędzią wysokiego progu model staje tyle w głąb półki
const FOOT_GROUND_RATE := 24.0               ## 1/s: wygładzenie gruntu pod stopą na postoju (krawędź stopnia pod stopą)
const STAND_UP_RATE := Vector2(14.0, 25.0)  ## 1/s: na postoju stopy i model wchodzą na wyższy stopień, biodra nadążają za stopami — bez przysiadu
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
const SMOOTH_PX := 0.6                       ## px: grunt pod środkiem buta najdalej tyle od linii pięta–czubek = gładkie zbocze (stopnie mają co najmniej 4 px)
const SLOPE_TILT := 0.1                      ## rad: od takiego nachylenia grunt pod stopą w podporze to zbocze, a nie krawędź stopnia
const SLOPE_FOLLOW := 3.5                    ## px na klatkę: o tyle stopa w podporze idzie za gruntem zbocza; większa różnica to stopień albo zsunięcie z krawędzi
const KNEE_CLEAR := 0.12                     ## m: środek kolana najniżej tyle nad gruntem w marszu w kucki po stromym
const KNEE_CLEAR_RUN := 0.08                 ## m: to samo w biegu po zboczu
const KNEE_R := 0.09                         ## m: promień bryły kolana przy narożniku stopnia
const KNEE_EDGE := 2.0                       ## px: różnica gruntu na promieniu kolana większa niż na zboczu 40° = narożnik stopnia
const KNEE_LIFT := Vector2(0.10, 1.5)        ## m, m/s: najwyżej tyle stopa w locie czeka nad niższym stopniem, aż kolano minie narożnik; tempo opadania
const KNEE_STEP_UP := 0.12                   ## m: na stopniach w kucki biodra idą co najmniej o tyle wyżej
const KNEE_LIFT_V := 4.0                     ## m/s: tempo unoszenia
const KNEE_LIFT_T := 0.06                    ## s: tyle po lądowaniu stopa może jeszcze czekać na kolano
const KNEE_HIT := 0.03                       ## m: goleń wchodzi w krawędź głębiej: tylna stopa odrywa się od wyższego stopnia
const KNEE_SWAY := 0.08                      ## m: schodząc w kucki po stopniach, biodra wychodzą tyle w stronę ruchu, dalej od wyższego stopnia
const KNEE_SWAY_RATE := 8.0                  ## 1/s: tempo tego przesunięcia
const KNEE_UP_MAX := 0.34                    ## m: najwięcej podniesienia bioder dla kolan
const LEG_BACK := {"male_scav": Vector2(0.150, 0.14), "female_scav": Vector2(0.125, 0.12), "male_medic": Vector2(0.160, 0.14), "female_medic": Vector2(0.155, 0.13),
	"male_hazmat": Vector2(0.130, 0.14), "female_hazmat": Vector2(0.110, 0.10)}      ## m: pięta za kostką i łydka za osią goleni (zmierzone na siatkach)
const SEAT_BACK := {"male": Vector2(0.23, 0.19), "female": Vector2(0.165, 0.13)}      ## m: pośladki i spód uda za stawem biodrowym
const SEAT_SIDE := 0.16                      ## m: pośladki od środka ciała w bok
const CARRY_GAP := 0.0                       ## m: w kuckach niższa stopa idzie najwyżej tyle nad gruntem (`_foot_carry`)
const CARRY_CALF := 0.02                     ## m: zapas dla pięty i łydki, które przy opuszczaniu stopy kładą się niżej
const CARRY_MAX := 0.12                      ## m: najdalej tyle stopa się opuszcza; większy prześwit to skok albo zejście ze stopnia
const CARRY_RATE := Vector2(8.0, 2.0)        ## m/s: opuszczanie i powrót
const TOE_HOLD := 0.45                       ## m: najdalej tyle stojący nosek odsuwa się od kroku klipu (`_toe_hold`)
const TOE_HOLD_REACH := 0.70                 ## m: ... i za stawem biodrowym
const TOE_BACK := Vector2(0.055, 0.1)        ## s: tak szybko stopa wraca potem do kroku klipu; w zatrzymaniu wolniej
const TOE_CLEAR := Vector3(0.05, 0.12, 0.4)  ## m: podeszwa stopy w locie tyle nad gruntem, gdy jest dalej niż y od miejsca oderwania i z od lądowania
const TOE_LAND := Vector3(0.034, 0.05, 0.12)  ## s: tyle przed lądowaniem klipu stopa staje; od z dochodzi nad to miejsce i jest nad nim w y
const TOE_START := 0.10                      ## s: po ruszeniu dojście nad miejsce lądowania narasta tyle, więc noga nie przeskakuje do niego z postoju
const LATCH_GAP := Vector2(0.015, 0.03)      ## m: prześwit podeszwy, przy którym but w kuckach staje, i od którego się odrywa (`_foot_latch`)
const LATCH_FAR := 0.45                      ## m: najdalej tyle stojący nosek odsuwa się od pozy
const LATCH_REST := 0.04                     ## m: na postoju stopa stojąca dalej od pozy dostawia się krokiem
const LATCH_REST_LAND := 0.08                ## m: ... po lądowaniu dalej, bo poza dochodzi jeszcze do postoju i krok byłby zbędny
const LATCH_HIP := 0.18                      ## m: na stopniach kostka wyżej niż tyle pod biodrem — stopa odrywa się od półki
const DROP_REACH := Vector2(3.0, 60.0)       ## px, px/s: w zeskoku w kucki stopa wyciąga się najwyżej tyle pod stopy ciała i tak szybko
const LATCH_UP := 8.0                        ## m/s: najszybsze uniesienie stopy na stopień po zatrzymaniu
const LATCH_SLOPE := Vector2(0.012, 0.005)   ## m: w marszu i na postoju but stoi na zboczu tyle nad linią gruntu (łydka leży tuż nad nim)
const LATCH_V := 5.0                         ## m/s: najszybsze dosunięcie stopy w pionie do gruntu pod nowym miejscem
const LATCH_T := Vector3(0.16, 0.18, 0.20)   ## s: powrót stopy do pozy w powietrzu: przy stopniach (i na postoju), na zboczu, na równym
const LATCH_SOFT := 0.08                    ## s: w tym czasie od oderwania but nabiera prędkości klipu
const LATCH_AIR := -0.05                     ## m (`ground_m`): niżej ciało jest w locie i obie stopy mogą się oderwać
const LATCH_FAST := 6.0                      ## m/s: przy takiej prędkości klipu nad gruntem krok ma pełne uniesienie
const LATCH_RUN := 11.0                       ## m/s: najszybszy ruch stopy w tym kroku
const LATCH_AIR_FOOT := 0.05                  ## m: tak wysoko nad gruntem but jest już w powietrzu i `LATCH_REACH` obowiązuje od chwili oderwania
const LATCH_REACH := 0.97                    ## długości nogi: najdalej tak wyciągnięta jest noga w tym kroku
const LATCH_JUMP := 0.25                    ## m: najdalej tyle but cofa się na miejsce, w którym dotknął gruntu klatkę wcześniej
const SWING_CLEAR := Vector2(0.09, 0.045)    ## m: tyle nad gruntem idzie but, który w biegu szybko się nad nim przesuwa: w locie i na początku podpory (dojeżdża jeszcze do miejsca)
const SWING_REACH := 0.45                    ## w biegu tyłem w dół zbocza: taka część brakującego zasięgu nogi (`_reach_slope`) idzie w uniesienie
const SWING_V := Vector2(3.0, 6.0)           ## m/s: od tej prędkości względem ziemi but zaczyna się unosić, i przy której jest w pełni uniesiony
const SWING_DROP := 400.0                    ## m/s²: najszybszy spadek prędkości, z której liczy się uniesienie
const SWING_RATE := Vector2(4.0, 1.0)        ## m/s: najszybsza zmiana tego uniesienia razem z ruchem pozy w tę samą stronę, i co najmniej tyle
const LATCH_LIFT := 0.06                     ## m: uniesienie tego kroku
const TOE_DOWN := 1.5                        ## m/s: najszybsze obniżenie tego prześwitu
const SEAT_GAP := 0.01                       ## m: tyle nad zboczem
const HIP_LIFT_V := 5.0                      ## m/s: najszybsze podniesienie bioder nad ziemię (`_hip_lift`)
const HIP_SWAY_MAX := 0.16                   ## m: najdalej tyle biodra odsuwają się od ściany stopnia
const STAND_UP_V := Vector2(5.0, 4.0)        ## m/s: najszybsze podniesienie stopy na wyższy stopień na postoju i w kuckach
const HIP_DOWN_V := 2.5                      ## m/s: po zatrzymaniu biodra opadają na niższą stopę najwyżej tak szybko
const LEG_CLEAR_MAX := 0.22                  ## m: najdalej tyle stopa odsuwa się od gruntu, w który wchodzi but albo łydka (`_leg_clear`)
const LEG_CLEAR_RATE := Vector3(8.0, 1.2, 4.0)    ## m/s: odsuwanie w kroku, powrót, odsuwanie na postoju
const KNEE_UP_RATE := Vector2(30.0, 1.2)     ## 1/s: podnoszenie i opadanie — wolne, żeby biodra nie falowały z każdym krokiem
const DIP_CROUCH := 0.25                     ## część ugięcia w kucaniu: biodra są już nisko, kolano nie wchodzi w ziemię
const BIG_FALL_VY := 30.0                    ## px/s: ciało 2D spada szybciej — zeskok z dużego stopnia (stopy w locie, nie w podporze)
const ROOT_FEET := 0.30                      ## m: linia terenu najwyżej tyle poniżej / powyżej gruntu pod środkiem ciała
const LINE_RATE := 20.0                      ## 1/s: wygładzenie linii terenu (krawędź wejścia na schody)
const LAND_MARGIN := 0.05                    ## m: zapas długości stopy przy lądowaniu (pięta tuż za krawędzią stopnia nie wchodzi w jego narożnik)
const BACK_MARGIN := -0.05                   ## m: ... stopy w kroku w biegu tyłem w dół: liczy się grunt pod środkiem buta
const TOE_GRIP := 0.16                       ## m: tyle czubka buta leży na stopniu w biegu tyłem (`_toe_grip`)
const TOE_EDGE := 2.0                        ## px: ... niższa krawędź to nierówność, nie stopień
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
var _leg_off := {"Left": Vector3.ZERO, "Right": Vector3.ZERO}      ## strona → m: odsunięcie stopy od gruntu (`_leg_clear`)
var _carry := {"Left": 0.0, "Right": 0.0}    ## strona → m: opuszczenie stopy, która niesie ciężar (`_foot_carry`)
var _toe := {"Left": {}, "Right": {}}        ## strona → nosek w marszu w kucki (`_toe_hold`): at — miejsce (m, z `_travel`), x — przesunięcie stopy (m), on — stoi, up — najmniejszy prześwit podeszwy (m)
var _skim := {"Left": {}, "Right": {}}       ## bieg: {x — nosek w świecie, up — dodane uniesienie} (`_swing_clear`)
var _land_on := false                         ## postój po lądowaniu: stopy stoją i dostawiają się po jednej (`_foot_latch`)
var _latch := {"Left": {}, "Right": {}}      ## strona → styk buta z gruntem w kuckach (`_foot_latch`): at — miejsce noska (m, z `_travel`), u — postęp dostawienia, x — przesunięcie stopy względem pozy (m), pre — ono w tej klatce
var _latch_y := 0.0                          ## y ciała w poprzedniej klatce (px)
var _ankle_fix := {"Left": Basis.IDENTITY, "Right": Basis.IDENTITY}   ## strona → obrót stopy przez ograniczenie skrętu kostki w poprzedniej klatce
var _leg_fin := {}                           ## strona → [cel kostki, kierunek kolana, obrót stopy] z tej klatki (`_hip_lift`)
var _flat_g := 0.0                           ## px: grunt pod środkiem ciała, gdy wokół jest płasko
var _uneven := false                         ## pod postacią i tuż obok nie jest płasko
var _knee_lift := {"Left": 0.0, "Right": 0.0}   ## strona → m: uniesienie stopy w locie, żeby kolano minęło narożnik stopnia
var _knee_hit := {"Left": 0.0, "Right": 0.0}    ## strona → m: ile kolano albo goleń wchodzi w stopień
var _knee_sway := 0.0                        ## m: przesunięcie bioder w stronę ruchu (`KNEE_SWAY`)
var _knee_land_t := {"Left": 0.0, "Right": 0.0}   ## strona → s od lądowania stopy
var _knee_up := 0.0                          ## m: podniesienie bioder w marszu w kucki po stromym, żeby kolano nie wchodziło w zbocze (`_knee_clear`)
var _reach_drop := 0.0                       ## m: dodatkowe zejście bioder, żeby stopa w podporze sięgnęła gruntu
var _line_slope := 0.0                       ## nachylenie linii terenu w tej klatce (px w górę na px w prawo świata)
var terrain_steep := 0.0                     ## 0..1 wygładzona stromizna terenu pod postacią w ruchu (1 = skos 45°): krótszy, szybszy krok
var _ft := {"Left": {}, "Right": {}}         ## strona → stan stopy w kroku: lock (px świata, grunt podpory), from (grunt oderwania), to (lądowania), c (w podporze)
var _v_skel := 0.0                           ## m/s: prędkość postaci wzdłuż osi x szkieletu (+ przód; bieg tyłem ujemna)
var _cyc_rate := 0.0                         ## cykle kroku na sekundę w tej klatce (ze znakiem: bieg tyłem cofa fazę); 0 poza stanami kroku
var _foot_g := {"Left": 0.0, "Right": 0.0}   ## strona → m: grunt pod stopą względem stóp ciała (+ w górę) w tej klatce
var _foot_tilt := {"Left": 0.0, "Right": 0.0}   ## strona → rad: nachylenie stopy do gruntu (+ czubek w górę)
var _foot_pull := {"Left": 0.0, "Right": 0.0}   ## strona → m: przesunięcie stopy wzdłuż osi szkieletu ku ciału (stromy teren, krawędź)
var _foot_to := {"Left": 0.0, "Right": 0.0}     ## strona → m: wybrane miejsce stopy na postoju (cel `_foot_pull`)
var _foot_spot := {"Left": [], "Right": []}     ## strona → miejsce, w którym but stoi (`_stand_ground`)
var _slide_left := 0.0                       ## m, oś szkieletu: tyle model odsunie się jeszcze na postoju (`ground_x_m`)
var _foot_turn := ""                         ## strona, która właśnie się przestawia na postoju („” — żadna)
var _foot_even := {"Left": 0.0, "Right": 0.0}   ## strona → 0..1: pod stopą w kroku jest gładkie zbocze (`_reach_slope`)
var _reach_off := {"Left": Vector3.ZERO, "Right": Vector3.ZERO}      ## strona → przesunięcie stopy z `_reach_slope`; w locie wygasa z `_terrain_w`
var _went_down := false                      ## ostatni krok prowadził w dół (schody, zbocze)
var _no_step_t := 0.0                          ## s: od ostatniego kroku
var _fit_on := false                         ## w tej klatce ciało stoi na gruncie z sondą (nie lot, upadek ani chwyt)
var _fall_vy := 0.0                          ## px/s: prędkość spadania z ostatniej klatki lotu
var _foot_grd := {}                          ## strona → px: grunt pod stopą (świat) w poprzedniej klatce
var _foot_hop := {"Left": 0.0, "Right": 0.0}    ## strona → m: uniesienie stopy dostawianej na postoju
var _root_abs := NAN                         ## px: wygładzony y gruntu, na którym model stoi na postoju (świat)
var _leg_lim := INF                          ## px w górę względem stóp ciała: najwyższy grunt pod stopą w kroku (`FOOT_UNDER_HIP`)
var _hip_keep := 0.0                         ## m: przesunięcie bioder względem modelu z ostatniej klatki na ziemi (wygasa w locie z `_terrain_w`)
var hip_terrain := 0.0                       ## m: przesunięcie bioder do terenu w tej klatce (− w dół; test)
var _line_riser := 0.0                       ## px: najwyższy podstopień w oknie linii terenu w tej klatce
var _big_w := 0.0                            ## 0..1 udział trybu dużych stopni (model z ciałem 2D, zeskok z biegu)
var _body_vy := 0.0                          ## px/s: prędkość ciała 2D w pionie (+ w dół), do wykrycia lądowania
var _body_prev := NAN                        ## px: y ciała 2D w poprzedniej klatce
var _body_dt := 0.0                          ## s od ostatniego ruchu ciała 2D (klatki obrazu między krokami fizyki)
var _dip := 0.0                              ## m: ugięcie bioder po lądowaniu z zeskoku (≤ 0)
var _dip_v := 0.0                            ## m/s
var terrain_step_w := 0.0                    ## 0..1 udział kroku (linia terenu, blokada stopy) w tej klatce (test)

## Wyniki ostatniej klatki, w pikselach świata względem stóp (z uwzględnieniem odbicia) — dla efektów.
var muzzle_px := Vector2.ZERO
var px_flip := 1.0                           ## +1 postać patrzy w prawo, −1 w lewo (znak, z jakim policzono muzzle_px / grip_px)
var grip_px := Vector2.ZERO
var ready_ok := false
var chest_k := 1.0                           ## mnożnik oddechu w postoju; 0 = wstrzymany (udawany gracz, mimic_decoy.gd)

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

## Czy ten proces pokazuje postacie 3D. Wynik się nie zmienia, a `ResourceLoader.exists` kosztuje ok. 0,3 ms (view3d.gd pyta co klatkę).
static func available() -> bool:
	if _available < 0:
		_available = 1 if _can_show() else 0
	return _available == 1

static var _available := -1
static var stat_usec := 0                 ## dev (--perf): łączny czas modeli graczy w µs (player.gd `_update_char3d`)

static func _can_show() -> bool:
	return (DisplayServer.get_name() != "headless" or "--char3dheadless" in OS.get_cmdline_user_args()) and ResourceLoader.exists(DIR + DEFAULT_CHAR + ".glb")

var _ss_now := 0

## Dopasowuje rozdzielczość renderu do widoku: zoom kamery × rozmiar okna. Woła gracz przy starcie, zmianie zoomu i rozmiaru okna.
func apply_view(zoom: float, win_h: float) -> void:
	_last_zoom = zoom
	_last_h = win_h
	if preview or not own_picture:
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
	_vp.size = Vector2i(int(FRAME_WP.x) * _ss_now, int(FRAME_WP.y) * _ss_now) if own_picture else Vector2i(2, 2)
	_vp.transparent_bg = true
	_vp.own_world_3d = true
	_vp.msaa_3d = Viewport.MSAA_2X if _q_msaa() else Viewport.MSAA_DISABLED
	_vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS if own_picture else SubViewport.UPDATE_DISABLED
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
	_root3d.add_child(_cam)
	_sprite = Sprite2D.new()
	_sprite.name = "Body3D"
	_sprite.position = Vector2(0.0, -CAM_Y * WP_PER_M)
	_sprite.visible = own_picture
	add_child(_sprite)
	if own_picture:
		_build_picture()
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

## Światła, przebieg normalnych i sprite własnego obrazka (`own_picture`).
func _build_picture() -> void:
	var env := Environment.new()
	env.background_mode = Environment.BG_CLEAR_COLOR
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.62, 0.64, 0.72)
	env.ambient_light_energy = 0.7
	_cam.environment = env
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

	_canvas_tex = CanvasTexture.new()
	_canvas_tex.diffuse_texture = _vp.get_texture()
	_sprite.texture = _canvas_tex
	_sprite.scale = Vector2.ONE / float(_ss_now)
	_sprite.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	if preview:
		return                                             # podgląd w karcie (szafka) bez obrysu — w powiększeniu był grubą obwódką — i bez normalnych
	_build_normal_pass()                                     # zawsze zbudowany; poziom jakości tylko go włącza / wyłącza (apply_quality)
	_canvas_tex.normal_texture = _vpn.get_texture() if normals else null
	_vpn.render_target_update_mode = SubViewport.UPDATE_ALWAYS if normals else SubViewport.UPDATE_DISABLED
	var mat := ShaderMaterial.new()
	mat.shader = shader_of(OUTLINE_SHADER)
	mat.set_shader_parameter("width", 0.5 * _ss_now)      # obrys 0,5 piksela świata niezależnie od ss
	_sprite.material = mat

func _q_msaa() -> bool:
	return true if preview else msaa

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
	if not own_picture:
		return
	var mode := SubViewport.UPDATE_ALWAYS if v else SubViewport.UPDATE_DISABLED
	_vp.render_target_update_mode = mode
	if _vpn != null:
		_vpn.render_target_update_mode = mode if normals else SubViewport.UPDATE_DISABLED

## Przełącza elementy zależne od poziomu jakości na działającej postaci (MSAA, mapa normalnych dla świateł 2D, cienie, rim) i
## przelicza rozdzielczość renderu z nowym limitem `ss`.
func apply_quality() -> void:
	if _vp == null or preview or not own_picture:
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
	_normal_mat = ShaderMaterial.new()
	_normal_mat.shader = shader_of("shader_type spatial;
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
")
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
func _prepare_materials(f: Fitting) -> void:
	# skóra ciała ma ten sam shader co strój. Do 1.7.844 miała `SSS_STRENGTH` (Q5), a jeden taki materiał każe Godotowi skompilować drugi
	# wariant potoków każdego materiału w grze: wczytywanie trwało dwa razy dłużej. Efektu nie było widać — postacie rysują viewporty
	# z przezroczystym tłem, w których silnik SSS wyłącza (FIRST_LAUNCH_PLAN.md E1; strażnik: tools/test_pipeline_features.gd)
	var shaders := palette_shaders()
	for n in f.model.find_children("*", "MeshInstance3D", true, false):
		var mi := n as MeshInstance3D
		if mi.mesh == null:
			continue
		for i in mi.mesh.get_surface_count():
			var src := mi.mesh.surface_get_material(i) as StandardMaterial3D
			var sm := palette_material(src, shaders, mi.name)
			if sm != null:
				mi.set_surface_override_material(i, sm)
				f.pal_mats.append(sm)
				var role := material_role(String(src.resource_name), mi.name)
				if role == 1:
					f.skin_mats.append([sm, src.albedo_texture])
				elif role == 3 and not mi.name.to_lower().begins_with("eyelash"):
					f.hair_mats.append([sm, src.albedo_color])

## Shadery palety: [strój i skóra, karty włosów / brwi / rzęs]. Karty (w GLB przycinanie alfa) mają ten sam shader z odrzucaniem
## przezroczystych tekseli i obie strony karty. `code` — kod shadera palety: Enemy3D dokleja do niego sygnały wroga przebranego Mimika
## (ENEMY_POLISH_PLAN.md E2), więc przebrany rysuje się tą samą drogą co postać gracza.
static func palette_shaders(code: String = PALETTE_SHADER) -> Array:
	var cut_code := code.replace("render_mode diffuse_burley, specular_schlick_ggx;", "render_mode diffuse_burley, specular_schlick_ggx, cull_disabled;")
	if cut_code == code:
		cut_code = code.replace("shader_type spatial;", "shader_type spatial;\nrender_mode cull_disabled;")
	return [shader_of(code), shader_of(cut_code.replace("\tALBEDO = c;", "\tALBEDO = c;\n\tALPHA = texture(albedo_tex, UV).a;\n\tALPHA_SCISSOR_THRESHOLD = 0.5;"))]

## Shader o tym kodzie: jeden na całą grę. Każda postać z własnym kompilowała wszystkie od nowa — w oknie ok. 130 ms w jednej klatce,
## gdy w środku misji dołączał gracz albo Mimik przybierał postać kolegi. Różnice między postaciami są w parametrach materiałów.
static func shader_of(code: String) -> Shader:
	return PipeWarm.shader(code)

## Rola powierzchni modelu gracza (0 = strój/ekwipunek, 1 = skóra, 2 = oczy, 3 = włosy/warkocz, 4 = szkło wizjera, 5 = wnętrze ust).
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
	if "mouth" in s:
		return 5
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

## Tekstura skóry twarzy `face` dla modelu `char_name`; "" — zostaje ta z modelu.
static func face_path(char_name: String, face: int) -> String:
	if face <= 0 or face >= Look.FACES.size():
		return ""
	var fid := String(Look.FACES[face]["id"])
	for who in [char_name, "female" if char_name.begins_with("female") else "male"]:
		var path := "res://art/char3d/faces/skin_%s_%s.webp" % [who, fid]
		if ResourceLoader.exists(path):
			return path
	return ""

func _apply_face() -> void:
	if _skin_mats.is_empty() and _hair_mats.is_empty():
		return
	var fd: Dictionary = Look.FACES[clampi(_face_id, 0, Look.FACES.size() - 1)]
	var fpath := face_path(_char_name, _face_id)
	var ftex: Texture2D = load(fpath) as Texture2D if fpath != "" else null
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
var _gun_mats: Array = []                    ## [materiał, chropowatość, barwa, metaliczność] trzymanej broni — osobne kopie na gracza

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

## Przemoczenie stroju deszczem (view3d_weather.gd `_sync_wet`, WEATHER_PLAN.md W6): 0..1, lokalnie — pod niebem moknie, pod dachem schnie.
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

## Stan postaci na nowych materiałach (strój, dodatki): kolor, krew, urobek i wilgoć.
func _apply_state() -> void:
	_apply_palette()
	_apply_damage()
	_apply_wounds()
	_apply_env_fx()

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
			# drobne kierunkowe rysy oksydy i przetarcia od kabury
			var h1 := fposmod(sin(float(x) * 12.9898 + float(y) * 78.233) * 43758.5453, 1.0)
			var brush := pow(maxf(0.0, sin(float(y) * 0.85 + float(x) * 0.06 + h1 * 0.9)), 14.0)
			var rub := pow(maxf(0.0, sin(float(x) * 0.09) * cos(float(y) * 0.28 + 0.7)), 6.0)
			var v := clampf(0.02 + 0.13 * brush + 0.06 * rub, 0.0, 0.17)
			im.set_pixel(x, y, Color(v * 0.96, v * 0.98, v * 1.04, 1.0))
	_gun_wear_tex = ImageTexture.create_from_image(im)
	return _gun_wear_tex

func _sync_gun_surface() -> void:
	_sync_surface(_gun_mats, _gun_wear)
	_sync_surface(_stowed_mats, _stowed_wear)
	_sync_surface(_sidearm_mats, _sidearm_wear)

func _sync_surface(mats: Array, wear: float) -> void:
	for entry in mats:
		var sm: StandardMaterial3D = entry[0]
		if not is_instance_valid(sm):
			continue
		var base_r: float = float(entry[1])
		var base_c: Color = entry[2]
		var base_m: float = float(entry[3]) if entry.size() > 3 else 1.0
		var r := clampf(base_r + 0.45 * wear, 0.08, 1.0)
		r = lerpf(r, r * 0.62, _rain_wet)
		r = lerpf(r, minf(1.0, r + 0.18), _soil * (1.0 - 0.5 * _rain_wet))
		sm.roughness = r
		sm.metallic = lerpf(base_m, base_m * 0.18, wear)
		sm.metallic_specular = lerpf(lerpf(0.60, 0.08, wear), 0.80, _rain_wet)
		var c := base_c.lerp(Color(0.24, 0.21, 0.18, base_c.a), wear * 0.60)
		c = c.lerp(Color(c.r * 0.78, c.g * 0.78, c.b * 0.78, c.a), _rain_wet * 0.4)
		c = c.lerp(Color(_soil_col.r, _soil_col.g, _soil_col.b, c.a), _soil * 0.30)
		sm.albedo_color = c
		# przetarcia oksydy tylko na metalu (na drewnie i bakelicie wychodziły białe plamy)
		if wear > 0.35 and base_m > 0.4:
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

## Dodatek pod szkieletem `sk`: [węzeł, jego kopia do normalnych]. Materiały dopisuje do `mats`.
func _spawn_acc(path: String, sk: Skeleton3D, mats: Array) -> Array:
	if path == "" or not ResourceLoader.exists(path):
		return [null, null]
	var inst := (load(path) as PackedScene).instantiate() as Node3D
	if inst == null:
		return [null, null]
	var shaders := palette_shaders()
	var holder := Node3D.new()
	holder.add_child(inst)
	sk.add_child(holder)
	for n in inst.find_children("*", "MeshInstance3D", true, false):
		var mi := n as MeshInstance3D
		if mi.mesh == null:
			continue
		for i in mi.mesh.get_surface_count():
			var sm := palette_material(mi.mesh.surface_get_material(i), shaders, mi.name)
			if sm != null:
				mi.set_surface_override_material(i, sm)
				mats.append(sm)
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
			sk.add_child(norm_h)
	return [holder, norm_h]

## Dodatki na głowę i plecy (Look.HEADS, Look.BACKS) pod szkieletem `sk`: [głowa, jej kopia do normalnych, plecy, kopia].
func _make_accessories(sk: Skeleton3D, head: int, back: int, mats: Array) -> Array:
	var made := _spawn_acc(Look.head_model_path(head), sk, mats) + _spawn_acc(Look.back_model_path(back), sk, mats)
	if back == 3 and made[2] != null:
		# wspornik modelu jest pod szelkę plecaka; na pasie biodrowym latarnię trzyma szlufka
		for h: Node3D in [made[2], made[3]]:
			if h == null:
				continue
			var mount := h.find_child("mount_strap", true, false) as Node3D
			if mount != null:
				mount.visible = false
		(made[2] as Node3D).add_child(Props.belt_loop())
	return made

func _take_accessories(made: Array) -> void:
	_acc_head_node = made[0]
	_acc_head_n = made[1]
	_acc_back_node = made[2]
	_acc_back_n = made[3]

func _rebuild_accessories() -> void:
	_clear_accessories()
	if _sk == null:
		return
	_take_accessories(_make_accessories(_sk, _head_acc, _back_acc, _acc_mats))
	_apply_state()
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
		var pf_b := _pack_frame()
		var p_orig: Vector3 = pf_b[0]
		var b: Basis = pf_b[1]
		var bx: float = float(fit["back_x"])
		var mx: float = float(fit["mid_x"])
		var sz: float = float(fit["side_z"])
		var by: float = float(fit["back_y"])
		var bsc := 0.90 if _char_name.begins_with("female") else 0.96
		var boff := Vector3(bx, by, 0.0)
		if _back_acc == 1:
			boff = Vector3(bx + 0.008, by - (0.04 if is_med else 0.02) + _gear_y * 0.45, -0.02 if is_med else 0.0)
		elif _back_acc == 2:
			boff = Vector3(mx - 0.018, by + 0.055 + _gear_y * 0.45, -sz + (0.024 if is_med else 0.012))
		elif _back_acc == 3:
			_place_lantern()
			return
		var xf := Transform3D(b.scaled(Vector3(bsc, bsc, bsc)), p_orig + b * boff)
		_acc_back_node.transform = xf
		if _acc_back_n != null and is_instance_valid(_acc_back_n):
			_acc_back_n.transform = xf

## Punkty na prawym boku munduru (spoczynek: x, y) z wagami jego skóry: oporządzenie przypięte do pasa i do nogawki idzie z ciałem w każdej pozie.
## Lista [punkt munduru w spoczynku, kości, wagi, normalna].
static func _outfit_pins(sk: Skeleton3D, pts: Array, read := {}) -> Array:
	var out := []
	var span := Rect2(pts[0], Vector2.ZERO)
	for p: Vector2 in pts:
		out.append([Vector3(p.x, p.y, 0.0), [sk.find_bone(PRE + "Hips")], [1.0], Vector3.BACK])
		span = span.expand(p)
	span = span.grow(0.05)
	var mi := sk.get_parent().find_child("outfit", true, false) as MeshInstance3D
	for s in (mi.mesh.get_surface_count() if mi != null and mi.skin != null else 0):
		var a := _surface_of(mi.mesh, s, read)
		var v: PackedVector3Array = a[Mesh.ARRAY_VERTEX]
		var ids: PackedInt32Array = a[Mesh.ARRAY_INDEX]
		var n := (a[Mesh.ARRAY_BONES] as PackedInt32Array).size() / maxi(v.size(), 1)
		for t in range(0, ids.size(), 3):
			var p0 := v[ids[t]]
			if p0.z < 0.05 or not span.has_point(Vector2(p0.x, p0.y)):
				continue
			var p1 := v[ids[t + 1]]
			var p2 := v[ids[t + 2]]
			for i in pts.size():
				var hit = Geometry3D.ray_intersects_triangle(Vector3(pts[i].x, pts[i].y, 1.0), Vector3.FORWARD, p0, p1, p2)
				if hit == null or hit.z <= (out[i][0] as Vector3).z or hit.z > 0.30:      # wierzchnia warstwa stroju, bez dłoni przed biodrem
					continue
				var bc := Geometry3D.get_triangle_barycentric_coords(hit, p0, p1, p2)
				var part := {}
				for c in 3:
					for k in n:
						var at: int = ids[t + c] * n + k
						var w: float = a[Mesh.ARRAY_WEIGHTS][at] * bc[c]
						if w > 0.005:
							var bind: int = a[Mesh.ARRAY_BONES][at]
							part[bind] = float(part.get(bind, 0.0)) + w
				var bones := []
				for bind: int in part:
					var bi := mi.skin.get_bind_bone(bind)
					bones.append(bi if bi >= 0 else sk.find_bone(mi.skin.get_bind_name(bind)))
				var nrm := Vector3.ZERO
				for c in 3:
					nrm += (a[Mesh.ARRAY_NORMAL][ids[t + c]] as Vector3) * bc[c]
				out[i] = [hit, bones, part.values(), nrm.normalized()]
	return out

## Punkt z `_outfit_pins` w bieżącej pozie; osie jak w spoczynku (y w górę, z na zewnątrz prawego boku).
func _pinned(pin: Array) -> Transform3D:
	var at := Vector3.ZERO
	var x := Vector3.ZERO
	var y := Vector3.ZERO
	var sum := 0.0
	for i in (pin[1] as Array).size():
		var bi: int = pin[1][i]
		var w: float = pin[2][i]
		var m := _gp(bi) * _sk.get_bone_global_rest(bi).affine_inverse()
		at += m * (pin[0] as Vector3) * w
		x += m.basis.x * w
		y += m.basis.y * w
		sum += w
	x = x.normalized()
	var z := x.cross(y).normalized()
	return Transform3D(Basis(x, z.cross(x), z), at / maxf(sum, 0.001))

## Latarnia na pasie biodrowym, za kaburą: wieszak jest przy pasie, a reszta wisi z niego pionowo i kołysze się w biegu.
const LANTERN_X := -0.088                    ## m: za osią biodra
const LANTERN_OUT := 0.046                   ## m: od pasa do osi latarni (żeby korpus nie wchodził w udo)

func _place_lantern() -> void:
	var belt := _pinned(_fit("lantern")[0])
	var b := belt.basis
	var at := belt.origin + b.z * LANTERN_OUT
	var fwd := Vector3(b.x.x, 0.0, b.x.z)
	fwd = fwd.normalized() if fwd.length() > 0.05 else Vector3.RIGHT
	var sway := clampf(_gear_sway * 0.40 - 0.12 * float(_aw.get("run", 0.0)) * (1.0 - _back_w) * (0.75 + 0.25 * sin(_phase)), -0.16, 0.14)
	var hang := Basis(fwd, Vector3.UP, fwd.cross(Vector3.UP)) * Basis(Vector3.BACK, sway)
	var xf := Transform3D(hang.scaled(Vector3.ONE * 0.92), at)
	_acc_back_node.transform = xf
	if _acc_back_n != null and is_instance_valid(_acc_back_n):
		_acc_back_n.transform = xf
	var loop := _acc_back_node.get_node_or_null("BeltLoop") as Node3D
	if loop != null:
		loop.transform = xf.affine_inverse() * belt

## Kopie siatek sceny na warstwie 2 z materiałem normalnych. skinned: kopie dzielą szkielet z oryginałem (są jego dziećmi).
func _normal_clones(root: Node, skinned: bool) -> void:
	for n in root.find_children("*", "MeshInstance3D", true, false):
		var mi := n as MeshInstance3D
		if not mi.visible:                                       # wnętrze ust: widać je tylko w krzyku, światła 2D się bez niego obejdą
			continue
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

## Plik modelu postaci w używanym zestawie; "" — nie ma takiego.
static func look_path(char_name: String) -> String:
	var path := DIR + char_name + ".glb"
	if charset != "" and charset != "tripo" and ResourceLoader.exists(DIR + charset + "/" + char_name + ".glb"):
		path = DIR + charset + "/" + char_name + ".glb"
	return path if ResourceLoader.exists(path) else ""

## Strój złożony, zanim postać go założy: węzły i materiały modelu. Miary kości, kolor, twarz i krew dostaje w `set_look`.
class Fitting:
	const STEPS := 3
	var look: Array                              ## [postać, dodatek na głowę, dodatek na plecy]
	var step := 0                                ## zrobione kroki `_compose`
	var warm := false                            ## drzewo klipów policzyło już pierwszą pozę
	var model: Node3D
	var sk: Skeleton3D
	var clips: AnimationTree
	var pal_mats: Array = []                     ## jak `_pal_mats`, `_skin_mats`, `_hair_mats` i `_acc_mats`
	var skin_mats: Array = []
	var hair_mats: Array = []
	var acc_mats: Array = []
	var acc: Array = []                          ## `_make_accessories`

	func _init(of: Array) -> void:
		look = of

## Krok składania stroju we własnym świecie postaci; false — nie ma takiego modelu.
func _compose(f: Fitting) -> bool:
	match f.step:
		0:
			var path := look_path(f.look[0])
			if path == "":
				return false
			f.model = (load(path) as PackedScene).instantiate()
			f.sk = f.model.find_child("Skeleton3D", true, false)
			if f.sk == null:
				f.model.free()
				return false
			pin_stray_roots(f.sk)
			prime_look(f.look[0], f.model, f.sk)
			var mouth := f.model.find_child("mouth", true, false) as MeshInstance3D
			if mouth != null:                                     # widać je tylko w krzyku: bez kopii do normalnych i bez cienia
				mouth.visible = false
				mouth.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			_prepare_materials(f)
			_root3d.add_child(f.model)
		1:
			if _camn != null:
				_normal_clones(f.model, true)
			f.acc = _make_accessories(f.sk, f.look[1], f.look[2], f.acc_mats)
		2:
			f.clips = CharClips.build(f.sk, f.look[0], clips_raw)
			if f.clips != null:
				f.sk.get_parent().add_child(f.clips)
	f.step += 1
	return true

## Składa strój obok noszonego, krok na klatkę (look_prep.gd); true — `set_look` tylko go założy. Złożony naraz, w klatce założenia, zatrzymywał
## obraz na 8–10 ms. Model stoi schowany tam, gdzie noszony: do aktora w widoku 3D zabiera go view3d.gd (`next_model`), a drzewo klipów rusza
## dopiero na miejscu, bo przepięcie do innego rodzica zaczyna je od nowa.
func prepare_look(char_name: String, head: int, back: int) -> bool:
	if char_name == _char_name:
		return true
	if _next != null and (_next.look != [char_name, head, back] or not is_instance_valid(_next.model)):
		_leave_next()
	if _next == null:
		_next = Fitting.new([char_name, head, back])
	if next_model() != null and _next.model.get_parent() != _char_node.get_parent():
		return false
	if _next.step < Fitting.STEPS:
		if _compose(_next):
			_next.model.visible = false
			return false
		_next = null                                              # nie ma takiego modelu: `set_look` go odrzuci
	elif not _next.warm:
		_next.warm = true
		if _next.clips != null and CharClips.has("idle"):
			CharClips.drive(_next.clips, {"idle": 1.0}, 0.0, 0.0, {})
			_next.sk.reset_bone_poses()                             # z tej pozy startuje strój złożony na miejscu; z innej powalony upadłby inaczej
		return false
	return true

## Model, który postać zaraz założy, z wszystkimi siatkami; null — nie ma takiego.
func next_model() -> Node3D:
	return _next.model if _next != null and _next.step >= 2 and is_instance_valid(_next.model) else null

func _leave_next() -> void:
	if _next != null and is_instance_valid(_next.model):
		_take_off(_next.model)
	_next = null

func _take_off(model: Node3D) -> void:
	model.visible = false
	_shed.append(model)
	_shed.append_array(model.find_children("*", "", true, false))

const SHED_MS := 1.0                         ## ms na klatkę na zwalnianie zdjętych modeli

## Zwalnia zdjęte modele po kawałku: naraz, z siatkami i teksturami, których nikt inny nie nosi, to 2–3 ms w klatce założenia nowego stroju.
func _drop_shed() -> void:
	var until := Time.get_ticks_usec() + int(SHED_MS * 1000.0)
	while not _shed.is_empty() and Time.get_ticks_usec() < until:
		var n: Variant = _shed.pop_back()
		if is_instance_valid(n):
			_clear_surface_overrides(n)
			(n as Node).free()

## Wymiana modelu postaci (wygląd z warsztatu, replikowany `player.look`). Zwraca false, gdy brak pliku. Bez `prepare_look` wczytuje, mierzy
## i składa model na miejscu; w trakcie gry stroje zmienia look_prep.gd, który robi to wcześniej. Nowy model od razu dostaje podaną twarz
## i dodatki: z twarzą poprzedniego stroju wczytywałby plik, którego nikt nie przygotował i który zaraz potem byłby zbędny.
func set_look(char_name: String, face := _face_id, head := _head_acc, back := _back_acc) -> bool:
	if char_name == _char_name and _sk != null:
		_leave_next()                                             # wrócił do noszonego, zanim nowy był gotowy
		return true
	var f := _next if _next != null and _next.look == [char_name, head, back] and is_instance_valid(_next.model) else Fitting.new([char_name, head, back])
	while f.step < Fitting.STEPS:
		if not _compose(f):
			return false
	if f != _next:
		_leave_next()
	_next = null
	if _char_node != null:
		_take_off(_char_node)
	f.model.visible = true
	_char_node = f.model
	_sk = f.sk
	_clips = f.clips
	_pal_mats = f.pal_mats
	_skin_mats = f.skin_mats
	_hair_mats = f.hair_mats
	_acc_mats = f.acc_mats
	_take_accessories(f.acc)
	_rag = null                                                     # nowy szkielet: ragdoll i otoczka od nowa (leżący — bez pchnięcia)
	_char_name = char_name
	_face_id = face
	_head_acc = head
	_back_acc = back
	_grip_depth_offset = 0.0
	_apply_state()
	_apply_face()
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
	_nominal.clear()
	_stride_c.clear()
	_arm_last.clear()                                              # numery kości z poprzedniego szkieletu
	_arm_snap_t = -1.0
	_posed = false
	_hand = _fit("hands")
	_measure_fingers()
	_setup_braid()
	_add_gear_springs()
	_clip_w = 0.0
	_origin_x = _sk.get_bone_global_rest(_b["Hips"]).origin.x
	_ankle_y = _sk.get_bone_global_rest(_b["RightFoot"]).origin.y
	_place_cameras()
	_acc_head_inv = _sk.get_bone_global_rest(_b["Head"]).basis.orthonormalized().inverse() if _b.has("Head") and int(_b["Head"]) >= 0 else Basis.IDENTITY
	_acc_back_inv = _sk.get_bone_global_rest(_b["Spine2"]).basis.orthonormalized().inverse() if _b.has("Spine2") and int(_b["Spine2"]) >= 0 else Basis.IDENTITY
	_holster_leg_inv = _sk.get_bone_global_rest(_b["RightUpLeg"]).basis.orthonormalized().inverse() if _b.has("RightUpLeg") and int(_b["RightUpLeg"]) >= 0 else Basis.IDENTITY
	_gear_bag_bone = _sk.find_bone("gear_bag")
	if _gear_bag_bone >= 0 and _b.has("Spine2") and int(_b["Spine2"]) >= 0:
		var gr := _sk.get_bone_global_rest(_gear_bag_bone)
		_gear_bag_inv = gr.basis.orthonormalized().inverse()
		_gear_bag_sp2_off = _sk.get_bone_global_rest(_b["Spine2"]).origin - gr.origin
	else:
		_gear_bag_bone = -1
		_gear_bag_inv = Basis.IDENTITY
		_gear_bag_sp2_off = Vector3.ZERO
	_setup_face(_char_node)
	_pose_accessories()
	return true

## Mimika P2: indeksy 6 kluczy kształtu (ciało, brwi, rzęsy, a sam krzyk także wnętrze ust i pasek hełmu; + kopie normalnych) oraz lokalne osie obrotu kości gałek ocznych (`eye_L`/`eye_R`).
func _setup_face(scene: Node) -> void:
	_face_meshes.clear()
	_eye_rest.clear()
	_mouth = scene.find_child("mouth", true, false) as MeshInstance3D
	for n in scene.find_children("*", "MeshInstance3D", true, false):
		var mi := n as MeshInstance3D
		if mi.mesh == null or mi.get_blend_shape_count() <= 0 or mi.has_meta("shadow_cast"):      # kopie cienia ma już model złożony przed założeniem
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

const SCREAM_WIDE := 0.30                     ## krzyk: o tyle klucza `blink` górna powieka idzie w górę
const SCREAM_LID := 0.12                      ## i tyle klucza `squint` napina dolną
const SCREAM_GAZE := 6.0                      ## °: o tyle oczy schodzą w dół względem odchylonej głowy

var _mouth: MeshInstance3D                    ## wnętrze ust (zęby, język, jama): rysowane tylko przy rozwartych ustach

## Barwa skóry szyi male_scav (liniowe RGB) dla karnacji z Look.FACES: policzek z tekstury twarzy
const NECK_TONES := [Vector3(0.365, 0.132, 0.082), Vector3(0.226, 0.079, 0.036), Vector3(0.057, 0.014, 0.0073), Vector3(0.345, 0.118, 0.054)]

## Uniformy głowy i szyi liczone od gotowej pozy: shader dostaje wierzchołki po skinningu, więc maskę szyi cofamy do pozy spoczynkowej
## macierzą kości. Wołane na końcu `update`, gdy poza głowy jest już ostateczna.
func _sync_skin_space() -> void:
	if _pal_mats.is_empty() or not _b.has("Head") or not _b.has("Neck"):
		return
	if not _char_name.ends_with("_scav"):                     # szyję poprawia się tylko na strojach scavów
		return
	var head := _sk.get_bone_global_rest(_b["Head"]) * _gp(_b["Head"]).affine_inverse()
	var neck_r := _sk.get_bone_global_rest(_b["Neck"])
	var neck := neck_r * _gp(_b["Neck"]).affine_inverse()
	var fix := Vector4.ZERO
	var cry := 0.0
	if _char_name == "male_scav":
		var tone: Vector3 = NECK_TONES[_face_id]
		fix = Vector4(1.0, tone.x, tone.y, tone.z)
		cry = float((face_override if not face_override.is_empty() else _face_w).get("scream", 0.0))
	else:
		fix = Vector4(-1.0, 0.0, 0.0, 0.0)
	for m in _pal_mats:
		var sm := m as ShaderMaterial
		if not is_instance_valid(sm):
			continue
		sm.set_shader_parameter(&"head_rest", Projection(head))
		sm.set_shader_parameter(&"neck_rest", Projection(neck))
		sm.set_shader_parameter(&"neck_pos", neck_r.origin)
		sm.set_shader_parameter(&"neck_fix", fix)
		sm.set_shader_parameter(&"eye_open", cry)

## Plamy krwi po trafieniach są zapisane w pozie spoczynkowej (`_add_wound`), a shader widzi pozę: każdą prowadzi kość, na której leży.
func _place_wounds() -> void:
	if _wounds.is_empty():
		return
	for i in _wounds.size():
		var w: Vector4 = _wounds[i]
		var bone := "Spine2" if w.y > 1.12 else ("Hips" if w.y > 0.88 else (("Right" if w.z > 0.0 else "Left") + ("UpLeg" if w.y > 0.52 else "Leg")))
		if not _b.has(bone):
			continue
		var p := _gp(_b[bone]) * (_sk.get_bone_global_rest(_b[bone]).affine_inverse() * Vector3(w.x, w.y, w.z))
		for m in _pal_mats:
			if is_instance_valid(m):
				(m as ShaderMaterial).set_shader_parameter(WOUND_PARAMS[i], Vector4(p.x, p.y, p.z, w.w))

const WOUND_PARAMS: Array[StringName] = [&"wound_0", &"wound_1", &"wound_2", &"wound_3"]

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
		if _mouth != null:
			_mouth.visible = float(face_override.get("scream", 0.0)) > 0.0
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
	var stun_f := clampf(stun_w, 0.0, 1.0)
	var pain_target := clampf(maxf(maxf(hit_pain, down_w * 0.65), stun_f * 1.00), 0.0, 1.0) * (1.0 - scream_w * 0.88)
	if dying > 0.25:
		blink_target = maxf(blink_target, smoothstep(0.25, 0.85, dying) * 0.92)
		pain_target = lerpf(pain_target, 0.35, smoothstep(0.35, 0.95, dying))
	elif down_w > 0.1:
		blink_target = maxf(blink_target, down_w * 0.45)
	var focus := clampf(maxf(_cheek_w * 0.85, combat_w), 0.0, 1.0) * (1.0 - down_w) * (1.0 - scream_w * 0.95)
	# Przy krzyku [G] oczy szeroko otwarte (blink poniżej zera unosi powiekę) i dolna powieka lekko napięta; brwi ściąga sam klucz `scream`
	# (tools/glb_mouth.py). Przy ogłuszeniu zaciśnięte powieki i szczęka
	blink_target -= SCREAM_WIDE * scream_w
	var squint_target := clampf(focus * 0.42 + stun_f * 1.00, 0.0, 1.0) * (1.0 - scream_w)
	var brow_target := clampf(focus * 0.48 + hit_pain * 0.65 + stun_f * 1.00 + (0.45 if push_strain else 0.0), 0.0, 1.0) * (1.0 - scream_w)
	var breath_cycle := 0.5 + 0.5 * sin(_time * (4.6 if breath_w > 0.4 else 2.1) + float(life_seed) * 0.31)
	var breath_target := clampf((breath_w * 0.72 + down_w * 0.35) * breath_cycle, 0.0, 1.0) * (1.0 - scream_w)
	var goals := {"blink": blink_target, "scream": scream_w, "pain": pain_target, "squint": squint_target, "breath": breath_target, "brow_furrow": brow_target}
	for k in goals:
		var spd := 28.0 if k == "blink" else (18.0 if k in ["scream", "pain"] else 9.0)
		_face_w[k] = move_toward(float(_face_w[k]), float(goals[k]), dt * spd)
	var jaw := clampf(maxf(float(_face_w["scream"]), stun_f * 0.24), 0.0, 1.0)      # ogłuszony: szczęki lekko rozchylone, zęby na wierzchu
	if _mouth != null:
		_mouth.visible = jaw > 0.01
	for entry in _face_meshes:
		var mi := entry[0] as MeshInstance3D
		if not is_instance_valid(mi):
			continue
		var idx: Dictionary = entry[1]
		for k in idx:
			var v := float(_face_w[k])
			if k == "scream":
				v = jaw
			elif k == "brow_furrow":
				v *= 1.85 if stun_f > 0.2 else 1.0
			elif k == "pain" and stun_f > 0.2:
				v *= 1.65
			elif k == "squint":
				v = maxf(v * (1.65 if stun_f > 0.2 else 1.0), scream_w * SCREAM_LID)
			mi.set_blend_shape_value(int(idx[k]), v)
	# ruch gałek ocznych: podążanie za pionem celowania (i spojrzenie w dół na zamek albo magazynek podczas przeładowania) i drobne mikro-sakady
	if not _eye_rest.is_empty():
		_saccade_cd -= dt
		if _saccade_cd <= 0.0:
			var s1 := sin(float(life_seed) * 3.17 + _time * 4.91)
			var s2 := cos(float(life_seed) * 1.73 + _time * 3.29)
			_eye_off = Vector2(s1 * deg_to_rad(5.5), s2 * deg_to_rad(3.0)) * (1.0 - focus * 0.65)
			_saccade_cd = 1.2 + absf(s2) * 1.7
		var rl_look := deg_to_rad(-11.0) * sin(PI * clampf(reload_t, 0.0, 1.0)) if reload_t >= 0.0 else 0.0
		var stare := _eye_off * (1.0 - scream_w)                  # krzyk: wzrok nieruchomo przed siebie mimo odchylonej głowy
		var pitch_goal := clampf(theta * 0.28 + rl_look + stare.y - deg_to_rad(SCREAM_GAZE) * scream_w, deg_to_rad(-18.0), deg_to_rad(16.0)) * (1.0 - down_w * 0.8)
		var yaw_goal := clampf(stare.x, deg_to_rad(-12.0), deg_to_rad(12.0)) * (1.0 - down_w * 0.8)
		var eye_rate := 1.0 - exp(-dt * 14.0)
		_eye_cur = _eye_cur.lerp(Vector2(yaw_goal, pitch_goal), eye_rate)
		for bn in _eye_rest:
			var e: Array = _eye_rest[bn]
			_sk.set_bone_pose_rotation(int(e[0]), (e[1] as Quaternion) * Quaternion(e[2] as Vector3, _eye_cur.x) * Quaternion(e[3] as Vector3, _eye_cur.y))

## Warkocz: łańcuch braid_1 → braid_3 → koniec pędzelka w układzie szkieletu. Wychodzi spod brzegu hełmu za uchem od strony kamery i opada przez
## bliższy jej bark, przed szelką. Gdy bark dochodzi do hełmu (uniesiona lufa) albo sięga ponad nasadę (kucanie, cel w dół), nasada przesuwa się
## wzdłuż brzegu tam, gdzie zostaje luz: do przodu przy kolbie po stronie kamery, a do tyłu przy barku wysuniętym do broni, i wtedy warkocz spada
## na plecy, po wierzchu szelki. Kierunek zwisania daje jedno wahadło (ciążenie w świecie, pęd powietrza, bezwładność).
## Odcinek odchyla się od zwisu o najmniejszy kąt, przy którym leży
## na wierzchu ubrania — nigdy ponad poziom, a pierwszy nie wyżej niż pod brzegiem hełmu — i omija głowę, kilof, broń i ziemię. Ta sama poza daje
## zawsze to samo ułożenie, bez drgań na styku. Model bez kości `braid_1` (mężczyźni, hazmat) — nic.
const BRAID_SIZE := 1.45                     ## skala siatki warkocza: krótszy ginie pod hełmem i za szelką medyczki
const BRAID_R := [0.022, 0.018, 0.009]       ## m: promień odcinków — warkocz zwęża się ku końcowi
const BRAID_AIR := 0.55                      ## 1/s: pęd powietrza (m/s) → przyspieszenie warkocza
const BRAID_DAMP := 5.0                      ## 1/s: tłumienie kołysania względem głowy
const BRAID_CARRY := 0.5                     ## jaką część ruchu głowy warkocz robi razem z nią (reszta to bezwładność)
const BRAID_SWING := 0.44                    ## rad: największy wychył wahadła od pionu
const BRAID_EASE := 40.0                     ## 1/s: tempo, w jakim odcinki dochodzą do ułożenia
const BRAID_TURN := 10.0                     ## rad/s: najszybszy obrót odcinka — przełożony na drugą stronę ostrza albo szelki przechodzi ruchem, nie skokiem
const BRAID_SINK := 8.0                      ## rad/s: tempo, w jakim opada z tego, na czym leżał
const BRAID_STEP := 0.14                     ## rad: krok szukania kąta
const BRAID_DEEP := Vector3(0.64, 0.77, 0.0) ## kierunek od nasady w głąb hełmu (głowa w spoczynku)
const BRAID_SLIP := 0.5                      ## rad: o tyle za ciasno między barkiem a brzegiem hełmu, by nasada przesunęła się do końca
const BRAID_SHIFT := 8.0                     ## 1/s: tempo przesuwania nasady
const BRAID_LEAN := 0.2                      ## o ile płaszczyzna warkocza odchyla się od kamery do tyłu
const BRAID_BACK := 1.2                      ## jak mocno warkocz przesunięty do tyłu układa się na plecy zamiast ku kamerze
const BRAID_BRIM := 0.006                    ## m: o ile może zachodzić na brzeg hełmu
## Wierzch ubrania pod warkoczem to punkty zebrane z siatek w spoczynku (`BRAID_AREA`: prawa strona, lewa to odbicie), co `BRAID_GRAIN` m.
const BRAID_CLOTH := ["gear", "chest_rig", "backpack", "medbag", "outfit"]
const BRAID_AREA := AABB(Vector3(-0.36, 1.21, 0.0), Vector3(0.45, 0.32, 0.33))
const BRAID_GRAIN := 0.025
const BRAID_PAD := 0.008                     ## m: zapas na to, co wystaje między punktami
## `root` = skąd warkocz wychodzi względem kości `braid_1`: w przód, w górę i ku kamerze (m), tak że gumka mieści się między karkiem a brzegiem
## hełmu; `front`, `back` = najdalsze przesunięcie nasady wzdłuż brzegu; `rim` = brzeg hełmu w spoczynku od potylicy do skroni (prawa strona);
## `out` = jak mocno (m) wysuwa nasadę pochylona w przód głowa: zwisając ku twarzy, splot przechodziłby przez skorupę; `tip` = koniec pędzelka
## względem ostatniej kości w spoczynku (m); `head` = środek kuli głowy z hełmem w spoczynku i jej promień (m).
const BRAID_FIT := {
	"female_scav": {"root": Vector3(0.024, 0.007, 0.040), "back": Vector3(-0.012, 0.0, -0.020), "front": Vector3(0.035, 0.0, 0.030), "out": 0.050,
		"rim": [Vector3(-0.162, 1.588, 0.0), Vector3(-0.158, 1.588, 0.045), Vector3(-0.140, 1.589, 0.077), Vector3(-0.110, 1.590, 0.099), Vector3(-0.060, 1.593, 0.116), Vector3(0.0, 1.604, 0.119)],
		"tip": Vector3(0.0, -0.080, 0.0), "head": [Vector3(-0.020, 1.670, 0.0), 0.120]},
	"female_medic": {"root": Vector3(0.024, 0.0, 0.055), "back": Vector3(-0.024, 0.0, -0.029), "front": Vector3(0.055, 0.010, 0.022), "out": 0.030,
		"rim": [Vector3(-0.165, 1.558, 0.0), Vector3(-0.158, 1.558, 0.045), Vector3(-0.140, 1.558, 0.068), Vector3(-0.110, 1.558, 0.092), Vector3(-0.080, 1.562, 0.103), Vector3(-0.050, 1.583, 0.109), Vector3(0.0, 1.622, 0.102)],
		"tip": Vector3(-0.034, -0.096, -0.001), "head": [Vector3(-0.025, 1.660, 0.0), 0.125]},
}
var _braid := []                             ## [[kość, kierunek odcinka w spoczynku (układ głowy), długość, układ kości w spoczynku (jw.)]]; pusto = warkocz sztywno za głową
var _braid_line := PackedVector3Array()      ## kierunki odcinków; pusto = ułożyć od nowa
var _braid_bob := Vector3.ZERO               ## m: koniec wahadła i jego prędkość
var _braid_v := Vector3.ZERO
var _braid_root := Vector3.ZERO
var _braid_yaw := 0.0
var _braid_side := 1.0                       ## −1..1: bark, przez który opada warkocz (bliższy kamery)
var _braid_slide := 0.0                      ## −1..1: przesunięcie nasady wzdłuż brzegu hełmu (do tyłu — do przodu)
var _braid_rise := 0.0                       ## m: o ile nasada unosi się ponad kołnierz
var _braid_up := PackedFloat32Array([0.0, 0.0, 0.0])      ## rad: odchylenie odcinków od zwisu

func _setup_braid() -> void:
	_braid = []
	_braid_line.clear()
	var fit: Dictionary = BRAID_FIT.get(_char_name, {})
	if not braid_spring or fit.is_empty() or _sk.find_bone(BRAID_ROOT) < 0 or _sk.find_bone(BRAID_END) < 0:
		return
	var inv := _sk.get_bone_global_rest(_b["Head"]).basis.orthonormalized().inverse()
	var chain := [_sk.find_bone(BRAID_END)]
	while chain[0] != _sk.find_bone(BRAID_ROOT):
		chain.push_front(_sk.get_bone_parent(chain[0]))
	for i in chain.size():
		var seg: Vector3 = fit["tip"]
		if i + 1 < chain.size():
			seg = _sk.get_bone_global_rest(chain[i + 1]).origin - _sk.get_bone_global_rest(chain[i]).origin
		_braid.append([chain[i], inv * seg.normalized(), seg.length() * BRAID_SIZE, inv * _sk.get_bone_global_rest(chain[i]).basis.orthonormalized()])
	_fit("braid")                                                 # pomiar razem z modelem, nie w pierwszym ruchu głowy

## Punkty warkocza na wierzchu ubrania: [prawa strona, lewa].
static func braid_cloths_of(sk: Skeleton3D, read := {}) -> Array:
	return [1.0, -1.0].map(func(side: float) -> Array:
		var area := BRAID_AREA if side > 0.0 else AABB(BRAID_AREA.position * Vector3(1.0, 1.0, -1.0) - Vector3(0.0, 0.0, BRAID_AREA.size.z), BRAID_AREA.size)
		return _cloth_points(sk, BRAID_CLOTH, area, Vector3(-1.0, 1.0, side), BRAID_GRAIN, read))

## Punkty siatek `names` w obszarze `area` spoczynku, zwrócone ku `away`, co `grain` metrów, z wagami skóry: najpierw te najdalej od środka ciała,
## więc szelka ma pierwszeństwo przed kurtką. Zwraca [liczba punktów, [[kość, punkty w jej układzie, ich numery, wagi]]].
static func _cloth_points(sk: Skeleton3D, names: Array, area: AABB, away: Vector3, grain: float, read := {}) -> Array:
	var parts := []
	var order := []
	for nm in names:
		var mi := sk.get_parent().find_child(nm, true, false) as MeshInstance3D
		for s in (mi.mesh.get_surface_count() if mi != null and mi.skin != null else 0):
			var a := _surface_of(mi.mesh, s, read)
			var v: PackedVector3Array = a[Mesh.ARRAY_VERTEX]
			var normal: PackedVector3Array = a[Mesh.ARRAY_NORMAL]
			for i in v.size():
				if area.has_point(v[i]) and normal[i].dot(away) > 0.3:
					order.append(Vector3(-v[i].dot(away), parts.size(), i))
			parts.append([v, a[Mesh.ARRAY_BONES], a[Mesh.ARRAY_WEIGHTS], mi.skin])
	order.sort()
	var kept := PackedVector3Array()
	var bones := {}
	for o: Vector3 in order:
		var part: Array = parts[int(o.y)]
		var i := int(o.z)
		var p: Vector3 = part[0][i]
		var new := true
		for q in kept:
			if q.distance_squared_to(p) < grain * grain:
				new = false
				break
		if not new:
			continue
		var n: int = (part[1] as PackedInt32Array).size() / (part[0] as PackedVector3Array).size()
		for k in range(i * n, i * n + n):
			var w: float = part[2][k]
			if w > 0.01:
				var skin: Skin = part[3]
				var bind: int = part[1][k]
				var bi := skin.get_bind_bone(bind)
				bi = bi if bi >= 0 else sk.find_bone(skin.get_bind_name(bind))
				var own: Array = bones.get_or_add(bi, [bi, PackedVector3Array(), PackedInt32Array(), PackedFloat32Array()])
				own[1].append(skin.get_bind_pose(bind) * p)
				own[2].append(kept.size())
				own[3].append(w)
		kept.append(p)
	return [kept.size(), bones.values()]

## Punkty ubrania pod warkoczem w układzie `frame` (x — wzdłuż zwisu, y — ku kamerze, z — od płaszczyzny warkocza).
func _braid_under(frame: Transform3D) -> PackedVector3Array:
	return _cloth_at(_fit("braid")[0 if _braid_side >= 0.0 else 1], frame)

## Punkty z `_cloth_points` w bieżącej pozie, w układzie `frame`.
func _cloth_at(cloth: Array, frame: Transform3D) -> PackedVector3Array:
	var at := PackedVector3Array()
	at.resize(cloth[0])
	for b: Array in cloth[1]:
		var to: PackedVector3Array = (frame * _gp(b[0])) * (b[1] as PackedVector3Array)
		var ids: PackedInt32Array = b[2]
		var w: PackedFloat32Array = b[3]
		for k in to.size():
			at[ids[k]] += to[k] * w[k]
	return at

## Ubranie w pasie szerokości warkocza.
static func _braid_strip(cloth: PackedVector3Array, level: float) -> PackedVector3Array:
	var out := PackedVector3Array()
	for p in cloth:
		if absf(p.z - level) < BRAID_R[0] + BRAID_PAD:
			out.append(p)
	return out

## Kąt (rad) od zwisu ku kamerze, przy którym odcinek z `joint` leży na punktach `cloth` (oba w układzie z `_braid_under`).
static func _braid_drape(joint: Vector3, length: float, thick: float, press: float, cloth: PackedVector3Array) -> float:
	var top := 0.0
	for p in cloth:
		var wide := thick * thick - (p.z - joint.z) * (p.z - joint.z)
		if wide <= 0.0:
			continue
		var to := Vector2(p.x - joint.x, p.y - joint.y)
		var far := to.length()
		var gap := sqrt(wide) - press
		var reach := length + maxf(gap, 0.0) - far
		if reach <= 0.0:
			continue
		var hold := minf(2.0 * minf(wide / thick, reach) / thick, 1.0)      # punkt, który dopiero wchodzi pod splot bokiem albo końcem, unosi go stopniowo, nie skokiem
		var turn := asin(clampf(gap / maxf(far, length * 0.7), -1.0, 1.0))
		if far * far - gap * gap > length * length:                    # punkt za końcem: odcinek dotyka go samym końcem
			turn = acos(clampf((length * length + far * far - gap * gap) / (2.0 * length * far), -1.0, 1.0))
		turn = minf(to.angle() + turn, PI * 0.5)
		top = maxf(top, hold * (turn if to.x > 0.0 else turn * clampf(to.y / thick, 0.0, 1.0)))
	return top

## O ile (m) trzeba unieść nasadę `joint`, żeby splot przeszedł ponad kołnierzem i barkiem `cloth` (układ z `_braid_under`).
static func _braid_over(joint: Vector3, cloth: PackedVector3Array) -> float:
	var rise := 0.0
	for p in cloth:
		p -= joint
		if p.y < 0.15 and absf(p.z) < BRAID_R[0]:
			rise = maxf(rise, BRAID_PAD - p.x - 2.0 * maxf(0.02 - p.y, 0.0))
	return rise

## Brzeg hełmu `rim` w płaszczyźnie warkocza, względem `joint` (układ z `_braid_under`). Płaszczyzna mija brzeg: warkocz ma nad sobą 3 cm luzu.
static func _braid_brim(joint: Vector3, rim: PackedVector3Array) -> Vector2:
	for i in rim.size() - 1:
		var a := rim[i] - joint
		var b := rim[i + 1] - joint
		if a.z * b.z <= 0.0 and a.z != b.z:
			var at := a.lerp(b, a.z / (a.z - b.z))
			return Vector2(at.x, at.y)
	return Vector2(-0.03, 1.0)

## Bryły, które warkocz omija: [początek osi, koniec osi, promień].
func _braid_solids() -> Array:
	var ball: Array = BRAID_FIT[_char_name]["head"]
	var at := _gp(_b["Head"]) * (_sk.get_bone_global_rest(_b["Head"]).affine_inverse() * (ball[0] as Vector3))
	var out := [[at, at + Vector3(0.0, 0.001, 0.0), ball[1]]]
	if _tool != null and _tool.visible:
		out.append([_tool.transform * Vector3(0.51, -0.165, 0.0), _tool.transform * Vector3(0.51, 0.335, 0.0), 0.014])
		out.append([_tool.transform * Vector3(0.0, 0.085, 0.0), _tool.transform * Vector3(0.51, 0.085, 0.0), 0.018])
	for g in [[_stowed, _stowed_box], [_gun if _gun_away >= 1.0 and _long_gun(_gun_key) else null, _gun_box]]:
		if g[0] != null and (g[0] as Node3D).visible:
			var bb: AABB = g[1]
			var axis := Vector3(0.0, bb.position.y + bb.size.y * 0.62, bb.get_center().z)
			out.append([(g[0] as Node3D).transform * (axis + Vector3.RIGHT * bb.position.x), (g[0] as Node3D).transform * (axis + Vector3.RIGHT * bb.end.x), 0.030])
	return out

## Bryły w zasięgu odcinka wychodzącego z `from`: [początek osi, koniec osi, najmniejsza odległość]. Od bryły, której dotyka już sam początek,
## odcinek nie musi się oddalać — nie może tylko wejść głębiej.
static func _braid_near(from: Vector3, length: float, thick: float, solids: Array) -> Array:
	var out := []
	for c: Array in solids:
		var gap := from.distance_to(Geometry3D.get_closest_point_to_segment(from, c[0], c[1])) - 0.002
		if gap < length + float(c[2]) + thick:
			out.append([c[0], c[1], minf(float(c[2]) + thick, gap)])
	return out

static func _braid_free(from: Vector3, to: Vector3, thick: float, near: Array) -> bool:
	if to.y < thick and to.y < from.y:                          # leżący: warkocz na ziemi
		return false
	for c: Array in near:
		var at := Geometry3D.get_closest_points_between_segments(from, to, c[0], c[1])
		if at[0].distance_to(at[1]) < float(c[2]):
			return false
	return true

## Kąt (rad), o jaki odcinek z `from` odchyla się od `dir` wokół `axis`, żeby na nic nie zachodził. `was` = poprzedni kąt: odcinek opada
## z niego do `base` (ułożenie na ubraniu) o najwyżej `sink`, a zepchnięty przez bryłę bierze najbliższy wolny kąt.
static func _braid_lift(from: Vector3, dir: Vector3, axis: Vector3, length: float, thick: float, base: float, was: float, sink: float, solids: Array) -> float:
	var near := _braid_near(from, length, thick, solids)
	var taken := maxf(base, was - sink)
	if _braid_free(from, from + dir.rotated(axis, taken) * length, thick, near):
		return taken
	for i in range(1, 14):
		for way: float in [1.0, -1.0]:
			var a := taken + way * BRAID_STEP * i
			if a < base or a > 1.9 or not _braid_free(from, from + dir.rotated(axis, a) * length, thick, near):
				continue
			var hit := a - way * BRAID_STEP
			for k in 3:
				var mid := (hit + a) * 0.5
				if _braid_free(from, from + dir.rotated(axis, mid) * length, thick, near):
					a = mid
				else:
					hit = mid
			return a
	return taken

func _step_braid(delta: float) -> void:
	if _braid.is_empty():
		_braid_line.clear()
		return
	var fresh := _braid_line.is_empty() or delta >= 0.1           # nowa poza: warkocz od razu zwisa, bez rozkołysania
	_braid_side = px_flip if fresh else move_toward(_braid_side, px_flip, delta * 5.0)
	var fit: Dictionary = BRAID_FIT[_char_name]
	var out := (fit["root"] as Vector3) * Vector3(1.0, 1.0, _braid_side)
	var place := _sk.get_bone_rest(_braid[0][0]).origin + _sk.get_bone_global_rest(_b["Head"]).basis.inverse() * out
	_sk.set_bone_pose_scale(_braid[0][0], Vector3.ONE * BRAID_SIZE)
	var head := _gp(_b["Head"])
	var root := head * place
	var total := 0.0
	for seg: Array in _braid:
		total += float(seg[2])
	var wind := _v_skel * (1.0 if _v_skel > 0.0 else 0.3) * BRAID_AIR
	var pull := Vector3(-wind * (1.0 + 0.25 * sin(_phase * 2.0)), -9.8, 0.12 * wind * sin(_phase))
	if fresh:
		_braid_bob = root + pull.normalized() * total
		_braid_v = Vector3.ZERO
		_braid_root = root
	else:                                                         # zwrot postaci: warkocz zostaje w tyle za ciałem
		_braid_bob = _braid_root + Basis(Vector3.UP, -0.4 * angle_difference(_braid_yaw, model_yaw)) * (_braid_bob - _braid_root)
		_braid_bob += (root - _braid_root) * BRAID_CARRY
		_braid_root += (root - _braid_root) * BRAID_CARRY
	_braid_yaw = model_yaw
	var steps := ceili(delta * 120.0)
	var h := delta / maxf(steps, 1.0)
	var drift := (root - _braid_root) / maxf(delta, 0.001)
	for i in steps:
		var was := _braid_bob
		var at := _braid_root.lerp(root, (i + 1.0) / steps)
		_braid_v = drift + (_braid_v + pull * h - drift) * exp(-BRAID_DAMP * h)
		_braid_bob = at + (_braid_bob + _braid_v * h - at).normalized() * total
		_braid_v = drift + ((_braid_bob - was) / h - drift).limit_length(4.0)
	_braid_root = root
	var hang := (_braid_bob - root).normalized()
	if hang.angle_to(Vector3.DOWN) > BRAID_SWING:
		hang = Vector3.DOWN.slerp(hang, BRAID_SWING / hang.angle_to(Vector3.DOWN))
		_braid_bob = root + hang * total
	var skull := head * _sk.get_bone_global_rest(_b["Head"]).affine_inverse()
	var deep := skull.basis * BRAID_DEEP
	var lean := (deep - hang) * float(fit["out"]) * minf(deep.y - 0.35, 0.0) / maxf(1.0 - deep.dot(hang), 0.3)
	root += lean
	var chest := (_pack_frame()[1] as Basis).x
	var axis := hang.cross(Vector3(0.0, 0.0, _braid_side) - chest * BRAID_LEAN).normalized()
	var frame := Transform3D(Basis(hang, axis.cross(hang), axis), root).affine_inverse()
	var cloth := _braid_under(frame) if chest.y < 0.6 else PackedVector3Array()      # leżąc na plecach, opada na ziemię za barkiem, nie na ramię
	var mirror := Vector3(1.0, 1.0, _braid_side)
	var rim := PackedVector3Array()
	for p: Vector3 in fit["rim"]:
		rim.append(frame * (skull * (p * mirror)))
	var shift := 1.0 if fresh else 1.0 - exp(-BRAID_SHIFT * delta)
	var edge := _braid_brim(Vector3.ZERO, rim)
	var room := edge.angle() - asin(minf(BRAID_R[0] / edge.length(), 1.0)) if edge.y > 0.0 else PI
	var under := _braid_strip(cloth, 0.0)
	var tight := (_braid_drape(Vector3.ZERO, total, BRAID_R[0] + BRAID_PAD, BRAID_R[0] - BRAID_PAD, under) - room) / BRAID_SLIP
	tight = maxf(tight, _braid_over(Vector3.ZERO, under) / BRAID_R[0])      # bark sięga ponad nasadę: uniesiona w miejscu wyszłaby przez skorupę
	_braid_slide = lerpf(_braid_slide, clampf(tight, 0.0, 1.0) * (_braid_side if _long_gun(_gun_key) else -absf(_braid_side)), shift)
	if _braid_slide < 0.0:                                        # dopiero teraz: ciasnota liczona w odchylonej płaszczyźnie zależałaby od wyniku i warkocz drżałby w bezruchu
		axis = hang.cross(Vector3(0.0, 0.0, _braid_side) - chest * (BRAID_LEAN - BRAID_BACK * _braid_slide)).normalized()
		var back := Transform3D(Basis(hang, axis.cross(hang), axis), root).affine_inverse()
		var turn := back * frame.affine_inverse()
		cloth = turn * cloth
		rim = turn * rim
		frame = back
	var joint := root + skull.basis * ((fit["front" if _braid_slide > 0.0 else "back"] as Vector3) * mirror * absf(_braid_slide))
	joint -= lean * maxf(_braid_slide, 0.0)                       # przy skroni splot zwisa obok skorupy: nasada zostaje pod brzegiem
	edge = _braid_brim(frame * joint, rim)
	under = _braid_strip(cloth, (frame * joint).z)
	_braid_rise = lerpf(_braid_rise, minf(_braid_over(frame * joint, under), maxf(-1.5 * edge.x, 0.0)), shift)      # w hełm pochylonej głowy, nie przez skorupę
	joint -= hang * _braid_rise
	edge.x += _braid_rise - BRAID_BRIM
	_sk.set_bone_pose_position(_braid[0][0], head.affine_inverse() * joint)
	var solids := _braid_solids()
	var ease := 1.0 if fresh else 1.0 - exp(-BRAID_EASE * delta)
	var sink := INF if fresh else delta * BRAID_SINK
	var q := head.basis.orthonormalized().get_rotation_quaternion()      # obrót kości najkrótszą drogą od ułożenia w spoczynku
	_braid_line.resize(_braid.size())
	for i in _braid.size():
		var length: float = _braid[i][2]
		var base := _braid_drape(frame * joint, total, BRAID_R[i] + BRAID_PAD, BRAID_R[0] - BRAID_PAD if i == 0 else 0.0, under)
		if i == 0 and edge.y > 0.0:
			base = clampf(edge.angle(), 0.0, base)
		_braid_up[i] = _braid_lift(joint, hang, axis, length, BRAID_R[i], base, _braid_up[i], sink, solids)
		var line := hang.rotated(axis, _braid_up[i])
		line = Vector3(line.x, minf(line.y, 0.0), line.z).normalized()
		if not fresh:
			line = _braid_line[i].slerp(line, minf(ease, delta * BRAID_TURN / maxf(_braid_line[i].angle_to(line), 0.001)))
		_braid_line[i] = line
		q = Quaternion((q * (_braid[i][1] as Vector3)).normalized(), line) * q
		_set_global_basis(_braid[i][0], Basis(q) * (_braid[i][3] as Basis))
		joint += line * length
		total -= length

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
		_put_away = _gun_key if _gun.visible else ""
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
	_tune_gun_materials(_gun, key, _gun_mats)
	_sync_gun_surface()
	_gun_box = Props.bounds(_gun)
	if _camn != null:                                        # kopia broni na warstwie 2 (osobny egzemplarz sceny, ta sama transformacja)
		_gun_n = GunModel.build(key, ids, base_muzzle, notch % 16, notch / 16)
		_gun_n.visible = false
		_root3d.add_child(_gun_n)
		for mi in _gun_n.find_children("*", "MeshInstance3D", true, false):
			(mi as MeshInstance3D).layers = 2
			(mi as MeshInstance3D).material_override = _normal_mat
	_gun_key = key
	bow.pull = -1.0
	_grip_depth_offset = 0.0
	_gun_fit = fit
	_gun_notch = notch
	_gun_info = info_with(key, ids)
	_hands = int(_gun_info["hands"])
	_gun_len = float(_gun_info["length"])
	_parts_pose = PartsPose.new()
	_parts_pose.bow = bow
	_parts_pose.bind(_gun)
	_add_lash(_gun, key)
	_parts_pose_n = null
	if _gun_n != null:
		_parts_pose_n = PartsPose.new()
		_parts_pose_n.bow = bow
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
	_tune_gun_materials(_tool, key)
	_add_lash(_tool, key)
	_tool_low = Props.corners(_tool)
	if _camn != null:
		_tool_n = GunModel.build(key, [], muzzle)
		_tool_n.visible = false
		_root3d.add_child(_tool_n)
		for mi in _tool_n.find_children("*", "MeshInstance3D", true, false):
			(mi as MeshInstance3D).layers = 2
			(mi as MeshInstance3D).material_override = _normal_mat

## Kilof na plecach: trzonek ukosem od lewego biodra do prawego barku, obuch nad barkiem, ostrza płasko przy plecach (model: x wzdłuż trzonka,
## y wzdłuż ostrzy, z — grubość). Układ liczony z kości (biodra → szyja, bark → bark, stopa → palce), więc idzie za każdą pozą i klipem.
## Wymiary plecaka / butli, elipsa przekroju uda (`thigh_rx`, `thigh_rz`) i wysokość środka pasa biodrowego nad kaburą (`belt_y`, w spoczynku;
## pas jest namalowany na teksturze munduru, więc zmierzony na niej) każdej postaci, w metrach. `belt_x` — szlufka paska kabury: miejsce,
## gdzie pas idzie bokiem ciała, a jeszcze nie skręca na brzuch.
const PACK_FIT := {
	"male_scav":     {"depth": 0.370, "half_z": 0.232, "thigh_r": 0.098, "thigh_rx": 0.096, "thigh_rz": 0.094, "belt_y": 1.056, "belt_x": -0.040},
	"female_scav":   {"depth": 0.285, "half_z": 0.214, "thigh_r": 0.096, "thigh_rx": 0.094, "thigh_rz": 0.092, "belt_y": 1.050, "belt_x": 0.007},
	"male_hazmat":   {"depth": 0.377, "half_z": 0.163, "thigh_r": 0.100, "thigh_rx": 0.102, "thigh_rz": 0.096, "belt_y": 1.054, "belt_x": -0.038},
	"female_hazmat": {"depth": 0.276, "half_z": 0.150, "thigh_r": 0.098, "thigh_rx": 0.098, "thigh_rz": 0.094, "belt_y": 1.068, "belt_x": 0.007},
	"male_medic":    {"depth": 0.339, "half_z": 0.246, "thigh_r": 0.102, "thigh_rx": 0.095, "thigh_rz": 0.096, "belt_y": 1.055, "belt_x": -0.045},
	"female_medic":  {"depth": 0.255, "half_z": 0.227, "thigh_r": 0.094, "thigh_rx": 0.088, "thigh_rz": 0.088, "belt_y": 1.052, "belt_x": 0.008},
}

func _pack_fit() -> Dictionary:
	return PACK_FIT.get(_char_name, PACK_FIT["male_scav"])

## Jednolity układ mocowań plecaka: na medykach podpięty na sztywno pod `gear_bag` (idzie razem z białym plecakiem), na pozostałych `Spine2`.
func _pack_frame() -> Array:
	if _gear_bag_bone >= 0:
		var gp := _gp(_gear_bag_bone)
		var b := gp.basis.orthonormalized() * _gear_bag_inv
		return [gp.origin + b * _gear_bag_sp2_off, b]
	var gp := _gp(_b["Spine2"])
	return [gp.origin, gp.basis.orthonormalized() * _acc_back_inv]

## Położenie trzonka kilofa w układzie plecaka (metry): `x` = zmierzona tylna ściana plecaka / butli, żeby trzonek ani obuch w nią nie wchodził.
const TOOL_FIT := {
	"male_scav":     {"x": -0.292, "z": 0.155, "y": -0.22},
	"female_scav":   {"x": -0.262, "z": 0.142, "y": -0.23},
	"male_hazmat":   {"x": -0.330, "z": 0.112, "y": -0.22},
	"female_hazmat": {"x": -0.281, "z": 0.104, "y": -0.23},
	"male_medic":    {"x": -0.280, "z": 0.148, "y": -0.22},
	"female_medic":  {"x": -0.250, "z": 0.136, "y": -0.23},
}

const TOOL_HELD := Vector3(0.31, 0.085, 0.0) ## m: trzonek pod górną taśmą, układ kilofa
const TOOL_END := 0.46                       ## m: od górnej taśmy do końca trzonka
const TOOL_GAP := 0.030                      ## m: oś trzonka najbliżej tyle od munduru
const TOOL_TURN := 24.0                      ## °: dalej taśmy nie puszczają trzonka od plecaka
const TOOL_NEAR := 0.40                      ## m: staw biodrowy dalej od trzonka — mundur na pewno go nie dotyka
const TOOL_SWING := Vector2(1.2, 5.0)        ## rad/s: tempo opadania trzonka na plecak i odpychania go
var _tool_turn := 0.0                        ## rad: wychylenie trzonka od pleców
const SEAT_AREA := AABB(Vector3(-0.32, 0.60, -0.20), Vector3(0.32, 0.46, 0.40))      ## pośladki i tył ud w spoczynku
const SEAT_GRAIN := 0.04

## Kilof przytroczony dwiema taśmami do prawej strony plecaka / butli, głowica płasko, równolegle do pleców.
func _place_back_tool(delta: float) -> void:
	if _tool == null or not _b.has("Spine2"):
		return
	var show := not _in_hands(_tool_key) and not tool_away
	_tool.visible = show
	if _tool_n != null:
		_tool_n.visible = show
	if not show:
		return
	var pf_b := _pack_frame()
	var p_orig: Vector3 = pf_b[0]
	var b: Basis = pf_b[1]
	var tf: Dictionary = TOOL_FIT.get(_char_name, TOOL_FIT["male_scav"])
	var loc_x := Vector3(0.0, 0.985, 0.17).normalized()
	var loc_y := Vector3(0.0, 0.0, 1.0)
	var loc_z := loc_x.cross(loc_y).normalized()
	loc_y = loc_z.cross(loc_x).normalized()
	var loc_b := Basis(loc_x, loc_y, loc_z)
	var mount_loc := Vector3(float(tf["x"]), float(tf["y"]), float(tf["z"]))
	var shaft_mid := Vector3(0.18, 0.085, 0.0)
	var origin := p_orig + b * (mount_loc - loc_b * shaft_mid)
	var xf := Transform3D(b * loc_b, origin)
	var on_pack := true
	if _down > 0.3:
		# leżący na plecach: pod ciężarem ciała kilof leży płasko na ziemi, głowica zostaje w tym samym miejscu przy barku
		var sunk := 0.012 - _lowest(xf, _tool_low)
		if sunk > 0.0:
			on_pack = false
			var head := Vector3(0.51, 0.085, 0.0)
			var head_at := xf * head
			var end := xf * Vector3(-0.15, 0.085, 0.0) - head_at
			var level := Vector3(end.x, 0.0, end.z)
			var rest_y := maxf(0.03 - head_at.y, -end.length())
			if end.y < rest_y and level.length() > 0.01:             # póki głowica jest wysoko, trzonek tylko opiera się końcem o ziemię
				var to := level.normalized() * sqrt(maxf(end.length_squared() - rest_y * rest_y, 0.0)) + Vector3.UP * rest_y
				xf.basis = Basis(Quaternion(end.normalized(), to.normalized())) * xf.basis
				xf.origin = head_at - xf.basis * head
			var shaft := Vector3(xf.basis.x.x, 0.0, xf.basis.x.z).normalized()
			var face := Vector3.UP * (signf(xf.basis.z.y) if xf.basis.z.y != 0.0 else 1.0)
			var flat := Basis(shaft, face.cross(shaft), face)
			xf = _mix(xf, Transform3D(flat, head_at - flat * head), smoothstep(0.0, 0.08, sunk) * (1.0 - smoothstep(0.08, 0.30, head_at.y)))
			xf.origin.y += maxf(0.012 - _lowest(xf, _tool_low), 0.0)
	_tool.transform = xf
	_show_lash(_tool, on_pack)                                    # kształt taśm liczy się z miejsca na plecaku, a wychylają się razem z trzonkiem
	if _down <= 0.0:
		xf = _clear_seat(xf, -b.x, delta)
		_tool.transform = xf
	else:
		_tool_turn = 0.0
	if _tool_n != null:
		_tool_n.transform = xf

## Pośladek w biegu tyłem i przy odchylonym tułowiu odpycha dolny koniec trzonka od pleców (`out`); górna taśma trzyma go w miejscu.
func _clear_seat(xf: Transform3D, out: Vector3, delta: float) -> Transform3D:
	var held := xf * TOOL_HELD
	var along := -xf.basis.x
	var side := along.cross(out).normalized()
	var turn := 0.0
	if (_gp(_b["RightUpLeg"]).origin - held - along * 0.33).dot(out) > -TOOL_NEAR:
		for p in _cloth_at(_fit("seat"), Transform3D(Basis(along, side.cross(along), side), held).affine_inverse()):
			var gap := TOOL_GAP * TOOL_GAP - p.z * p.z
			if gap > 0.0 and p.x > 0.05:
				var far := Vector2(p.x, p.y).length()
				turn = maxf(turn, (atan2(p.y, p.x) + asin(minf(sqrt(gap) / far, 1.0))) * (1.0 - smoothstep(TOOL_END - 0.02, TOOL_END + 0.02, p.x)))
		turn = minf(turn, deg_to_rad(TOOL_TURN))
	_tool_turn = turn if delta >= 0.1 else clampf(turn, _tool_turn - TOOL_SWING.x * delta, _tool_turn + TOOL_SWING.y * delta)
	if _tool_turn > 0.0:
		xf.basis = Basis(side, _tool_turn) * xf.basis
		xf.origin = held - xf.basis * TOOL_HELD
	return xf

static func _lowest(xf: Transform3D, pts: PackedVector3Array) -> float:
	var low := INF
	for p in pts:
		low = minf(low, (xf * p).y)
	return low

## Broń, która ma swoje miejsce na oporządzeniu, zamiast znikać, gdy nie ma jej w dłoniach.
func _in_hands(key: String) -> bool:
	return key == _gun_key and _gun != null and _gun.visible

static func _long_gun(key: String) -> bool:
	return key != "" and key != "p64" and key != "maczeta" and key != "kilof"

func _holster_xform() -> Transform3D:
	# sztywno w układzie kości uda, więc kabura nie obraca się przy głębokim zgięciu biodra (podciąganie na pomost)
	var up_gp := _gp(_b["RightUpLeg"])
	return _holster_at(up_gp.origin, up_gp.basis.orthonormalized() * _holster_leg_inv, _pack_fit())

## Kabura na udzie, którego staw biodrowy jest w `hip`, a obrót względem spoczynku to `leg_b`. `size` — wiersz PACK_FIT.
static func _holster_at(hip: Vector3, leg_b: Basis, size: Dictionary) -> Transform3D:
	var bx := (leg_b * Vector3.DOWN).normalized()
	var by := (leg_b * Vector3.RIGHT).normalized()
	var bz := bx.cross(by).normalized()
	by = bz.cross(bx).normalized()
	var side_r: float = float(size["thigh_r"]) - 0.004
	var pos := hip + leg_b * Vector3(0.006, -0.155, side_r)
	var basis := Basis(bx, by, bz)
	return Transform3D(basis, pos - basis * Vector3(0.068, 0.148, 0.0))

## Pistolet w kaburze na prawym udzie (weapon_view.gd): ma go każdy gracz. Kabura zostaje na udzie, a pistolet znika z niej, gdy jest w dłoni.
func set_sidearm(fit := 0, notch := 0) -> void:
	if _sidearm != null and fit == _sidearm_fit and notch == _sidearm_notch:
		return
	if _sidearm != null:
		_clear_surface_overrides(_sidearm)
		_sidearm.queue_free()
	_sidearm_fit = fit
	_sidearm_notch = notch
	_sidearm_mats.clear()
	_sidearm = _carried_gun("p64", fit, notch, _sidearm_mats)
	_sync_gun_surface()

## Model broni noszonej poza dłońmi: części i nacięcia jak w dłoniach, mechanizm w spoczynku, materiały na liście `mats` (deszcz, pył, zużycie).
func _carried_gun(key: String, fit: int, notch: int, mats: Array) -> Node3D:
	var gun := GunModel.build(key, Parts.decode(key, fit), gun_info(key)["muzzle"], notch % 16, notch / 16)
	PartsPose.rest(gun, key, _stowed_bolts if key == "ciegno6" else -1)
	gun.visible = false
	_root3d.add_child(gun)
	_tune_gun_materials(gun, key, mats)
	return gun

func _place_sidearm() -> void:
	if _sidearm == null:
		return
	if _holster == null or _holster_look != _char_name:          # opaski kabury mają wymiar uda postaci
		if _holster != null:
			_holster.queue_free()
		_holster = Props.holster(_pack_fit())
		_root3d.add_child(_holster)
		_holster_look = _char_name
		_holster_pin = _fit("holster")
		var turn: Vector3 = _holster_pin[2][0] - _holster_pin[1][0]              # jak pas skręca w tym miejscu
		_loop_out = Vector3(-turn.z, 0.0, turn.x).normalized()
	var xf := _holster_xform()
	_holster.transform = xf
	_place_holster_strap(xf)
	_sidearm.transform = xf
	_sidearm.visible = not _in_hands("p64") and not sidearm_away

const LOOP_TILT := 0.6                        ## rad: najdalej o tyle szlufka przechyla się na pasie za paskiem
const STRAP_SIDE := 0.018                     ## m: o tyle przed paskiem i za nim leżą punkty nogawki

## Miejsca paska kabury na boku munduru (spoczynek: x, y): szlufka na pasie, a pod nią punkty nogawki, po których schodzi.
static func _strap_points(sk: Skeleton3D, size: Dictionary) -> Array:
	var eye := _holster_at(sk.get_bone_global_rest(sk.find_bone(PRE + "RightUpLeg")).origin, Basis.IDENTITY, size) * Props.HOLSTER_EYE
	var top := Vector2(float(size["belt_x"]), float(size["belt_y"]))
	var pts := [top, top - Vector2(0.012, 0.0), top + Vector2(0.012, 0.0)]
	for i in range(1, Props.DROP_SEG):
		var mid := (top + Vector2(0.0, Props.LOOP_END)).lerp(Vector2(eye.x, eye.y), float(i) / Props.DROP_SEG)
		pts.append_array([mid - Vector2(STRAP_SIDE, 0.0), mid + Vector2(STRAP_SIDE, 0.0)])
	return pts

## Pasek nośny kabury: napięty od szlufki na pasie biodrowym do ucha kabury i oparty na nogawce (punkty `_holster_pin`: szlufka, dwa obok niej
## na pasie, potem pary po obu stronach paska) — przy zgiętym biodrze leży na materiale, a fałdę przechodzi górą. Szlufka przechyla się za nim,
## a pasek wychodzi z niej łagodnym łukiem i cały czas leży płasko.
func _place_holster_strap(xf: Transform3D) -> void:
	var inv := xf.affine_inverse()
	var loop := inv * _pinned(_holster_pin[0])
	var out := (loop.basis * _loop_out).normalized()
	var to := Props.HOLSTER_EYE - loop.origin
	to = (to - out * minf(to.dot(out), 0.0)).normalized()          # od pasa szlufka może odstawać, w biodro nie wchodzi
	var down := -loop.basis.y
	down = down.slerp(to, minf(1.0, LOOP_TILT / maxf(down.angle_to(to), 0.001)))
	out = (out - down * out.dot(down)).normalized()
	loop.basis = Basis(out.cross(down), -down, out)
	_part(_holster, "Loop", loop)
	var top := loop * Vector3(0.0, Props.LOOP_END, Props.STRAP_OUT)
	var chord := Props.HOLSTER_EYE - top
	var bow := -loop.basis.y * chord.length() - chord
	var n := Props.DROP_SEG
	var line := PackedVector3Array()
	var high := PackedFloat32Array()                              # wysokość paska nad swobodnym łukiem
	high.resize(n + 1)
	for i in n + 1:
		var t := float(i) / n
		line.append(top + chord * t + bow * t * (1.0 - t) * (1.0 - t))
		if i > 0 and i < n:
			var rear := inv * _pinned(_holster_pin[1 + i * 2]).origin
			var fore := inv * _pinned(_holster_pin[2 + i * 2]).origin
			high[i] = lerpf(rear.z, fore.z, clampf(inverse_lerp(rear.y, fore.y, line[i].y), 0.0, 1.0)) - line[i].z + Props.STRAP_OUT
	for pass_i in n:
		for i in range(1, n):
			high[i] = maxf(high[i], (high[i - 1] + high[i + 1]) * 0.5)
	for i in n:
		var a := line[i] + Vector3.BACK * high[i]
		var b := line[i + 1] + Vector3.BACK * high[i + 1]
		var ext := (b - a).normalized() * 0.002                    # zakładka zasłania szczeliny na załamaniach
		_part(_holster, "Drop%d" % i, Props.span(a - ext, b + ext, out.lerp(Vector3.BACK, (i + 0.5) / n)))

## Miejsca, w których taśmy trzymają broń długą i kilof na plecaku (układ broni, metry): [x wzdłuż lufy, dół, góra, połowa grubości przekroju] —
## odcinek leżący na plecaku, poza celownikiem. Zmierzone na modelach.
const LASH := {
	"m83":      [[0.06, 0.069, 0.180, 0.024], [0.30, 0.115, 0.185, 0.021]],
	"spread12": [[0.04, 0.073, 0.184, 0.030], [0.28, 0.115, 0.191, 0.020]],
	"srut8":    [[0.04, 0.048, 0.147, 0.037], [0.30, 0.082, 0.154, 0.020]],
	"sokol6":   [[0.05, 0.068, 0.180, 0.031], [0.28, 0.119, 0.210, 0.026]],
	"hkm9":     [[0.06, 0.060, 0.183, 0.026], [0.28, 0.030, 0.183, 0.045]],
	"lr7":      [[0.06, 0.071, 0.170, 0.035], [0.28, 0.004, 0.193, 0.043]],
	"gniew4":   [[0.04, 0.020, 0.187, 0.022], [0.28, 0.099, 0.174, 0.036]],
	"widmo1":   [[0.08, 0.059, 0.204, 0.027], [0.32, 0.060, 0.195, 0.043]],
	"ciegno6":  [[0.24, 0.036, 0.156, 0.033], [0.44, 0.059, 0.155, 0.033]],
	"kilof":    [[0.14, 0.060, 0.110, 0.021], [0.31, 0.060, 0.110, 0.021]],
}
const LASH_REACH := 0.15                     ## m: dalej od broni taśma nie sięga plecaka
const LASH_TUCK := 5                          ## kroki WALL_CELL, o które koniec taśmy cofa się pod broń w poszukiwaniu ściany plecaka
const LASH_SLIDE := [0.0, 0.03, -0.03, 0.06, -0.06, 0.09, -0.09]      ## m: przesunięcia taśmy wzdłuż broni, gdy pod nią nie ma plecaka

## Taśmy troczące jako dziecko broni `gun`; kształt dostają przy pierwszym pokazaniu, gdy znane jest jej miejsce na plecaku (`_show_lash`).
func _add_lash(gun: Node3D, key: String) -> void:
	if LASH.has(key):
		var lash := MeshInstance3D.new()
		lash.name = "Lash"
		lash.visible = false
		lash.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		lash.set_meta("key", key)
		gun.add_child(lash)

## `over` (m): grubość broni leżącej pod spodem — taśmy obejmują obie.
func _show_lash(gun: Node3D, on: bool, over := 0.0) -> void:
	var lash := gun.get_node_or_null("Lash") as MeshInstance3D
	if lash == null:
		return
	lash.visible = on
	if not on:
		return
	var pf := _pack_frame()
	var rel := Transform3D(pf[1], pf[0]).affine_inverse() * gun.transform
	var at := "%s %v %.2f" % [_char_name, rel.origin.snappedf(0.01), over]
	if lash.get_meta("at", "") == at:
		return
	lash.set_meta("at", at)
	lash.mesh = _lash_mesh(lash.get_meta("key"), rel, LASH_REACH + over)
	for n in gun.find_children("*", "MeshInstance3D", true, false):
		if n != lash:
			lash.layers = (n as MeshInstance3D).layers               # powstaje już po przeniesieniu broni na warstwę graczy (view3d.gd)
			break

## Siatka taśm broni `key` leżącej w `rel` (układ plecaka): każdy koniec dochodzi do ściany plecaka pod nim, a taśma bez plecaka pod spodem
## przesuwa się wzdłuż broni. Gdy broń wszędzie wystaje poza plecak, koniec taśmy zawija się pod nią do najbliższego miejsca na ścianie.
func _lash_mesh(key: String, rel: Transform3D, reach: float) -> Mesh:
	var wall: Dictionary = _fit("wall")
	var at := []
	for l: Array in LASH[key]:
		var best := []
		var best_in := LASH_TUCK + 1
		for dx: float in LASH_SLIDE:
			var row := [snappedf(float(l[0]) + dx, 0.001), l[1], l[2], l[3]]
			var tucked := 0
			for e in [[float(l[1]) - 0.016, 1.0], [float(l[2]) + 0.016, -1.0]]:
				for i in LASH_TUCK + 1:
					var p := rel * Vector3(float(l[0]) + dx, float(e[0]) + float(e[1]) * WALL_CELL * i, 0.0)
					var cell := Vector2i(floori(p.y / WALL_CELL), floori(p.z / WALL_CELL))
					var d := float(wall.get(cell, INF)) - p.x
					if d < reach and d > float(l[3]) * 0.3:
						row.append_array([snappedf(d, 0.002), i > 0])
						tucked = maxi(tucked, i)
						break
			if row.size() == 8 and tucked < best_in:
				best = row
				best_in = tucked
			if best_in == 0:
				break
		if not best.is_empty():
			at.append(best)
	return Props.lash_mesh(at) if not at.is_empty() else null

const WALL_CELL := 0.015                     ## m
const WALL_PARTS := ["backpack", "medbag", "airtank"]

## Tył plecaka / torby / butli: {komórka (y, z) układu plecaka: x tylnej ściany}.
static func _pack_wall(sk: Skeleton3D, read := {}) -> Dictionary:
	var wall := {}
	var o := sk.get_bone_global_rest(sk.find_bone(PRE + "Spine2")).origin
	for nm in WALL_PARTS:
		var mi := sk.get_parent().find_child(nm, true, false) as MeshInstance3D
		if mi == null:
			continue
		for s in mi.mesh.get_surface_count():
			var a := _surface_of(mi.mesh, s, read)
			var v: PackedVector3Array = a[Mesh.ARRAY_VERTEX]
			var ix: PackedInt32Array = a[Mesh.ARRAY_INDEX]
			for t in range(0, ix.size(), 3):
				var p0 := v[ix[t]] - o
				var p1 := v[ix[t + 1]] - o
				var p2 := v[ix[t + 2]] - o
				var den := (p1.z - p2.z) * (p0.y - p2.y) + (p2.y - p1.y) * (p0.z - p2.z)
				if absf(den) < 1e-9:
					continue
				for cy in range(floori(minf(p0.y, minf(p1.y, p2.y)) / WALL_CELL), floori(maxf(p0.y, maxf(p1.y, p2.y)) / WALL_CELL) + 1):
					for cz in range(floori(minf(p0.z, minf(p1.z, p2.z)) / WALL_CELL), floori(maxf(p0.z, maxf(p1.z, p2.z)) / WALL_CELL) + 1):
						var y := (cy + 0.5) * WALL_CELL - p2.y
						var z := (cz + 0.5) * WALL_CELL - p2.z
						var u := ((p1.z - p2.z) * y + (p2.y - p1.y) * z) / den
						var w := ((p2.z - p0.z) * y + (p0.y - p2.y) * z) / den
						if u >= -0.02 and w >= -0.02 and u + w <= 1.02:
							var cell := Vector2i(cy, cz)
							wall[cell] = minf(float(wall.get(cell, INF)), u * p0.x + w * p1.x + (1.0 - u - w) * p2.x)
	return wall

## Broń długa na plecach (weapon_view.gd): ta z ekwipunku, której gracz nie ma w dłoniach. "" — brak.
func set_stowed_gun(key: String, fit := 0, notch := 0) -> void:
	if key != "" and not ResourceLoader.exists(DIR + "gun_%s.glb" % key):
		key = ""
	var bolts := (9 if bow.rounds < 0 else bow.rounds) if key == "ciegno6" else 0
	if key == _stowed_key and fit == _stowed_fit and notch == _stowed_notch and bolts == _stowed_bolts:
		return
	_stowed_bolts = bolts
	if _stowed != null:
		_clear_surface_overrides(_stowed)
		_stowed.queue_free()
	_stowed = null
	_stowed_key = key
	_stowed_fit = fit
	_stowed_notch = notch
	_stowed_mats.clear()
	if key == "":
		return
	_stowed = _carried_gun(key, fit, notch, _stowed_mats)
	_stowed_info = info_with(key, Parts.decode(key, fit))
	_stowed_box = Props.bounds(_stowed)
	_add_lash(_stowed, key)
	_sync_gun_surface()

## Ubiera postać tak jak `o` (Char3D kolegi): model, paleta, twarz, dodatki, broń w dłoniach, na plecach i w kaburze, kilof, zużycie
## i urobek (udawany gracz, mimic_decoy.gd). Cios bronią białą trwa chwilę, więc zamiast niej w dłoniach jest broń z pleców albo
## pistolet. `null` — żołnierz patrolu z PPSz.
func dress_like(o: Node2D) -> void:
	if o == null:
		set_look("male_scav")
		set_gun("m83")
		set_back_tool("kilof")
		set_sidearm()
		return
	set_look(o._char_name)
	set_palette(o._palette)
	set_face(o._face_id)
	set_accessories(o._head_acc, o._back_acc)
	bow.rounds = o.bow.rounds
	var melee: bool = o._gun_key in ["kilof", "maczeta"]
	if melee and o._stowed_key != "":
		set_gun(o._stowed_key, o._stowed_fit, o._stowed_notch)
		set_gun_wear(o._stowed_wear)
	elif melee:
		set_gun("p64", o._sidearm_fit, o._sidearm_notch)
		set_gun_wear(o._sidearm_wear)
	else:
		set_gun(o._gun_key, o._gun_fit, o._gun_notch)
		set_gun_wear(o._gun_wear)
	set_back_tool("kilof")
	set_sidearm(o._sidearm_fit, o._sidearm_notch)
	set_stowed_gun("" if melee else o._stowed_key, o._stowed_fit, o._stowed_notch)
	set_carried_wear(o._stowed_wear, o._sidearm_wear)
	set_soil(o._soil, o._soil_col)

## Zużycie broni na plecach i w kaburze (0..1), osobne od broni w dłoniach (`set_gun_wear`).
func set_carried_wear(stowed: float, sidearm: float) -> void:
	var s := clampf(stowed, 0.0, 1.0)
	var p := clampf(sidearm, 0.0, 1.0)
	if absf(s - _stowed_wear) < 0.01 and absf(p - _sidearm_wear) < 0.01:
		return
	_stowed_wear = s
	_sidearm_wear = p
	_sync_gun_surface()

## Broń długa płasko na tylnej ścianie plecaka / butli: prawy bok (zamek) do pleców, magazynek w lewo i w dół, lufa ukosem nad lewy bark.
## Odległość od pleców = `back_x` (zmierzona tylna ściana) + połowa grubości modelu, więc broń z bębnem odstaje o swój bęben.
## `over` (m): grubość broni, która już tam wisi — druga kładzie się na niej na krzyż.
func _back_mount(bb: AABB, over := 0.0) -> Transform3D:
	var pf_b := _pack_frame()
	var b: Basis = pf_b[1]
	var fit: Dictionary = ACC_FIT.get(_char_name, ACC_FIT["male_scav"])
	var half := bb.size * 0.5
	var tilt := -0.31 if over == 0.0 else 0.24
	var loc_x := Vector3(0.0, 0.95, tilt).normalized()
	var loc_z := Vector3.RIGHT
	var world_b := b * Basis(loc_x, loc_z.cross(loc_x).normalized(), loc_z)
	var side := -maxf(float(fit["side_z"]) * 0.47, 0.105) if over == 0.0 else -0.03
	var centre := Vector3(float(fit["back_x"]) - half.z - 0.002 - over, float(fit["back_y"]) - 0.08 + maxf(half.x - 0.44, 0.0) * 0.5, side)
	return Transform3D(world_b, (pf_b[0] as Vector3) + b * centre - world_b * bb.get_center())

## To samo miejsce z przejściem: 0 — prosto na plecaku, 1 — na wierzchu broni o wymiarach `under`.
func _back_on(bb: AABB, under: AABB, k: float) -> Transform3D:
	return _mix(_back_mount(bb), _back_mount(bb, under.size.z + 0.012), k)

func _place_stowed_gun() -> void:
	if _stowed == null:
		return
	_stowed.visible = not (_stowed_key == _gun_key and _gun != null and _gun.visible)
	if not _stowed.visible:
		return
	_stowed.transform = _back_mount(_stowed_box) if _swing.is_empty() else _swing["xf"]
	_show_lash(_stowed, _swing.is_empty() or float(_swing["k"]) >= 1.0)
	_swing = {}

## Broń z dłoni, gdy obie ręce robią co innego (podkładanie, opatrunek, barykada, stanowisko warsztatu, dźwignia drezyny): z wagą `_gun_away`
## przechodzi na plecy, a pistolet do kabury, i wraca do dłoni tą samą drogą. Druga broń długa z pleców może w tym czasie trafić na stół
## stanowiska albo z niego wrócić: ta z wierzchu przekłada się wtedy płynnie. Kto padł z bronią na plecach, ma ją tam, aż wstanie.
func _place_idle_gun(holding: bool) -> void:
	if _gun == null:
		return
	var w := 0.0
	if _armed_now or gun_slung:
		w = _gun_away if _down <= 0.0 else smoothstep(0.0, 1.0, _slung_w)
	var xf := _gun_hold_xf
	var shown := holding
	var top := float(_stowed != null and _stowed.visible)
	_over_w = move_toward(_over_w, top, _pose_dt / WORK_TIME) if w > 0.0 and _pose_dt < 0.1 else top
	if w > 0.0:
		if _long_gun(_gun_key):
			xf = _mix(xf, _back_on(_gun_box, _stowed_box, smoothstep(0.0, 1.0, _over_w)), w)
			xf.origin.z -= 0.14 * sin(PI * w)
			shown = true
		else:
			shown = w < (1.0 if _gun_key == "p64" else 0.5)
			if _gun_key == "p64":
				xf = _mix(xf, _holster_xform(), w)
	_gun.transform = xf
	_gun.visible = shown
	_show_lash(_gun, w >= 1.0 and _over_w == top, _stowed_box.size.z + 0.012 if top > 0.0 else 0.0)
	if _gun_n != null:
		_gun_n.transform = xf
		_gun_n.visible = shown

static func _part(root: Node3D, nm: String, xf: Transform3D) -> void:
	(root.get_node(nm) as Node3D).transform = xf

# ---------------------------------------------------------------- rekwizyty w dłoniach

## Przedmioty trzymane jedną dłonią: [dłoń, przesunięcie od środka dłoni (m, układ dłoni), obrót (°)].
const HAND_ITEM := {
	"flare": ["Right", Vector3.ZERO, Vector3(0.0, 0.0, 82.0)],
	"frag": ["Right", Vector3(0.012, -0.022, 0.0), Vector3(0.0, 0.0, 15.0)],
	"smoke": ["Right", Vector3(0.016, -0.020, 0.0), Vector3(0.0, 0.0, 80.0)],
	"phos": ["Right", Vector3(0.016, -0.020, 0.0), Vector3(0.0, 0.0, 80.0)],
	"lure": ["Right", Vector3(0.014, -0.006, 0.0), Vector3.ZERO],
	"mine": ["Right", Vector3(0.018, -0.025, 0.0), Vector3.ZERO],
	"charge": ["Right", Vector3(0.018, -0.025, 0.0), Vector3.ZERO],
	"tape": ["Right", Vector3(0.015, 0.0, 0.0), Vector3.ZERO],
}

func _set_hand_prop(key: String) -> void:
	if key == _hand_prop_key:
		return
	if _hand_prop != null:
		_hand_prop.queue_free()
	_hand_prop = null
	_hand_prop_key = ""
	_laid_at = Vector2.INF
	if key == "" or not Props.has(key) or not Props.is_ready(key):   # model jeszcze się wczytuje: następna próba w kolejnej klatce
		return
	_hand_prop_key = key
	_hand_prop = Props.build(key)
	if key == "cleankit":
		var mag := _own_mag()
		if mag != null:
			mag.name = "Mag"
			_hand_prop.add_child(mag)
	_root3d.add_child(_hand_prop)

## Osobny egzemplarz magazynka trzymanej broni (środek w zerze) albo null, gdy broń nie ma wyjmowanego.
func _own_mag() -> Node3D:
	return _parts_pose.loose_mag() if _parts_pose != null else null

func _want_hand_prop() -> String:
	if _down > 0.25 or _pump_w > 0.05:
		return ""
	if throw_t >= 0.0 and throw_t < HandRelease.THROW:
		return throw_prop
	if place_t >= 0.0 and place_t < HandRelease.PLACE:
		return throw_prop
	if work_kind != "" and _act_w > 0.3:
		match work_kind:
			"self_heal":
				return "dressing"
			"heal_ally", "revive":
				return "medkit"
			"barricade":
				return "walkway_plank"
			"generator":
				return "starter_cord"
			"defib", "cleankit", "tape":
				return work_kind
	if reload_t >= 0.0 and reload_variant != Motion.CLEAR:
		match _gun_key:
			"srut8":
				return "shell_12ga" if reload_t >= 0.20 and reload_t < 0.72 else ""
			"gniew4":
				return "grenade_40mm" if reload_t >= 0.28 and reload_t <= 0.68 else ""
			"p64":
				return "p64_mag" if PartsPose.p64_mag_out(reload_t, reload_variant) else ""
	if _scan_w > 0.35:
		return "scanner"
	return ""

func _palm_xf(side: String) -> Array:
	var hand := _gp(_b[side + "Hand"])
	var axes := hand.basis.orthonormalized() * (_hand[side]["fix"] as Basis).inverse()
	var palm := hand.origin + axes.x * float(_hand[side]["len"]) * PALM_AT - axes.y * float(_hand[side]["thick"]) * 0.85
	return [axes, palm]

## Miejsce na ziemi obok postaci w układzie jej modelu: `ahead` m przed postacią, `z` m głębokości w świecie (+ ku kamerze), `yaw` — obrót
## rzeczy. Liczone w świecie, więc apteczka nie skacze za plecy przy patrzeniu w lewo ani przy obrocie ratownika nad leżącym.
func _ground_xf(ahead: float, z: float, yaw: float) -> Transform3D:
	var inv := Basis(Vector3.UP, -model_yaw)
	return Transform3D(inv * Basis(Vector3.UP, yaw), inv * Vector3(px_flip * ahead, 0.0, z - work_z_m) + Vector3(_origin_x, 0.0, 0.0))

## Punkt świata w układzie modelu: `ahead` m przed postacią, `y` nad ziemią, `z` głębokości.
func _world_pt(ahead: float, y: float, z: float) -> Vector3:
	return _ground_xf(ahead, z, 0.0).origin + Vector3(0.0, y, 0.0)

## Miejsce opatrywania na ciele rannego `p` (Char3D albo null), gdy stopy ratownika bez przesunięć obrazu są w `base`. Leżący: klatka, a gdy
## jest za daleko — najbliższa część tułowia; stojący: udo. Woła view3d.gd, gdy gracz pracuje przy koledze.
func care_for(p: Node, base: Vector3) -> void:
	if p == null and work_kind == "" and maxf(_care_w, _act_w) > 0.0:
		return                                                    # czynność skończona: miejsce zostaje, aż poza zgaśnie
	care_at = Vector3.INF
	care_solid.clear()
	care_limb = Transform3D(Basis(), Vector3.INF)
	if p == null or p._sk == null or not (p._sk as Node3D).is_inside_tree():
		return
	var lying: bool = p._down > 0.5
	var at := func(bone: String) -> Vector3: return (p._sk as Node3D).global_transform * (p._gp(p._b[bone]) as Transform3D).origin - base
	var spots: Array = [at.call("Spine2"), at.call("Spine"), at.call("Hips")] if lying else [(at.call("RightUpLeg") as Vector3).lerp(at.call("RightLeg"), 0.62), (at.call("LeftUpLeg") as Vector3).lerp(at.call("LeftLeg"), 0.62)]
	if not lying and spots[1].z > spots[0].z:                     # udo bliższe kamery
		spots.reverse()
	var best := INF
	for s: Vector3 in spots:
		var step := absf(s.x - px_flip * (CARE_AHEAD if lying else CARE_AHEAD_UP))
		if step < best - 0.02 and best > CARE_STEP:
			best = step
			care_at = s
	if lying and not _laid_at.is_finite():
		var pts: PackedVector3Array = p._tool.transform * p._tool_low if p._tool != null and p._tool.visible else PackedVector3Array()
		for i in (p._sk as Skeleton3D).get_bone_count():
			var o: Vector3 = p._gp(i).origin
			var up := (p._sk as Skeleton3D).get_bone_parent(i)
			pts.append(o)
			if up >= 0:
				pts.append((o + (p._gp(up) as Transform3D).origin) * 0.5)
		for q in (p._sk as Node3D).global_transform * pts:
			care_solid.append(Vector2(q.x - base.x, q.z - base.z))
	if best > CARE_STEP + 0.20:
		care_at = Vector3.INF
		return
	if not lying:
		# przekrój uda: środek poza kością, osie x — przód nogi, y — ku biodru
		var leg := "Left" if care_at.distance_to(at.call("LeftUpLeg")) < care_at.distance_to(at.call("RightUpLeg")) else "Right"
		var bi: int = p._b[leg + "UpLeg"]
		var turn: Basis = (p._sk as Node3D).global_transform.basis.orthonormalized() * (p._gp(bi) as Transform3D).basis.orthonormalized() \
				* (p._sk as Skeleton3D).get_bone_global_rest(bi).basis.orthonormalized().inverse()
		var girth: Array = CARE_THIGH.get(p._char_name, CARE_THIGH["male_scav"])
		var c: Vector2 = girth[0]
		care_girth = girth[1]
		care_limb = Transform3D(turn, care_at + turn * Vector3(c.x, -0.030, c.y if leg == "Right" else -c.y))
	if lying:
		care_at.y = maxf(care_at.y, 0.05) + CARE_SKIN
		care_legs = signf(((at.call("LeftLeg") as Vector3).x - (at.call("Spine2") as Vector3).x) * px_flip)

const CARE_SKIN := 0.150                     ## m: od kości tułowia leżącego do wierzchu munduru i kamizelki
## Udo rannego w połowie długości: środek mięśnia względem kości (przód, na zewnątrz) i półosie przekroju z nogawką (m).
const CARE_THIGH := {
	"male_scav":     [Vector2(-0.016, -0.024), Vector2(0.115, 0.107)],
	"female_scav":   [Vector2(0.008, -0.016), Vector2(0.087, 0.082)],
	"male_hazmat":   [Vector2(-0.019, -0.024), Vector2(0.119, 0.111)],
	"female_hazmat": [Vector2(0.008, -0.014), Vector2(0.092, 0.092)],
	"male_medic":    [Vector2(0.008, -0.011), Vector2(0.100, 0.111)],
	"female_medic":  [Vector2(0.0, -0.018), Vector2(0.092, 0.081)],
}
var care_limb := Transform3D(Basis(), Vector3.INF)      ## opatrywane udo stojącego: oś y wzdłuż nogi, środek na wysokości opatrunku (osie świata jak `care_at`)
var care_girth := Vector2.ONE                ## m: półosie jego przekroju (x, z)

## Udo rannego w układzie modelu ratownika; początek nieskończony, gdy ranny leży albo go nie ma.
func _care_limb_xf() -> Transform3D:
	var inv := Basis(Vector3.UP, -model_yaw)
	return Transform3D(inv * care_limb.basis, inv * (care_limb.origin - Vector3(work_x_m, 0.0, work_z_m)) + Vector3(_origin_x, 0.0, 0.0))

## Obwód uda `limb` pod kątem `ang` od strony ratownika ku jego prawej: [punkt `off` m nad nogawką, kierunek na zewnątrz, styczna ku prawej].
func _limb_side(limb: Transform3D, ang: float, off: float) -> Array:
	var axis := limb.basis.y
	var near := Vector3(_origin_x - limb.origin.x, 0.0, -limb.origin.z)
	near = (near - axis * near.dot(axis)).normalized()
	var right := axis.cross(near).normalized()
	right *= signf(right.z) if absf(right.z) > 0.05 else 1.0
	var d := near * cos(ang) + right * sin(ang)
	var r := 1.0 / sqrt(pow(d.dot(limb.basis.x) / care_girth.x, 2.0) + pow(d.dot(limb.basis.z) / care_girth.y, 2.0))
	return [limb.origin + d * (r + off), d, right * cos(ang) - near * sin(ang)]

## Opatrywane miejsce w układzie modelu; bez rannego w zasięgu rąk — nad ziemią przed ratownikiem.
func _care_point() -> Vector3:
	if not care_at.is_finite():
		return _world_pt(CARE_AHEAD, 0.34, 0.0)
	return Basis(Vector3.UP, -model_yaw) * (care_at - Vector3(work_x_m, 0.0, work_z_m)) + Vector3(_origin_x, 0.0, 0.0)

## Zaczep linki rozrusznika na przodzie maszyny; `work_dx` — odległość do jej środka.
func _gen_anchor() -> Vector3:
	return _world_pt(maxf(0.34, (work_dx if is_finite(work_dx) else 0.0) - GEN_HALF + 0.15), 0.88, GEN_FRONT)

func _place_hand_prop() -> void:
	_set_hand_prop(_want_hand_prop())
	if _hand_prop == null:
		return
	var palm_r: Vector3 = _palm_xf("Right")[1]
	var palm_l: Vector3 = _palm_xf("Left")[1]
	var ax_r: Basis = _palm_xf("Right")[0]
	match _hand_prop_key:
		"dressing":
			# bandaż na lewym przedramieniu, rolka w prawej dłoni, między nimi rozwinięty koniec
			var fa := _gp(_b["LeftForeArm"]).origin
			var wrist := _gp(_b["LeftHand"]).origin
			var axis := (wrist - fa).normalized()
			var out := axis.cross(Vector3.UP).normalized()
			var at := fa.lerp(wrist, 0.52)
			_part(_hand_prop, "ArmWrap", Transform3D(Basis(out, axis, out.cross(axis)), at))
			var roll := palm_r - ax_r.y * 0.020
			_part(_hand_prop, "Roll", Transform3D(Basis(out, axis, out.cross(axis)), roll))
			var from_dir := (roll - at) - axis * (roll - at).dot(axis)
			_place_strip(at + from_dir.normalized() * 0.050, roll, axis, 0.012)
		"medkit":
			_part(_hand_prop, "Case", _laid_xf(CASE_HALF, CASE_YAW))
			var wrap := _hand_prop.get_node("LimbWrap") as Node3D
			wrap.visible = care_limb.origin.is_finite()
			(_hand_prop.get_node("Stain") as Node3D).visible = wrap.visible
			if wrap.visible:
				_place_limb_wrap(wrap, palm_r - ax_r.y * 0.030)
				return
			var roll := palm_r - ax_r.y * 0.020
			var across := (palm_l - palm_r).normalized()
			var side_ax := across.cross(Vector3.UP).normalized()
			_part(_hand_prop, "Roll", Transform3D(Basis(across, side_ax, across.cross(side_ax)), roll))
			_place_strip(roll + across * 0.020, palm_l, side_ax, 0.030)
		"defib":
			_place_defib()
		"walkway_plank":
			# deska stoi w poprzek przejścia, przyciśnięta lewą dłonią; młotek w prawej, bijakiem ku desce
			_part(_hand_prop, "Plank", Transform3D(Basis(Vector3.RIGHT, deg_to_rad(-3.0)) * Basis(Vector3.UP, PI * 0.5), palm_l + Vector3(0.017, 0.0, 0.10)))
			_part(_hand_prop, "Hammer", Transform3D(Basis(ax_r.x, -ax_r.z, ax_r.y), palm_r - ax_r.y * 0.012))
		"starter_cord":
			var hold := palm_r - ax_r.y * 0.010
			var anchor := _gen_anchor()
			var dir := (anchor - hold).normalized()
			var z_ax := (ax_r.z - dir * ax_r.z.dot(dir)).normalized()
			_part(_hand_prop, "Handle", Transform3D(Basis(dir, z_ax.cross(dir), z_ax), hold))
			_part(_hand_prop, "Starter", Transform3D(_ground_xf(0.0, 0.0, 0.0).basis, anchor - _ground_xf(0.0, 0.0, 0.0).basis.z * 0.028))
			(_hand_prop.get_node("Starter") as Node3D).visible = is_finite(work_dx)
			var prev := hold + dir * 0.030
			for i in Props.CORD_SEG:
				var u := float(i + 1) / Props.CORD_SEG
				var p := (hold + dir * 0.030).lerp(anchor, u) + Vector3(0.0, -0.05 * u * (1.0 - u), 0.0)
				_part(_hand_prop, "Cord%d" % i, Props.span(prev, p))
				(_hand_prop.get_node("Cord%d" % i) as Node3D).visible = is_finite(work_dx)
				prev = p
		"cleankit":
			# szmatka pod dłonią; skrzynka, wycior i wyjęty magazynek na ziemi obok kolana
			_part(_hand_prop, "Rag", Transform3D(ax_r, palm_r - ax_r.y * 0.006 + ax_r.x * 0.020))
			var lay: Array = KIT_SPOTS if ground_front else KIT_SPOTS_BACK
			_part(_hand_prop, "KitGround", _ground_xf(lay[0].x, lay[0].y, deg_to_rad(18.0)))
			var rod := _ground_xf(lay[1].x, lay[1].y, PI * 0.5 * (1.0 - px_flip) + px_flip * deg_to_rad(8.0))      # końcówką od postaci, w obie strony
			_part(_hand_prop, "Rod", Transform3D(rod.basis * Basis(Vector3.BACK, -PI * 0.5), rod.origin + Vector3(0.0, 0.011, 0.0)))
			if _hand_prop.has_node("Mag"):
				var g := _ground_xf(lay[2].x, lay[2].y, deg_to_rad(38.0))
				_part(_hand_prop, "Mag", Transform3D(g.basis * Basis(Vector3.RIGHT, PI * 0.5), g.origin + Vector3(0.0, 0.020, 0.0)))
		"scanner":
			# obudowa za dolną część, ekran ku oczom operatora i częściowo ku kamerze
			_part(_hand_prop, "Model", Transform3D(Basis(Vector3.UP, deg_to_rad(-65.0)) * Basis(Vector3.RIGHT, deg_to_rad(-22.0)), palm_l + Vector3(0.012, 0.083, -0.008)))
		"shell_12ga":
			_part(_hand_prop, "Shell", Transform3D(_gun.transform.basis * Basis(Vector3.BACK, deg_to_rad(-86.0)), palm_l + Vector3(0.014, 0.014, 0.006)))
		"grenade_40mm":
			_part(_hand_prop, "Round", Transform3D(_gun.transform.basis * Basis(Vector3.BACK, deg_to_rad(90.0)), palm_l + Vector3(0.0, 0.018, 0.004)))
		"p64_mag":
			var seat := PartsPose.p64_seat(_gun.transform)
			var in_palm := Transform3D(seat.basis, palm_l + seat.basis.y * 0.030)
			_part(_hand_prop, "P64Mag", PartsPose.p64_mag_xf(reload_t, reload_variant, seat, in_palm))
		_:
			_place_item()

func _place_item() -> void:
	var spec: Array = HAND_ITEM[_hand_prop_key]
	var pf := _palm_xf(spec[0])
	var axes: Basis = pf[0]
	var palm: Vector3 = pf[1]
	var rot := axes * Basis.from_euler((spec[2] as Vector3) * (PI / 180.0))
	var pos := palm + axes * (spec[1] as Vector3)
	if place_t >= 0.0:
		# mina / ładunek: poziomo między dłońmi, a po dojściu do ziemi płasko na niej
		rot = Basis.IDENTITY
		var between := (palm + (_palm_xf("Left")[1] as Vector3)) * 0.5
		var low := Props.bounds(_hand_prop).size.y * 0.5
		var down := smoothstep(0.34, 0.44, place_t)
		pos = Vector3(between.x, lerpf(maxf(between.y, low), low, down), between.z)
	_part(_hand_prop, "Model", Transform3D(rot, pos))
	if _hand_prop_key == "flare":
		_place_fire(_hand_prop.get_node("Fire") as Node3D, Transform3D(rot, pos))

## Ogień na końcu flary w dłoni, od początku zamachu: płomień wieje przeciw ruchowi dłoni, a migotanie i iskry liczą się z czasu.
func _place_fire(fire: Node3D, held: Transform3D) -> void:
	var lit := smoothstep(0.0, 0.10, throw_t)
	var end := float(Props.ITEM_LEN["flare"]) * -0.5             # pali się koniec od strony kciuka (dół modelu)
	fire.transform = Transform3D(Basis(), held * Vector3(0.0, end, 0.0))
	fire.visible = lit > 0.01
	var flick := 0.86 + 0.14 * sin(_time * 47.0) * sin(_time * 31.0 + 1.3)
	_part(fire, "Core", Transform3D(held.basis, Vector3.ZERO))
	_part(fire, "Flame0", Transform3D(Basis.from_scale(Vector3(0.92 + 0.10 * sin(_time * 38.0), flick, 1.0) * lit), Vector3.ZERO))
	_part(fire, "Flame1", Transform3D(Basis.from_scale(Vector3(1.0, 1.06 - 0.20 * sin(_time * 53.0 + 0.7), 1.0) * lit), Vector3(0.0, 0.006, 0.0)))
	_part(fire, "Glow", Transform3D(Basis.from_scale(Vector3.ONE * (0.94 + 0.10 * flick) * lit), Vector3(0.0, 0.03, 0.0)))
	(fire.get_node("Light") as OmniLight3D).light_energy = Props.FLARE_LIGHT * flick * lit
	for i in Props.SPARKS:
		var life := fposmod(_time * (2.3 + 0.17 * i) + 0.37 * i, 1.0)
		var seed_a := float(i) * 2.399 + floorf(_time * (2.3 + 0.17 * i) + 0.37 * i) * 1.7
		var vel := Vector3(cos(seed_a) * 0.34, 0.34 + 0.22 * sin(seed_a * 1.9), sin(seed_a) * 0.34)
		var p := vel * life * 0.55 + Vector3(0.0, -0.42 * life * life * 0.55, 0.0)
		var v := vel + Vector3(0.0, -0.84 * life, 0.0)
		var sp := Props.span(p, p + v.normalized() * 0.016 * (1.0 - life) * lit)
		_part(fire, "Spark%d" % i, sp)

## Rozwinięty koniec bandaża od `a` do `b`; `wide` — kierunek szerokości taśmy, `sag` — zwis (m).
func _place_strip(a: Vector3, b: Vector3, wide: Vector3, sag: float) -> void:
	var prev := a
	for i in Props.STRIP_SEG:
		var u := float(i + 1) / Props.STRIP_SEG
		var p := a.lerp(b, u) + Vector3(0.0, -4.0 * sag * u * (1.0 - u), 0.0)
		var xf := Props.span(prev, p, wide)
		xf.basis = Basis(xf.basis.z, xf.basis.y, -xf.basis.x)      # szerokość taśmy (x siatki) wzdłuż `wide`
		_part(_hand_prop, "Strip%d" % i, xf)
		prev = p

## Bandaż na udzie stojącego kolegi: zwoje na nogawce, rolka w `roll` i pas między nimi, styczny do uda.
func _place_limb_wrap(wrap: Node3D, roll: Vector3) -> void:
	var limb := _care_limb_xf()
	(wrap as MeshInstance3D).mesh = Props.limb_wrap(care_girth)
	wrap.transform = limb
	var axis := limb.basis.y
	var blood := _limb_side(limb, deg_to_rad(138.0), 0.0085)
	_part(_hand_prop, "Stain", Transform3D(Basis(axis.cross(blood[1]), axis, blood[1]), blood[0]))
	var out := roll - limb.origin
	out = (out - axis * out.dot(axis)).normalized()
	_part(_hand_prop, "Roll", Transform3D(Basis(axis.cross(out), axis, -out).scaled_local(Vector3(1.18, 1.25, 1.18)), roll + axis * 0.026))
	var d := out.rotated(axis, deg_to_rad(38.0) * signf(axis.cross(out).dot(Vector3(limb.origin.x - _origin_x, 0.0, limb.origin.z))))
	var r := 1.0 / sqrt(pow(d.dot(limb.basis.x) / care_girth.x, 2.0) + pow(d.dot(limb.basis.z) / care_girth.y, 2.0))
	_place_strip(roll + axis * 0.020 + out * 0.027, limb.origin + axis * 0.010 + d * (r + 0.007), axis, 0.0)

const DEFIB_YAW := 0.24                      ## rad: obrót aparatu ku kamerze
const DEFIB_HALF := Vector2(0.15, 0.07)      ## m: połowa jego szerokości i głębokości
const CASE_YAW := -0.28                      ## rad: to samo dla otwartej apteczki
const CASE_HALF := Vector2(0.16, 0.125)
const LAID_GAP := 0.13                       ## m: od kości do ścianki odłożonej rzeczy — ciało i prześwit
const LAID_ALONG := [0.30, 0.40, 0.50, 0.60, -0.62, -0.74, -0.86]      ## m: od klatki leżącego ku nogom (− za głowę), od najchętniej branego
const LAID_DEEP := [0.44, 0.52, 0.60, 0.70, 0.82]               ## m: w głąb (+ ku kamerze)
const LAID_AHEAD := [0.46, 0.60, 0.76, 0.92]                     ## m: przed ratownikiem, gdy nikt nie leży w zasięgu rąk
const LAID_DEEP_BACK := [-0.40, -0.52, -0.64, -0.76]             ## m: to samo przy korycie torów, gdzie przed postacią nie ma podłogi
## m: biodra, kolana i stopy ratownika w klęku (x w przód, z w prawo), wspólne dla obu szkieletów.
const KNEEL_LEGS := [Vector2(0.0, -0.11), Vector2(0.40, -0.15), Vector2(0.34, -0.19), Vector2(0.49, -0.21), Vector2(0.01, 0.11), Vector2(0.24, -0.08), Vector2(0.30, 0.12),
	Vector2(-0.11, 0.19), Vector2(-0.24, 0.20)]
## m: skrzynka, wycior i magazynek przy czyszczeniu broni (przed postacią, w głąb); przy korycie torów wszystko leży na peronie.
const KIT_SPOTS := [Vector2(0.62, 0.30), Vector2(0.20, 0.52), Vector2(0.26, 0.36)]
const KIT_SPOTS_BACK := [Vector2(0.70, -0.06), Vector2(0.62, 0.14), Vector2(0.52, 0.02)]

var _laid_at := Vector2.INF                  ## m: gdzie stoi rzecz odłożona na czas czynności (x, z względem stóp ratownika, osie świata)

## O ile (m) ratownik przesuwa się wzdłuż rannego, żeby mieć go pod rękami.
func _care_step() -> float:
	return clampf(care_at.x - px_flip * (CARE_AHEAD_UP if care_limb.origin.is_finite() else CARE_AHEAD), -CARE_STEP, CARE_STEP) if care_at.is_finite() else 0.0

## Rzecz odłożona na ziemię: miejsce wybiera się raz, gdy się pojawia, więc stoi, choć ratownik dopiero klęka, a ranny się rusza.
func _laid_xf(half: Vector2, yaw: float) -> Transform3D:
	if not _laid_at.is_finite():
		_laid_at = _laid_spot(half, yaw)
	var inv := Basis(Vector3.UP, -model_yaw)
	return Transform3D(inv * Basis(Vector3.UP, yaw), inv * Vector3(_laid_at.x - work_x_m, 0.0, _laid_at.y - work_z_m))

## Wolna podłoga na rzecz o połowie wymiarów `half`: przy biodrze leżącego, obok stojącego, a gdy nikogo nie ma w zasięgu rąk — przed ratownikiem.
func _laid_spot(half: Vector2, yaw: float) -> Vector2:
	var from := _care_step()
	if care_limb.origin.is_finite():
		return Vector2(from + px_flip * 0.06, 0.66) if ground_front else Vector2(from - px_flip * 0.62, 0.04)
	var pts := care_solid.duplicate()                              # leżący, kilof i nogi ratownika w klęku, do którego dopiero schodzi
	var turn := Basis(Vector3.UP, PI * 0.5 * (px_flip - 1.0) - px_flip * CARE_YAW)
	for p: Vector2 in KNEEL_LEGS:
		var w := turn * Vector3(p.x, 0.0, p.y)
		pts.append(Vector2(w.x + from, w.z + CARE_Z))
	var near := care_at.is_finite()
	var best := Vector2.ZERO
	var most := -1.0
	for d: float in (LAID_ALONG if near else LAID_AHEAD):
		for z: float in (LAID_DEEP if ground_front else LAID_DEEP_BACK):
			var at := Vector2(from + px_flip * (CARE_AHEAD + care_legs * d), z) if near else Vector2(px_flip * d, z)
			var room := INF
			for p in pts:
				room = minf(room, ((p - at).rotated(yaw).abs() - half).max(Vector2.ZERO).length())
			if room >= LAID_GAP:
				return at
			if room > most:
				most = room
				best = at
	return best

## Defibrylator: aparat na wolnej podłodze, łyżki w dłoniach, spiralne przewody łukiem do obu.
func _place_defib() -> void:
	var near := care_at.is_finite()
	var unit := _laid_xf(DEFIB_HALF, DEFIB_YAW)
	var cam := Basis(Vector3.UP, -model_yaw) * Vector3.BACK
	_part(_hand_prop, "DefibUnit", unit)
	var i := 0
	for side in [["R", "Right"], ["L", "Left"]]:
		# uchwyt w poprzek palców; przy rannym płytki płasko na klatce, inaczej zwrócone ku sobie
		var hand := _palm_xf(side[1])
		var ax: Basis = hand[0]
		var up := Vector3.UP if near else ax.y
		var along := (ax.z - up * ax.z.dot(up)).normalized()
		var pad := Transform3D(Basis(along, up, along.cross(up)), (hand[1] as Vector3) - up * 0.012)
		_part(_hand_prop, "Paddle" + String(side[0]), pad)
		# tył łyżki to koniec bliższy aparatowi
		var tail := signf((unit.origin - pad.origin).dot(pad.basis.x))
		var a := pad * Vector3(0.072 * tail, -0.026, 0.0)
		var to := signf((pad.origin - unit.origin).dot(unit.basis.x))
		var b := unit * Vector3(0.146 * to, 0.150 + 0.050 * i, 0.034)
		var c1 := a + pad.basis.x * 0.08 * tail + cam * (0.30 + 0.05 * i) + Vector3(0.0, 0.08 + 0.05 * i, 0.0)
		var c2 := b + unit.basis.x * to * (0.20 + 0.03 * i) + Vector3(0.0, 0.14 + 0.05 * i, 0.0)
		var prev := a
		for k in Props.CABLE_SEG:
			var p := a.bezier_interpolate(c1, c2, b, float(k + 1) / Props.CABLE_SEG)
			_part(_hand_prop, "Cable%s%d" % [side[0], k], Props.span(prev, p))
			prev = p
		i += 1

## Sprężyna wtórnego ruchu ekwipunku na plecach (kilof, zapasowa broń, akcesorium): podskok przy lądowaniu / biegu i przechył przy zwrocie.
func _step_gear_bounce(delta: float) -> void:
	if not _b.has("Hips") or delta <= 0.0 or delta > 0.1:
		_gear_y = 0.0
		_gear_vy = 0.0
		_gear_sway = 0.0
		_gear_vsway = 0.0
		return
	var hy := _gp(_b["Hips"]).origin.y
	if is_nan(_gear_hips_y):
		_gear_hips_y = hy
		_gear_yaw = model_yaw
		return
	var vy_body := clampf((hy - _gear_hips_y) / maxf(delta, 0.001), -4.0, 4.0)
	_gear_hips_y = hy
	var dyaw := wrapf(model_yaw - _gear_yaw, -PI, PI) / maxf(delta, 0.001)
	_gear_yaw = model_yaw
	var acc_y := -vy_body * 1.4
	_gear_vy += (acc_y - 165.0 * _gear_y - 14.0 * _gear_vy) * delta
	_gear_y = clampf(_gear_y + _gear_vy * delta, -0.032, 0.032)
	var acc_s := clampf(-dyaw * 0.045, -1.8, 1.8)
	_gear_vsway += (acc_s - 120.0 * _gear_sway - 12.0 * _gear_vsway) * delta
	_gear_sway = clampf(_gear_sway + _gear_vsway * delta, -0.18, 0.18)

## Materiały broni z GLB (albedo + normalne + ORM + opcjonalnie emisja): pełna metaliczność z tekstury — stal odbija „niebo odbić" warstwy graczy
## (view3d.gd, `_actor_reflection_sky`) i światła sceny; reszta modeli ma metaliczność wyzerowaną w shaderach. Emisja (cewki, kontrolki) wzmocniona
## dla bloomu.
func _tune_gun_materials(root: Node, key: String, mats = null) -> void:
	for n in root.find_children("*", "MeshInstance3D", true, false):
		var mi := n as MeshInstance3D
		if mi.mesh == null:
			continue
		for i in mi.mesh.get_surface_count():
			var m := mi.mesh.surface_get_material(i)
			if m is StandardMaterial3D:
				var sm: StandardMaterial3D = (m as StandardMaterial3D).duplicate() if mats != null else (m as StandardMaterial3D)
				if mats != null and key == "spread12" and sm.metallic <= 0.35:
					# postarzony ciemny orzech na kolbie i łożu zamiast jasnego drewna z modelu
					sm.albedo_color = sm.albedo_color * Color(0.64, 0.52, 0.40, 1.0)
					sm.roughness = clampf(sm.roughness, 0.56, 0.80)
				# drewno i guma z weapon_parts_pose.gd (bez tekstur) zostają niemetaliczne
				sm.metallic = 1.0 if sm.metallic > 0.35 or (key != "spread12" and sm.metallic_texture != null) else sm.metallic
				sm.metallic_specular = 0.5
				if sm.emission_enabled:
					sm.emission_energy_multiplier = 1.8
				if mats != null:
					mi.set_surface_override_material(i, sm)
					mats.append([sm, sm.roughness, sm.albedo_color, sm.metallic])

## Dane broni z `gun_<klucz>.json` w układzie Godota (x wzdłuż lufy, y w górę, z ku prawej stronie postaci), raz na sesję: rear = początek układu modelu,
## grip = środek chwytu (dłoń tylna), hold = spód łoża (dłoń przednia; hold_v = chwyt przedni pionowy), fore = stary punkt dłoni przedniej, muzzle = wylot.
## Dane broni z częściami `ids`: jak gun_info, ale wylot z założonej lufy i tłumika (GunModel.muzzle).
static func info_with(key: String, ids: Array) -> Dictionary:
	var o := gun_info(key)
	if ids.is_empty():
		return o
	o = o.duplicate()
	o["muzzle"] = GunModel.muzzle(o["muzzle"], ids)
	for id: String in ids:
		if LONG_GRIP.has(id):                                     # część zmienia łoże pod lewą dłonią
			o["forend"] = id
	return o

static func gun_info(key: String) -> Dictionary:
	if _gun_infos.has(key):
		return _gun_infos[key]
	var o := {"key": key, "forend": key, "rear": Vector3.ZERO, "fore": Vector3(0.4, 0.03, 0.0), "muzzle": Vector3(0.9, 0.08, 0.0), "hands": 2, "length": 1.2, "hold_v": false}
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

## Miejsce stawu barkowego i kąt obojczyka (rad) przy dłoni w `target`; `follow_w` 0..1 — pistolet oburącz. Bark idzie za dłonią tylko trochę,
## a gdy ręka się prostuje, dokłada tyle, żeby jej wyprost rósł łagodnie od ARM_STRETCH.x i nie przekroczył ARM_STRETCH.y.
func _grip_shoulder(side: String, target: Vector3, follow_w: float) -> Array:
	var start := _gp(_b[side + "Arm"]).origin
	var clavicle: int = _b[side + "Shoulder"]
	if clavicle < 0:
		return [start, 0.0]
	var c := _gp(clavicle).origin
	var cur := start - c
	var to := target - c
	var axis := cur.cross(to)
	var arm := cur.length()
	var far := to.length()
	if arm < 0.001 or far < 0.001 or axis.length() < 0.0001:
		return [start, 0.0]
	var full := cur.angle_to(to)
	var ease := CLAVICLE_FREE.lerp(CLAVICLE_PISTOL, follow_w)
	if not _mc.is_empty():
		ease = ease.lerp(CLAVICLE_SWING, smoothstep(0.0, 0.12, swing_t) * (1.0 - smoothstep(0.80, 1.0, swing_t)))
	var free := minf(full * ease.x, deg_to_rad(ease.y))
	if side == "Right":
		free *= 1.0 - _seat_w
	var ang := free
	var reach: float = float(_arm_len[side][0]) + float(_arm_len[side][1])
	var stretch := sqrt(maxf(arm * arm + far * far - 2.0 * arm * far * cos(full - free), 0.0)) / reach
	if stretch > ARM_STRETCH.x:
		var room := ARM_STRETCH.y - ARM_STRETCH.x
		var soft := reach * (ARM_STRETCH.y - room * exp((ARM_STRETCH.x - stretch) / room))
		ang = minf(full - acos(clampf((arm * arm + far * far - soft * soft) / (2.0 * arm * far), -1.0, 1.0)), deg_to_rad(CLAVICLE_MAX))
	# wygładzenie przy celu blisko stawu albo prawie naprzeciw obojczyka (np. kucanie ze srut8, dot≈-0,99): bez niego `cur.cross(to)` obraca się o 180° między klatkami
	ang *= smoothstep(0.03, 0.08, far) * smoothstep(-0.98, -0.78, cos(full))
	if ang > 0.0001:
		start = c + Basis(axis.normalized(), ang) * cur
	return [start, ang]

func _grip_arm(side: String, hand: Transform3D, pole: Vector3, follow_w := 0.0) -> void:
	var shoulder := _grip_shoulder(side, hand.origin, follow_w)
	_reach_clavicle(side, hand.origin, shoulder[1])
	_arm_ik(side, hand.origin, _grip_pole(side, hand, pole))

func _grip_pole(side: String, hand: Transform3D, pole: Vector3) -> Vector3:
	var out := pole.normalized()
	if _pole_free < 1.0:
		out = _wrist_pole(side, hand, pole).normalized().lerp(out, _pole_free)
	_elbow_dir[side] = out                                        # `_wrist_pole` przejmuje łokieć tam, gdzie zostawiło go dobycie
	return out

## Kierunek łokcia przy dłoni na broni: jedna ciągła funkcja kosztu po kącie obrotu łokcia wokół linii bark–dłoń. Koszt rośnie, gdy nadgarstek
## zgina się ponad `limit`, łokieć wchodzi w żebra albo ponad bark i gdy odchodzi od podanego `pole`. Wszystkie składniki są liniowe
## w (cos, sin) kąta, więc jedna próbka to kilka mnożeń. Poprzednia klatka daje oś pomiaru kąta, a łokieć porusza się najwyżej z ELBOW_SPEED:
## wcześniejszy dobór z progów potrafił w jednej klatce biegu przerzucić go o 0,45 m (dłoń w poprzek ciała, kierunek „na zewnątrz” z reszty rzutu).
func _wrist_pole(side: String, hand: Transform3D, pole: Vector3) -> Vector3:
	var s := _gp(_b[side + "Arm"]).origin
	var la: float = _arm_len[side][0]
	var lb: float = _arm_len[side][1]
	var d := hand.origin - s
	var dist := clampf(d.length(), absf(la - lb) + 0.001, (la + lb) * 0.999)
	var dn := d.normalized()
	var x := (la * la - lb * lb + dist * dist) / (2.0 * dist)
	var h := sqrt(maxf(la * la - x * x, 0.0))
	var want := pole.normalized()
	var fresh := not _elbow_dir.has(side) or _pose_dt <= 0.0 or _pose_dt >= 0.1
	var u: Vector3 = want if fresh else _elbow_dir[side]
	u -= dn * u.dot(dn)
	if u.length() < 0.05:                                         # łokieć z poprzedniej klatki wypada na linii bark–dłoń: bez pamięci
		fresh = true
		u = want - dn * want.dot(dn)
		if u.length() < 0.05:
			u = Vector3.DOWN - dn * Vector3.DOWN.dot(dn)
	u = u.normalized()
	var v := dn.cross(u)
	var forward := (hand.basis * (_hand[side]["fix"] as Basis).inverse()).x.normalized()
	var out_sgn := 1.0 if side == "Right" else -1.0
	var sp2z := _gp(_b["Spine2"]).origin.z
	# nadgarstek: cosinus kąta między przedramieniem a palcami. Przy celowaniu poziomym do ~54°, stromo do 65° (łokieć nie cofa się za głowę)
	var cos_lim := cos(deg_to_rad(lerpf(54.0, 65.0, smoothstep(0.10, 0.58, absf(forward.y)))))
	var w0 := (dist - x) * dn.dot(forward) / lb
	var wu := -h * u.dot(forward) / lb
	var wv := -h * v.dot(forward) / lb
	# żebra i kamizelka: łokieć na zewnątrz od osi tułowia; celując stromo w górę idzie swobodnie
	var rib_w := 1.0 - smoothstep(0.30, 0.65, forward.y)
	var min_out := maxf(0.155, maxf(0.12, (s.z - sp2z) * out_sgn) * 0.96) if side == "Right" else 0.072
	var c0 := min_out - (s.z + dn.z * x - sp2z) * out_sgn
	var cu := -h * u.z * out_sgn
	var cv := -h * v.z * out_sgn
	# wysokość: łokieć pod barkiem, chyba że sama dłoń jest wyżej; w przeładowaniu wyraźnie niżej
	var top := 1.3 * maxf(d.y - 0.06, 0.0) - ((0.075 if side == "Right" else 0.065) if reload_t >= 0.0 else 0.05)
	var y0 := dn.y * x - top
	var yu := h * u.y
	var yv := h * v.y
	var bu := u.dot(want)
	var bv := v.dot(want)
	var keep := 0.0 if fresh else ELBOW_KEEP
	# 8 próbek po całym okręgu, potem 5 zawężeń po obu stronach najlepszej i parabola przez ostatnią trójkę (jedna pętla: wywołanie lambdy
	# kosztuje więcej niż sama próbka)
	var best := 0.0
	var low := INF
	var step := TAU / 16.0
	var mid := 0.0
	var below := 0.0
	var side_cost := Vector2.ZERO                                 # koszt po obu stronach (ćwierć obrotu): wybór drogi, gdy cel jest naprzeciwko
	for i in 20:
		if i >= 8 and i % 2 == 0:
			mid = best
		var a := TAU / 8.0 * i if i < 8 else (mid - step if i % 2 == 0 else mid + step)
		var c := cos(a)
		var n := sin(a)
		var bend := w0 + wu * c + wv * n
		var wr := maxf(cos_lim - bend, 0.0)
		var far := maxf(ELBOW_WRIST_HARD - bend, 0.0)
		var rib := maxf(c0 + cu * c + cv * n, 0.0)
		var hi := maxf(y0 + yu * c + yv * n, 0.0)
		var e := 4.0 * wr * wr + 30.0 * far * far + 200.0 * rib_w * rib * rib + 400.0 * hi * hi + 0.7 * (1.0 - bu * c - bv * n) + keep * (1.0 - c)
		if i < 8:
			if e < low:
				low = e
				best = a
			if i == 2:
				side_cost.x = e
			elif i == 6:
				side_cost.y = e
		elif i % 2 == 0:
			below = e
		elif i < 18:
			if below < low and below <= e:
				low = below
				best = mid - step
			elif e < low:
				low = e
				best = mid + step
			if i < 17:
				step *= 0.5
		else:
			var bow := below + e - 2.0 * low
			if bow > 1e-9:
				best += clampf(0.5 * (below - e) / bow, -1.0, 1.0) * step
	best = wrapf(best, -PI, PI)
	if not fresh:
		var lim := ELBOW_SPEED * _pose_dt / maxf(h, 0.01)
		if absf(best) > lim:
			if absf(best) > 2.0:                                      # prawie naprzeciwko: krótsza strona nie znaczy nic, więc ta tańsza po drodze
				best = lim if side_cost.x < side_cost.y else -lim
			else:
				best = clampf(best, -lim, lim)
	var out := u * cos(best) + v * sin(best)
	_elbow_dir[side] = out
	return out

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
## `span` (°) — zakres skrętu dłoni względem przedramienia szerszy albo przesunięty wobec ±180 (chwyt kuszy BOW_TWIST, broń biała MELEE_TWIST).
func _set_hand(side: String, gb: Basis, w := 1.0, share := 0.55, span := Vector2.ZERO) -> void:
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
	if span != Vector2.ZERO:                                      # przy ±180° przedramię przerzucałoby się o 120°: skręt idzie dalej w tę samą stronę co w poprzedniej klatce
		var mid := deg_to_rad(span.x + span.y) * 0.5
		var last: float = _hand_twist.get(side, mid)
		tw = last + wrapf(tw - last, -PI, PI)
		if tw < deg_to_rad(span.x) or tw > deg_to_rad(span.y):
			tw = mid + wrapf(tw - mid, -PI, PI)
		_hand_twist[side] = tw
		var over := tw - clampf(tw, -PI, PI)                      # trzy odcinki ręki po 60° nie dają więcej: dłoń nie dokręca reszty
		gb = Basis(axis, -over) * gb
		tw -= over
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

## Obojczyk obraca się ku celowi dłoni o `ang` (rad, z `_grip_shoulder`). Wołać przed IK ręki.
func _reach_clavicle(side: String, target: Vector3, ang: float) -> void:
	var c: int = _b[side + "Shoulder"]
	if c < 0 or ang <= 0.0001:
		return
	var o := _gp(c).origin
	var axis := (_gp(_b[side + "Arm"]).origin - o).cross(target - o)
	if axis.length() > 0.0001:
		_rot_world(c, axis.normalized(), ang)

## Układ anatomiczny dłoni z siatki i kości palców modelu: zbiera wierzchołki całej dłoni WRAZ Z PALCAMI (`Hand` + 15 kości `Hand*1..3`,
## dzięki czemu długość dłoni `len` nie jest ucięta do śródręcza!). Gdy szkielet ma kości palców Mixamo, kierunek śródręcza `fwd` i płaszczyznę
## grzbietu `back` wyznacza anatomiczny trójkąt kości `(Hand → Middle1, Index1 − Pinky1)` bez przechyłu od kciuka (zero „połamanych nadgarstków”).
static func hands_of(sk: Skeleton3D, scene: Node, read := {}) -> Dictionary:
	var out := {}
	for side in ["Left", "Right"]:
		var rest := sk.get_bone_global_rest(sk.find_bone(PRE + side + "Hand"))
		var wrist := rest.origin
		var pts := PackedVector3Array()
		var hand_prefix: String = PRE + String(side) + "Hand"
		for n in scene.find_children("*", "MeshInstance3D"):        # bez kopii do normalnych i cienia: powstają w kodzie i nie mają właściciela
			var mi := n as MeshInstance3D
			var hand_binds := _hand_binds(sk, mi, hand_prefix)
			if hand_binds.is_empty():
				continue
			var xf := _xf_under(sk, scene).affine_inverse() * _xf_under(mi, scene)
			for si in mi.mesh.get_surface_count():
				var arr := _surface_of(mi.mesh, si, read)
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
		var fwd := (wrist - sk.get_bone_global_rest(sk.find_bone(PRE + side + "ForeArm")).origin).normalized()      # zapas: dłoń jako przedłużenie przedramienia
		var back := Vector3.UP
		var length := 0.18
		var thick := 0.03
		var i_m1 := sk.find_bone(hand_prefix + "Middle1")
		var i_i1 := sk.find_bone(hand_prefix + "Index1")
		var i_p1 := sk.find_bone(hand_prefix + "Pinky1")
		var has_bone_frame := i_m1 >= 0 and i_i1 >= 0 and i_p1 >= 0
		if has_bone_frame:
			var m1 := sk.get_bone_global_rest(i_m1).origin
			var i1 := sk.get_bone_global_rest(i_i1).origin
			var p1 := sk.get_bone_global_rest(i_p1).origin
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
	return out

## Powiązania skóry siatki `mi` z kośćmi dłoni o przedrostku `prefix` (`Hand` i palce): numer → true.
static func _hand_binds(sk: Skeleton3D, mi: MeshInstance3D, prefix: String) -> Dictionary:
	var out := {}
	if mi.skin == null or mi.mesh == null:
		return out
	for j in mi.skin.get_bind_count():
		var bn := String(mi.skin.get_bind_name(j))
		if bn == "":
			var bi := mi.skin.get_bind_bone(j)
			if bi >= 0:
				bn = sk.get_bone_name(bi)
		if bn.begins_with(prefix):
			out[j] = true
	return out

## Tablice powierzchni `s` siatki: z `read` (look_prep.gd odczytał je wcześniej, bo wątek nie może pytać karty graficznej) albo prosto z siatki.
static func _surface_of(mesh: Mesh, s: int, read: Dictionary) -> Array:
	return read[mesh][s] if read.has(mesh) else mesh.surface_get_arrays(s)

## Pomiary stroju z siatek i spoczynku kości (`measure`), wspólne dla wszystkich postaci w tym stroju. W trakcie gry liczy je w tle look_prep.gd,
## zanim strój wejdzie na postać: robione na miejscu, w klatce założenia, zatrzymywały obraz na ok. 150 ms. Nowy pomiar dopisz tutaj, nie
## do osobnej pamięci, inaczej ten przestój wróci.
const FITS := ["hands", "braid", "seat", "wall", "holster", "lantern", "hull"]
static var _fits := {}                       ## postać → {nazwa z FITS → wynik `measure`}

## Pamięci stroju, które zwykle napełnia plik obok modelu (model_data.gd). Nową pamięć „raz na strój” dopisz tutaj.
static func skin_caches() -> Dictionary:
	return {"fits": _fits, "strides": _strides, "gaits": _gait_ev}

## Pomiary, klipy i kroki stroju `char_name` z pliku; `scene`, `sk` — świeży egzemplarz modelu po `pin_stray_roots`. Czego w pliku nie ma,
## policzy `_fit`, `_stride_of` albo look_prep.gd.
static func prime_look(char_name: String, scene: Node, sk: Skeleton3D) -> void:
	ModelData.prime(look_path(char_name), "player", scene, sk, {"pack": PACK_FIT.get(char_name)}, ["player"], skin_caches())

## Pomiar `what` stroju tej postaci; brakujący (model bez pliku z pomiarami, testy) powstaje na miejscu.
func _fit(what: String) -> Variant:
	var mine: Dictionary = _fits.get_or_add(_char_name, {})
	if not mine.has(what):
		mine[what] = measure(what, _sk, _char_node, _char_name)
	return mine[what]

## Jeden pomiar z FITS dla modelu `scene` stroju `char_name`. Z tablicami siatek w `read` (siatka → tablice powierzchni) nie pyta o nic karty
## graficznej ani pamięci wspólnych, więc może iść w wątku; wynik odkłada `keep_fits`.
static func measure(what: String, sk: Skeleton3D, scene: Node, char_name: String, read := {}) -> Variant:
	var size: Dictionary = PACK_FIT.get(char_name, PACK_FIT["male_scav"])
	match what:
		"hands":
			return hands_of(sk, scene, read)
		"braid":
			return braid_cloths_of(sk, read) if BRAID_FIT.has(char_name) else []
		"seat":
			return _cloth_points(sk, ["outfit"], SEAT_AREA, Vector3.LEFT, SEAT_GRAIN, read)
		"wall":
			return _pack_wall(sk, read)
		"holster":
			return _outfit_pins(sk, _strap_points(sk, size), read)
		"lantern":
			return _outfit_pins(sk, [Vector2(LANTERN_X, float(size["belt_y"]))], read)
		"hull":
			return _rag_hull_of(sk, scene, read)
	return null

## Siatki modelu `scene`, z których powstają pomiary z FITS.
static func measured_meshes(scene: Node) -> Array:
	return scene.find_children("*", "MeshInstance3D").map(func(mi: MeshInstance3D) -> Mesh: return mi.mesh)

## Wszystko, co postać mierzy raz na strój, jest już w pamięci: FITS, klipy i kroki.
static func is_measured(char_name: String) -> bool:
	return missing_fits(char_name).is_empty() and CharClips.is_built(char_name) and missing_gaits(char_name).is_empty()

static func missing_fits(char_name: String) -> Array:
	return FITS.filter(func(what: String) -> bool: return not (_fits.get(char_name, {}) as Dictionary).has(what))

## Odkłada gotowe pomiary. Te, które już są, zostają: postać w tym stroju z nich korzysta.
static func keep_fits(char_name: String, made: Dictionary) -> void:
	(_fits.get_or_add(char_name, {}) as Dictionary).merge(made)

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
					var along := (g.basis.orthonormalized().inverse() * dir.cross(fwd).normalized()).normalized()      # przywodzi człon ku kierunkowi palców
					list.append([i, _sk.get_bone_rest(i).basis.get_rotation_quaternion(), axb, seg, f == "Thumb", f == "Index", fi, along])
					prev = i
		_fing[side] = list
		_fing_held.erase(side)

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
		var grip := [k, firearm, _gun_key, _thumb_out, reload_t >= 0.0]
		var held: Dictionary = _fing_held.get(side, {})
		if not held.is_empty() and held["grip"] == grip:             # ten sam chwyt co klatkę temu: te same obroty
			var turns: Array = held["turns"]
			for i in turns.size():
				_sk.set_bone_pose_rotation(int(_fing[side][i][0]), turns[i])
			continue
		var fresh := []
		_fing_held[side] = {"grip": grip, "turns": fresh}
		for e in _fing[side]:
			var seg_i: int = int(e[3]) - 1
			var fi: int = int(e[6])
			var deg: float
			if firearm and side == "Right" and bool(e[5]) and k > 0.85:
				deg = float(TRIGGER_DEG[seg_i])
			else:
				deg = (THUMB_CURL if bool(e[4]) else FINGER_CURL)[seg_i] * float(CASCADE[fi][seg_i])
				if _gun_key == "p64" and side == "Right" and not bool(e[4]) and not bool(e[5]) and k > 0.85:
					deg *= 1.14  # ciasne domknięcie palców środkowego/serdecznego/małego na wąskiej rękojeści P-64
			var rest: Quaternion = e[1]
			if side == "Right" and bool(e[4]) and seg_i == 0 and THUMB_ALONG.has(_gun_key):
				rest *= Quaternion(e[7] as Vector3, deg_to_rad(float(THUMB_ALONG[_gun_key])) * smoothstep(0.7, 1.0, k))
			if side == "Left" and bool(e[4]):
				deg *= 1.0 - _thumb_out
				if seg_i == 0:
					rest *= Quaternion(e[7] as Vector3, deg_to_rad(-THUMB_OUT * _thumb_out))
			var turn := rest * Quaternion(e[2] as Vector3, deg_to_rad(deg) * (k * 0.52 if side == "Right" and bool(e[5]) and reload_t >= 0.0 else k))
			fresh.append(turn)
			_sk.set_bone_pose_rotation(int(e[0]), turn)

var _fing_held := {}                      ## strona → {grip: od czego zależy zgięcie, turns: obroty kości palców}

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
		# P-64: lewa dłoń obejmuje palce prawej wysoko na chwycie
		var point := (info["grip"] as Vector3) + Vector3(0.014, float(wp.get("grip_dy", 0.0)) - 0.002, 0.0)
		return _hand_target("Left", gx, point, _wrist_dir(wp), Vector3.FORWARD, 0.018)
	if bool(info.get("hold_v", false)):
		return _hand_target("Left", gx, info["hold"], _wrist_dir(wp), Vector3.FORWARD, GRIP_HALF)
	# łoże: dłoń przed magazynkiem, bębnem i pakietem ogniw. Klucz z danych broni, a nie z broni w dłoniach — `aim_points` pyta też o inne.
	match String(info.get("key", "")):
		"widmo1":
			return _hand_target("Left", gx, Vector3(0.385, 0.092, 0.0), Vector3(0.40, 0.22, 0.89).normalized(), Vector3.DOWN, 0.0)
		"spread12":
			return _hand_target("Left", gx, Vector3(0.335, 0.114, 0.0), Vector3(0.30, 0.42, 0.86).normalized(), Vector3.DOWN, 0.0)
		"srut8":                                                  # tylna połowa pompki
			return _hand_target("Left", gx, Vector3(0.395, 0.073, 0.0), Vector3(0.58, 0.22, 0.78).normalized(), Vector3.DOWN, 0.0)
		"m83", "sokol6":
			return _hand_target("Left", gx, Vector3(0.305, 0.116, 0.0), Vector3(0.12, 0.44, 0.89).normalized(), Vector3.DOWN, 0.0)
	return _hand_target("Left", gx, info["hold"], Vector3(0.42, 0.22, 0.88), Vector3.DOWN, 0.0)

## Początek układu broni dla barków sr / sl: na promieniu `radial` od prawego barku wzdłuż kierunku `hd`, opuszczony o `perp`; broń trzymana oburącz jest
## wsuwana ku ciału, dopóki dłoń przednia nie sięga swojego chwytu. Wspólne dla pozy (barki z animacji) i punktów celowania rozgrywki (barki nominalne).
## cam: strona kamery (+1 / −1, `_cam_c`) — celując w dół broń wysuwa się ku niej, żeby nie schować się za tułowiem.
func _gun_origin(sr: Vector3, sl: Vector3, hd: float, gun_b: Basis, radial: float, perp: float, info: Dictionary, wp: Dictionary, two: bool, cam := 1.0) -> Vector3:
	var reach_l: float = (float(_arm_len["Left"][0]) + float(_arm_len["Left"][1])) * 0.97
	var is_mag := String(wp.get("reload", "")) == "mag"
	var is_fem := _char_name.begins_with("female")
	var is_haz := _char_name.ends_with("hazmat")
	if bool(wp.get("shoulder", false)):
		# Q6: w poziomym celowaniu karabinkiem (`mag`) kolba leży wyżej w dołku barku, bliżej policzka, ale najwyżej 8 cm od stawu
		# (test_proportions.gd); przy stromym celowaniu wraca do SHOULDER_PERP / SHOULDER_POCKET
		var horiz := 1.0 - smoothstep(0.18, 0.58, absf(sin(hd)))
		var pocket_h := 0.068 if is_haz else (0.044 if is_fem else 0.048)
		var pocket := lerpf(SHOULDER_POCKET, pocket_h, horiz) if is_mag else SHOULDER_POCKET
		radial = maxf(radial, -float(info.get("butt", (info["muzzle"] as Vector3).x - float(info["length"]))) + pocket)
		var perp_steep := SHOULDER_PERP - (0.010 if is_fem else 0.0)
		if is_mag:
			var perp_h := 0.054 if is_haz else (0.022 if is_fem else 0.042)
			perp = lerpf(perp_steep, perp_h, horiz)
		else:
			perp = perp_steep
	var side_z := float(wp.get("side", -0.13))
	if bool(wp.get("shoulder", false)):
		# Węższe kobiece barki: kolba bliżej osi ciała (−0,086 m, mężczyźni −0,116 m)
		if is_mag:
			side_z = -0.086 if is_fem else -0.116
		# gładkie zejście kolby ku osi ciała przy stromym celowaniu w górę lub w dół (bez skoku łokcia między klatkami)
		side_z = lerpf(side_z, -0.13, smoothstep(0.18, 0.80, absf(sin(hd))))
	# celowanie w dół: broń wysuwa się ku kamerze, żeby nie chować się za tułowiem (z=+ to bliższa strona)
	# celowanie w górę: broń odsuwa się od barku, żeby ręce nie zasłaniały twarzy
	var at := func(rad: float) -> Vector3:
		return sr + Vector3(cos(hd), sin(hd), 0.0) * (rad + UP_REACH * maxf(0.0, sin(hd))) - Vector3(-sin(hd), cos(hd), 0.0) * perp \
				+ Vector3(0.0, 0.0, side_z + 0.28 * maxf(0.0, -sin(hd)))
	# broń z długim łożem: brakujące centymetry daje obojczyk, więc kolba zostaje w dołku barkowym także przy krótszych rękach
	var far := 1.06 if String(info.get("key", "")) in FAR_HOLD else 1.0
	var fits := func(rad: float) -> bool:
		var gx := Transform3D(gun_b, at.call(rad))
		var reach: Vector3
		if String(wp.get("reload", "")) == "pistol":
			# Zachowujemy dotychczasowy punkt zasięgu broni: zmiana wizualnego chwytu nie przesuwa toru pocisku
			# ani nie wysuwa pistoletu poza zasięg prawej ręki.
			reach = _hand_target("Left", gx, (info["grip"] as Vector3) + Vector3(-0.01, -0.105, 0.0), Vector3(0.42, 0.22, 0.88), Vector3.DOWN, 0.0).origin
		else:
			reach = _left_hold(gx, info, wp).origin
		return reach.distance_to(sl) <= reach_l * far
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

## Barki (prawy, lewy) i biodra w pozie nominalnej: sama postawa (stoi / kuca), pochylenie od broni i celowanie tułowiem — bez kroku, kołysania, odrzutu,
## trafień i lądowań. Te same obroty co w `_pose_body`, policzone na punktach postawy (`_stance_pts`).
## cam: znak zwrotu tułowia ku kamerze (`_cam_c`); rozgrywka liczy zawsze z +1. Wynik jest wspólny (`_nominal`) — nie zmieniaj go w miejscu.
func _nominal_shoulders(theta: float, crouching: bool, wp: Dictionary, cam := 1.0) -> Array:
	var key := [theta, crouching, wp.get("lean", 0.0), cam]
	var known: Variant = _nominal.get(key)
	if known != null:
		return known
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
	var out := [p[3], p[4], h - Vector3(0.0, drop, 0.0)]
	if _stance.has(crouching):
		if _nominal.size() >= 12:
			_nominal.clear()
		_nominal[key] = out
	return out

## `_nominal_shoulders` w przejściu między postojem (`low` 0) a kucaniem (1).
func _nominal_mix(theta: float, low: float, wp: Dictionary, cam := 1.0) -> Array:
	var out := _nominal_shoulders(theta, false, wp, cam).duplicate()
	if low > 0.001:
		var kneel := _nominal_shoulders(theta, true, wp, cam)
		for k in 3:
			out[k] = (out[k] as Vector3).lerp(kneel[k], low)
	return out

## Stopka kolby w układzie broni (m wzdłuż lufy).
func _butt_x() -> float:
	return float(_gun_info.get("butt", (_gun_info["muzzle"] as Vector3).x - float(_gun_info["length"])))

## Punkty celowania dla ROZGRYWKI: [chwyt, wylot lufy] w pikselach świata względem stóp, dla kierunku celowania `aim` (y w dół), strony `side` (±1),
## postawy i broni `gun_key`. Liczone z pozy nominalnej, więc nie zależą od klatki animacji: bieg, odrzut, trafienie, przeładowanie ani obrót modelu
## nie przesuwają toru pocisków, a każdy peer dostaje ten sam wynik dla tego samego stanu. Strona jest od razu docelowa — obrót modelu
## (TURN_TIME) jest samym widokiem. Do efektów (błysk, wiązka) służą `muzzle_px` / `grip_px`.
func aim_points(aim: Vector2, side: float, crouching: bool, gun_key: String, fit := 0) -> Array:
	var asked := [aim, side, crouching, gun_key, fit]
	if not _aim_asked.is_empty() and _aim_asked == asked:
		return _aim_known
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
	var out := [_to_px_side(rear, fl), _to_px_side(Transform3D(gun_b, rear) * (info["muzzle"] as Vector3), fl)]
	if _stance.has(crouching):                                    # jak `_nominal`: dopóki postawa nie jest zmierzona, wynik jest tymczasowy
		_aim_asked = asked
		_aim_known = out
	return out

var _aim_asked := []                      ## ostatnie pytanie do `aim_points` i odpowiedź: celownik i lufa pytają o to samo w każdej klatce
var _aim_known := []

# ---------------------------------------------------------------- klatka

## Strzał broni postaci (weapon_view `_on_shot`, przed klatką widoku): w najbliższym `update` obrót modelu przy zwrocie kończy się od razu,
## żeby błysk i smuga z widocznej lufy (`muzzle_px`) wyszły tam, skąd leci pocisk (z pozy nominalnej po stronie patrzenia).
func shot_fired() -> void:
	_snap_turn = true
	# strzał od razu kończy nakładki, które odciągają broń od linii celowania: błysk pierwszej klatki wychodzi z wylotu
	_shot_age = 0.0
	_fire_hold = 1.0
	_scan_w = 0.0
	_scream_w = 0.0
	place_t = -1.0
	throw_t = -1.0
	_throw_w = 0.0
	_place_w = 0.0
	_acc_turn_t = -1.0                                            # A4: wybieg tułowia po zwrocie nie odciąga broni od linii strzału
	_acc_turning = false

## Wagi nakładek akcji na tę klatkę. Przeskok czasu (podgląd, test) ustawia je od razu.
func _layer_step(delta: float) -> void:
	var step := delta / LAYER_TIME if delta < 0.1 and _posed else 1.0
	_shot_age = minf(_shot_age + delta, fire_t if fire_t >= 0.0 else INF)
	_fire_hold = 1.0 - smoothstep(0.10, 0.40, _shot_age)
	var still := reload_t < 0.0 and swing_t < 0.0 and throw_t < 0.0 and place_t < 0.0
	var one_hand := _gun_key == "p64" or _gun_key == "maczeta"
	var scan := scan_on and still and one_hand and _armed_now and cycle_t < 0.0 and draw_t < 0.0 and _shot_age > SCAN_REST and _clip_arms < 0.2 and _down < 0.01
	_scan_w = move_toward(_scan_w, 1.0 if scan else 0.0, step * 0.7)
	_scream_w = move_toward(_scream_w, smoothstep(0.2, 0.5, scream_t) if still and _shot_age > 0.4 else 0.0, step)
	_scream_body = move_toward(_scream_body, clampf(scream_t, 0.0, 1.0), step)
	_stun_s = move_toward(_stun_s, clampf(stun_w, 0.0, 1.0), step)
	_stun_a = move_toward(_stun_a, clampf(stun_w, 0.0, 1.0) if still else 0.0, step)
	_limp_a = move_toward(_limp_a, _limp_run() if still else 0.0, step)
	var up := 1.0 - _clip_down
	var place := smoothstep(0.0, 0.12, place_t) * (1.0 - smoothstep(0.78, 1.0, place_t)) if place_t >= 0.0 else 0.0
	_place_w = move_toward(_place_w, place * up, step)
	_place_u = place_t if place_t >= 0.0 else _place_u
	var throw := smoothstep(0.0, 0.14, throw_t) * (1.0 - smoothstep(0.76, 1.0, throw_t)) if throw_t >= 0.0 and place_t < 0.0 else 0.0
	_throw_w = move_toward(_throw_w, throw * up, step * 3.0)
	_throw_u = throw_t if throw_t >= 0.0 else _throw_u
	if reload_t >= 0.0 and _rl_was >= 0.0 and reload_t > _rl_was and delta > 0.0 and delta < 0.1:
		_rl_ramp = clampf(0.07 * (reload_t - _rl_was) / delta, 0.04, 0.16)
	_rl_was = reload_t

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
	if _posed and not _shed.is_empty():                           # nie w klatce założenia
		_drop_shed()
	_shares_set = false                                           # wagi póz zmieni dopiero `_pose_body`
	_time += delta
	_pose_dt = delta
	_armed_now = armed
	_sprite.flip_h = facing < 0.0
	var flip_was := px_flip
	px_flip = -1.0 if _sprite.flip_h else 1.0
	# blokada stopy przy zatrzymaniu (`_plant_foot`): droga postaci w osi szkieletu, dostawianie, zwrot kasuje blokadę
	_land_on = (anim == "idle" or anim == "crouch") and px_flip == flip_was and (_land_on or (_anim_key != anim and (_anim_key == "run" or (land_t >= 0.0 and land_t < 0.35))))
	_anim_key = anim
	_pace_k = move_toward(_pace_k, uphill_k, delta * UPHILL_RATE)
	var pace := speed * _pace_k                    # krok w tempie faktycznego przesuwania; hamowanie i ruszanie z prędkości zadanej
	_v_skel = (-1.0 if back_run else 1.0) * pace / WP_PER_M
	_travel += _v_skel * delta
	# hamowanie: postać jeszcze w stanie kroku, ale zwalnia ku zatrzymaniu (gra hamuje z 95 px/s w ok. 4 klatki) — krok klipu nie nadąża
	_braking = (anim == "run" or anim == "crouch_walk") and speed < _speed_was - 0.1 and speed < PLANT_BRAKE_V
	_accent_motion(delta, anim, speed)
	_ride_lean = move_toward(_ride_lean, ride_lean, RIDE_LEAN_RATE * delta) if delta < 0.1 else ride_lean
	_start_stop_motion(delta, anim, speed)
	_speed_was = speed
	for side in _plant_u:
		if px_flip != flip_was or delta >= 0.1:
			_toe[side] = {}
			_latch[side] = {}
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
		_grip_turn_t = 0.0                                        # głębokość chwytu też od razu docelowa: z limitem brakujący zasięg zabierałby lufę z linii pocisku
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
		_grip_turn_t = 0.25
	elif _acc_turning:
		_acc_turning = false
		_acc_turn_t = 0.0                                         # A4: obrót modelu skończony — tułów biegnie dalej i wraca
	elif _acc_turn_t >= 0.0:
		_acc_turn_t += delta
		if _acc_turn_t >= ACC_TURN_T:
			_acc_turn_t = -1.0
	if absf(_face - px_flip) <= 0.001 and _grip_turn_t > 0.0:
		_grip_turn_t = maxf(0.0, _grip_turn_t - delta)
	_cam_c = sin(PI * 0.5 * _face)
	model_yaw = (PI * 0.5 - PI * 0.5 * _cam_c) if is_finite(drag_turn) else (-PI * 0.5 + PI * 0.5 * _cam_c)
	# strzał albo cios zaraz po odejściu od stanowiska lub od dźwigni kończy przejście od razu: broń jest w dłoniach, na linii pocisku
	var snap := delta >= 0.1 or (armed and (_fire_hold >= 1.0 or swing_t >= 0.0))
	_work_w = work if snap else move_toward(_work_w, work, delta / WORK_TIME)
	var fell := _slung_w > 0.0 and (anim == "down" or _down >= 0.2)     # padł z bronią na plecach: dłonie sięgną po nią, gdy wstanie
	var free := 1.0 if fell or not armed else 0.0
	var free_step := delta / WORK_TIME if _posed and not snap else 1.0
	_free_w = move_toward(_free_w, free, free_step)
	_slung_w = move_toward(_slung_w, free, free_step) if armed or gun_slung else 0.0     # broń, która właśnie legła na stole, znika z postaci od razu
	_calm_w = move_toward(_calm_w, float(waits), free_step)
	var wk := smoothstep(0.0, 1.0, _work_w)
	if wk > 0.0:
		model_yaw += px_flip * WORK_YAW * wk                       # półbokiem do ściany (ku stołowi za płaszczyzną gry)
	_pump_w = move_toward(_pump_w, pump, delta / PUMP_TIME) if delta < 0.1 else pump
	var pw := smoothstep(0.0, 1.0, _pump_w)
	_pump_z_m = move_toward(_pump_z_m, pump_z * pw, delta * 1.2) if delta < 0.1 else pump_z * pw     # drugi pompujący przy rączce: krok w bok
	# opieka nad leżącym: ratownik klęka za nim (w głąb od osi gry) i obraca się półprzodem do kamery, zamiast klękać w ciele kolegi
	_care_w = move_toward(_care_w, 1.0 if anim == "revive" and work_kind in CARE_KINDS else 0.0, delta / CARE_TIME) if delta < 0.1 else _care_w
	var ck := smoothstep(0.0, 1.0, _care_w)
	model_yaw -= px_flip * CARE_YAW * ck
	var care_up := care_limb.origin.is_finite()                  # opatrywany stoi: ratownik klęka przed nim, a nie za leżącym
	var up_to := 1.0 if care_up else 0.0
	_care_up_w = up_to if _care_w < 0.3 or delta >= 0.1 else move_toward(_care_up_w, up_to, delta / CARE_TIME)
	model_yaw += px_flip * CARE_YAW * ck * 1.12 * _care_up_w
	_gen_w = move_toward(_gen_w, 1.0 if anim == "work" and work_kind == "generator" else 0.0, delta / CARE_TIME) if delta < 0.1 else _gen_w
	var gk := smoothstep(0.0, 1.0, _gen_w)
	work_z_m = work_z * wk + _pump_z_m + lerpf(CARE_Z, 0.10, _care_up_w) * ck + GEN_OUT * gk
	var care_x := _care_step() * ck
	work_x_m = move_toward(work_x_m, care_x, delta * 3.2) if delta < 0.1 else care_x
	model_yaw += px_flip * GEN_YAW * gk
	if _sprite.material != null:                              # podgląd w karcie nie ma materiału obrysu
		(_sprite.material as ShaderMaterial).set_shader_parameter("flip_n", _sprite.flip_h)
	_sprite.modulate = tint
	if not _on_screen:
		return                                                    # poza ekranem nic nie rysujemy (viewport wyłączony), pozę nadrobi pierwsza klatka po wejściu
	_sk.reset_bone_poses()
	var theta := _aim_theta(aim)
	_hit_step(minf(delta, 0.1))
	_layer_step(delta)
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
	if _gun_key == "ciegno6":
		bow.step(delta, reload_t, cycle_t, fire_t)
		if bow.brace > 0.0 or fire_t > 0.0:                       # po strzale ręce sięgają na dwóch głębokościach: bez limitu broń przeskakuje między nimi
			_grip_turn_t = 0.25 if bow.brace < 0.9 else 0.0       # wracając z biodra broń od razu ma głębokość, przy której ręce sięgną
	else:
		bow.brace = 0.0
	var weld_on := armed and _down < 0.2 and reload_t < 0.0 and bow.brace <= 0.0 and draw_t < 0.0 and swing_t < 0.0 and throw_t < 0.0 and place_t < 0.0 and _stun_s < 0.25 and _scream_w < 0.25 \
			and bool((WEAPON_POSE.get(_gun_key, {}) as Dictionary).get("shoulder", false))
	_weld_w = move_toward(_weld_w, 1.0 if weld_on else 0.0, delta / 0.15)
	var sighting := weld_on and _shot_age < CHEEK_TIME.y
	_cheek_w = move_toward(_cheek_w, 1.0 if sighting else 0.0, delta / (CHEEK_TIME.x if sighting else CHEEK_TIME.z if weld_on else 0.15))
	_brace_w = move_toward(_brace_w, 1.0 if armed and _gun_key != "maczeta" and _gun_key != "kilof" else 0.0, delta / 0.25)
	_long_w = move_toward(_long_w, 1.0 if armed and _long_gun(_gun_key) else 0.0, delta / 0.25)
	# w lewo tułów zwrócony ku kamerze wystawiał prawy bark z kolbą przed twarz; z celem w górę lewa ręka sięga łoża, a trzonek kilofa mija udo
	# tylko z lewym barkiem z przodu
	_yaw_c = _cam_c * lerpf(1.0, -smoothstep(0.1, 0.55, sin(theta)), _brace_w) if _cam_c < 0.0 else _cam_c
	var body_theta := _reload_pose_theta(theta) if armed and _down < 0.2 else theta
	if not _mc.is_empty():
		body_theta = lerpf(theta, clampf(theta, deg_to_rad(-40.0), deg_to_rad(45.0)), sin(PI * swing_t))
	_pose_body(delta, anim, pace, body_theta)
	if not _posed:
		_posed = true
		_stance.clear()
		_nominal.clear()
		for k in 5:                                               # pomiar kroku klipów od razu (ok. 20 ms raz na model), nie w chwili pierwszego biegu
			_stride_run(k * JOG_MIX_STEP)
		_stride_of("run_back")
		_stride_of("run_limp")
		_stride_of("crouch_walk")
		_stride_of("crouch_back")
	var busy := maxf(_clip_arms, _place_w)
	_gun_away = 0.0 if _act_kind == "cleankit" else smoothstep(0.0, 0.6, busy) * (1.0 - _fire_hold)
	_gun_away = maxf(_gun_away, smoothstep(0.0, 1.0, _slung_w))
	# przy pracy i podkładaniu ręce wychodzą z chwytu broni z wagą nakładki; sam klip klęczenia bierze ręce w całości
	var holding := armed and _down < 0.2 and (_clip_arms < 0.5 or _act_kind != "" or _place_w > 0.0)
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
	if holding:
		_rest_clavicles()
	_curl_was = _curl.duplicate()
	_curl["Left"] = CURL_RELAX
	_curl["Right"] = CURL_RELAX
	_thumb_out = 0.0
	var free_arms := _down < 0.2 and _clip_down < 0.5
	if _throw_w > 0.0 and free_arms:
		_throw_body()
	if holding:
		_pose_arms(_vis_aim)
	else:
		_pose_arms_relaxed(_clip_down < 0.5 and (_clip_arms < 0.5 or _act_kind != "" or _place_w > 0.0))   # z klipem upadku albo klęczenia ręce zostają z klipu
		if _push_w > 0.01:
			_pose_push_hands()
		elif _work_w > 0.01 and work_hand.y > 0.0:
			_pose_work_hands()
		elif _pump_w > 0.01:
			_pose_pump_hands()
	if free_arms:
		if _throw_w > 0.0:
			_throw_arm(theta)
		if _place_w > 0.0:
			_place_arms()
		if _act_w > 0.0:
			_act_arms()
	if delta < 0.1:
		for side in _curl:                                        # palce zaciskają się i puszczają w czasie, a nie w jednej klatce
			_curl[side] = move_toward(float(_curl_was[side]), float(_curl[side]), delta / 0.08)
	_arm_swap(holding, anim, delta)
	_align_knees()
	_knee_clear(delta)
	_rag_apply(anim, delta)
	_align_knees(true)
	_drag_sit_step(delta)
	_apply_fingers()
	_apply_twist()
	_pose_face(delta, theta)
	_pose_accessories()
	_step_gear_bounce(delta)
	var stored := not holding and _gun_away > 0.0                 # na plecach, gdy ręce prowadzi klip (pchanie skrzyni)
	if (holding or stored) and _parts_pose != null:
		_gun.transform = _gun_hold_xf
		var palm: Vector3 = _palm_xf("Left")[1]
		var kind := String((WEAPON_POSE.get(_gun_key, {}) as Dictionary).get("reload", ""))
		var rl := reload_t if _gun_away <= 0.0 else -1.0          # broń odłożona na plecy albo do kabury: części w spoczynku, a nie przy dłoni
		var cy := -1.0 if stored else cycle_t
		var ft := -1.0 if stored else fire_t
		if stored:
			bow.rest(0.0 if bow.rounds == 0 else 1.0)
		bow.hand = _gun.transform.affine_inverse() * (_palm_xf("Right")[1] as Vector3)
		_parts_pose.pose(_gp(_b["LeftHand"]), palm, kind, rl, cy, ft, _gun_info, reload_variant)
		if _act_kind == "cleankit" and _act_w > 0.3:
			_parts_pose.hide_mag()                                # wyjęty magazynek leży obok kolana
		if _parts_pose_n != null:
			_parts_pose_n.pose(_gp(_b["LeftHand"]), palm, kind, rl, cy, ft, _gun_info, reload_variant)
	_sync_skin_space()
	_place_wounds()
	_place_stowed_gun()
	_place_idle_gun(holding)
	_place_back_tool(delta)                                       # po broni w dłoniach: kilof znika z pleców w tej samej klatce, w której pojawia się w rękach
	_step_braid(delta)
	_place_sidearm()
	_place_hand_prop()
	_feet_was = _feet_x
	_feet_x = Vector2(_gp(_b["RightFoot"]).origin.x, _gp(_b["LeftFoot"]).origin.x)     # oś szkieletu: +x = przód (noga prowadząca w skoku)
	# model przesunięty do linii terenu (`ground_m`): wylot i chwyt dla efektów tam, gdzie widać broń; własny podgląd Char3D schodzi z modelem
	var moved := Vector2(ground_x_m, -ground_m) * WP_PER_M
	muzzle_px += moved
	grip_px += moved
	_sprite.position = Vector2(0.0, -CAM_Y * WP_PER_M) + moved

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
		var clip_drop := CharClips.param(a, "drop", 0.0)
		if a == "crouch_walk" and _back_w > 0.001 and CharClips.has("crouch_back"):
			# `crouch_back` ma własny przysiad: nagranie idzie niżej niż `crouch_walk`
			clip_drop = lerpf(clip_drop, CharClips.param("crouch_back", "drop", 0.0), _back_w)
		drop = lerpf(drop, clip_drop, clip)
	return {"lean": lean, "drop": drop, "bob": bob}

## Długość kroku klipu stanu (m na cykl) i środek toru każdej stopy w osi x szkieletu: prędkość stopy w podporze (najniżej, w pasie 2 cm nad 10. percentylem)
## względem bioder przez tempo cyklu — przy tempie = prędkość / długość stopa w podporze stoi na ziemi. Klip grany sam, w pozie spoczynkowej
## modelu, jak w `_stance_pts`; poza szkieletu wraca na miejsce. Raz na model i plik klipu (`_strides`), w instancji kopia w `_stride_c`.
func _stride_of(st: String, jog := -1.0) -> Array:
	var ws := {st: 1.0}
	var name := st
	if jog >= 0.0:                                                # mieszanka sprintu i truchtu: zmieszane klipy mają inny tor stopy niż każdy z osobna
		ws = _jog_mix(jog)
		name = "run~%.2f" % jog
	if _stride_c.has(name):
		return _stride_c[name]
	if _clips == null or not clips_on or not CharClips.enabled or not _posed:
		return []
	for w in ws:
		if not CharClips.has(w):
			return []
	var key := _stride_key(_char_name, ws)
	if not _strides.has(key):
		measure_stride(_sk, _clips, _char_name, ws)
	_stride_c[name] = _strides[key]
	_gait_ev_c[name] = _gait_ev.get(key, {})
	return _stride_c[name]

static func _jog_mix(jog: float) -> Dictionary:
	return {"run": 1.0 - jog, "run_jog": jog} if jog > 0.0 else {"run": 1.0}

static func _stride_key(char_name: String, ws: Dictionary) -> String:
	var key := char_name
	for w in ws:
		key += "|%s=%.2f" % [CharClips.file_key(w), float(ws[w])]
	return key

## Mieszanki klipów (stan → waga), których krok postać mierzy razem z pierwszą pozą, a ten strój jeszcze go nie ma.
static func missing_gaits(char_name: String) -> Array:
	var out := []
	for k in (roundi(1.0 / JOG_MIX_STEP) + 1 if CharClips.has("run_jog") else 1):
		out.append(_jog_mix(k * JOG_MIX_STEP))
	for st in ["run_back", "run_limp", "crouch_walk", "crouch_back"]:
		out.append({st: 1.0})
	return out.filter(func(ws: Dictionary) -> bool:
		return ws.keys().all(func(st: String) -> bool: return CharClips.has(st)) and not _strides.has(_stride_key(char_name, ws)))

## Mierzy krok mieszanki `ws` drzewem klipów `clips` na szkielecie `sk` i odkłada go w `_strides` i `_gait_ev`. Tylko na głównym wątku (węzły
## grafu klipów są wspólne dla wszystkich postaci) i w drzewie sceny (poza nim AnimationTree nie rusza kości i krok wychodzi pusty).
static func measure_stride(sk: Skeleton3D, clips: AnimationTree, char_name: String, ws: Dictionary) -> void:
	var key := _stride_key(char_name, ws)
	var keep: Array = []
	for i in sk.get_bone_count():
		keep.append([sk.get_bone_pose_position(i), sk.get_bone_pose_rotation(i)])
	var tr := {"Left": [], "Right": []}
	for k in STRIDE_SAMPLES:
		sk.reset_bone_poses()
		CharClips.drive(clips, ws, float(k) / STRIDE_SAMPLES, 0.0, {})
		for side in tr:
			(tr[side] as Array).append(sk.get_bone_global_pose(sk.find_bone(PRE + side + "Foot")).origin)
	for i in sk.get_bone_count():
		sk.set_bone_pose_position(i, keep[i][0])
		sk.set_bone_pose_rotation(i, keep[i][1])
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
	_gait_ev[key] = _contact_events(tr, speeds / n if ws.has("run_back") and n > 0 else 0.0)

## Podpora każdej stopy w cyklu klipu kroku (tor stopy z `_stride_of`, próbki co 1/STRIDE_SAMPLES fazy): najdłuższy ciągły odcinek,
## w którym stopa stoi przy podłożu kroku (`stand` > 0: m na cykl, klip grany wstecz — bez chwil, w których but dojeżdża jeszcze do miejsca). Strona → [faza początku, faza końca (po podporze), x stopy na początku, x na końcu] albo {}.
static func _contact_events(tr: Dictionary, stand := 0.0) -> Dictionary:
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
		while best > 3 and stand > 0.0 and absf((pts[(best_a + best - 1) % n] as Vector3).x - (pts[(best_a + best - 2) % n] as Vector3).x) * n < STAND_SPEED * stand:
			best -= 1
		var b := (best_a + best) % n
		out[side] = [float(best_a) / n, float(b) / n, (pts[best_a] as Vector3).x, (pts[b if stand > 0.0 else (b - 1 + n) % n] as Vector3).x]      # wstecz stopa ląduje dokładnie w fazie końca
	return out

## Zdarzenia podpory obecnej mieszanki kroku (`_contact_events`): przeważający stan kroku, w biegu najbliższy pomiar mieszanki truchtu.
func _events_now() -> Dictionary:
	var wr := 0.0
	for st in ["run", "run_jog", "run_back", "run_limp"]:
		wr += float(_clip_ws.get(st, 0.0))
	var wc := float(_clip_ws.get("crouch_walk", 0.0)) + float(_clip_ws.get("crouch_back", 0.0))
	_ev_back = _back_w > 0.5 and CharClips.has("run_back" if wr >= wc else "crouch_back")
	return _events_of(wr < wc, _ev_back)

func _events_of(low: bool, back: bool) -> Dictionary:
	var name := "crouch_back" if back else "crouch_walk"
	if not low:
		if back:
			name = "run_back"
		elif _limp_w() > 0.5 and CharClips.has("run_limp"):
			name = "run_limp"
		elif CharClips.has("run_jog"):
			name = "run~%.2f" % (roundf(clampf(_jog_w, 0.0, 1.0) / JOG_MIX_STEP) * JOG_MIX_STEP)
		else:
			name = "run"
	return _gait_ev_c.get(name, {})

## Faza kroku, który dopiero wchodzi do mieszanki (lądowanie z lotu, zwrot biegu bez obrotu): noga, która teraz niesie ciało, zaczyna go
## w podporze — inaczej klip bywa akurat w fazie lotu i postać po dotknięciu ziemi biegnie nad nią. Po lądowaniu niesie noga z przodu ruchu.
func _step_in(low: bool, back: bool, landed: bool) -> void:
	var ev := _events_of(low, back)
	if ev.is_empty():
		return
	var side := "Left"
	if landed:
		side = "Left" if (float(_foot_tgt["Left"].x) > float(_foot_tgt["Right"].x)) != back else "Right"
	else:
		var l := bool((_ft["Left"] as Dictionary).get("c", false))
		var r := bool((_ft["Right"] as Dictionary).get("c", false))
		if l == r:
			side = "Left" if float(_foot_tgt["Left"].y) < float(_foot_tgt["Right"].y) else "Right"
		elif r:
			side = "Right"
	var e: Array = ev.get(side, [])
	if e.is_empty():
		return
	var span := fposmod(float(e[1]) - float(e[0]), 1.0)
	var k := 0.0
	if not landed:
		# zwrot: chwila podpory, w której stopa klipu jest tam, gdzie teraz stoi
		var a := float(e[3]) if back else float(e[2])
		var b := float(e[2]) if back else float(e[3])
		k = clampf((float(_foot_tgt[side].x) - a) / (b - a), 0.0, 0.6) if absf(b - a) > 0.05 else 0.0
	if back:
		_back_ph = fposmod(0.25 - (float(e[1]) - k * span), 1.0)
	else:
		_phase = fposmod(float(e[0]) + k * span, 1.0) * TAU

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
func _step_rate(delta: float, anim: String, speed: float, eff_back := false) -> float:
	var old := clampf(speed / 95.0, 0.4, 1.4) * 2.0
	var g: Array = GAIT.get(anim, [])
	if g.is_empty():
		return old
	# długość kroku stanu: w biegu tyłem od razu długość kroku `run_back`, żeby przy zwrocie nie było 6-krotnego opóźnienia z mieszanki z `run`
	var sd := _stride_of("run_back") if (anim == "run" and eff_back and CharClips.has("run_back")) else _gait_stride(anim)
	if sd.is_empty() or float(sd[0]) < 0.05:
		_stride_k = move_toward(_stride_k, 1.0, delta * STRIDE_RATE)
		return old
	var stride := float(sd[0])
	var v := speed / WP_PER_M
	var back_low := 1.0 if (anim == "crouch_walk" and eff_back) else 0.0
	var limp_mocap := _limp_w() if (anim == "run" and not eff_back) else 0.0
	var back := GAIT_BACK if eff_back else 1.0
	var steep := 1.0 + STEEP_CADENCE * terrain_steep            # stromy teren (char3d `_terrain_pose`): krótszy krok w szybszym tempie
	var c_hi := float(g[3]) * lerpf(1.0, 1.42, limp_mocap)
	var c := clampf(float(g[0]) + float(g[1]) * v, float(g[2]), c_hi) * back * steep
	var k_min := float(g[4]) * (1.0 - STEEP_STRIDE * terrain_steep)
	var k_max := lerpf(lerpf(float(g[5]), 1.72, limp_mocap), BACK_LOW_STRIDE, back_low)      # utykanie i marsz tyłem w kucaniu mają w nagraniu krótki krok
	var k := clampf(v / maxf(c * stride, 0.001), k_min, k_max)
	c = clampf(v / (stride * k), float(g[2]), c_hi * back * steep)
	var rate := STRIDE_RATE * (16.0 if eff_back != (_back_w > 0.5) or (_back_w > 0.01 and _back_w < 0.99) else 1.0)
	_stride_k = lerpf(_stride_k, k, 1.0 - exp(-rate * delta))
	return c

## Środek toru stopy (x szkieletu) w stanach kroku z wagami klipów tej klatki i ich udział w całej wadze klipów — wokół niego `_pose_legs`
## rozsuwa albo zsuwa krok (`_stride_k`). [środek x, udział].
func _stride_mid(side: String) -> Array:
	var x := 0.0
	var w := 0.0
	var i := 1 if side == "Left" else 2
	var wr := 0.0
	for st in ["run", "run_jog", "run_back", "run_limp"]:
		wr += float(_clip_ws.get(st, 0.0))
	var wc := float(_clip_ws.get("crouch_walk", 0.0)) + float(_clip_ws.get("crouch_back", 0.0))
	for pw in [["run", wr], ["crouch_walk", wc]]:
		if float(pw[1]) <= 0.0:
			continue
		var sd := _gait_stride(String(pw[0]))
		if sd.is_empty():
			continue
		x += float(pw[1]) * float(sd[i])
		w += float(pw[1])
	return [x / w if w > 0.0 else 0.0, w / maxf(_clip_w, 0.0001) if _clip_w > 0.0 else 0.0]

## Udział kulejącego biegu przy ciężkich ranach (1 HP / _damage >= 0.55).
## Udział biegu i marszu w kucaniu w bieżącej pozie.
func _moving_share() -> float:
	var s := _run_shares()
	return s.x + s.y

## Udziały stanów w bieżącej pozie: x bieg, y marsz w kucaniu, z całe kucanie.
func _run_shares() -> Vector3:
	if _shares_set:
		return _shares
	var sum := 0.0
	for n in AW_STATES:
		sum += float(_aw.get(n, 0.0))
	var cw := float(_aw.get("crouch_walk", 0.0))
	return Vector3(float(_aw.get("run", 0.0)), cw, float(_aw.get("crouch", 0.0)) + cw) / maxf(sum, 0.0001)

var _shares := Vector3.ZERO               ## `_run_shares` po ustaleniu wag tej klatki: poza pyta o nie ok. 20 razy
var _shares_set := false

## Utykanie widoczne w kroku (bieg przodem).
func _limp_run() -> float:
	var lw := _limp_w()
	return lw * _run_shares().x * (1.0 - _back_w) if lw > 0.0 else 0.0

## Szarpnięcie linki rozrusznika: 0 = rączka przy silniku, 1 = ramię odciągnięte.
func _yank() -> float:
	var c := fposmod(_time, 1.05) / 1.05
	return smoothstep(0.24, 0.46, c) * (1.0 - smoothstep(0.62, 0.95, c))

func _limp_w() -> float:
	if not CharClips.has("run_limp"):
		return 0.0
	return smoothstep(0.55, 0.78, _damage)

## Długość kroku i środki torów stóp stanu kroku przy obecnych wagach: bieg = mieszanka sprint + trucht (`_jog_w`), utykanie (`_limp_w`) i bieg tyłem (`_back_w`); kucanie = przód + tył.
func _gait_stride(st: String) -> Array:
	if st == "crouch_walk":
		var cf := _stride_of("crouch_walk")
		var cb_w := _back_w if CharClips.has("crouch_back") else 0.0
		if cb_w <= 0.0 or cf.is_empty():
			return cf
		var cb := _stride_of("crouch_back")
		return cf if cb.is_empty() else _lerp_arr(cf, cb, cb_w)
	if st != "run":
		return _stride_of(st)
	var fwd := _stride_run(_jog_w)
	var lw := _limp_w()
	if lw > 0.0 and not fwd.is_empty():
		var lp := _stride_of("run_limp")
		if not lp.is_empty():
			fwd = _lerp_arr(fwd, lp, lw)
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
		if to_plant and w_step > 0.03 and float(_plant_u[side]) < 0.0 and _climb_free() and target.y <= _ankle_y + PLANT_UP and not _latching():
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

## Waga klipu biegu rozdzielona na sprint („run”), trucht („run_jog”), utykanie ciężko rannego („run_limp”) i bieg tyłem („run_back”).
func _split_run(wc: float) -> void:
	var wb := wc * _back_w if CharClips.has("run_back") else 0.0
	var rem := wc - wb
	var wl := rem * _limp_w()
	var rem2 := rem - wl
	var wj := rem2 * _jog_w if CharClips.has("run_jog") else 0.0
	for st in [["run", rem2 - wj], ["run_jog", wj], ["run_limp", wl], ["run_back", wb]]:
		if float(st[1]) > 0.002:
			_clip_ws[st[0]] = float(st[1])

## Waga marszu w kucaniu rozdzielona na chód przodem („crouch_walk”) i tyłem („crouch_back”).
func _split_crouch_walk(wc: float) -> void:
	var wb := wc * _back_w if CharClips.has("crouch_back") else 0.0
	for st in [["crouch_walk", wc - wb], ["crouch_back", wb]]:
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
	var landed := ((key == "run" or key == "crouch_walk") and (_aw_key == "jump" or _aw_key == "fall") or (key == "crouch_walk" and _aw_key == "crouch")) and _moving_share() < 0.05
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
	_shares_set = false
	_shares = _run_shares()
	_shares_set = true
	var pw_pl_w := smoothstep(0.0, 0.14, place_t) * (1.0 - smoothstep(0.86, 1.0, place_t)) if place_t >= 0.0 else 0.0
	_stand_w = float(_aw["idle"]) / maxf(sum, 0.0001) * (1.0 - smoothstep(0.0, 0.12, _down)) * (1.0 - _grab_w) * (1.0 - pw_pl_w) if not _climbing() else 0.0
	var stand_offset := Vector3.ZERO
	var eff_back := back_run and (_face * px_flip >= 0.05)
	var rested := is_zero_approx(_cyc_rate)
	_cyc_rate = 0.0
	if anim == "run" or anim == "crouch_walk":
		if landed:
			_back_w = 1.0 if eff_back else 0.0
			_step_in(anim == "crouch_walk", eff_back, true)
		elif _probe.is_valid() and absf(_face - px_flip) <= 0.001 and ((eff_back and _back_w <= 0.01) or (not eff_back and _back_w >= 0.99)):
			var fresh := anim == "run" and eff_back and rested and _run_shares().x < 0.5      # z postoju od razu cały klip tyłem: klip przodem ciągnął nogi w przeciwną stronę
			_step_in(anim == "crouch_walk", eff_back, false)
			if fresh:
				_back_w = 1.0
		_cyc_rate = (-1.0 if eff_back else 1.0) * _step_rate(delta, anim, speed, eff_back)
		_phase += delta * _cyc_rate * TAU
		if _back_w <= 0.01 and not eff_back and not landed:
			_back_ph = fposmod(_phase / TAU - 0.25, 1.0)
		else:
			_back_ph = fposmod(_back_ph + delta * absf(_cyc_rate), 1.0)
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
	var back_t := 0.04 if absf(_face - px_flip) > 0.001 else RUN_BLEND_TIME
	if anim == "run" or anim == "crouch_walk" or _moving_share() < 0.02:      # po zatrzymaniu krok gaśnie w swoim kierunku: klip przodem nie szarpie nogą
		_back_w = move_toward(_back_w, 1.0 if eff_back else 0.0, delta / back_t)
	if anim == "run":
		var jog_tgt := 1.0 if wade_depth > 0.05 else (1.0 - smoothstep(JOG_SPEED[0], JOG_SPEED[1], speed))
		_jog_w = move_toward(_jog_w, jog_tgt, delta / RUN_BLEND_TIME)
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
				elif n == "crouch_walk":
					_split_crouch_walk(wc)
				else:
					_clip_ws[n] = wc
				_clip_w += wc
				if CharClips.param(n, "arms", 0.0) > 0.0:
					_clip_arms += wc
		if work_kind != "":
			_act_kind = work_kind
		elif _clip_arms < 0.02:
			_act_kind = ""
		_act_w = smoothstep(0.1, 0.9, _clip_arms) if _act_kind != "" else 0.0
		_clip_prog["revive"] = _kneel_t
		_clip_prog["work"] = _work_t
		_clip_prog["_back_ph"] = _back_ph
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
		var pw_pl := _place_w * (1.0 - _moving_share())
		if pw_pl > 0.002 and CharClips.has("place"):
			# podkładanie miny / ładunku: przyklęk na jedno kolano i powrót; w ruchu zostają same ręce
			for st_k in _clip_ws.keys():
				_clip_ws[st_k] = float(_clip_ws[st_k]) * (1.0 - pw_pl)
			_clip_ws["place"] = pw_pl
			_clip_prog["place"] = sin(PI * clampf(_place_u, 0.0, 1.0))
			_clip_w = maxf(_clip_w, pw_pl)
		_clip_arms = maxf(_clip_arms, _place_w)
		if _throw_w > 0.002 and CharClips.has("throw"):
			# rzut nad głową: część górnej połowy klipu, reszta z `_throw_arm` (pełny klip łamał kręgosłup przy wybiegu)
			var tw_cl := _throw_w * (1.0 - smoothstep(0.46, 0.72, _throw_u)) * 0.42
			if tw_cl > 0.002:
				_clip_ws["throw"] = tw_cl
				_clip_prog["throw"] = clampf(_throw_u, 0.0, 1.0)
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
	lean += 7.5 * w_run * _back_w                                     # bieg tyłem: tułów nad środkiem ciężkości
	lean += PUSH_STRAIN_LEAN * _strain_w * float(_aw["push"]) / maxf(sum, 0.0001)     # zaparcie się o stojącą skrzynię
	var lunge := 0.0
	var throw_still := _throw_w * (1.0 - smoothstep(0.05, 0.35, w_run))
	if throw_still > 0.001:
		# rzut z miejsca: wykrok masy w przód i skręt miednicy od zamachu do wypuszczenia
		var th_lunge := smoothstep(0.24, 0.54, _throw_u) * throw_still
		lunge += 0.11 * th_lunge
		lean += 6.0 * th_lunge
		drop += 0.045 * th_lunge
		_rot_world(hips, Vector3.UP, deg_to_rad(lerpf(-22.0, 18.0, smoothstep(0.16, 0.56, _throw_u))) * throw_still)
	if wade_depth > 0.02 and _down < 0.3:
		# brodzenie: cięższy krok, środek ciężkości niżej
		drop += 0.042 * clampf(wade_depth / 0.22, 0.0, 1.0)
	if _act_kind == "generator":                                  # rozruch: wykrok nad maszyną, odchylenie w tył przy szarpnięciu linki
		drop += lerpf(0.12, 0.07, _yank()) * _act_w
		lean += lerpf(20.0, 0.0, _yank()) * _act_w
	elif _act_kind == "barricade":
		drop += 0.025 * _act_w
		lean += 4.0 * _act_w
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
	# Ciężko ranny (1 HP): pochylenie ograniczone przy broni na barku (inaczej maska gazowa wchodzi w kolbę)
	var hurt_w := clampf((_damage - 0.55) / 0.45, 0.0, 1.0)
	var free := smoothstep(0.0, 1.0, _free_w)
	lean += lerpf(3.5, 7.0, free) * hurt_w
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
		var kl := _land_bend()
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
			var kl := _land_bend()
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
		_rot_world(_b["Spine2"], Vector3.BACK, deg_to_rad(BREATH_CHEST) * br * w_still * chest_k)
		_rot_world(_b["Spine1"], Vector3.BACK, deg_to_rad(BREATH_CHEST * 0.5) * br * w_still * chest_k)
		# IdleLife.shift: subtelne przenoszenie ciężaru w dłuższym postoju (odblokowane w grze; bez wpływu na krótkie przejścia i statyczny podgląd warsztatu)
		_shift_w = move_toward(_shift_w, 1.0 if (w_idle > 0.95 and stand > 0.95 and pw < 0.05 and absf(ride_lean) < 0.5) else 0.0, delta / 0.25)
		_still_t = _still_t + delta if _shift_w > 0.0 else 0.0
		var sh_w := _shift_w * smoothstep(0.8, 1.8, _still_t) * (0.0 if _static_unarmed_idle() else 1.0)
		if sh_w > 0.001:
			var sh: float = _life.shift * sh_w
			_move_global(hips, Vector3(0.0, -0.016 * absf(sh), 0.058 * sh))
			_rot_world(_b["Spine"], Vector3.RIGHT, deg_to_rad(5.5) * sh)
			_rot_world(_b["Spine2"], Vector3.RIGHT, -deg_to_rad(4.2) * sh)
			if _still_t > 1.5 and combat_w < 0.05:
				var rl_sh := smoothstep(1.5, 2.5, _still_t)
				_rot_world(_b["Head"], Vector3.UP, deg_to_rad(10.0) * sh * rl_sh)
		if free > 0.0:
			var look: float = _life.tic_k * _life.tic_sign if _life.tic == "look" else 0.0
			_rot_world(_b["Head"], Vector3.UP, deg_to_rad(2.5 * sin(_time * 0.43) + 1.2 * sin(_time * 1.1) + LOOK_YAW * look) * w_still * free)
	# Krzyk [G] (scream_t): odchylenie głowy w tył i wyrzut klatki piersiowej
	if _scream_body > 0.001:
		var sw := _scream_body * stand
		_rot_world(_b["Spine2"], Vector3.BACK, deg_to_rad(5.5) * sw)
		_rot_world(_b["Neck"], Vector3.BACK, deg_to_rad(3.0) * sw)
		_rot_world(_b["Head"], Vector3.BACK, deg_to_rad(4.0) * sw)
	# ogłuszenie: tułów i głowa odrzucone w tył i w bok, kolana głębiej ugięte
	if _stun_s > 0.001:
		var stw := _stun_s * stand
		lean -= 14.0 * stw
		drop += 0.11 * stw
		lunge -= 0.08 * stw
		_rot_world(_b["Spine1"], Vector3.RIGHT, deg_to_rad(14.0) * stw)
		_rot_world(_b["Spine2"], Vector3.UP, deg_to_rad(18.0) * stw)
		_rot_world(_b["Neck"], Vector3.BACK, deg_to_rad(7.0) * stw)
		_rot_world(_b["Head"], Vector3.BACK, deg_to_rad(15.0) * stw)
		_rot_world(_b["Head"], Vector3.UP, deg_to_rad(16.0) * stw)
		_rot_world(_b["Head"], Vector3.RIGHT, deg_to_rad(14.0) * stw)
	# utykanie: krok niesie klip `run_limp`, nakładka dodaje przypadanie na chorą nogę
	var lw_body := _limp_run() * stand
	if lw_body > 0.001:
		var limp_hit := pow(maxf(0.0, sin(_phase)), 0.80)
		drop += 0.040 * limp_hit * lw_body
		lean += 4.0 * limp_hit * lw_body
		_rot_world(hips, Vector3.RIGHT, deg_to_rad(4.0) * lw_body * limp_hit)
		_rot_world(_b["Spine1"], Vector3.RIGHT, deg_to_rad(6.0) * lw_body * limp_hit)
		_rot_world(_b["Spine2"], Vector3.UP, deg_to_rad(-6.0) * lw_body * limp_hit)
	# bieg i marsz w kucaniu tyłem: niższy środek ciężkości, kołysanie tułowia i kontra barków
	if w_run > 0.3 and _back_w > 0.3 and stand > 0.5:
		var bw_t := w_run * _back_w * stand
		var is_cb := float(_aw.get("crouch_walk", 0.0)) > 0.35
		if is_cb:                                                 # bieg tyłem ma ugięcie w podporze i lot we własnym klipie
			bob -= 0.038 * absf(sin(_back_ph * TAU)) * bw_t
		# z bronią przy ramieniu góra ciała zostaje spokojna: pełne kołysanie przesuwało bark o 20 cm w głąb na krok, a z nim broń i łokieć
		var sway := bw_t * lerpf(0.30, 0.8, free)
		_rot_world(_b["Spine1"], Vector3.RIGHT, deg_to_rad(10.0) * cos(_back_ph * TAU) * sway)
		_rot_world(_b["Spine2"], Vector3.UP, deg_to_rad(22.0) * sin(_back_ph * TAU) * sway)
		_rot_world(_b["Spine2"], Vector3.BACK, deg_to_rad(7.5) * sin(_back_ph * TAU * 2.0) * sway)
		if is_cb:
			lunge += 0.065 * bw_t
			_rot_world(_b["Neck"], Vector3.BACK, deg_to_rad(5.0) * bw_t)
			_rot_world(_b["Head"], Vector3.BACK, deg_to_rad(4.0) * bw_t)
	# przyklęk przy podkładaniu i przy pracy na ziemi: kręgosłup z klipu wyprostowany (plecak nie leży poziomo), biodra niżej
	var place_kn := _place_w * (1.0 - _moving_share())
	var work_kn := _act_w * (1.0 - e) if _act_kind in KNEEL_KINDS else 0.0
	var straight_kn := maxf(place_kn * 0.88, work_kn * 0.72)
	if straight_kn > 0.001:
		for bn in ["Spine", "Spine1", "Spine2"]:
			var bi: int = _b[bn]
			if bi >= 0:
				var rq := _sk.get_bone_rest(bi).basis.get_rotation_quaternion()
				_sk.set_bone_pose_rotation(bi, _sk.get_bone_pose_rotation(bi).slerp(rq, straight_kn))
	if place_kn > 0.001:
		var reach := smoothstep(0.14, 0.36, _place_u) * (1.0 - smoothstep(0.70, 0.90, _place_u)) * place_kn
		var press := smoothstep(0.46, 0.60, _place_u) * (1.0 - smoothstep(0.66, 0.76, _place_u)) * place_kn
		drop += 0.12 * reach + 0.02 * press
		lean += 26.0 * reach + 4.0 * press
	if work_kn > 0.001:
		drop += 0.08 * work_kn
		var stands := care_at.is_finite() and care_at.y > 0.45
		lean += (20.0 if _act_kind == "cleankit" else (8.0 if stands or (_act_kind == "defib" and not care_at.is_finite()) else 26.0)) * work_kn
	# dobycie: ciężar przechodzi z nogi na nogę, biodra skręcają się ku odkładanej, a potem ku dobywanej broni
	if draw_t >= 0.0:
		var dp := sin(PI * clampf(draw_t, 0.0, 1.0)) * stand
		drop += 0.058 * dp
		lean += 5.5 * dp
		_rot_world(hips, Vector3.UP, deg_to_rad(lerpf(-14.0, 14.0, smoothstep(0.30, 0.60, draw_t))) * dp)
		_rot_world(_b["Spine1"], Vector3.UP, deg_to_rad(-14.0) * dp)
		_rot_world(_b["Spine2"], Vector3.UP, deg_to_rad(-12.0) * dp)
	var gait := _run_shares() * _brace_w * stand                  # bieg i marsz w kucki z bronią: biodra bliżej miejsca z postoju, stopy trzyma IK
	lunge -= lerpf(HIPS_BACK.x, HIPS_BACK.y, _back_w) * gait.y + RUN_BACK * gait.x * (1.0 - _back_w)
	drop -= HIPS_UP.x * gait.y + lerpf(HIPS_UP.y, HIPS_UP.z, _back_w) * gait.x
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
	var yaw_total := deg_to_rad(BODY_YAW) * aim_k * _yaw_c * (1.0 - pw) * lerpf(1.0, 0.25, free)     # bez broni skręt tułowia jest stonowany
	_rot_world(_b["Spine"], Vector3.UP, yaw_total * 0.40)
	_rot_world(_b["Spine1"], Vector3.UP, yaw_total * 0.35)
	_rot_world(_b["Spine2"], Vector3.UP, yaw_total * 0.25)
	if _acc_turn_t >= 0.0:                                        # A4: wybieg tułowia po zwrocie (dalej w stronę obrotu i z powrotem)
		_rot_world(_b["Spine"], Vector3.UP, px_flip * deg_to_rad(ACC_TURN_YAW) * accent * _acc_turn_curve() * aim_k)
	# P1-1 & P2-4 & P2-5: W postoju bez broni (warsztat/podgląd/obrót): płynne wygładzenie zgarbionego klipu UAL w 85% do czystej,
	# wyprostowanej, pionowej sylwetki spoczynkowej (koniec garbu „goryla” mężczyzn w `aaa_02 R4` i idealnie poziomy wzrok `male_medic` w R2C1!)
	var idle_k := w_idle * stand * (1.0 - pw) * free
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
	var spine_k := lerpf(SPINE_AIM_FREE, 1.0, _brace_w) if theta > 0.0 else 1.0
	for n in ["Spine", "Spine1", "Spine2"]:
		# przesadzenie (A4) pochyla tylko biodra: z kręgosłupem rósłby ruch barków, który w strzale wybierają ręce
		_rot_world(_b[n], Vector3.BACK, (_spine_pitch(theta) * spine_k + deg_to_rad(lean - acc_lean) * 0.12 - gun_extra * 0.06) * aim_k)
	if _brace_w > 0.001:
		_brace_back(theta, _brace_w * aim_k * (1.0 - _limp_a), delta)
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
	# w biegu przodem, z celem w górze, przy silnym odrzucie po trafieniu (`_hr_x.x`), twardym lądowaniu i hamowaniu policzek odrywa się od kolby
	# (głowa zostaje w strefie trafień)
	var hit_lift := clampf(absf(_hr_x.x) / 12.0, 0.0, 1.0)
	var land_lift := clampf(0.75 * sin(PI * clampf(land_t, 0.0, 1.0)) * land_str, 0.0, 1.0) if land_t >= 0.0 else 0.0
	var stop_lift := clampf(0.55 * sin(PI * clampf(_stop_t, 0.0, 1.0)) * _stop_k, 0.0, 1.0) if _stop_t >= 0.0 else 0.0
	var start_lift := clampf(0.55 * _start_drive() * _start_k, 0.0, 1.0) if _start_t >= 0.0 else 0.0
	var fem := 1.0 if _char_name.begins_with("female") else 0.0
	var run_w := gait.x * (1.0 - _back_w)
	var up_w := smoothstep(deg_to_rad(ROLL_UP_AIM.x), deg_to_rad(ROLL_UP_AIM.y), theta)
	var tight := maxf(run_w, up_w)
	var cw := smoothstep(0.0, 1.0, _cheek_w) * (1.0 - tight) * (1.0 - maxf(maxf(hit_lift, land_lift), maxf(stop_lift, start_lift))) * (1.0 - _limp_a * (1.0 - _fire_hold))
	if cw > 0.001:                                                # Q6: policzek przy kolbie
		_rot_world(_b["Neck"], Vector3.BACK, -deg_to_rad(lerpf(CHEEK_NECK.x, CHEEK_NECK.y, fem)) * cw * aim_k)
		_rot_world(_b["Head"], Vector3.BACK, (theta * CHEEK_FOLLOW - deg_to_rad(CHEEK_HEAD - 6.0 * fem)) * cw * aim_k)
	# wzrok za celem: bez kolby (pistolet, broń biała, stromy kąt w górę) głowa idzie mocniej za kątem, z kolbą oddaje odchylenie
	# kręgosłupa przy celowaniu w górę (`SPINE_AIM_UP` — trzy kości), inaczej oko uciekało ponad lufę.
	var gaze := HEAD_FOLLOW_FREE * theta * (1.0 - cw) - 3.0 * SPINE_AIM_UP * theta * maxf(0.0, sin(theta)) * cw
	var lean_comp := lerpf(0.5, 0.25, _limp_run())
	_rot_world(_b["Head"], Vector3.BACK, (theta * 0.2 + gaze - deg_to_rad(lean) * lean_comp) * aim_k + deg_to_rad(head_hit))
	if aim_k > 0.01 and free < 1.0:
		# Dokładne wyzerowanie odchylenia YAW głowy po wszystkich obrotach tułowia/klipu → wzrok 0.0° prosto wzdłuż lufy i muszki!
		# Przy odkładaniu broni prawie do końca: tułów dopiero się prostuje i zabrałby głowę w bok.
		var hd_fwd := _gp(_b["Head"]).basis.z
		var yaw_err := atan2(hd_fwd.z, maxf(hd_fwd.x, 0.1)) * (1.0 - pow(free, 4.0))
		_rot_world(_b["Neck"], Vector3.UP, yaw_err * 0.42 * aim_k)
		_rot_world(_b["Head"], Vector3.UP, yaw_err * 0.58 * aim_k)
	if aim_k > 0.01 and _brace_w > 0.0:
		var side := lerpf(lerpf(lerpf(NECK_LEAN.x, NECK_LEAN.y, fem), lerpf(NECK_LEAN_CHEEK.x, NECK_LEAN_CHEEK.y, fem), cw), NECK_LEAN_TIGHT, tight)
		var roll := maxf(lerpf(ROLL_UP.x, ROLL_UP.y, fem) * up_w, ROLL_RUN * run_w) * _weld_w - lerpf(CHEEK_ROLL.x, CHEEK_ROLL.y, fem) * cw
		_look_at_aim(theta, deg_to_rad(head_hit), deg_to_rad(roll), deg_to_rad(side), _brace_w * aim_k * (1.0 - maxf(_scream_body, _stun_s)))
	# wzrok na tym, co robią dłonie: ekran skanera, opatrunek na przedramieniu, ładunek na ziemi
	if _scan_w > 0.001:
		var sc := _scan_w * stand
		_rot_world(_b["Neck"], Vector3.BACK, deg_to_rad(-4.0) * sc)
		_rot_world(_b["Head"], Vector3.BACK, deg_to_rad(-8.0) * sc)
		_rot_world(_b["Neck"], Vector3.UP, deg_to_rad(12.0) * sc)
		_rot_world(_b["Head"], Vector3.UP, deg_to_rad(26.0) * sc)
	if _act_kind == "self_heal":
		_rot_world(_b["Neck"], Vector3.BACK, deg_to_rad(-10.0) * _act_w * stand)
		_rot_world(_b["Head"], Vector3.BACK, deg_to_rad(-16.0) * _act_w * stand)
		_rot_world(_b["Head"], Vector3.UP, deg_to_rad(10.0) * _act_w * stand)
	if _place_w > 0.001:
		var arm_look := smoothstep(0.46, 0.58, _place_u) * (1.0 - smoothstep(0.66, 0.78, _place_u))
		_rot_world(_b["Head"], Vector3.BACK, deg_to_rad(-14.0 - 10.0 * arm_look) * _place_w * stand)
	# Głowa i szyja śledzą magazynek albo komorę przez całe przeładowanie, zacięcie i cykl po strzale, a po przerwaniu wracają ruchem, nie skokiem
	var nod := Vector3.ZERO                                       # °: szyja i głowa w dół, głowa w bok
	if reload_t >= 0.0 and stand > 0.5:
		nod = Vector3(-11.0, -24.0 if _gun_key in ["gniew4", "ciegno6", "p64"] else -18.0, 7.0) * smoothstep(0.0, 0.12, reload_t) * (1.0 - smoothstep(0.88, 1.0, reload_t))
	elif cycle_t >= 0.0 and stand > 0.5:
		nod = Vector3(-7.0, -11.0, 0.0) * (sin(PI * clampf(cycle_t, 0.0, 1.0)) if _gun_key != "ciegno6" else 2.0 * bow.brace)
	_nod = nod if delta >= 0.1 else _nod.move_toward(nod, delta * NOD_SPEED)
	if _nod != Vector3.ZERO:
		_rot_world(_b["Neck"], Vector3.BACK, deg_to_rad(_nod.x))
		_rot_world(_b["Head"], Vector3.BACK, deg_to_rad(_nod.y))
		_rot_world(_b["Head"], Vector3.UP, deg_to_rad(_nod.z))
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

## Klipy biegu i marszu w kucki niosą barki ok. 13 cm przed miejscem, z którego rozgrywka liczy wylot, i skręcają ich linię, więc głowa trafia
## na chwyt i komorę. Kręgosłup ustawia linię barków jak w pozie nominalnej i prostuje się; nogi biegną bez zmian.
func _brace_back(theta: float, w: float, delta: float) -> void:
	var moving := _run_shares()
	var low := moving.z
	# ruszanie i zatrzymanie: pełna korekta, dopóki klip niesie barki do przodu; w locie pochylenie z biegu zostaje
	var gait := smoothstep(0.0, 0.3, moving.x + moving.y) * clampf(1.0 - float(_aw["jump"]) - float(_aw["fall"]), 0.0, 1.0)
	_knelt = 0.0
	if gait + low < 0.001:
		return
	var wp: Dictionary = WEAPON_POSE.get(_gun_key, {})
	var nom := _nominal_mix(theta, low, wp, _yaw_c)
	var right: Vector3 = nom[0]
	var left: Vector3 = nom[1]
	var line := Quaternion((_gp(_b["RightArm"]).origin - _gp(_b["LeftArm"]).origin).normalized(), (right - left).normalized())
	line = Quaternion.IDENTITY.slerp(line, gait * w / 3.0 * (1.0 - sin(PI * clampf(draw_t, 0.0, 1.0))))      # skręt tułowia przy dobyciu zostaje
	for n in ["Spine", "Spine1", "Spine2"]:
		_set_global_basis(_b[n], Basis(line) * _gp(_b[n]).basis)
	var mid := (_gp(_b["RightArm"]).origin + _gp(_b["LeftArm"]).origin) * 0.5
	var over := maxf(mid.x - (right.x + left.x) * 0.5 - (_acc_dsr.x + _acc_dsl.x) * 0.5, 0.0)
	var back := (over - AIM_LEAD * tanh(over / AIM_LEAD)) * gait + KNEEL_BACK * (low - moving.y) * _long_w
	if _long_w > 0.0:                                             # tylko tak daleko, żeby prawy bark sięgał stopki kolby, a lewa dłoń łoża
		var base := _nominal_mix(theta, low, wp)
		var aim := Basis(Vector3.BACK, theta)
		var gun := Transform3D(aim, _gun_origin(base[0], base[1], theta, aim, float(wp.get("radial", 0.30)), float(wp.get("perp", 0.11)), _gun_info, wp, true))
		var gap := (gun.origin - _gp(_b["RightArm"]).origin).dot(aim.x) + _butt_x()
		var hold := _left_hold(gun, _gun_info, wp).origin - _gp(_b["LeftArm"]).origin
		var arm := float(_arm_len["Left"][0]) + float(_arm_len["Left"][1])
		var room := lerpf(maxf(SEAT.y - gap, 0.0) / maxf(aim.x.x, 0.5), back, 0.5 * smoothstep(0.8, 1.0, aim.x.y))      # stromo w górę cofnięcie idzie w poprzek kolby
		room = minf(room, sqrt(maxf(arm * arm - hold.y * hold.y, 0.0)) - hold.x)
		_room = move_toward(_room, clampf(room, 0.0, 0.25), delta)                # najwyżej 1 m/s: szybki ruch celu i zmiana broni nie szarpią tułowiem
		back = lerpf(back, minf(back, _room), _long_w)
	_knelt = minf(back, KNEEL_BACK * (low - moving.y) * _long_w) * w
	# tułów odchyla się najwyżej tak jak w postoju przy tym samym celu
	var stand := _nominal_shoulders(theta, false, wp, _yaw_c)
	var up: Vector3 = ((stand[0] as Vector3) + (stand[1] as Vector3)) * 0.5 - (stand[2] as Vector3)
	var now := mid - _gp(_b["Hips"]).origin
	var ang := minf(back / (mid - _gp(_b["Spine1"]).origin).length(), maxf(atan2(now.x, now.y) - atan2(up.x, up.y) - deg_to_rad(RUN_LEAN) * gait * maxf(sin(theta), 0.0), 0.0))
	for n in ["Spine", "Spine1", "Spine2"]:
		_rot_world(_b[n], Vector3.BACK, ang * w / 3.0)

## Prawy bark szuka stopki kolby: obojczyk przesuwa staw o `shift` metrów wzdłuż lufy.
func _seat_shoulder(barrel: Vector3, shift: float) -> void:
	var arm := _gp(_b["RightArm"]).origin - _gp(_b["RightShoulder"]).origin
	_rot_world(_b["RightShoulder"], arm.cross(barrel).normalized(), shift / arm.length())

## Głowa patrzy w cel niezależnie od pochylenia tułowia; część kąta oddaje oczom.
## `roll` — przechył czubka głowy od broni. Szyja bierze stałą część obrotu, więc głowa cofa się znad chwytu, i odchyla się w bok od broni o `side`.
func _look_at_aim(theta: float, nod: float, roll: float, side: float, w: float) -> void:
	var fwd := Vector3.RIGHT.rotated(Vector3.BACK, theta * (0.6 if theta < 0.0 else 0.85) + nod)
	var up := Vector3.BACK.cross(fwd).rotated(fwd, -roll)
	var head := _gp(_b["Head"]).basis
	var turn := Quaternion.IDENTITY.slerp((Basis(up.cross(fwd), up, fwd) * head.orthonormalized().inverse()).get_rotation_quaternion(), w)
	var lean := Basis(Vector3.RIGHT, -side * w)
	_set_global_basis(_b["Neck"], lean * Basis(Quaternion.IDENTITY.slerp(turn, GAZE_NECK)) * _gp(_b["Neck"]).basis)
	_set_global_basis(_b["Head"], Basis(turn) * head)

## Ręce przy upadku i wstawaniu (PLAYER_RAGDOLL_PLAN.md G3): przy `_down` 0,2 broń znika, a ręce przechodziły w jednej klatce z chwytu
## do pozy klipu (dłonie o ok. 0,45 m, przy wstawaniu do 0,9 m). Teraz ręce przechodzą z ostatniej klatki w ARM_SWAP_T. Z kośćmi skrętu
## `_set_hand` oddaje część skrętu dłoni przedramieniu, więc przejście nie może zależeć od tego podziału (test_twist_bones.gd): przedramię
## przechodzi osobno kierunkiem i skrętem wokół własnej osi, a dłoń — obrotem względem klatki piersiowej (rodzica obojczyka).
## Tak samo ręce przechodzą przy zmianie modelu broni bez dobycia (GUN_SNAP_T); strzał kończy to przejście od razu.
func _arm_swap(holding: bool, anim: String, delta: float) -> void:
	var near_down := anim == "down" or _down > 0.0
	var drawn_late := _draw_was < 0.0 and draw_t >= STOW_AT       # dobycie od razu w drugiej fazie: poprzedniej broni już nie ma
	_draw_was = draw_t
	var swapped := holding and _hold_was and _gun_key != _arm_gun and draw_t < 0.0
	_arm_gun = _gun_key
	if (holding != _hold_was or drawn_late or swapped) and _posed and delta < 0.1 and not _arm_last.is_empty():
		_arm_snap = _arm_last.duplicate()
		_arm_snap_t = 0.0
		_arm_snap_len = ARM_SWAP_T if near_down else (GUN_BACK_T if _hands == 2 else GUN_SNAP_T) if swapped else 0.14
		_gun_snap = swapped
	_hold_was = holding
	if _arm_snap_t >= 0.0:
		_arm_snap_t += delta
		var k := smoothstep(0.0, _arm_snap_len, _arm_snap_t)
		if k >= 1.0 or delta >= 0.1 or _arm_snap.is_empty() or (_gun_snap and _fire_hold >= 1.0):
			_arm_snap_t = -1.0
		else:
			var held := _gp(_b["RightHand"]).orthonormalized().affine_inverse() * _gun_hold_xf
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
				if _gun_snap and side == "Left" and _hands == 2:          # powrót na łoże łukiem na zewnątrz: na wprost dłoń szła przez magazynek
					var h := _gp(hnd)
					var sl := _gp(_b["LeftArm"]).origin
					_arm_ik(side, h.origin + Vector3(0.0, 0.0, -SNAP_ARC * sqrt(sin(PI * k))), _gp(f).origin - sl)
					_sk.set_bone_pose_rotation(hnd, (_gp(f).basis.orthonormalized().inverse() * h.basis.orthonormalized()).get_rotation_quaternion())
			if _gun_snap:
				_gun_hold_xf = _gp(_b["RightHand"]).orthonormalized() * held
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
	return not _armed_now and not gun_slung and _pump_w < 0.001 and _work_w < 0.001 and _down < 0.01 and _grab_w < 0.01 and not _climbing() and not hit_active() and float(_aw.get("crouch", 0.0)) < 0.01 and float(_aw.get("revive", 0.0)) < 0.01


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
		if not rag:
			_ankle_fix[side] = Basis.IDENTITY
			if _leg_fin.has(side) and _latching():
				foot = _clamp_ankle(side, shin_b, _leg_fin[side][2])
				_ankle_fix[side] = foot * (_leg_fin[side][2] as Basis).inverse()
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
	if _rag_hull != null and _rag_hull_key == _char_name:
		return
	var made: Array = _fit("hull")
	_rag_hull = SkinHull.new(made[0], made[1], made[2])
	_rag_hull_key = _char_name

## [próbki otoczki, ich zwarta postać, główne kości]. Razem z plecakiem i sakwami: powalony leży na plecaku, a bez niego w otoczce wszedłby
## nim 12–20 cm w ziemię. Kopie siatek do normalnych i cienia powstają w kodzie, więc nie mają właściciela i tu nie wchodzą.
static func _rag_hull_of(sk: Skeleton3D, scene: Node, read: Dictionary) -> Array:
	var hull := SkinHull.measure(scene as Node3D, sk, scene.find_children("*", "MeshInstance3D"), 2, read)
	return [hull, SkinHull.Flat.new(hull), SkinHull.mains_of(hull, sk)]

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
	# z przodu tułów w tył, z tyłu do przodu; z góry lekko do przodu. Cios w plecy słabiej: głowa dochodziła do krawędzi strefy trafień (5 px)
	# i w niektórych fazach oddechu ją przekraczała
	var dir_t := -rel * (0.92 if rel < 0.0 else 1.0) if rel != 0.0 else 0.3
	var dir_h := 1.0 if rel > 0.0 else (-0.92 if rel < 0.0 else -1.0)     # z przodu głowa w tył, z tyłu i z góry w dół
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
		x = _stretch_x(side, x) + float((_toe[side] as Dictionary).get("x", 0.0))
	if _stand_w > 0.001:
		x = lerpf(x, (_stand_foot[side] as Transform3D).origin.x, _stand_w)
	if _clip_w > 0.0 and not is_nan(float(_plant[side])):           # przytrzymana stopa (`_plant_foot`): grunt pod nią, nie pod pozą
		var lx := float(_plant[side]) - _travel
		x = lx if float(_plant_u[side]) < 0.0 else lerpf(lx, x, smoothstep(0.0, 1.0, clampf(float(_plant_u[side]), 0.0, 1.0)))
	return x + float(_foot_pull[side]) + float((_latch[side] as Dictionary).get("pre", 0.0))

## x celu stopy z klipu po rozsunięciu / zsunięciu kroku wokół środka toru stopy (`_stride_k`, `_step_rate`) — ten sam w `_pose_legs`
## i w sondzie gruntu (`_foot_x`), żeby stopa stawała tam, gdzie sonda sprawdziła grunt.
func _stretch_x(side: String, x: float) -> float:
	var sm := _stride_mid(side)
	var out := x
	if absf(_stride_k - 1.0) > 0.001:
		out += (out - float(sm[0])) * (_stride_k - 1.0) * float(sm[1]) * lerpf(1.0, _clip_w, _back_w)      # tyłem razem z klipem: po lądowaniu bez rozkroku w jednej klatce
	return out

## Grunt pod stopą o kostce w `x` (oś szkieletu) z sondy: [px w górę względem stóp ciała albo NAN, nachylenie (rad, + czubek w górę)].
## Stopa opiera się na wyższym z punktów pod piętą i czubkiem; na zboczu — nachylona podeszwa, nie sama kostka.
## `margin` (m) wydłuża stopę w obie strony — przy lądowaniu tuż za krawędzią stopnia stopa staje na wyższym, czubkiem nad krawędzią. Na gładkim
## zboczu (grunt pod środkiem buta na linii pięta–czubek, trzeci element wyniku) zapas znika: podnosiłby stopę nad zbocze.
func _ground_at(x: float, z: float, margin := 0.0) -> Array:
	var shift := ground_x_m * WP_PER_M
	var heel := float(_probe.call(_to_px(Vector3(x + FOOT_HEEL - margin, 0.0, z)).x + shift))
	var toe := float(_probe.call(_to_px(Vector3(x + FOOT_TOE + margin, 0.0, z)).x + shift))
	var g := NAN
	if not is_nan(heel) or not is_nan(toe):
		g = maxf(heel if not is_nan(heel) else -INF, toe if not is_nan(toe) else -INF)
	var tilt := 0.0
	var smooth := false
	if not is_nan(heel) and not is_nan(toe) and absf(toe - heel) > 0.5:
		var mid := float(_probe.call(_to_px(Vector3(x + 0.5 * (FOOT_HEEL + FOOT_TOE), 0.0, z)).x + shift))
		smooth = not is_nan(mid) and absf(mid - 0.5 * (heel + toe)) < SMOOTH_PX
		if smooth and margin > 0.0:
			var cut := (toe - heel) * margin / (FOOT_TOE - FOOT_HEEL + 2.0 * margin)
			heel += cut
			toe -= cut
			margin = 0.0
	if not is_nan(heel) and not is_nan(toe):
		# czubek stopy patrzy w stronę `_to_px` dodatniego x szkieletu — nachylenie liczone wzdłuż stopy w jej własnym kierunku
		var run := absf(_to_px(Vector3(FOOT_TOE - FOOT_HEEL, 0.0, 0.0)).x) / WP_PER_M
		if run > 0.05 and not (_edge_flat and not smooth):
			tilt = clampf(atan2((toe - heel) / WP_PER_M, run), -deg_to_rad(FOOT_TILT_MAX), deg_to_rad(FOOT_TILT_MAX))
			if absf(toe - heel) > 0.5:
				# zbocze opada dalej za niższym końcem stopy; na pojedynczej krawędzi stopnia but zostaje płasko i nie wchodzi w jej narożnik
				var past := x + (FOOT_TOE + margin + run if toe < heel else FOOT_HEEL - margin - run)
				var next := float(_probe.call(_to_px(Vector3(past, 0.0, z)).x + shift))
				var even := clampf((minf(heel, toe) - next) / absf(toe - heel), 0.0, 1.0) if not is_nan(next) else 0.0
				tilt *= even
				# but obraca się wokół kostki: koniec podeszwy, który idzie w górę, nie potrzebuje kostki na swojej wysokości
				var rise := (toe - heel) / WP_PER_M / run * even
				var need := -INF
				for p: Vector2 in [Vector2(FOOT_HEEL - margin, heel), Vector2(FOOT_TOE + margin, toe)]:
					need = maxf(need, p.y / WP_PER_M + rise * (p.x * (cos(tilt) - 1.0) + _ankle_y * sin(tilt)) \
							- _ankle_y * (1.0 - cos(tilt)) - p.x * sin(tilt))
				g = need * WP_PER_M
	return [g, tilt, smooth]

## Stopa w kroku: przesunięcie ku ciału (`_foot_pull`), gdy grunt pod nią sięga ponad biodro — za ciałem w dół stromych schodów, przed nim
## w górę zbocza. Stopa w podporze stoi, zmienia się tylko w locie: do lądowania (za `t_to` s) dochodzi do `to`. Zwraca grunt pod stopą.
func _pull_step(side: String, x: float, z: float, to: float, t_to: float, delta: float, margin := LAND_MARGIN) -> Array:
	var pull := float(_foot_pull[side])
	var near: Array = _ground_at(x, z, margin)
	var lim := _leg_lim + minf(_line_slope * _to_px(Vector3(_v_skel * FOOT_PULL_AHEAD, 0.0, 0.0)).x, 0.0)
	if not is_nan(float(near[0])) and float(near[0]) > lim:
		_foot_pull[side] = clampf(move_toward(x, _under_body(side, x), FOOT_PULL_RATE.x * delta) - (x - pull), -FOOT_PULL_MAX, FOOT_PULL_MAX)
		near = _ground_at(x - pull + float(_foot_pull[side]), z, margin)
		near[0] = minf(float(near[0]), _leg_lim + FOOT_OVER_LIM * WP_PER_M) if not is_nan(float(near[0])) else NAN
		return near
	if absf(pull - to) > 0.001:
		var rate := clampf(absf(to - pull) / maxf(t_to, 0.001), FOOT_PULL_RATE.y, FOOT_PULL_RATE.x)
		var next := move_toward(pull, to, rate * delta)
		var back: Array = _ground_at(x - pull + next, z, margin)
		if is_nan(float(back[0])) or float(back[0]) <= lim:
			_foot_pull[side] = next
			return back
	return near

## Przesunięcie stopy (m) w stronę czubka, z którym na stopniu leży co najmniej `TOE_GRIP` buta, a nie sam jego koniec; 0, gdy leży i bez
## tego albo gdy to nie krawędź stopnia.
func _toe_grip(x: float, z: float) -> float:
	var top := float(_ground_at(x, z)[0])
	if is_nan(top):
		return 0.0
	var at := x + FOOT_TOE - TOE_GRIP
	for i in 9:
		var g := float(_probe.call(_to_px(Vector3(at + TOE_GRIP * i / 7.0, 0.0, z)).x + ground_x_m * WP_PER_M))
		if is_nan(g) or (i == 0 and top - g < TOE_EDGE):
			return 0.0
		if g >= top - 0.5:
			return TOE_GRIP * i / 7.0
	return 0.0

## Najniższa wysokość stopy w kroku (px), z której podnosząc się z prędkością `FOOT_UP_V` zdąży nad grunt, do którego dojdzie za najwyżej
## `FOOT_UP_AHEAD` s: przed podstopniem wyżej niż grunt pod nią, na gładkim zboczu tuż nad nim.
func _near_up(x: float, z: float, margin := LAND_MARGIN) -> float:
	var g := float(_ground_at(x, z, margin)[0])
	if is_nan(g) or _line_slope * _to_px(Vector3(_v_skel, 0.0, 0.0)).x <= 0.0:
		return g
	var need := g
	for i in range(1, 4):
		var t := FOOT_UP_AHEAD * i / 3.0
		var ahead := float(_ground_at(x + _v_skel * t, z, margin)[0])
		if not is_nan(ahead):
			need = maxf(need, ahead - FOOT_UP_V * WP_PER_M * t)
	return need

## Grunt lądowania stopy (px): stopa dosuwa się jeszcze przez klatkę — pod górę może wejść w podstopień i staje wtedy od razu na nim.
func _land_up(x: float, z: float, delta: float, margin := LAND_MARGIN) -> float:
	var g := float(_ground_at(x, z, margin)[0])
	if is_nan(g) or _line_slope * _to_px(Vector3(_v_skel, 0.0, 0.0)).x <= 0.0:
		return g
	var ahead := float(_ground_at(x + _v_skel * delta, z, margin)[0])
	return ahead if not is_nan(ahead) and ahead - g > FOOT_UP_V * WP_PER_M * delta else g

## px: o tyle stopa jest jeszcze nad swoim torem po zejściu z krawędzi stopnia (`rise`), krok dalej. `steady`: stałą prędkością aż do gruntu (podpora biegu tyłem jest za krótka na wolne dochodzenie).
func _sink_rise(st: Dictionary, delta: float, steady := false) -> float:
	var r := float(st.get("rise", 0.0))
	var down := maxf(-_line_slope * _to_px(Vector3(_v_skel, 0.0, 0.0)).x, _body_vy)
	if steady:
		return maxf(r - (FOOT_BACK_V * WP_PER_M + maxf(down, 0.0)) * delta, 0.0)
	return maxf(r * exp(-delta / FOOT_RISE_T), r - (FOOT_RISE_V * WP_PER_M + maxf(down, 0.0)) * delta)

## Czy między ciałem a miejscem `dx` (px) jest wysoki próg w dół (`BIG_STEP`), a nie zwykłe schody. Grunt poza zasięgiem sondy (NAN)
## leży co najmniej `PROBE_DOWN` px pod ciałem.
func _drop_ahead(dx: float) -> bool:
	var prev := float(_probe.call(0.0))
	var n := ceili(absf(dx) / 4.0)
	for i in range(1, n + 1):
		var g := float(_probe.call(dx * i / n))
		if is_nan(prev) or prev - (g if not is_nan(g) else -PROBE_DOWN) > BIG_STEP:
			return true
		if is_nan(g):
			return false
		prev = g
	return false

## x stopy pod ciałem, do którego dochodzi stopa z `x`: dalszy z punktów pod stawem biodrowym i pod środkiem ciała (w kucaniu biodra są z tyłu).
func _under_body(side: String, x: float) -> float:
	var hip_x := _gp(_b[side + "UpLeg"]).origin.x
	var mid := _origin_x - 0.5 * (FOOT_HEEL + FOOT_TOE)
	return maxf(hip_x, mid) if x < mid else minf(hip_x, mid)

## Stopa na postoju: gdy pod nią jest stopień wyższy albo niższy niż grunt pod ciałem (`base`, px) o więcej niż `STAND_STEP`, dostawia się
## bliżej środka ciała, aż stanie na tym samym poziomie. Zwraca x po przesunięciu.
## `slid` (m, oś szkieletu): o tyle w tej klatce przesunął się cały model (`ground_x_m`) — stopa zostaje w miejscu świata i dostawia się krokiem;
## naraz tylko jedna (`_foot_turn`).
func _pull_stand(side: String, x: float, z: float, base: float, limit: float, slid: float, delta: float) -> float:
	var pull := float(_foot_pull[side])
	var raw := x - pull
	var mid := _origin_x - 0.5 * (FOOT_HEEL + FOOT_TOE)
	var held := clampf(float(_foot_to[side]), minf(mid - raw, 0.0), maxf(mid - raw, 0.0))      # dotychczasowe miejsce, póki leży na drodze pod ciało
	var to := held
	var most := limit * WP_PER_M
	if _foot_off(raw + held, z, base, 0.0) > most:
		var best := _foot_off(raw + held, z, base, STAND_EDGE) - 1.0      # nigdzie nie pasuje (zsyp żwiru): inne miejsce tylko, gdy wyraźnie lepsze
		for k in 5:
			var at := lerpf(raw, mid, k / 4.0)
			var off := _foot_off(at, z, base, STAND_EDGE)
			if off < best - 0.01:
				best = off
				to = at - raw
			if off <= most:
				break
	elif absf(held) > 0.001:
		for k in 5:                                                  # z powrotem ku pozie, gdy stopa mieści się tam z zapasem `STAND_EDGE`
			var back := lerpf(0.0, mid - raw, k / 4.0)
			if absf(back) > absf(held) - 0.01:
				break
			if _foot_off(raw + back, z, base, STAND_EDGE) <= most:
				to = back
				break
	_foot_to[side] = to
	if delta >= 0.1:
		_foot_hop[side] = 0.0
		_foot_pull[side] = to
		return raw + to
	var now := clampf(pull - slid, -FOOT_PULL_MAX, FOOT_PULL_MAX)
	# bieg tyłem: stopa zatrzymana w locie ląduje od razu tam, gdzie będzie stała, gdy model się odsunie — nie wraca na górny stopień po swoją kolej
	if _back_w > 0.5 and _no_step_t < 0.3 and _run_shares().z < 0.3 and float(_foot_tgt[side].y) - _ankle_y > 2.0 * PLANT_UP and is_nan(float(_plant[side])):
		_foot_pull[side] = move_toward(now, clampf(to + _slide_left, -FOOT_PULL_MAX, FOOT_PULL_MAX), STEP_RATE * delta)
		return raw + float(_foot_pull[side])
	if absf(now - to) > 0.02 and _foot_turn.is_empty():
		_foot_turn = side
	if _foot_turn == side or absf(now - to) <= 0.02:
		now = move_toward(now, to, STEP_RATE * delta)
	var going := _foot_turn == side and absf(now - to) > 0.02
	if _foot_turn == side and not going:
		_foot_turn = ""
	_foot_hop[side] = move_toward(float(_foot_hop[side]), PLANT_LIFT if going else 0.0, delta * 1.6)
	_foot_pull[side] = now
	return raw + now

## Grunt pod stopą na postoju: kołysanie ciała przesuwa but o 1–3 cm — przy krawędzi stopnia zostaje na tym, na którym stanął, zamiast
## przeskakiwać z niego i z powrotem. Ruch ciała, zwrot i przestawienie stopy liczą grunt od nowa.
func _stand_ground(side: String, x: float, z: float) -> Array:
	var now := _ground_at(x, z)
	var was: Array = _foot_spot[side]                              # [x, grunt i nachylenie, zwrot modelu, wysokość ciała]
	var still := not was.is_empty() and absf(_v_skel) < 0.01 and absf(model_yaw - float(was[2])) < 0.01 and is_equal_approx(_body_y, float(was[3])) \
			and absf(x - float(was[0])) <= STAND_EDGE
	if still and not is_nan(float(now[0])) and absf(float(now[0]) - float((was[1] as Array)[0])) > 0.8 \
			and absf(float(_ground_at(float(was[0]), z)[0]) - float((was[1] as Array)[0])) < 0.8:      # ten stopień nadal tam jest (kopanie)
		return (was[1] as Array).duplicate()
	_foot_spot[side] = [float(was[0]) if still else x, now.duplicate(), model_yaw, _body_y] if not is_nan(float(now[0])) else []
	return now

## O ile px grunt pod stopą o kostce w `x` różni się od gruntu modelu (`base`); `margin` (m): zapas od krawędzi w obie strony — but dłuższy nie
## zahacza o wyższy stopień, krótszy nadal na nim stoi.
func _foot_off(x: float, z: float, base: float, margin: float) -> float:
	var off := 0.0
	for m: float in ([0.0] if margin <= 0.0 else [margin, -margin]):
		var g := float(_ground_at(x, z, m)[0])
		off = maxf(off, absf(g - base) if not is_nan(g) else 1000.0)
	return off

## Postój: grunt, na którym stoi model (px względem stóp ciała, ≤ 0), i cofnięcie modelu nad próg (m, świat), gdy środek ciała wisi za jego krawędzią.
## Biodra cofnięte za środek ciała (kucanie przodem w dół skosu) mają pod sobą wyższy grunt — model staje o tyle wyżej, inaczej kolano wchodzi w ziemię.
func _stand_base() -> Vector2:
	var c := float(_probe.call(0.0))
	if not is_nan(c) and c >= -BIG_STEP:
		# tuż przed krawędzią w dół przednia stopa stałaby w powietrzu — model cofa się na półkę o tyle samo co zza krawędzi
		var lip := Vector2.ZERO
		for near: float in [0.0, 0.5, 1.0, 1.5]:
			for dir: float in [1.0, -1.0]:
				var down := float(_probe.call(dir * (near + 0.25)))
				if lip == Vector2.ZERO and (is_nan(down) or c - down > EDGE_DROP):
					lip = Vector2(minf(c, 0.0), -dir * (LEDGE_KEEP - near) / WP_PER_M)
		# tuż przy podstopniu stopa pod środkiem ciała nie mieści się na niższym stopniu — model wchodzi na wyższy
		for near: float in [0.5, 1.0, 1.5, FOOT_HALF]:
			for dir: float in [1.0, -1.0]:
				var up := float(_probe.call(dir * near))
				if not is_nan(up) and up - c > EDGE_DROP:
					if _went_down and not is_nan(_root_abs) and c < 0.0 and _root_abs - _body_y > -c * LOWER_KEEP:      # zbiegał i już jest niżej: zostaje na dolnym stopniu, odsunięty od ściany
						return Vector2(c, -dir * (_feet_reach(dir) - _riser_at(dir, near, c)) / WP_PER_M)
					return Vector2(minf(up, 0.0), dir * (near + LEDGE_IN) / WP_PER_M)
		if lip != Vector2.ZERO:
			return lip
		for dir: float in [1.0, -1.0]:
			var up := float(_probe.call(dir * LOWER_FIT))
			if not is_nan(up) and up - c > EDGE_DROP:
				return Vector2(minf(c, 0.0), -dir * (LOWER_FIT - _riser_at(dir, LOWER_FIT, c)) / WP_PER_M)
		var dx := _to_px(Vector3(_gp(_b["Hips"]).origin.x, 0.0, 0.0)).x
		var h := float(_probe.call(dx))
		return Vector2(minf(c + (clampf(h - c, 0.0, absf(dx)) if not is_nan(h) else 0.0), 0.0), 0.0)
	for k in range(1, 8):
		for dir in [1.0, -1.0]:
			var g := float(_probe.call(dir * k))
			if not is_nan(g) and g >= -BIG_STEP:
				return Vector2(minf(g, 0.0), dir * (k + LEDGE_IN) / WP_PER_M)
	return Vector2.ZERO

## Odległość (px) do podstopnia, który sonda widzi już w `near` w stronę `dir`; `c`: grunt pod środkiem ciała.
func _riser_at(dir: float, near: float, c: float) -> float:
	var free := maxf(near - 0.75, 0.0)
	var wall := near
	for i in 4:
		var mid := 0.5 * (free + wall)
		var g := float(_probe.call(dir * mid))
		if not is_nan(g) and g - c > EDGE_DROP:
			wall = mid
		else:
			free = mid
	return free

## O ile px w stronę `dir` (świat) sięga na postoju dalszy but, z zapasem od podstopnia — tyle miejsca potrzebują obie stopy na dolnym stopniu.
func _feet_reach(dir: float) -> float:
	var reach := FOOT_HALF
	for side: String in ["Left", "Right"]:
		var x := _foot_x(side) - float(_foot_pull[side])
		var z := _sk.get_bone_global_rest(_b[side + "Foot"]).origin.z
		for d: float in [FOOT_HEEL - BOOT_EDGE, FOOT_TOE + BOOT_EDGE]:
			reach = maxf(reach, dir * _to_px(Vector3(x + d, 0.0, z)).x)
	return minf(reach, LOWER_REACH)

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
	var dir := -1.0 if _ev_back else signf(_cyc_rate)
	var u := fposmod(0.25 - _back_ph if _ev_back else _phase / TAU, 1.0)      # zdarzenia są zmierzone w chwili klipu 0,25 − faza
	var td := float(e[0]) if dir > 0.0 else float(e[1])           # początek podpory w kierunku biegu fazy
	var lo := float(e[1]) if dir > 0.0 else float(e[0])
	var x_td := _stretch_x(side, float(e[2]) if dir > 0.0 else float(e[3]))
	var span := fposmod((lo - td) * dir, 1.0)                    # długość podpory (część cyklu)
	var since := fposmod((u - td) * dir, 1.0)                    # od lądowania
	var g_abs := NAN
	var tilt := 0.0
	var runs_back := _ev_back and _run_shares().x > 0.5
	var down_back := runs_back and _line_slope * _to_px(Vector3(_v_skel, 0.0, 0.0)).x <= 0.0
	var margin := 0.0 if runs_back else LAND_MARGIN              # tyłem palce są ostatnie: czubek tuż za krawędzią to jeszcze nie podpora
	var early := free
	if not early and _big_w < 0.5 and since < span and bool(st.get("c", false)) and not is_nan(_line_abs) and not is_nan(float(st.get("lock", NAN))):
		# zbieganie: stopa za biodrami wysoko nad linią terenu odrywa się, zanim klip skończy podporę (dalej leci jak w locie)
		var behind := (_foot_x(side) - _gp(_b["Hips"]).origin.x) * signf(_v_skel) < 0.0
		early = behind and ((_line_abs - float(st["lock"])) / WP_PER_M > LIFT_ABOVE or _body_y - float(st["lock"]) > _leg_lim or float(_knee_hit[side]) > KNEE_HIT)
	if not early and since < span and not bool(st.get("c", false)) and not bool(st.get("up", false)) and st.has("h"):
		# pod stopą wysoki próg, z którego ciało już zeszło: ta podpora mija w locie, stopa nie wraca na górę
		var edge := float(_ground_at(x, z, LAND_MARGIN)[0])
		early = not is_nan(edge) and edge > _leg_lim + FOOT_OVER_LIM * WP_PER_M
	if since < span and not early and not bool(st.get("up", false)):
		if not bool(st.get("c", false)) or is_nan(float(st.get("lock", NAN))):
			var land := float(st.get("to", NAN))                  # właśnie wylądowała: na przewidzianym gruncie, chyba że pod stopą jest wyżej
			var near := _land_up(x, z, delta, margin)
			if not is_nan(near):
				under_abs = _body_y - near
			if is_nan(land):
				land = under_abs
			elif not is_nan(under_abs):
				land = under_abs if bool(under[2]) or (runs_back and under_abs - land < BIG_STEP) else minf(land, under_abs)
			st["lock"] = land if not is_nan(land) else _body_y
			st["c"] = true
			st["to"] = NAN
			st["rise"] = maxf(float(st["lock"]) - float(st.get("h", st["lock"])), 0.0)      # stawia stopę z wysokości lotu, nie skokiem
			st.erase("s0")
		elif absf(float(under[1])) > SLOPE_TILT and not is_nan(under_abs) and float(st["lock"]) - under_abs < SLOPE_FOLLOW:
			# stopa jeszcze dojeżdża po zboczu: idzie po nim, zamiast w nie wchodzić albo odrywać się od niego
			if under_abs < float(st["lock"]) or bool(under[2]):
				if under_abs - float(st["lock"]) >= SLOPE_FOLLOW:      # zsunęła się z krawędzi na zbocze (zwrot): opada na nie płynnie
					st["rise"] = float(st["rise"]) + under_abs - float(st["lock"])
				st["lock"] = under_abs
		st["rise"] = _sink_rise(st, delta, runs_back)
		g_abs = float(st["lock"]) - float(st["rise"])
		tilt = float(under[1])
		st["w"] = 1.0
	else:
		if since < span:
			if not bool(st.get("up", false)) and not bool(st.get("c", false)) and st.has("h"):
				st["from"] = float(st["h"])                          # pominięte lądowanie: nowy lot z bieżącej wysokości
				st.erase("s0")
			st["up"] = true                                          # oderwana wcześniej: do końca tej podpory klipu w locie
		if bool(st.get("c", false)) or not st.has("from"):
			var from := float(st.get("lock", NAN))
			st["from"] = from if not is_nan(from) else (under_abs if not is_nan(under_abs) else _body_y)
			st["c"] = false
			st["lock"] = NAN
			st["pull"] = 0.0
		if free:
			st["from"] = maxf(float(st["from"]), _body_y)            # zeskok: stopa oderwana od stopnia idzie w dół z ciałem, nie podkurcza się pod nim
		if since >= span:
			st["up"] = false
			if not st.has("s0"):
				st["s0"] = since
		elif not st.has("s0"):
			st["s0"] = since                                         # początek lotu (wczesne oderwanie — jeszcze w podporze klipu)
		if since < float(st["s0"]):                                  # zwrot albo zmiana klipu cofnęły fazę: nowy lot z bieżącej wysokości
			st["s0"] = since
			st["from"] = float(st.get("h", st["from"]))
		var s0 := float(st["s0"])
		var s := clampf(fposmod(since - s0, 1.0) / maxf(fposmod(1.0 - s0, 1.0), 0.01), 0.0, 1.0)
		var t_to := (1.0 - since) / maxf(absf(_cyc_rate), 0.05)    # s do lądowania
		var pull := float(st.get("pull", 0.0))
		var land := _ground_at(x_td + pull + _v_skel * t_to, z, margin)
		if not is_nan(float(land[0])) and float(land[0]) > _leg_lim + _line_slope * _to_px(Vector3(_v_skel * t_to, 0.0, 0.0)).x:
			# lądowałaby nad biodrem (w górę zbocza): krótszy krok
			pull = clampf(move_toward(x_td + pull, _under_body(side, x_td), FOOT_PULL_RATE.x * delta) - x_td, -FOOT_PULL_MAX, FOOT_PULL_MAX)
			st["pull"] = pull
		if runs_back:                                                 # tyłem czubek buta ma leżeć na stopniu, a nie muskać jego krawędź
			var grip := _toe_grip(x_td + pull + _v_skel * t_to, z)
			if grip > 0.0:
				pull += grip
				land = _ground_at(x_td + pull + _v_skel * t_to, z, margin)
		var land_dx := _to_px(Vector3(x_td + pull + _v_skel * t_to, 0.0, 0.0)).x
		# poza zasięgiem sondy (strome schody): dalej po nachyleniu terenu, co najmniej tak nisko, jak sięga sonda
		var land_abs := _body_y - (float(land[0]) if not is_nan(float(land[0])) else minf(_line_slope * land_dx, -PROBE_DOWN))
		if not free and land_abs - _body_y > BIG_STEP and (_big_w > 0.5 or _drop_ahead(land_dx)):
			land_abs = _body_y + EDGE_STEP
		var to := float(st.get("to", NAN))
		st["to"] = land_abs if is_nan(to) else lerpf(to, land_abs, 1.0 - exp(-LAND_RATE * delta))
		var k := smoothstep(0.0, 1.0, s)
		g_abs = lerpf(float(st["from"]), float(st["to"]), k)
		# gładkie zbocze: tor to grunt pod stopą (uniesienie daje klip) — ruszając albo zawracając w środku wymachu, stopa nie leci od razu
		# na wysokości lądowania
		var flat_t := 1.0 if bool(under[2]) and not free else 0.0
		var flat := move_toward(float(st.get("flat", flat_t)), flat_t, delta / 0.1)
		st["flat"] = flat
		if not is_nan(under_abs):
			g_abs = lerpf(g_abs, under_abs, flat)
		# nad gruntem pod sobą (krawędź stopnia pod stopą w locie, z zapasem na narożnik); za krawędzią schodzi płynnie na tor lotu
		var air := BACK_MARGIN if down_back else LAND_MARGIN        # tyłem w dół stopa odchodzi od stopnia, z którego schodzi: jego krawędź jej nie podnosi
		var near := _pull_step(side, x, z, pull, t_to, delta, air)
		var ahead := _near_up(x, z, air)
		if not is_nan(float(near[0])) and not is_nan(ahead):
			near[0] = maxf(float(near[0]), minf(ahead, _leg_lim))
		var rise := maxf(g_abs - (_body_y - float(near[0])), 0.0) if not is_nan(float(near[0])) else 0.0
		st["rise"] = maxf(rise, _sink_rise(st, delta))
		g_abs -= float(st["rise"])
		if free and _run_shares().z > 0.5:                          # zeskok w kucki: noga wyciąga się raz, trochę, i czeka tak na grunt
			var ext := g_abs - _body_y
			var was := float(st.get("ext", maxf(float(st.get("h", g_abs)) - _body_y, 0.0)))
			ext = clampf(ext, was, clampf(was + DROP_REACH.y * delta, was, maxf(DROP_REACH.x, was)))
			st["ext"] = ext
			g_abs = _body_y + ext
			for g: float in [float(land[0]), float(under[0])]:            # nie głębiej niż grunt, na który spada
				if not is_nan(g) and g <= 0.0:
					g_abs = minf(g_abs, _body_y - g)
		else:
			st.erase("ext")
		tilt = float(land[1]) * k
		st["w"] = smoothstep(0.7, 1.0, s)                           # tuż przed lądowaniem stopa też musi sięgnąć
	if st.has("h"):
		var climb := maxf(_line_slope * _to_px(Vector3(_v_skel, 0.0, 0.0)).x, 0.0)      # pod górę: tyle szybciej, ile wznosi się ciało
		g_abs = maxf(g_abs, float(st["h"]) - ((FOOT_UP_BACK_V if down_back else FOOT_UP_V) * WP_PER_M + climb) * delta)
		var fall := FOOT_BACK_V if runs_back else FOOT_RISE_V
		if st.has("high") or fall < FOOT_RISE_V:                                           # krok zaczęty ze stopą w górze: w dół też ruchem, aż dogoni swój tor
			var down := maxf(maxf(-_line_slope * _to_px(Vector3(_v_skel, 0.0, 0.0)).x, _body_vy), 0.0)
			var low := float(st["h"]) + (fall * WP_PER_M + down) * delta
			if g_abs > low:
				g_abs = low
			else:
				st.erase("high")
	st["h"] = g_abs
	_ft[side] = st
	return [_body_y - g_abs, tilt]

## Marsz w kucki: klip zabiera tylną stopę do przodu, zanim przednia stanie, a tyłem stawia ją, zanim dojdzie na miejsce — jedno i drugie nisko,
## więc but jechał po ziemi (ok. 0,1 s, do 9 px). Nosek stoi w miejscu świata od lądowania do chwili, gdy stanie druga stopa; potem dogania
## krok klipu (`TOE_BACK`), a między miejscami oderwania i lądowania podeszwa idzie nad ziemią (`TOE_CLEAR`).
func _toe_hold(delta: float) -> void:
	var ev := _events_now() if _clip_w > 0.0 else {}
	var on := _run_shares().z > 0.9 and _anim_key == "crouch_walk" and not _braking and absf(_cyc_rate) > 0.05 and ev.size() == 2 \
			and _down < 0.01 and _grab_w < 0.01 and delta < 0.1
	var dir := -1.0 if _ev_back else signf(_cyc_rate)
	var u := fposmod(0.25 - _back_ph if _ev_back else _phase / TAU, 1.0)
	var since := {}
	var left := {}                                                    # s do lądowania w klipie
	var air := {}
	if on:
		for side in ["Left", "Right"]:
			var e: Array = ev[side]
			var td := float(e[0]) if dir > 0.0 else float(e[1])
			var lo := float(e[1]) if dir > 0.0 else float(e[0])
			since[side] = fposmod((u - td) * dir, 1.0)
			left[side] = (1.0 - float(since[side])) / absf(_cyc_rate)
			air[side] = (float(since[side]) >= fposmod((lo - td) * dir, 1.0) or bool((_ft[side] as Dictionary).get("up", false))) and float(left[side]) > TOE_LAND.x
	for side in ["Left", "Right"]:
		var st: Dictionary = _toe[side]
		var off := float(st.get("x", 0.0))
		var stood := bool(st.get("on", false))
		st["x"] = 0.0
		st["on"] = false
		var up := maxf(float(st.get("up", 0.0)) - TOE_DOWN * delta, 0.0)      # opuszczanie po trochu, także gdy krok się urywa
		st["up"] = up
		if not on or int(_leg_toe[side]) < 0:
			off = off * exp(-delta / TOE_BACK.y) if is_nan(float(_plant[side])) else 0.0      # `_plant_foot` trzyma już stopę w miejscu
			st["x"] = off if absf(off) > 0.001 else 0.0
			st.erase("was")
			st.erase("in")
			continue
		st["in"] = minf(float(st.get("in", 0.0)) + delta / TOE_START, 1.0)
		var rest := _sk.get_bone_global_rest(_b[side + "Foot"])
		var toe_r := _sk.get_bone_global_rest(_leg_toe[side]).origin - rest.origin
		var turn := (_clip_foot[side] as Transform3D).basis.orthonormalized() * rest.basis.orthonormalized().inverse()
		var foot := _foot_x(side) - float((_latch[side] as Dictionary).get("pre", 0.0))      # kostka z klipu, bez przytrzymania
		var tip := foot + (turn * toe_r).x
		var other := "Right" if side == "Left" else "Left"
		if not bool(air[side]) or (stood and bool(air[other])):
			if not stood:
				st["at"] = float(st.get("was", tip + off + _travel))         # staje tam, gdzie była w poprzedniej klatce
			off = clampf(float(st["at"]) - _travel - tip, -TOE_HOLD, TOE_HOLD)
			st.erase("b")
			st["on"] = not bool(air[side]) or (absf(off) < TOE_HOLD and absf(foot + off - _gp(_b[side + "UpLeg"]).origin.x) < TOE_HOLD_REACH)
			if not bool(air[side]):
				st["at"] = tip + off + _travel
		if not bool(st["on"]):
			off = float(st.get("b", off)) * exp(-delta / TOE_BACK.x)
			var e: Array = ev[side]
			var to := _stretch_x(side, float(e[2]) if dir > 0.0 else float(e[3])) + float(_foot_pull[side]) + _v_skel * float(left[side])
			var near := (1.0 - smoothstep(TOE_LAND.y, TOE_LAND.z, float(left[side]))) * smoothstep(0.0, 1.0, float(st["in"]))
			st["b"] = off
			off = lerpf(off, to - foot, near)
			st["up"] = maxf(up, TOE_CLEAR.x * smoothstep(0.0, TOE_CLEAR.y, absf(tip + off + _travel - float(st.get("at", INF)))) * smoothstep(0.0, TOE_CLEAR.z, absf(foot + off - to)))
		st["was"] = tip + off + _travel
		st["x"] = off if absf(off) > 0.001 else 0.0

## Teren pod postacią (sonda player.gd): stopy na gruncie, biodra na linii terenu w ruchu, nad niższą stopą na postoju. W ruchu cały model
## schodzi na linię terenu, na postoju na grunt pod środkiem ciała (`ground_m`) — razem z bronią, bo barki nominalne broni są w układzie modelu.
func _terrain_pose(delta: float) -> void:
	for side in ["Left", "Right"]:                                # stojąca stopa zostaje w miejscu, gdy ciało jedzie dalej
		var st: Dictionary = _latch[side]
		var x := float(st.get("x", 0.0))
		st["pre"] = x - _v_skel * delta if st.has("at") and float(st["u"]) < 0.0 else move_toward(x, 0.0, absf(float(st.get("v", 0.0))))
	_toe_hold(delta)
	if not is_nan(_body_prev) and (absf(_body_y - _body_prev) > TELEPORT_PX \
			or (_probe.is_valid() and _body_prev - _body_y > (PUSH_UP.x + PUSH_UP.y * delta if terrain_step_w < 0.5 else PUSH_UP_RUN))):
		# odrodzenie, przejście drzwiami, wypchnięcie z osypiska: stopy zaczynają od nowa
		_foot_abs.clear()
		_ft = {"Left": {}, "Right": {}}
		_hip_abs = NAN
		_root_abs = NAN
		_line_abs = NAN
		_hip_keep = 0.0
		for side in ["Left", "Right"]:
			_foot_g[side] = 0.0
			_foot_tilt[side] = 0.0
		ground_m = 0.0
		ground_x_m = 0.0
	# ziemia podnosi stojące ciało po trochu (osypisko, ok. 3 px na klatkę): model jedzie razem z nim, bez przysiadu
	if terrain_step_w <= 0.001 and _probe.is_valid() and _body_prev > _body_y:
		var up := _body_prev - _body_y
		_hip_abs -= up
		_root_abs -= up
		for side: String in _foot_abs:
			_foot_abs[side] = float(_foot_abs[side]) - up
			_foot_grd[side] = float(_foot_grd.get(side, _foot_abs[side])) - up      # to samo podniesienie nie liczy się drugi raz na zboczu
	_dip_step(delta)
	var sum := 0.0
	for v in _aw.values():
		sum += float(v)
	var on := _probe.is_valid() and not is_nan(_body_y) and _down < 0.01 and _grab_w < 0.01 and not _climbing()
	if on and _fall_vy >= LAND_FAST and _touching():
		_terrain_w = 1.0
	else:
		_terrain_w = move_toward(_terrain_w, 1.0 if on else 0.0, delta / (LAND_FIT_T if on else 0.12))
	if not on:
		_fall_vy = maxf(air_vy, 0.0)
	elif _terrain_w >= 1.0:                                      # „na ziemi” zaczyna się do 1,5 px nad nią — prędkość czeka na prawdziwe dotknięcie
		_fall_vy = 0.0
	_fit_on = on
	_uneven = false
	if on:
		var mid := float(_probe.call(0.0))
		_flat_g = mid
		for dx: float in [-10.0, -5.0, 5.0, 10.0]:
			var g := float(_probe.call(dx))
			_uneven = _uneven or is_nan(mid) or (not is_nan(g) and absf(g - mid) > 0.6)
	if not on or _terrain_w <= 0.001:
		_foot_abs.clear()
		_foot_even = {"Left": 0.0, "Right": 0.0}
		_hip_abs = _body_y + maxf(air_vy, 0.0) * maxf(delta, BODY_TICK)                # w klatce lądowania biodra opadają dalej z prędkością lotu, zamiast w niej stanąć
		_root_abs = NAN
		ground_x_m = move_toward(ground_x_m, 0.0, STAND_RATE * delta)
		_line_abs = NAN
		_reach_drop = 0.0
		_knee_up = 0.0
		# oderwanie od ziemi: ostatnie ułożenie stóp i bioder wygasa z `_terrain_w`, a nie znika w jednej klatce
		var gone := _terrain_w <= 0.001
		if gone:
			terrain_step_w = 0.0
			_hip_keep = 0.0
		for side in ["Left", "Right"]:
			if gone:
				_foot_g[side] = 0.0
				_foot_tilt[side] = 0.0
			_foot_pull[side] = move_toward(float(_foot_pull[side]), 0.0, STAND_RATE * delta)
			_foot_to[side] = 0.0
			_foot_hop[side] = 0.0
			_ft[side] = {}
		ground_m = move_toward(ground_m, 0.0, GROUND_FADE * delta) if delta < 0.1 else 0.0
		hip_terrain = _hip_keep * _terrain_w
		_move_global(_b["Hips"], Vector3(_knee_sway, hip_terrain, 0.0))
		_big_w = move_toward(_big_w, 0.0, delta / 0.6)
		terrain_steep = move_toward(terrain_steep, 0.0, delta * STEEP_RATE)
		return
	# krok: stany kroku z klipem i zmierzoną podporą; poza nimi (postój, kucanie, pchanie) — grunt pod stopą jak dawniej
	var ev := _events_now() if _clip_w > 0.0 else {}
	var stepping := absf(_cyc_rate) > 0.05 and not ev.is_empty()
	var w_target := (float(_aw.get("run", 0.0)) + float(_aw.get("crouch_walk", 0.0))) / maxf(sum, 0.0001) if stepping else 0.0
	# koniec ruchu: postój przejmuje stopy, biodra i model tam, gdzie są, i razem prowadzi je na stopień
	_no_step_t = 0.0 if stepping else _no_step_t + delta
	terrain_step_w = move_toward(terrain_step_w, w_target, delta / 0.15) if _no_step_t < STEP_HOLD else 0.0
	var kf := 1.0 - exp(-FOOT_GROUND_RATE * delta)
	var low := (float(_aw.get("crouch", 0.0)) + float(_aw.get("crouch_walk", 0.0)) + float(_aw.get("revive", 0.0))) / maxf(sum, 0.0001)
	var base := _stand_base() if terrain_step_w < 0.999 else Vector2.ZERO
	var x_was := ground_x_m
	var x_to := 0.0 if stepping else base.y      # rusza: od razu wraca nad ciało
	ground_x_m = move_toward(ground_x_m, x_to, STAND_RATE * delta) if delta < 0.1 else x_to
	var slid := (ground_x_m - x_was) * _to_px(Vector3.RIGHT).x / WP_PER_M
	_slide_left = (x_to - ground_x_m) * _to_px(Vector3.RIGHT).x / WP_PER_M
	var base_abs := _body_y - base.x
	var touched := is_nan(_root_abs)                              # pierwsza klatka na ziemi
	var root_was := base_abs if touched else _root_abs
	_root_abs = base_abs if is_nan(_root_abs) else lerpf(_root_abs, base_abs, 1.0 - exp(-(STAND_UP_RATE.x if base_abs < _root_abs else HIP_TERRAIN_RATE) * delta))
	_root_abs = clampf(_root_abs, _body_y, maxf(base_abs + ROOT_LAG * WP_PER_M, root_was - ROOT_UP_V * WP_PER_M * delta))       # nie nad stopami ciała (zejście ze stopnia) ani głęboko pod gruntem
	var root_stand := (_body_y - _root_abs) / WP_PER_M
	var line_was := (_body_y - _line_abs) / WP_PER_M * (1.0 - _big_w) * terrain_step_w if not is_nan(_line_abs) else 0.0
	_leg_lim = (_gp(_b["LeftUpLeg"]).origin.y + line_was + _dip - _ankle_y - lerpf(FOOT_UNDER_HIP.x, FOOT_UNDER_HIP.y, low)) * WP_PER_M
	var lowest := root_stand
	var limit := lerpf(STAND_STEP.x, STAND_STEP.y, low)
	_edge_flat = stepping and _ev_back and _run_shares().x > 0.5
	for side in ["Left", "Right"]:
		var x := _foot_x(side)
		var z := _sk.get_bone_global_rest(_b[side + "Foot"]).origin.z
		if not (stepping and terrain_step_w > 0.001):
			x = _pull_stand(side, x, z, base.x, limit, slid, delta)
		else:
			_foot_to[side] = 0.0
			_foot_turn = ""
			_foot_hop[side] = 0.0
		var under := _stand_ground(side, x, z) if terrain_step_w <= 0.001 else _ground_at(x, z)
		var g := float(under[0]) if not is_nan(float(under[0])) else 0.0   # brak gruntu w zasięgu sondy: stopa na wysokości ciała
		if terrain_step_w < 0.999 and g < base.x - EDGE_DROP:
			g = base.x                                               # za krawędzią (model cofa się na półkę, obraca, kuca): stopa nie spada na niższy stopień
			under[1] = 0.0
		var target_abs := _body_y - g
		_foot_even[side] = move_toward(float(_foot_even[side]), 1.0 if stepping and bool(under[2]) and _terrain_w >= 1.0 else 0.0, delta / 0.1)
		var tgt_was := float(_foot_grd.get(side, target_abs))
		_foot_grd[side] = target_abs
		var seen := float(_foot_abs.get(side, target_abs))
		if not _foot_abs.has(side):
			_foot_abs[side] = target_abs
		else:
			if bool(under[2]) and absf(target_abs - tgt_was) < SLOPE_FOLLOW:      # gładkie zbocze: stopa sunąca do pozy idzie po nim, nie pod nim ani nad nim
				_foot_abs[side] = float(_foot_abs[side]) + clampf(target_abs - tgt_was, -FOOT_FOLLOW, FOOT_FOLLOW)
			var foot_was := float(_foot_abs[side])
			_foot_abs[side] = maxf(lerpf(foot_was, target_abs, kf if target_abs > foot_was else 1.0 - exp(-STAND_UP_RATE.x * delta)), foot_was - lerpf(STAND_UP_V.x, STAND_UP_V.y, low) * WP_PER_M * maxf(delta, 0.0) if delta < 0.1 else -INF)
			if delta < 0.1 and float(_foot_abs[side]) > foot_was:      # w dół też ruchem, nie przeskokiem
				_foot_abs[side] = minf(float(_foot_abs[side]), foot_was + (FOOT_RISE_V * WP_PER_M + maxf(_body_vy, 0.0)) * delta)
		var g_px := _body_y - float(_foot_abs[side])
		var tilt := float(under[1])
		if stepping and terrain_step_w > 0.001:
			if (_ft[side] as Dictionary).is_empty() and seen < target_abs - 0.5:      # krok zaczyna się, gdy stopa jest jeszcze w górze: schodzi z tej wysokości
				_ft[side] = {"h": seen, "from": seen, "high": true}
			var gs := _step_ground(side, x, z, under, ev, delta, _big_w > 0.5 and _body_vy > BIG_FALL_VY)
			g_px = lerpf(g_px, float(gs[0]), terrain_step_w)
			tilt = lerpf(tilt, float(gs[1]), terrain_step_w)
		else:
			_ft[side] = {}
		_foot_g[side] = clampf(g_px / WP_PER_M, -TERRAIN_DOWN, TERRAIN_UP)
		_foot_tilt[side] = lerpf(float(_foot_tilt[side]), tilt, kf)
		lowest = minf(lowest, (_body_y - float(_foot_abs[side])) / WP_PER_M)
	# postój: biodra schodzą tyle, żeby niższa stopa sięgnęła
	var want_abs := _body_y - maxf(lowest, root_stand - HIP_TERRAIN_MAX) * WP_PER_M
	if touched and _hip_abs > want_abs:                           # opadanie z lotu kończy się tam, gdzie sięgają stopy
		_hip_abs = want_abs
	var hip_was := _hip_abs
	_hip_abs = want_abs if is_nan(_hip_abs) else lerpf(_hip_abs, want_abs, 1.0 - exp(-(STAND_UP_RATE.y if want_abs < _hip_abs else HIP_TERRAIN_RATE) * delta))
	if not is_nan(hip_was) and not stepping and _no_step_t < 0.4 and land_t < 0.0:
		_hip_abs = minf(_hip_abs, hip_was + HIP_DOWN_V * WP_PER_M * delta)
	var shift := clampf((_body_y - _hip_abs) / WP_PER_M, root_stand - HIP_TERRAIN_MAX, TERRAIN_UP)
	var root := root_stand * (1.0 - terrain_step_w)
	if terrain_step_w > 0.001:
		# ruch: biodra na linii terenu (świat), niżej, gdy stopa w podporze nie sięga gruntu
		# linia nie dalej od gruntu niż ROOT_FEET: przepaść albo ściana w oknie obok równego gruntu (bieg od krawędzi dołu) nie zapada modelu
		# — względem gruntu pod środkiem ciała: na dużym stopniu (schodki terenu, 1,3 m) model schodzi, dopiero gdy środek ciała minie krawędź,
		# zamiast kucać przy niej; na drobnych schodach (±0,33 m od linii) ograniczenie prawie nie działa
		var line := _terrain_line()
		if stepping:                                                # w klatce zatrzymania prędkość jest zerowa albo (bieg tyłem) ma już odwrotny znak — kierunek zostaje
			_went_down = _line_slope * _v_skel * px_flip < 0.0          # bez kąta modelu: w połowie obrotu wskazywałby przeciwną stronę niż ruch
		# duży stopień w oknie (schodki terenu 16 px): linia terenu zjeżdżałaby po skosie przez krawędź, zanim ciało ją minie —
		# model jedzie wtedy z ciałem 2D (zeskok w biegu), a lądowanie amortyzują biodra (`_dip_step`); szybko wchodzi, wolno gaśnie
		# (między krawędziami stopni okno ich nie widzi)
		var big_t := 1.0 if _line_riser > BIG_STEP else 0.0
		_big_w = move_toward(_big_w, big_t, delta / (0.08 if big_t > _big_w else 0.6))
		if is_nan(_line_abs) and big_t > 0.0:
			_big_w = 1.0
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
			var start := _gp(_b[side + "UpLeg"]).origin + Vector3.UP * (line_shift + _knee_up)
			var fy := ((_clip_foot[side] as Transform3D).origin.y if _clip_w > 0.0 else _ankle_y) + float(_foot_g[side])   # oba względem stóp ciała
			var reach: float = (float(_leg_len[side][0]) + float(_leg_len[side][1])) * REACH_SLACK
			var dx := _foot_x(side) - start.x
			var dz := _sk.get_bone_global_rest(_b[side + "Foot"]).origin.z - start.z
			var h := sqrt(maxf(reach * reach - dx * dx - dz * dz, 0.0))
			need = maxf(need, (start.y - fy - h) * w)
		_reach_drop = lerpf(_reach_drop, minf(need, REACH_MAX), 1.0 - exp(-REACH_RATE * delta))
		var on_line := clampf(line_shift, -HIP_LINE_MAX, TERRAIN_UP)
		root += on_line * terrain_step_w
		shift = lerpf(shift, on_line - _reach_drop, terrain_step_w)
	else:
		_line_abs = NAN
		_reach_drop = 0.0
		_big_w = move_toward(_big_w, 0.0, delta / 0.6)
		terrain_steep = move_toward(terrain_steep, 0.0, delta * STEEP_RATE)
	if terrain_step_w > 0.001:                                   # postój po ruchu, także krótkim, zaczyna się tam, gdzie są teraz stopy, biodra i model
		_hip_abs = _body_y - shift * WP_PER_M
		_root_abs = _body_y - root * WP_PER_M
		if stepping:
			for side in ["Left", "Right"]:
				_foot_abs[side] = _body_y - float(_foot_g[side]) * WP_PER_M
	shift += _knee_up
	ground_m = root * _terrain_w                                  # grunt stóp i biodra liczone są dalej względem przesuniętego modelu
	for side in ["Left", "Right"]:
		_foot_g[side] = float(_foot_g[side]) - ground_m
	hip_terrain = (shift + _dip) * _terrain_w
	_hip_keep = hip_terrain - ground_m
	_move_global(_b["Hips"], Vector3(_knee_sway, _hip_keep, 0.0))

## Ciało stoi na gruncie pod środkiem albo rogiem (prostokąt 10 px), a nie tylko mija krawędź w locie.
func _touching() -> bool:
	for dx: float in [0.0, 4.9, -4.9]:
		if float(_probe.call(dx)) >= -LAND_TOUCH:                   # NAN (brak gruntu) nie spełnia warunku
			return true
	return false

## Ugięcie po lądowaniu (0..`land_str`): kolana uginają się od pierwszej klatki, bez chwili stania na prostych nogach, i wolniej wracają.
func _land_bend() -> float:
	return (sin(PI * pow(land_t, LAND_EASE)) - 0.22 * sin(TAU * land_t) * land_t) * land_str

## Gładkie zbocze: stopa, do której noga nie sięga (długi krok w dół), staje bliżej bioder na tym samym zboczu — bez tego noga kończyła się
## wyprostowana nad ziemią. Tak samo długi krok pod górę: kostka zostaje pod stawem biodrowym. Zwraca cel stopy przesunięty wzdłuż zbocza
## najmniej, jak trzeba.
func _reach_slope(side: String, target: Vector3) -> Vector3:
	var hip := _gp(_b[side + "UpLeg"]).origin
	var reach: float = (float(_leg_len[side][0]) + float(_leg_len[side][1])) * REACH_SLACK
	var top := hip.y - SLOPE_TOP
	if hip.distance_to(target) <= reach and target.y <= top:
		return target
	var s := _line_slope * signf(_to_px(Vector3.RIGHT).x)
	var near := 1.0
	var far := 0.0
	for i in 8:
		var k := 0.5 * (near + far)
		var dx := (hip.x - target.x) * k
		var p := target + Vector3(dx, s * dx, 0.0)
		if hip.distance_to(p) > reach or p.y > top:
			far = k
		else:
			near = k
	var dx := (hip.x - target.x) * near
	return target + Vector3(dx, s * dx, 0.0)

## Pod ciałem jest gładkie zbocze (nie krawędź stopnia).
func _on_slope() -> bool:
	if not _probe.is_valid():                                       # w locie sondy nie ma
		return false
	var l := float(_probe.call(-3.0))
	var r := float(_probe.call(3.0))
	return not is_nan(l) and not is_nan(r) and absf(r - l) > 0.6 and absf(float(_probe.call(0.0)) - 0.5 * (l + r)) < SMOOTH_PX

## Kucanie i marsz w kucki na zboczu i stopniach: kolana, uda i pośladki nie wchodzą w ziemię ani w narożnik stopnia. Biodra podnoszą się,
## gdy czegoś brakuje (`_hip_lift` od razu, po ułożeniu nóg), i wolno opadają; na stopniach idą z góry trochę wyżej i bardziej w stronę ruchu.
func _knee_clear(delta: float) -> void:
	var low := _run_shares().z
	var steps := _low_on_steps(low)
	var need := _low_need(low, steps)
	var miss := maxf(need, (KNEE_STEP_UP if steps else 0.0) - _knee_up) if not is_nan(need) else -_knee_up
	var sway := 0.0
	if low > 0.3 and _went_down and terrain_step_w > 0.5 and _terrain_w > 0.5 and absf(_line_slope) > 0.1 and not _on_slope():
		sway = KNEE_SWAY * signf(_v_skel) * low
	# pośladki przy ścianie stopnia: biodra odsuwają się od niej tyle, ile trzeba z położenia bez przesunięcia
	if low > 0.3 and _uneven and _terrain_w > 0.5:
		var wall := 0.0
		for q: Vector3 in _seat_points():
			var n := _ground_push(q - Vector3(_knee_sway, 0.0, 0.0), true)
			if absf(n.x) > absf(wall):
				wall = n.x
		wall = clampf(wall * signf(_to_px(Vector3.RIGHT).x), -HIP_SWAY_MAX, HIP_SWAY_MAX)
		if absf(wall) > absf(sway) or wall * sway < 0.0:
			sway = wall
	_knee_sway = lerpf(_knee_sway, sway, 1.0 - exp(-KNEE_SWAY_RATE * delta))
	_knee_up = clampf(_knee_up + miss * (1.0 - exp(-(KNEE_UP_RATE.x if miss > 0.0 else KNEE_UP_RATE.y) * delta)), 0.0, KNEE_UP_MAX)

func _low_on_steps(low: float) -> bool:
	return low > 0.3 and terrain_step_w > 0.0 and absf(_line_slope) > 0.1 and not _on_slope()

## O ile (m) biodra powinny być wyżej w tej pozie; ujemne — o tyle mogą opaść, NAN — nie ma czego pilnować. Ustawia `_knee_hit`.
func _low_need(low: float, steps: bool) -> float:
	_knee_hit = {"Left": 0.0, "Right": 0.0}
	if not _probe.is_valid() or _terrain_w <= 0.5:
		return NAN
	var slope := _on_slope()
	var run_up := low <= 0.3 and slope and terrain_step_w > 0.5 and not _went_down and absf(_line_slope) > 0.3
	var stop := not slope and _uneven and terrain_step_w < 1.0 and (low > 0.3 or _no_step_t < 0.6)
	if not run_up and not stop and not (low > 0.3 and (slope or terrain_step_w > 0.0)):
		return NAN
	var need := -INF
	for side in ["Left", "Right"]:
		var kn := _gp(_b[side + "Leg"]).origin
		var g := float(_probe.call(_to_px(kn).x + ground_x_m * WP_PER_M))
		if is_nan(g):
			continue
		need = maxf(need, g / WP_PER_M + (KNEE_CLEAR_RUN if run_up else KNEE_CLEAR) - kn.y - ground_m)
		if steps or stop:
			_knee_hit[side] = maxf(_knee_corner(kn), _knee_corner(kn.lerp(_gp(_b[side + "Foot"]).origin, 0.3)))
			need = maxf(need, _knee_hit[side])
	if slope and low > 0.3:
		for q: Vector3 in _seat_points():
			var g := float(_probe.call(_to_px(q).x + ground_x_m * WP_PER_M))
			if not is_nan(g):
				need = maxf(need, g / WP_PER_M + SEAT_GAP - q.y - ground_m)
	return need if need > -INF else NAN

## Obrys pośladków i spodu ud w obecnej pozie (układ szkieletu).
func _seat_points() -> Array:
	var back: Vector2 = SEAT_BACK["female" if _char_name.begins_with("female") else "male"]
	var hips: int = _b["Hips"]
	var joint := _sk.get_bone_global_rest(_b["LeftUpLeg"]).origin
	var body := _gp(hips) * _sk.get_bone_global_rest(hips).affine_inverse()
	var out := []
	for z: float in [-SEAT_SIDE, SEAT_SIDE]:
		out.append(body * Vector3(joint.x - back.x, joint.y + 0.1, z))
		out.append(body * Vector3(joint.x - back.x, joint.y - 0.01, z))
	var between := Vector3.ZERO
	for side in ["Left", "Right"]:
		var up_leg: int = _b[side + "UpLeg"]
		var thigh := _gp(up_leg) * _sk.get_bone_global_rest(up_leg).affine_inverse()
		between += 0.5 * (thigh * Vector3(joint.x - 0.5 * (back.x + back.y), joint.y - 0.04, 0.0))
		out.append(thigh * Vector3(joint.x - back.y, joint.y - 0.10, _sk.get_bone_global_rest(up_leg).origin.z))
		out.append(thigh * Vector3(joint.x - 0.8 * back.y, joint.y - 0.18, _sk.get_bone_global_rest(up_leg).origin.z))
	out.append(between)
	return out

## Zaraz po ułożeniu nóg: jeśli kolano albo udo jest w ziemi, biodra idą w górę jeszcze w tej klatce, a nogi układają się od nowa.
func _hip_lift(delta: float) -> void:
	if not _fit_on or not _uneven or _down > 0.01 or _grab_w > 0.01 or _leg_fin.size() < 2:
		return
	var low := _run_shares().z
	var need := _low_need(low, _low_on_steps(low))
	if is_nan(need) or need < 0.004:
		return
	var up := minf(minf(need, KNEE_UP_MAX - _knee_up), HIP_LIFT_V * delta)
	if up <= 0.0:
		return
	_knee_up += up
	_move_global(_b["Hips"], Vector3(0.0, up, 0.0))
	for side in ["Left", "Right"]:
		var fin: Array = _leg_fin[side]
		var foot: int = _b[side + "Foot"]
		_two_bone(_b[side + "UpLeg"], _b[side + "Leg"], foot, _leg_len[side][0], _leg_len[side][1], fin[0], fin[1], _leg_hinge[side], _stand_w)
		_set_global_basis(foot, fin[2])

## W kuckach but trzyma się gruntu: nosek, który dotknął ziemi, stoi w miejscu świata, aż klip go oderwie — w marszu, przy ruszaniu,
## zatrzymaniu i zwrocie, na płaskim, półce i zboczu. Do pozy stopa wraca w powietrzu; na postoju kroczy jedna, gdy druga stoi.
## Tak samo staje postać, która po skoku zostaje w miejscu (`_land_on`): bliższa gruntu stopa od razu trzyma ciężar, druga dochodzi krokiem.
func _latching() -> bool:
	return (_land_on or _run_shares().z > 0.9 and (_anim_key == "crouch" or _anim_key == "crouch_walk")) and _fit_on and _terrain_w >= 1.0 and _climb_free() and not _turn_on \
			and _act_w < 0.01 and _throw_w < 0.01 and _place_w < 0.01 and _stun_s < 0.01 and absf(_to_px(Vector3.RIGHT).x) > 0.5 * WP_PER_M

func _foot_latch(delta: float) -> void:
	_foot_hold(delta)
	_latch_y = _body_y

func _foot_hold(delta: float) -> void:
	var on := _latching() and _leg_fin.size() == 2 and delta < 0.1 and int(_leg_toe["Left"]) >= 0 and int(_leg_toe["Right"]) >= 0
	var drift := _travel + ground_x_m * signf(_to_px(Vector3.RIGHT).x)
	var tip := {}
	var far := {}
	var held := {}
	var ledge := _uneven and not _on_slope()
	for side in ["Left", "Right"]:
		var st: Dictionary = _latch[side]
		if not on:
			st.erase("at")
			st["x"] = float(st.get("pre", 0.0)) * exp(-delta / TOE_BACK.y)
			st["lift"] = 0.0
			st["dy"] = 0.0
			st["tip"] = NAN
			st.erase("y")
			if _braking and _leg_fin.size() == 2 and int(_leg_toe[side]) >= 0:      # hamowanie: tu stoi but, gdy zaraz zacznie się postój
				st["y"] = (_leg_fin[side][0] as Vector3).y + ground_m - _body_y / WP_PER_M
				st["was"] = _gp(_leg_toe[side]).origin.x + drift if _sole_gap(side).x < LATCH_GAP.y else NAN
			else:
				st.erase("was")
			continue
		_set_foot(side, Vector3.ZERO)
		tip[side] = _gp(_leg_toe[side]).origin.x + drift - float(st.get("pre", 0.0))
		var stood := float(st.get("was", NAN))
		if _land_on and not st.has("at") and not is_nan(stood) and absf(stood - float(tip[side])) < LATCH_FAR:
			st["at"] = stood                                             # but stał już w ostatniej klatce biegu: zostaje tam, a nie w pozie po przeskoku
			st["u"] = -1.0
		st.erase("was")
		held[side] = st.has("at") and float(st["u"]) < 0.0
		far[side] = absf(float(st["at"]) - float(tip[side])) if held[side] else 0.0
	if not on:
		return
	var rest := _land_on or _anim_key == "crouch" and _run_shares().y < 0.3
	var air := (_big_w > 0.5 and absf(_body_y - _latch_y) > 0.3) or ground_m < LATCH_AIR                    # ciało jeszcze spada ze stopnia
	var land := ""
	if not air and (_land_on or _anim_key == "crouch") and not bool(held["Left"]) and not bool(held["Right"]):
		land = "Left" if _sole_gap("Left").x <= _sole_gap("Right").x else "Right"      # nic nie niesie ciężaru: bliższa gruntu staje od razu
	for side in ["Left", "Right"]:
		var other := "Right" if side == "Left" else "Left"
		var st: Dictionary = _latch[side]
		var up := float((_toe[side] as Dictionary).get("up", 0.0))      # stopa w locie idzie nad ziemią (`_toe_hold`)
		var gap := maxf(_sole_gap(side).x, up)
		if up < 0.001 and bool((_ft[side] as Dictionary).get("c", false)):
			gap = minf(gap, 0.0)                                         # podpora z butem wystającym za krawędź stopnia
		var off := 0.0
		var lift := 0.0
		if st.has("at"):
			var d := float(st["at"]) - float(tip[side])
			var u := float(st["u"])
			var high := gap                                              # prześwit w miejscu, w którym but stoi: na zboczu grunt jest tam na innej wysokości niż pod pozą
			if u < 0.0 and _uneven and not ledge:
				var toe := _gp(_leg_toe[side]).origin
				high = minf(high, gap + _over_ground(toe + Vector3(d, 0.0, 0.0)) - _over_ground(toe))
			if u < 0.0 and ((high > LATCH_GAP.y and (bool(held[other]) or high > CARRY_MAX)) or (ledge and (_gp(_b[side + "UpLeg"]).origin.y - _gp(_b[side + "Foot"]).origin.y < LATCH_HIP) \
					or ((air or bool(held[other])) and (ledge or _anim_key == "crouch_walk") and not bool((_ft[side] as Dictionary).get("c", rest)) and not bool((_toe[side] as Dictionary).get("on", rest)))) or (absf(d) > LATCH_FAR and not rest) or (rest and absf(d) > (LATCH_REST_LAND if _land_on else LATCH_REST) and bool(held[other]) and float(far[side]) >= float(far[other]))):
				u = 0.0
				held[side] = false
				st["t"] = -delta
				st["amp"] = 0.0
				st["from"] = Vector2(d, float(st.get("v", 0.0)) / delta)      # dalej prowadzi klip; przesunięcie z chwili oderwania zanika
			if u >= 0.0:
				var soft := 0.0                                              # rusza z miejsca, nie od razu z prędkością klipu
				u += delta / (LATCH_T.x if rest or ledge else (LATCH_T.y if _uneven else LATCH_T.z))
				var t0: Vector2 = st["from"]
				st["t"] = float(st["t"]) + delta
				soft = clampf(float(st["t"]) / LATCH_SOFT, 0.0, 1.0)
				off = t0.x * (1.0 - smoothstep(0.0, 1.0, u)) + t0.y * LATCH_SOFT * soft * (1.0 - soft) * (1.0 - soft)
				st["amp"] = clampf(maxf(absf(t0.x) / 0.15, absf(float(tip[side]) - float(st.get("clip", tip[side]))) / delta / LATCH_FAST), float(st["amp"]), 1.0)
				if rest and _uneven and not ledge and absf(t0.x) > 0.5 * LATCH_REST:
					st["amp"] = 1.0                                          # na zboczu mały krok na postoju schodzi też w dół: bez pełnego uniesienia but szorowałby po gruncie
				lift = LATCH_LIFT * float(st["amp"]) * sin(PI * pow(clampf(u, 0.0, 1.0), 0.6))
				var was := float(st.get("tip", NAN))
				if not is_nan(was):                                           # poza zmienia się szybciej niż noga: stopa ją dogania
					off = was + clampf(float(tip[side]) + off - was, -LATCH_RUN * delta, LATCH_RUN * delta) - float(tip[side])
				# noga nie sięga dalej niż wyprostowana: inaczej but unosiłby się po łuku, zamiast wracać do pozy
				var ankle := (_leg_fin[side][0] as Vector3).x - float(st.get("pre", 0.0))
				var hip := _gp(_b[side + "UpLeg"]).origin - (_leg_fin[side][0] as Vector3)
				var reach := sqrt(maxf(pow(LATCH_REACH * (float(_leg_len[side][0]) + float(_leg_len[side][1])), 2.0) - hip.y * hip.y, 0.0))
				hip.x += (_leg_fin[side][0] as Vector3).x
				if (float(st["t"]) > 0.0 or float(st.get("gap", 0.0)) > LATCH_AIR_FOOT) and absf(ankle + off - hip.x) > maxf(reach, absf(ankle - hip.x)):
					off = hip.x + maxf(reach, absf(ankle - hip.x)) * signf(ankle + off - hip.x) - ankle      # ale nigdy bliżej niż poza
				if (u >= 1.0 and (absf(off) < 0.02 or gap < LATCH_GAP.x)) or (u > 0.7 and lift < 0.02 and not is_nan(float(st.get("end", NAN)))) or (u > 0.5 and bool((_toe[side] as Dictionary).get("on", false))):
					st.erase("at")
			else:
				off = d
			st["u"] = u
		if not st.has("at") and lift < 0.02 and (gap < LATCH_GAP.x or (up < 0.001 and gap < CARRY_MAX and not is_nan(float(st.get("end", NAN))))):
			st["at"] = float(tip[side]) + off
			var end := float(st.get("end", NAN))                         # but dotknął gruntu już w poprzedniej klatce (`_foot_carry`)
			if not is_nan(end) and absf(end - float(tip[side])) < LATCH_JUMP:
				st["at"] = end
				off = end - float(tip[side])
			st["u"] = -1.0
		if side == land and (not st.has("at") or float(st["u"]) >= 0.0) and gap - lift < CARRY_MAX:
			st["at"] = float(tip[side]) + off
			st["u"] = -1.0
			st["lift"] = 0.0
			lift = 0.0
		var stands := st.has("at") and float(st["u"]) < 0.0
		held[side] = stands
		lift = maxf(lift, float(st.get("lift", 0.0)) - TOE_DOWN * delta)
		st["lift"] = lift
		st["tip"] = float(tip[side]) + off
		st["clip"] = float(tip[side])
		st["v"] = off - float(st.get("x", off))
		st["x"] = off
		var move := off - float(st.get("pre", 0.0))
		if absf(move) > 0.0005:
			_set_foot(side, Vector3(move, 0.0, 0.0))
		var now := _sole_gap(side)
		var dy := 0.0
		if stands:
			var over := (LATCH_SLOPE.y if rest else LATCH_SLOPE.x) if _uneven and not ledge else 0.0
			dy = clampf(lift + over - now.x, -maxf(now.y - over, 0.0), CARRY_MAX)
			_carry[side] = 0.0
			if now.x > CARRY_MAX or absf(dy) < 0.006:
				dy = 0.0
		else:
			dy = clampf(maxf(lift, up) - now.x, 0.0, maxf(lift, up) + CARRY_MAX)
		dy = move_toward(float(st.get("dy", 0.0)), dy, (LATCH_V if ledge else LEG_CLEAR_RATE.x) * delta)
		var y := (_leg_fin[side][0] as Vector3).y + ground_m - _body_y / WP_PER_M      # świat: razem z ruchem pozy stopa nie podskakuje szybciej
		if ledge or _land_on:
			dy = minf(dy, maxf(float(st.get("y", y)) + LATCH_V * delta - y, -maxf(now.y, 0.0)))
		if _uneven and st.has("at") and not stands:
			dy = maxf(dy, float(st.get("y", y)) - LATCH_RUN * delta - y)
		st["dy"] = dy
		st["y"] = y + dy
		st["gap"] = now.x + dy
		if absf(dy) > 0.001:
			_set_foot(side, Vector3(0.0, dy, 0.0))

## W biegu but, który jedzie nad ziemią z prędkością ciała, nie dotyka jej: na zboczu (tyłem w dół czubek szurał nawet 2 m) i tuż przed
## podporą klip prowadzi go za nisko. Uniesienie znika, gdy but zwalnia do podpory.
func _swing_clear(delta: float) -> void:
	var ready := _leg_fin.size() == 2 and delta < 0.1 and _fit_on and int(_leg_toe["Left"]) >= 0 and int(_leg_toe["Right"]) >= 0
	var on := ready and _anim_key == "run" and _run_shares().x > 0.5 and _terrain_w >= 1.0 and _climb_free() and not _turn_on \
			and _down < 0.01 and _grab_w < 0.01 and absf(_to_px(Vector3.RIGHT).x) > 0.5 * WP_PER_M
	var drift := _travel + ground_x_m * signf(_to_px(Vector3.RIGHT).x)
	for side in ["Left", "Right"]:
		var st: Dictionary = _skim[side]
		if not ready:
			st.clear()
			continue
		var need := 0.0
		if on:
			var x := _gp(_leg_toe[side]).origin.x + drift
			var v := maxf(absf(x - float(st.get("x", x))) / maxf(delta, 0.001), float(st.get("v", 0.0)) - SWING_DROP * delta)      # nosek zwalnia na chwilę, gdy stopa się obraca: but nie opada
			var clear := SWING_CLEAR.x if not bool((_ft[side] as Dictionary).get("c", false)) else SWING_CLEAR.y
			clear = maxf(clear, SWING_REACH * (_reach_off[side] as Vector3).y * float(_foot_even[side]) * _back_w)      # tyłem w dół noga nie sięga tam, gdzie klip: łuk, który opada, gdy zasięg wraca
			var room := _gp(_b[side + "UpLeg"]).origin.y - FOOT_UNDER_HIP.y - (_leg_fin[side][0] as Vector3).y      # nie pod samo biodro
			need = clampf(clear * smoothstep(SWING_V.x, SWING_V.y, v) - _sole_gap(side).x, 0.0, maxf(room, 0.0))
			st["x"] = x
			st["v"] = v
		else:
			st.erase("x")
			st.erase("v")
		var was := float(st.get("up", 0.0))
		var y := (_leg_fin[side][0] as Vector3).y - _gp(_b["Hips"]).origin.y
		var way := (y - float(st.get("y", y))) * signf(need - was)      # poza sama rusza stopę w tę stronę: uniesienie dokłada mniej, bez szarpnięcia
		st["y"] = y
		st["up"] = move_toward(was, need, maxf(SWING_RATE.x * delta - maxf(way, 0.0), SWING_RATE.y * delta))
		if float(st["up"]) > 0.001:
			_set_foot(side, Vector3(0.0, float(st["up"]), 0.0))

## But w kuckach stoi na gruncie (`_foot_latch`) albo ma stać według klipu (`_toe_hold`).
func _stands(side: String) -> bool:
	var st: Dictionary = _latch[side]
	return st.has("at") and float(st["u"]) < 0.0 if _latching() else bool((_toe[side] as Dictionary).get("on", false))

## Stopa wraca w powietrzu do pozy (`_foot_latch`).
func _stepping_back(side: String) -> bool:
	return float((_latch[side] as Dictionary).get("lift", 0.0)) > 0.0

## Przesuwa gotową stopę (`_leg_fin`) o `by`; obrót zostaje, z ograniczeniem skrętu kostki z poprzedniej klatki (`_align_knees`), więc prześwit liczy się z tej stopy, którą widać.
func _set_foot(side: String, by: Vector3) -> void:
	var fin: Array = _leg_fin[side]
	fin[0] = (fin[0] as Vector3) + by
	_two_bone(_b[side + "UpLeg"], _b[side + "Leg"], _b[side + "Foot"], _leg_len[side][0], _leg_len[side][1], fin[0], fin[1], _leg_hinge[side], _stand_w)
	_set_global_basis(_b[side + "Foot"], (_ankle_fix[side] as Basis) * (fin[2] as Basis))

## Marsz w kucki to nie bieg: gdy obie stopy są nad ziemią (zmiana nogi, zatrzymanie), niższa z nich schodzi na grunt.
func _foot_carry(delta: float) -> void:
	var on := _fit_on and _terrain_w >= 1.0 and _run_shares().z > 0.3 and _down < 0.01 and _grab_w < 0.01 and _leg_fin.size() == 2 \
			and (not _uneven or _on_slope() or bool((_toe["Left"] as Dictionary).get("on", false)) or bool((_toe["Right"] as Dictionary).get("on", false))) \
			and absf(_to_px(Vector3.RIGHT).x) > 0.5 * WP_PER_M
	var gap := {}
	var free := {}
	if on:
		for side in ["Left", "Right"]:
			var g := _sole_gap(side)
			gap[side] = g.x
			free[side] = maxf(g.y, 0.0)
	var low := "" if gap.is_empty() else ("Left" if float(gap["Left"]) <= float(gap["Right"]) else "Right")
	var on_l := _stands("Left")
	if low != "" and on_l != _stands("Right"):
		low = "Left" if on_l else "Right"                             # ciężar przejmuje stopa, która staje, a nie ta, która się właśnie odrywa
	for side in ["Left", "Right"]:
		var want := 0.0
		if side == low and not _stepping_back(side) and float(gap[side]) > CARRY_GAP and float(gap[side]) < CARRY_MAX:
			want = float(gap[side]) - CARRY_GAP
		var was := float(_carry[side])
		var now := move_toward(was, want, (CARRY_RATE.x if want > was else CARRY_RATE.y) * delta)
		if not free.is_empty():
			now = minf(now, float(free[side]))                       # ani but, ani łydka nie wchodzi przy tym w grunt
		_carry[side] = now
		var st: Dictionary = _latch[side]
		st["end"] = float(st.get("tip", NAN)) if on and float(gap[side]) - now < LATCH_GAP.x else NAN
		if now < 0.001 or _leg_fin.size() < 2:
			continue
		var fin: Array = _leg_fin[side]
		var foot: int = _b[side + "Foot"]
		_two_bone(_b[side + "UpLeg"], _b[side + "Leg"], foot, _leg_len[side][0], _leg_len[side][1], (fin[0] as Vector3) + Vector3.DOWN * now, fin[1], _leg_hinge[side], _stand_w)
		_set_global_basis(foot, fin[2])

## Prześwit (m, w pionie) nad gruntem w obecnej pozie: x — podeszwy, y — podeszwy z jej zewnętrzną krawędzią i łydki.
func _sole_gap(side: String) -> Vector2:
	var foot: int = _b[side + "Foot"]
	var rest := _sk.get_bone_global_rest(foot)
	var at := _gp(foot)
	var turn := at.basis.orthonormalized() * rest.basis.orthonormalized().inverse()
	var toe: int = _leg_toe[side]
	var toe_r := _sk.get_bone_global_rest(toe).origin - rest.origin if toe >= 0 else Vector3(0.14, -0.045, 0.0)
	var tip := _gp(toe).origin if toe >= 0 else at.origin + turn * toe_r
	var back: Vector2 = LEG_BACK.get(_char_name, Vector2(0.14, 0.13))
	var edge := turn * Vector3(0.0, 0.0, 0.05 * signf(rest.origin.z))
	var up := (_gp(_b[side + "Leg"]).origin - at.origin).normalized()
	var rear := Vector3(-up.y, up.x, 0.0).normalized()
	var size := float(_leg_len[side][1]) / 0.454
	var sole := [at.origin + turn * Vector3(0.6 * toe_r.x, 0.004 - rest.origin.y, 0.0), at.origin + turn * Vector3(0.2 * toe_r.x, 0.012 - rest.origin.y, 0.0), at.origin + turn * Vector3(-0.5 * back.x, 0.012 - rest.origin.y, 0.0), tip + turn * Vector3(0.01, 0.005 - rest.origin.y - toe_r.y, 0.0), at.origin + turn * Vector3(-back.x, 0.035 - rest.origin.y, 0.0)]
	var out := Vector2(INF, INF)
	for q: Vector3 in sole:
		out.x = minf(out.x, _over_ground(q))
	for q: Vector3 in sole:
		out.y = minf(out.y, _over_ground(q + edge))
	for h: float in [0.02, 0.07, 0.13, 0.25, 0.36]:
		out.y = minf(out.y, _over_ground(at.origin + rear * (back.x if h < 0.1 else back.y) + up * h * size) - CARRY_CALF)
	out.y = minf(out.x, out.y)
	return out

func _over_ground(p: Vector3) -> float:
	var g := _flat_g if not _uneven else float(_probe.call(_to_px(p).x + ground_x_m * WP_PER_M))
	return p.y + ground_m - g / WP_PER_M if not is_nan(g) else INF

## O ile (m) kolano w punkcie `kn` musi się podnieść, żeby jego bryła nie wchodziła w stopień pod sobą ani w narożnik obok.
func _knee_corner(kn: Vector3, r := KNEE_R) -> float:
	var x := _to_px(kn).x + ground_x_m * WP_PER_M
	var y := kn.y + ground_m
	var g := float(_probe.call(x))
	if is_nan(g):
		return 0.0
	var need := maxf(g / WP_PER_M + r - y, 0.0)
	for dir: float in [1.0, -1.0]:
		var top := float(_probe.call(x + dir * r * WP_PER_M))
		if is_nan(top):
			continue
		if top - g > KNEE_EDGE:                                     # stopień obok kolana
			var free := 0.0
			var wall := r
			for i in 4:
				var mid := 0.5 * (free + wall)
				if float(_probe.call(x + dir * mid * WP_PER_M)) - g > KNEE_EDGE:
					wall = mid
				else:
					free = mid
			var deep := top / WP_PER_M - y
			var w := clampf(1.0 - 1.5 * wall * maxf(deep, 0.0) / (r * r), 0.0, 1.0)      # głęboko obok ściany nie ma czego podnosić
			need = maxf(need, (deep + sqrt(r * r - wall * wall)) * w)
	return need

## Schodzenie w kucki po stopniach: stopa w locie opada na niższy stopień dopiero, gdy kolano minie narożnik wyższego. Zwraca uniesienie stopy (m).
func _knee_lift_step(side: String, target: Vector3, pole: Vector3, delta: float) -> float:
	var was := float(_knee_lift[side])
	var low := clampf((_run_shares().z - 0.3) / 0.4, 0.0, 1.0) * terrain_step_w
	var lift := maxf(was - KNEE_LIFT.y * delta, 0.0)               # od obecnego uniesienia: kolano nad krawędzią nie opada w narożnik
	_knee_land_t[side] = float(_knee_land_t[side]) + delta if bool((_ft[side] as Dictionary).get("c", false)) else 0.0
	if low > 0.0 and _probe.is_valid() and absf(_line_slope) > 0.1 and not _on_slope() and float(_knee_land_t[side]) < KNEE_LIFT_T:
		var la: float = _leg_len[side][0]
		var lb: float = _leg_len[side][1]
		var hip := _gp(_b[side + "UpLeg"]).origin
		for i in 5:
			var d := target + Vector3.UP * lift - hip
			var dist := clampf(d.length(), absf(la - lb) + 0.001, (la + lb) * 0.999)
			var dn := d.normalized()
			var x := (la * la - lb * lb + dist * dist) / (2.0 * dist)
			var pv := (pole - dn * pole.dot(dn)).normalized()
			var need := _knee_corner(hip + dn * x + pv * sqrt(maxf(la * la - x * x, 0.0)), KNEE_R + 0.015)
			if need < 0.003:
				break
			lift = minf(lift + 1.3 * need, KNEE_LIFT.x)
	lift = minf(lift, was + KNEE_LIFT_V * delta)
	_knee_lift[side] = lift
	return lift * low

## But i łydka nie wchodzą w zbocze ani w stopień: po ułożeniu nogi obrys buta (czubek, śródstopie, pięta) i tył goleni porównujemy z gruntem,
## a stopa odsuwa się najkrótszą drogą — w górę albo od ściany stopnia. Na płaskim nic nie robi.
func _leg_clear(side: String, target: Vector3, pole: Vector3, kneel: float, delta: float) -> void:
	var was: Vector3 = _leg_off[side]
	var off := Vector3.ZERO
	var on := (_uneven or _run_shares().z > 0.3) and _fit_on and _terrain_w > 0.5 and _down < 0.01 and _grab_w < 0.01 and kneel < 0.01 and not _climbing()
	var foot: int = _b[side + "Foot"]
	var fwd := _to_px(Vector3.RIGHT).x / WP_PER_M                 # −1..1: oś szkieletu w poziomie ekranu (w obrocie bliżej zera)
	if on and absf(fwd) > 0.5:
		var la: float = _leg_len[side][0]
		var lb: float = _leg_len[side][1]
		var hip := _gp(_b[side + "UpLeg"]).origin
		var foot_t := _gp(foot)
		var rest := _sk.get_bone_global_rest(foot)
		var turn := foot_t.basis.orthonormalized() * rest.basis.orthonormalized().inverse()
		var toe_r := _sk.get_bone_global_rest(_leg_toe[side]).origin - rest.origin if int(_leg_toe[side]) >= 0 else Vector3(0.14, -0.045, 0.0)
		var size := lb / 0.454
		var back: Vector2 = LEG_BACK.get(_char_name, Vector2(0.14, 0.13))
		var ball := turn * Vector3(0.6 * toe_r.x, 0.004 - rest.origin.y, 0.0)
		var tip := (_gp(_leg_toe[side]).origin - foot_t.origin if int(_leg_toe[side]) >= 0 else turn * toe_r) + turn * Vector3(0.01, 0.005 - rest.origin.y - toe_r.y, 0.0)
		var edge := turn * Vector3(0.0, 0.0, 0.05 * signf(rest.origin.z) * terrain_step_w)
		var heel_f := turn * Vector3(-back.x, 0.035 - rest.origin.y, 0.0)
		for i in 4:
			var at := target + off
			var d := at - hip
			var dist := clampf(d.length(), absf(la - lb) + 0.001, (la + lb) * 0.999)
			var dn := d.normalized()
			var ankle := hip + dn * dist
			var x := (la * la - lb * lb + dist * dist) / (2.0 * dist)
			var pv := (pole - dn * pole.dot(dn)).normalized()
			var up := (hip + dn * x + pv * sqrt(maxf(la * la - x * x, 0.0)) - ankle).normalized()      # goleń od kostki do kolana
			var rear := Vector3(-up.y, up.x, 0.0).normalized()
			var heel := heel_f.lerp(rear * back.x + up * (0.035 - rest.origin.y), 0.55)
			var push := Vector2.ZERO
			for q: Vector3 in [ankle + ball, ankle + ball + edge, ankle + tip, ankle + tip + edge, ankle + heel, ankle + heel + edge, ankle + rear * back.x + up * 0.02, ankle + rear * back.x + up * 0.07 * size,
					ankle + rear * back.y + up * 0.13 * size, ankle + rear * back.y + up * 0.19 * size, ankle + rear * back.y + up * 0.25 * size, ankle + rear * back.y * 0.85 + up * 0.36 * size]:
				var n := _ground_push(q)
				if absf(n.x) > absf(push.x):
					push.x = n.x
				push.y = maxf(push.y, n.y)
			if push.length() < 0.002:
				break
			off += Vector3(push.x * signf(fwd), push.y, 0.0) * 1.15
			off = off.limit_length(LEG_CLEAR_MAX)
	off = was.move_toward(off, ((LEG_CLEAR_RATE.x if _no_step_t <= 0.0 else LEG_CLEAR_RATE.z) if off.length() > was.length() else LEG_CLEAR_RATE.y) * delta)
	var seen := float((_latch[side] as Dictionary).get("y", NAN))
	if _no_step_t > 0.0 and not is_nan(seen) and _latching():      # na postoju razem z gruntem pod stopą nie szybciej niż `LATCH_UP`, po biegu i skoku `LATCH_V`
		off.y = minf(off.y, maxf(seen + (LATCH_V if _land_on else LATCH_UP) * delta - (target.y + ground_m - _body_y / WP_PER_M), 0.0))
	_leg_off[side] = off
	var basis := _gp(foot).basis.orthonormalized()
	_leg_fin[side] = [target + off, pole, basis]
	if off.length() < 0.001:
		return
	_two_bone(_b[side + "UpLeg"], _b[side + "Leg"], foot, _leg_len[side][0], _leg_len[side][1], target + off, pole, _leg_hinge[side], _stand_w)
	_set_global_basis(foot, basis)

## Najkrótsze wyjście punktu z gruntu (m, świat): x — w bok od ściany stopnia, y — w górę. `aside` — w bok, jeśli ściana jest blisko.
func _ground_push(p: Vector3, aside := false) -> Vector2:
	var x := _to_px(p).x + ground_x_m * WP_PER_M
	var y := (p.y + ground_m) * WP_PER_M
	if not _uneven:
		return Vector2(0.0, maxf(_flat_g - y, 0.0) / WP_PER_M)
	var g := float(_probe.call(x))
	if is_nan(g) or g - y <= 0.0:
		return Vector2.ZERO
	var deep := g - y
	for e: float in [0.5, 1.0, 1.5, 2.0, 2.5, 3.0]:
		if e >= deep and not aside:
			break
		for dir: float in [1.0, -1.0]:
			var s := float(_probe.call(x + dir * e))
			if not is_nan(s) and s <= y and g - s > KNEE_EDGE:
				return Vector2(dir * e / WP_PER_M, 0.0)
	return Vector2(0.0, deep / WP_PER_M)

## Prędkość ciała 2D w pionie i sprężyste ugięcie bioder po lądowaniu z zeskoku z dużego stopnia (bieg dalej, bez pozy lotu i przysiadu):
## lądowanie z prędkością v daje ugięcie z prędkością DIP_K·v, sprężyna DIP_W / DIP_Z wraca w ok. 0,2 s. Teleport (skok y) się nie liczy.
func _dip_step(delta: float) -> void:
	var vy := 0.0
	_body_dt += delta
	if _body_y == _body_prev and _body_dt < BODY_TICK:
		vy = _body_vy                                               # klatka obrazu między krokami fizyki (ponad 60 kl./s): ciało nie stanęło
	else:
		if _body_dt > 0.0 and not is_nan(_body_y) and not is_nan(_body_prev):
			vy = (_body_y - _body_prev) / _body_dt
		_body_prev = _body_y
		_body_dt = 0.0
	var soft := lerpf(1.0, DIP_CROUCH, _run_shares().z)
	if _big_w > 0.1 and _body_vy > BIG_FALL_VY * 2.0 and _body_vy < 600.0 and vy < _body_vy * 0.3:
		_dip_v -= DIP_K * soft * (_body_vy - maxf(vy, 0.0)) / WP_PER_M * _big_w
	_body_vy = vy
	var a := -DIP_W * DIP_W * _dip - 2.0 * DIP_Z * DIP_W * _dip_v
	_dip_v += a * delta
	_dip += _dip_v * delta
	if _dip < -DIP_MAX * soft:
		_dip = -DIP_MAX * soft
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
	if (planted <= 0.995 and _stand_w < 0.001) or _down >= 0.12 or _grab_w >= 0.01 or _climbing() or place_t >= 0.0:
		return
	var unarmed_idle := _static_unarmed_idle()
	# czeka na swoją kolej przy stanowisku: bez broni w rękach stoi prosto, z biodrami nad stopami; stopy się przy tym nie ruszają
	var calm := smoothstep(0.0, 1.0, _calm_w) * _stand_w * (1.0 - smoothstep(0.0, 0.12, _down))
	if calm > 0.0:
		var mid := 0.5 * ((_stand_foot["Left"] as Transform3D).origin.x + (_stand_foot["Right"] as Transform3D).origin.x)
		_move_global(_b["Hips"], Vector3((mid - _gp(_b["Hips"]).origin.x) * calm, 0.0, 0.0))
	var drop := -INF if unarmed_idle or calm > 0.0 else 0.0
	for side in ["Left", "Right"]:
		var start := _gp(_b[side + "UpLeg"]).origin
		var target := (_clip_foot[side] as Transform3D).origin if _clip_w > 0.0 else Vector3(_origin_x, _ankle_y, _sk.get_bone_global_rest(_b[side + "Foot"]).origin.z)
		var stand_tgt := (_stand_foot[side] as Transform3D).origin
		if unarmed_idle:
			stand_tgt.x = _origin_x + (0.006 if side == "Left" else -0.008)
		target = target.lerp(stand_tgt, _stand_w)
		target.x += float(_foot_pull[side])
		target.y = lerpf(target.y, _ankle_y, planted) + float(_foot_g[side]) * _terrain_w
		var la: float = _leg_len[side][0]
		var lb: float = _leg_len[side][1]
		# Bez broni (warsztat/podgląd): kompensacja wbudowanego wygięcia spodni Meshy (mężczyźni i hazmat 4,5°, kobiety scav/medic 9,5° — wszystkie 6 profili w `aaa_02` stoją idealnie pionowo!). Z bronią i przy pompowaniu: 12,1° (`test_standing_legs`, `test_pump_pose`)
		var fem_straight := _char_name == "female_scav" or _char_name == "female_medic"
		var bend_deg := (9.5 if fem_straight else 4.5) if unarmed_idle else lerpf(12.1, CALM_KNEE, calm)
		var reach := lerpf((la + lb) * 0.995, sqrt(la * la + lb * lb + 2.0 * la * lb * cos(deg_to_rad(bend_deg))), _stand_w)
		var horizontal := Vector2(target.x - start.x, target.z - start.z).length_squared()
		var height := sqrt(maxf(reach * reach - horizontal, 0.0))
		drop = maxf(drop, start.y - target.y - height)
	if drop < 0.0 and not unarmed_idle:
		drop *= calm                                              # z bronią biodra nigdy nie idą w górę
	if drop != 0.0 and is_finite(drop):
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
	var cb_ground_drop := 0.0
	if _clip_w > 0.0 and float(_aw.get("crouch_walk", 0.0)) > 0.35 and _back_w > 0.35 and _down < 0.01 and _grab_w < 0.01 and not _climbing():
		var min_fy := minf((_clip_foot["Left"] as Transform3D).origin.y, (_clip_foot["Right"] as Transform3D).origin.y)
		if min_fy > _ankle_y:
			cb_ground_drop = min_fy - _ankle_y
	var moving := _moving_share()
	var place_kn := smoothstep(0.10, 0.34, _place_u) * (1.0 - smoothstep(0.72, 0.94, _place_u)) * _place_w * (1.0 - moving)
	var act_leg := _act_w * (1.0 - _clip_down)
	var kneel_k := maxf(place_kn, act_leg if _act_kind in KNEEL_KINDS else 0.0)
	var back_low := smoothstep(0.1, 0.6, _back_w) * smoothstep(0.1, 0.6, float(_aw.get("crouch_walk", 0.0)) / maxf(sum, 0.0001))
	var back_run_w := smoothstep(0.1, 0.6, _back_w) * smoothstep(0.1, 0.6, float(_aw.get("run", 0.0)) / maxf(sum, 0.0001))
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
		if mlw > 0.001:                                           # podciąganie na pomost: kolana wysoko pod klatkę z prześwitem 6 cm przed ładownicami
			off.y += (0.24 if side == "Right" else 0.16) * mlw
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
			target.x = _stretch_x(side, target.x) + float((_toe[side] as Dictionary).get("x", 0.0))      # krok rozsunięty / zsunięty wokół środka toru stopy (`_step_rate`)
			rest_gb = cf.basis
			# kolano tam, gdzie w klipie (leżenie na plecach, przyklęk): bez tego IK wyginałoby je zawsze do przodu
			var ck: Vector3 = _clip_knee[side]
			if ck.length() > 0.02:
				pole = pole.lerp(ck.normalized(), _clip_w)
				if pole.length() < 0.05:
					pole = ck
		var planted := (float(_aw.get("idle", 0.0)) + float(_aw.get("crouch", 0.0))) / maxf(sum, 0.0001)
		if planted > PLANTED_FROM and _down < 0.01 and _grab_w < 0.01 and not _climbing():
			# statyczna postawa: podparcie na ziemi, bez pionowego pływania klipu; opada na nią, gdy klip postoju przejmuje pozę
			target.y = lerpf(target.y, _ankle_y, smoothstep(PLANTED_FROM, 0.97, planted))
		elif _down < 0.01 and _grab_w < 0.01 and not _climbing() and (float(_aw.get("run", 0.0)) + float(_aw.get("crouch_walk", 0.0))) / maxf(sum, 0.0001) > 0.5:
			target.y = maxf(target.y - cb_ground_drop, _ankle_y) # stopa w biegu nie zapada się pod podłoże, a w marszu tyłem w kucaniu jedna stoi
			# tyłem stopa idzie nisko: w nagraniu unosi się zbyt wysoko przed ciałem
			target.y = lerpf(target.y, minf(target.y, _ankle_y + 0.045), back_low)
			if wade_depth > 0.02:
				# brodzenie: opór wody, więc stopa unosi się niżej
				var raw_lift := maxf(target.y - _ankle_y, 0.0)
				var lift := clampf(raw_lift * 1.25, 0.0, 0.14) if raw_lift > 0.02 else raw_lift
				target.y = _ankle_y + lift
			# utykanie: chora lewa stopa sunie nisko nad ziemią; długość kroku zostaje z klipu, inaczej stopy ślizgają się po ziemi
			var lw_leg := _limp_run()
			if lw_leg > 0.001:
				target.y = lerpf(target.y, _ankle_y + clampf(target.y - _ankle_y, 0.0, 0.018 if side == "Left" else 0.11), lw_leg)
		if _stand_w > 0.001:
			var support: Transform3D = _stand_foot[side]
			var sup_pos := support.origin
			if _static_unarmed_idle():
				sup_pos.x = _origin_x + (0.006 if side == "Left" else -0.008)  # stopy pod biodrami: proste kolana w podglądzie z boku
			target = target.lerp(sup_pos, _stand_w)
			rest_gb = rest_gb.orthonormalized().slerp(support.basis, _stand_w)
			var outward := -1.0 if side == "Left" else 1.0
			pole = pole.lerp(Basis(Vector3.UP, -outward * deg_to_rad(3.0)) * Vector3.RIGHT, _stand_w)
		# praca nóg w akcjach: przesunięcia stóp narastają i gasną z wagą nakładki
		var left: bool = side == "Left"
		if _throw_w > 0.001:
			var stay := _throw_w * (1.0 - smoothstep(0.05, 0.35, moving))
			var step := smoothstep(0.08, 0.52, _throw_u) * stay
			var wind := smoothstep(0.0, 0.28, _throw_u) * (1.0 - smoothstep(0.32, 0.52, _throw_u)) * stay
			target.x += 0.35 * step - 0.04 * wind if left else -0.22 * step - 0.14 * wind
			if not left:
				tilt -= deg_to_rad(8.0) * step
			# w biegu: wyrzut na przedniej lewej stopie; krok klipu zostaje widoczny
			var lunge_w := smoothstep(0.44, 0.54, _throw_u) * (1.0 - smoothstep(0.62, 0.90, _throw_u)) * _throw_w * smoothstep(0.35, 0.8, moving) * 0.5
			target.x = lerpf(target.x, _origin_x + (0.35 if left else -0.30), lunge_w)
			target.y = lerpf(target.y, _ankle_y + (0.0 if left else 0.068), lunge_w)
		if draw_t >= 0.0:
			var d_sh := sin(PI * clampf(draw_t, 0.0, 1.0)) * _stand_w
			target += Vector3(0.14 * d_sh, 0.0, 0.0) if left else Vector3(-0.20 * d_sh, 0.0, 0.03 * d_sh)
		match _act_kind if act_leg > 0.001 else "":
			"generator":
				target = target.lerp(Vector3(_origin_x + 0.18, _ankle_y, rest_foot.z - 0.02) if left else Vector3(_origin_x - 0.28, _ankle_y, rest_foot.z + 0.06), act_leg)
			"barricade":
				target = target.lerp(Vector3(_origin_x + (0.20 if left else -0.18), _ankle_y, target.z), act_leg)
			"self_heal":
				target = target.lerp(Vector3(_origin_x + (0.10 if left else -0.08), _ankle_y, target.z), act_leg)
		if _stun_s > 0.001 and _down < 0.01:                          # ogłuszenie: chwiejny, szeroki rozkrok
			target += Vector3(0.16, 0.0, -0.05) * _stun_s if left else Vector3(-0.18, 0.0, 0.08) * _stun_s
		if kneel_k > 0.001 and _down < 0.01 and _grab_w < 0.01:
			# przyklęk na prawe kolano: lewa stopa płasko pod kolanem, prawa goleń leży, stopa oparta na czubku buta
			target = target.lerp(Vector3(_origin_x + 0.34, _ankle_y, rest_foot.z) if left else _kneel_ankle(side, rest_foot.z), kneel_k)
			pole = pole.normalized().lerp(Vector3(1.0, 0.25, -0.10).normalized() if left else Vector3(0.75, -0.66, 0.05).normalized(), kneel_k)
		if _clip_w > 0.0:
			target = _plant_foot(side, target, sum) + Vector3(float((_latch[side] as Dictionary).get("pre", 0.0)), 0.0, 0.0)                     # po pozie postoju: przytrzymana stopa nie sunie do rozkroku postoju
		target = _turn_foot(side, target)                           # zwrot na postoju (A3a): stopy stoją w świecie, potem krok w miejscu
		_foot_tgt[side] = target
		target += _hit_step_off(side) * planted                     # krok ratunkowy po ciosie (A1) — tylko w postoju; druga stopa stoi
		target += _acc_step_off(side) * planted                     # pół kroku tylnej stopy przy strzale z ciężkiej broni (A4)
		if _terrain_w > 0.001:                                    # stopa na gruncie pod sobą (zbocze, stopień) z nachyleniem do skosu
			target.x += float(_foot_pull[side])
			target.y += float(_foot_g[side]) * _terrain_w + float(_foot_hop[side])
			tilt += float(_foot_tilt[side]) * _terrain_w
			if terrain_step_w > 0.001:                                # stroma droga: uniesienie z klipu nie wynosi stopy ponad biodro
				var top := maxf(_gp(_b[side + "UpLeg"]).origin.y - lerpf(FOOT_UNDER_HIP.y, FOOT_UNDER_HIP.x, _run_shares().x), _ankle_y + float(_foot_g[side]))
				target.y = lerpf(target.y, minf(target.y, top), terrain_step_w * _terrain_w)
				if _fit_on:
					_reach_off[side] = (_reach_slope(side, target) - target) * float(_foot_even[side])
				target += (_reach_off[side] as Vector3) * _terrain_w
			else:
				_reach_off[side] = Vector3.ZERO
			target.y += _knee_lift_step(side, target, pole, _pose_dt) * _terrain_w
		if e > 0.001:
			# upadek: stopy zostają na ziemi, dopóki biodra opadają (kolana się uginają), potem nogi podążają sztywno za ciałem
			var rigid := _gp(foot).origin
			target = target.lerp(rigid, smoothstep(0.5, 0.9, e))
		# podgląd bez broni: oś kolana cofnięta, co znosi wygięcie nogawek modelu w spoczynku
		var straight_unarmed := _static_unarmed_idle() and _stand_w > 0.5 and e < 0.001
		if straight_unarmed:
			_two_bone(_b[side + "UpLeg"], _b[side + "Leg"], foot, _leg_len[side][0], _leg_len[side][1], target, -pole, [], 0.0, 0.99998)
		else:
			_two_bone(_b[side + "UpLeg"], _b[side + "Leg"], foot, _leg_len[side][0], _leg_len[side][1], target, pole, _leg_hinge[side], _stand_w)
		# stopa płasko (z lekkim obrotem czubka); przy upadku obraca się razem z ciałem
		var flat := (Basis(Vector3.BACK, tilt) * rest_gb).orthonormalized()
		var stand_b: Basis = (_stand_foot[side] as Transform3D).basis.orthonormalized()
		if _down < 0.01:
			var grade := float(_foot_tilt[side]) * _terrain_w
			if back_low > 0.001:                                  # marsz tyłem w kucaniu: odepchnięcie ze śródstopia, bez zadartych palców
				var push := lerpf(-4.0, -8.0, smoothstep(-0.05, 0.25, target.x - _origin_x))
				flat = flat.slerp((Basis(Vector3.BACK, deg_to_rad(push) + grade) * stand_b).orthonormalized(), back_low)
			if back_run_w > 0.001:                                # bieg tyłem: tylna stopa ląduje na śródstopiu; w wymachu stopa idzie za golenią, jak w klipie
				var land := lerpf(-6.0, -22.0, smoothstep(-0.15, 0.30, _origin_x - target.x))
				var high := smoothstep(0.02, 0.12, target.y - _ankle_y - float(_foot_g[side]) * _terrain_w)
				flat = flat.slerp((Basis(Vector3.BACK, deg_to_rad(land) + grade) * stand_b).orthonormalized(), back_run_w * (1.0 - high))
			flat = flat.slerp(stand_b, maxf(0.62 * _limp_run(), 0.80 * smoothstep(0.40, 0.54, _throw_u) * (1.0 - smoothstep(0.62, 0.90, _throw_u)) * _throw_w))
			if _act_kind == "generator":
				flat = flat.slerp(stand_b, act_leg)
			if kneel_k > 0.001:
				flat = flat.slerp(stand_b if side == "Left" else (Basis(Vector3.BACK, KNEEL_FOOT) * stand_b).orthonormalized(), kneel_k)
		if e > 0.001:
			flat = _gp(foot).basis.orthonormalized().slerp(flat, 1.0 - smoothstep(0.3, 0.8, e))
		_set_global_basis(foot, flat)
		var toe: int = _leg_toe[side]
		if toe >= 0:
			var toe_w := maxf(maxf(_stand_w, 0.85 * kneel_k), 0.85 * back_low)
			if toe_w > 0.001:
				_sk.set_bone_pose_rotation(toe, _sk.get_bone_pose_rotation(toe).slerp(_sk.get_bone_rest(toe).basis.get_rotation_quaternion(), toe_w))
			# czubek buta nie wchodzi w ziemię: stopa obraca się wokół kostki w tę stronę, w którą wskazuje but (u klęczącej nogi do tyłu)
			if _down < 0.01 and _grab_w < 0.01 and not _climbing():
				var foot_p := _gp(foot).origin
				var toe_p := _gp(toe).origin
				# najwyżej wysokość palców w pozie spoczynkowej: na płasko stojąca stopa zostaje płaska
				var min_toe_y := minf(lerpf(0.042, 0.020, maxf(kneel_k, _back_w)), _sk.get_bone_global_rest(toe).origin.y) + float(_foot_g[side]) * _terrain_w
				var span_ft := maxf(foot_p.distance_to(toe_p), 0.08)
				var grade_ft := float(_foot_tilt[side]) * _terrain_w
				var toe_h := min_toe_y - float(_foot_g[side]) * _terrain_w
				if toe_p.x >= foot_p.x:                               # na zboczu grunt pod palcami jest niżej albo wyżej niż pod piętą
					min_toe_y += span_ft * sin(grade_ft)
				var turn := 0.0
				if toe_p.y < min_toe_y:
					turn = asin(clampf((min_toe_y - toe_p.y) / span_ft, 0.0, 0.72)) * (1.0 if toe_p.x >= foot_p.x else -1.0)
				# stopa na palcach (tylna w kucaniu) pochylona jeszcze o skos: najmniejszy kąt, przy którym palce leżą na linii zbocza, a nie pod nią;
				# but nie przewraca się poza pion
				var on_grade := smoothstep(0.05, 0.2, absf(grade_ft)) * (1.0 - kneel_k)
				if on_grade > 0.0:
					var g_ft := float(_foot_g[side]) * _terrain_w           # but obraca się wokół kostki, więc linia zbocza pod nią leży niżej
					var low_at := grade_ft + asin(clampf((maxf(toe_h, _sk.get_bone_global_rest(toe).origin.y) - (foot_p.y - g_ft) * cos(grade_ft) - _ankle_y * (1.0 - cos(grade_ft))) / span_ft, -1.0, 1.0))
					turn = lerpf(turn, maxf(wrapf(low_at - atan2(toe_p.y - foot_p.y, toe_p.x - foot_p.x), -PI, PI), 0.0), on_grade)
					# but leży na zboczu: palce prosto, a nie zadarte jak w klipie, w którym noga stoi na czubku
					var lying := on_grade * (1.0 - smoothstep(0.02, 0.10, foot_p.y - g_ft - _ankle_y))
					_sk.set_bone_pose_rotation(toe, _sk.get_bone_pose_rotation(toe).slerp(_sk.get_bone_rest(toe).basis.get_rotation_quaternion(), lying))
				if absf(turn) > 0.0001:
					_rot_world(foot, Vector3.BACK, turn)
		_leg_clear(side, target, pole, kneel_k, _pose_dt)
	_hip_lift(_pose_dt)
	_swing_clear(_pose_dt)
	_foot_latch(_pose_dt)
	_foot_carry(_pose_dt)

const KNEEL_KNEE_Y := 0.075                  ## m: środek kolana nad ziemią w przyklęku
const KNEEL_ANKLE_Y := 0.150                 ## m: kostka klęczącej nogi (stopa na czubku buta)
const KNEEL_FOOT := -2.27                    ## rad: obrót tej stopy względem postawy (czubek w dół i do tyłu)

## Kostka klęczącej nogi: kolano leży na ziemi pod biodrem (albo przed nim, gdy biodra są niżej niż długość uda), goleń biegnie od niego do tyłu.
func _kneel_ankle(side: String, z: float) -> Vector3:
	var hip := _gp(_b[side + "UpLeg"]).origin
	var th: float = _leg_len[side][0]
	var sh: float = _leg_len[side][1]
	var kx := hip.x + sqrt(maxf(th * th - (hip.y - KNEEL_KNEE_Y) * (hip.y - KNEEL_KNEE_Y), 0.0))
	return Vector3(kx - sqrt(maxf(sh * sh - (KNEEL_ANKLE_Y - KNEEL_KNEE_Y) * (KNEEL_ANKLE_Y - KNEEL_KNEE_Y), 0.0)), KNEEL_ANKLE_Y, z)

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
## Najpierw powstaje poza strzelecka dopasowana do obu rąk, potem z wagami wchodzą na nią nakładki, w których broń trzyma jedna ręka
## (skaner, ogłuszenie, rzut, dobycie, czyszczenie). Ustawia też `muzzle_px` / `grip_px` — punkty MODELU dla efektów; rozgrywka liczy swoje
## z `aim_points`.
func _pose_arms(theta: float) -> void:
	theta = _reload_pose_theta(theta)
	var sr := _gp(_b["RightArm"]).origin
	var sl := _gp(_b["LeftArm"]).origin
	var swinging := not _mc.is_empty()
	var wp: Dictionary = WEAPON_POSE.get(_gun_key, {})
	var pistol := String(wp.get("reload", "")) == "pistol"
	var two := (_hands == 2 or pistol) and not swinging
	var u := clampf(reload_t, 0.0, 1.0)
	var rl_env := smoothstep(0.0, 0.14, u) * (1.0 - smoothstep(0.86, 1.0, u))
	var steady := 1.0 - _fire_hold                             # strzał trzyma broń na linii celowania mimo nakładek
	var limp := 0.0 if swinging else _limp_a * steady
	var scream := 0.0 if swinging else _scream_w * steady
	var stun := 0.0 if swinging else _stun_a * steady
	# broń biała w spoczynku: garda — ostrze uniesione, dłoń przed piersią; cios wychodzi z gardy i do niej wraca (bez gardy ostrze sterczało poziomo spod brody)
	var guard := 0.0
	if _hands == 1 and not pistol:
		guard = 1.0 - smoothstep(0.0, 0.12, swing_t) + smoothstep(0.8, 1.0, swing_t) if swinging else 1.0
	var aim_t := theta * float(_mc["aim"]) + deg_to_rad(float(_mc["blade"])) if swinging else theta
	aim_t = lerpf(aim_t, theta * 0.5 + MELEE_GUARD, guard) - (0.0 if swinging else gun_extra)
	if not swinging:
		if reload_t >= 0.0 and wp.has("reload"):
			aim_t = theta - _reload_tilt("clear" if reload_variant == Motion.CLEAR else String(wp["reload"]), u)
		aim_t += _recoil_offset().y       # wznos lufy po strzale
	var wpa: Dictionary = {} if swinging else wp
	var radial := float(wpa.get("radial", 0.30))
	var perp := float(wpa.get("perp", 0.11))
	var wade := 0.0 if swinging else clampf(wade_depth / 0.25, 0.0, 1.0)      # brodzenie: broń wyżej nad lustrem wody
	perp -= 0.070 * wade
	var hd := theta
	if reload_t >= 0.0:
		hd = aim_t
		radial = lerpf(radial, float(RELOAD_RADIAL.get(_gun_key, 0.32)), sin(PI * u))
	var moving := _run_shares()
	# broń palna trzyma się pozy nominalnej (tej, z której rozgrywka liczy wylot), a ruch barku z animacji — krok, kołysanie, odrzut ciała, trafienie —
	# przechodzi na nią tylko w części: ciało pracuje pod bronią, ręce to wybierają, a lufa zostaje przy torze pocisku
	var anchor := sr
	var anchor_l := sl
	var ahead := 0.0                                              # m: o tyle bark wysuwa broń przed wylot z rozgrywki
	if _hands == 2 or pistol:
		var wc: float = moving.z
		var base := _nominal_mix(theta, wc, wp)                           # barki, z których rozgrywka liczy wylot (zwrot jak w prawo)
		var now := _nominal_mix(theta, wc, wp, _yaw_c)                    # barki nominalne przy obecnym zwrocie tułowia
		for k in 2:
			now[k] = (now[k] as Vector3) - Vector3(_knelt, 0.0, 0.0)
		# stałe przesunięcie barków od zwrotu tułowia wybierają ręce (broń zostaje przy wylocie rozgrywki); z ruchu animacji broń bierze część
		var fol := float(wp.get("follow", GUN_FOLLOW))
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
		ahead = maxf((anchor - (base[0] as Vector3)).dot(Vector3.RIGHT.rotated(Vector3.BACK, aim_t)), 0.0)
	var gun_b := Basis(Vector3.BACK, aim_t)
	var rear := _gun_origin(anchor, anchor_l, hd, gun_b, radial, perp, _gun_info, wpa, two, _cam_c)
	if reload_t >= 0.0:
		# w przeładowaniu lewa dłoń opuszcza łoże: nominalny test tego chwytu cofał pistolet w tułów
		rear = rear.lerp(_gun_origin(anchor, anchor_l, hd, gun_b, radial, perp, _gun_info, wpa, false, _cam_c), sin(PI * u))
	if swinging:                                                  # tor dłoni wokół barku z danych ciosu
		rear = sr - gun_b * (_gun_info["grip"] as Vector3) + Basis(Vector3.BACK, theta * MELEE_AIM.x * float(_mc["aim"])) * (_mc["hand"] as Vector3)
	if guard > 0.0:
		var up_g := sin(theta)                                    # celując w górę tułów odchyla się do tyłu, więc ręka sięga dalej
		var held := sr - gun_b * (_gun_info["grip"] as Vector3)
		# łukiem wokół barku: na skróty dłoń mijałaby staw o kilkanaście centymetrów, a łokieć przeskakiwał
		rear = held + (rear - held).slerp(MELEE_HOLD + Vector3(0.09 * maxf(up_g, 0.0), 0.06 * up_g, 0.0), guard)
	var low := maxf(limp, scream)
	if low > 0.001:
		# kolba zdjęta z barku: utykający niesie broń nisko przy biodrze i kiwa lufą z krokiem, krzyczący opuszcza ją i odsłania twarz
		var lm := limp / low
		var sc := scream / low
		var bob := pow(maxf(0.0, sin(_phase)), 0.80)
		var aim_f := lerpf(aim_t - deg_to_rad(8.0 + 16.0 * bob) * lm, deg_to_rad(-38.0), sc)
		var free_b := Basis(Vector3.BACK, aim_f)
		var free := _gun_origin(anchor, anchor_l, hd, free_b, lerpf(0.30 + 0.055 * lm, 0.32, sc), lerpf(0.11 + (0.155 + 0.042 * bob) * lm, 0.36, sc),
			_gun_info, {}, two, _cam_c)
		free += Vector3(0.025, -0.045, 0.048) * lm + Vector3(0.06, -0.14, 0.04) * sc
		gun_b = Basis(Vector3.BACK, lerpf(aim_t, aim_f, low))
		rear = rear.lerp(free, low)
	rear -= gun_b.x * (_recoil_offset().x + minf(gun_kick_px, 0.0) / WP_PER_M * 0.6)
	if charge_t > 0.0:                                            # ładowanie szyny: drżenie trzymanej broni
		rear += Vector3(randf() - 0.5, randf() - 0.5, 0.0) * 0.018 * charge_t
	var gx := Transform3D(gun_b, rear)
	var draw_env := smoothstep(0.0, 0.12, draw_t) * (1.0 - smoothstep(0.80, 0.98, draw_t)) if draw_t >= 0.0 and not swinging else 0.0
	if not swinging:
		var carry := 1.0 - rl_env
		var step := sin(_back_ph * TAU * 2.0) * steady
		gx.origin += (Vector3(0.020, -0.004 + 0.014 * step, -0.010 * _cam_c) * moving.y + Vector3(0.0, 0.016 * step, 0.0) * moving.x) * _back_w * carry
		gx.origin.y += 0.095 * wade * carry
		if pistol and _mantle_hand_w() > 0.0:
			var m_pw := _mantle_hand_w()
			gx.basis = Basis(Vector3.BACK, deg_to_rad(4.0) * m_pw) * gx.basis
			gx.origin += Vector3(-0.04, 0.06, 0.14) * m_pw
		if reload_t >= 0.0 and RELOAD_SHIFT.has(_gun_key):
			if _gun_key == "gniew4":                                  # druciana kolba przechodzi pod pachą, zamiast ciąć bark
				gx.basis = Basis(Vector3.UP, deg_to_rad(-12.0) * rl_env) * gx.basis
			gx.origin += (RELOAD_SHIFT[_gun_key] as Vector3) * rl_env
		elif cycle_t >= 0.0 and _gun_key == "srut8":
			gx.origin += Vector3(-0.010, 0.024, -0.006) * sin(PI * clampf(cycle_t, 0.0, 1.0))
		if _hands == 2:
			# stopka w dołku barkowym także w głąb: z nominalnej głębokości broń przechodziła przez twarz
			gx.origin.z += maxf(sr.z - (POCKET_Z.y if _char_name.ends_with("hazmat") else POCKET_Z.x) - gx.origin.z, 0.0) * carry
			_seat_w = _long_w * carry * (1.0 - draw_env) * (1.0 - _gun_away)
			# nad wodą broń unosi się tylko tyle, żeby stopka kolby nie wyszła nad bark
			gx.origin -= gun_b.y * clampf((gx.origin - sr).dot(gun_b.y) - WADE_SEAT, 0.0, 0.165 * wade) * _seat_w
			var gap := (gx.origin - sr).dot(gun_b.x) + _butt_x() - SEAT.x
			gx.origin -= gun_b.x * clampf(gap - SEAT.z, 0.0, ahead + WADE_BACK * wade) * _seat_w
			# bark nie podchodzi do chwytu bliżej, niż składa się ręka; gdy to nie wystarcza, broń idzie na zewnątrz, a nie w głąb przez twarz
			var near := _right_weapon_hand(gx, wp).origin - sr
			var along := near.dot(gun_b.x)
			var fold := _arm_fold("Right") ** 2
			_seat_shoulder(gun_b.x, clampf(minf(gap, along - sqrt(maxf(fold - near.length_squared() + along * along, 0.0))), -SEAT.z, SEAT.z) * _seat_w)
			near += sr - _gp(_b["RightArm"]).origin
			gx.origin.z += maxf(sqrt(maxf(fold - near.x * near.x - near.y * near.y, 0.0)) - near.z, 0.0) * carry
	elif _gun_key == "kilof":
		gx = _pickaxe_strike(gx, theta)
	if bow.brace < 1.0:
		gx = _fit_weapon_grips(gx, wp, pistol, two)
	if bow.brace > 0.0:
		gx = _bow_brace(gx, moving)
	# broń w jednej ręce
	var scan := _scan_w if pistol and not swinging else 0.0
	if not swinging:
		if scan > 0.0:
			gx = _mix(gx, Transform3D(Basis(Vector3.UP, deg_to_rad(-10.0)) * Basis(Vector3.BACK, deg_to_rad(-28.0)), sr + Vector3(0.38, -0.26, 0.34)), scan)
		if stun > 0.0:                                            # broń zwisa w prawej dłoni po zewnętrznej stronie uda
			gx = _mix(gx, Transform3D(Basis(Vector3.UP, deg_to_rad(-16.0)) * Basis(Vector3.BACK, deg_to_rad(-82.0)), sr + Vector3(0.18, -0.44, 0.34)), stun)
		var mw := _mantle_hand_w() * steady
		if _hands == 2 and mw > 0.0:                              # podciąganie: broń długa w prawej dłoni przy boku, lufą w dół, kolba za łokciem
			gx = _mix(gx, Transform3D(Basis(Vector3.UP, deg_to_rad(-12.0)) * Basis(Vector3.BACK, deg_to_rad(-55.0)), sr + Vector3(0.20, -0.30, 0.24)), mw)
		if _throw_w > 0.0:                                        # broń zostaje w lewej dłoni
			var low_b := Basis(Vector3.UP, deg_to_rad(-12.0)) * Basis(Vector3.BACK, deg_to_rad(-38.0))
			var low_at := Vector3(0.28, -0.28, -0.12)
			if _hands == 2:                                       # broń długa zwisa na zewnątrz lewego ramienia i idzie za skrętem tułowia, więc kolba mija plecak
				low_b = _chest_basis() * Basis(Vector3.UP, deg_to_rad(-8.0)) * Basis(Vector3.BACK, deg_to_rad(-66.0))
				low_at = _chest_basis() * Vector3(0.265, -0.83, -0.32) * (float(_arm_len["Left"][0]) + float(_arm_len["Left"][1]))
			gx = _mix(gx, Transform3D(low_b, sl + low_at - low_b * (_gun_info["hold" if _hands == 2 else "grip"] as Vector3)), _throw_w)
		if draw_t >= 0.0:
			gx = _draw_gun(gx, sl)
		if _act_kind == "cleankit":
			gx = _mix(gx, _clean_gun(pistol), _act_w)
	_gun_hold_xf = gx
	if _gun != null:
		_gun.transform = gx
	# łokcie pod bronią w jej układzie i do przodu: przy celowaniu w górę kierunek wygięcia obraca się razem z lufą i wychodzi przed tułów —
	# ze stałym „w dół i do tyłu” łokieć przy stromym kącie przeskakiwał za głowę (prawy od ok. 65°, lewy od ok. 50°); w dół bez zmian
	var up := maxf(theta, 0.0)
	var up_r := up * (1.0 - maxf(guard, draw_env if pistol else 0.0))            # prawy w gardzie i przy sięganiu do kabury nie idzie za celem w górę
	var pole_r := Vector3(-0.22, -0.90, 0.78).lerp(Vector3(-0.36, -1.0, 0.65), smoothstep(0.55, 0.92, sin(up_r)))
	pole_r = pole_r.lerp(Vector3(-0.24, -0.78, 0.92), moving.y * _back_w)       # marsz w kucaniu tyłem: przedramię omija prawe kolano
	pole_r = pole_r.lerp(BOW_POLE, bow.brace)                                    # naciąg kuszy: łokieć szeroko na zewnątrz kolby
	pole_r = pole_r.lerp(Vector3(-0.42, -0.95, 0.55), maxf(stun, draw_env if draw_t < STOW_AT and not pistol else 0.0))
	var melee := not pistol and not _long_gun(_gun_key)
	if draw_t >= 0.0 and melee:
		pole_r = pole_r.lerp(_chest_basis() * DRAW_POLE_BACK, smoothstep(0.02, 0.24, draw_t) * (1.0 - smoothstep(0.56, DRAW_UP, draw_t)))
	elif pistol or draw_t >= STOW_AT:
		pole_r = pole_r.lerp(DRAW_POLE_HIP, smoothstep(0.08, 0.27, draw_t) if draw_t < STOW_AT else 1.0 - smoothstep(STOW_AT, DRAW_UP, draw_t))
	_pole_free = maxf(stun, draw_env * (1.0 - smoothstep(0.50, 0.70, draw_t)) if melee else draw_env)      # dłoń z bronią białą schodzi do ciała: nadgarstek znów prowadzi łokieć, bo sam biegun leży tam prawie w osi ręki
	if swinging and _gun_key == "maczeta":
		pole_r = pole_r.lerp(SLASH_POLE, smoothstep(0.16, 0.34, swing_t) * (1.0 - smoothstep(0.66, 0.90, swing_t)))
	var clav := (1.0 - rl_env) * (1.0 - draw_env) * (1.0 - scan) if pistol else 0.0      # oburącz z przodu barki lekko idą za dłońmi
	var rh := _right_weapon_hand(gx, wp)
	_grip_arm("Right", rh, Basis(Vector3.BACK, up_r) * pole_r + Vector3(ELBOW_AIM_FWD * sin(up_r), 0.0, 0.0), clav)
	var bow_held := _gun_key == "ciegno6"
	_set_hand("Right", rh.basis, 1.0, 0.55, BOW_TWIST["Right"] if bow_held else MELEE_TWIST if melee else Vector2.ZERO)
	_curl["Right"] = 1.0
	if swinging or _gun_key == "kilof":
		_pose_left_melee(gx, "chop" if _gun_key == "kilof" else "slash", theta)
	elif two:
		var left_pose := _left_weapon_pose(gx, wp, pistol)
		var lh: Transform3D = left_pose[0]
		var keep: float = left_pose[1]
		var pole_l := Vector3(-0.22, -0.95, -0.58) if pistol else Vector3(0.20, -0.88, -0.84)
		if reload_t >= 0.0:
			if reload_variant == Motion.CLEAR or reload_variant == Motion.EMPTY:
				pole_l = pole_l.lerp(Vector3(-0.18, -0.96, -0.22), rl_env)
		pole_l = pole_l.lerp(Vector3(0.10, -0.96, -0.26), bow.brace)       # kusza przy biodrze: łokieć pod łożem
		_grip_arm("Left", lh, Basis(Vector3.BACK, up) * pole_l + Vector3(ELBOW_AIM_FWD * sin(up), 0.0, 0.0), clav)
		_set_hand("Left", lh.basis, keep, 0.55, BOW_TWIST["Left"] if bow_held else Vector2.ZERO)
		_curl["Left"] = left_pose[2]
	else:
		_pose_left_relaxed()
		if _throw_w > 0.0:
			_reach("Left", _hand_target("Left", gx, _gun_info["grip"], _wrist_dir(wp), Vector3.FORWARD, GRIP_HALF), Vector3(-0.22, -0.95, -0.58), _throw_w, 1.0)
	_pole_free = 0.0
	_seat_w = 0.0
	if not swinging:
		_free_left_hand(sl, two, stun)
		if draw_t >= 0.0:
			_draw_hands(sl, draw_env)
	muzzle_px = _to_px(gx * (_gun_info["muzzle"] as Vector3))
	grip_px = _to_px(gx.origin)

## Kolba w przeładowaniu: przesunięcie broni (m), które trzyma ją w dołku barkowym i z dala od masek oraz węży; promień od barku.
const RELOAD_SHIFT := {
	"m83": Vector3(-0.050, -0.010, -0.022), "sokol6": Vector3(-0.050, -0.010, -0.022), "spread12": Vector3(-0.012, 0.000, -0.010),
	"hkm9": Vector3(-0.022, -0.016, 0.058), "gniew4": Vector3(-0.015, -0.048, 0.072), "srut8": Vector3(-0.028, 0.008, -0.012),
	"widmo1": Vector3(0.080, -0.035, 0.075),
}
const RELOAD_RADIAL := {"p64": 0.45, "hkm9": 0.38, "gniew4": 0.39}

static func _mix(a: Transform3D, b: Transform3D, w: float) -> Transform3D:
	return a if w <= 0.0 else (b if w >= 1.0 else a.interpolate_with(b, w))

## Nakładka na rękę: z bieżącej pozy do dłoni `to` z wagą `w`. `hand_w` — ile orientacji `to` dostaje dłoń (reszta idzie za przedramieniem).
func _reach(side: String, to: Transform3D, pole: Vector3, w: float, curl: float, hand_w := 1.0) -> void:
	if w <= 0.0 or not _hand.has(side):
		return
	_hand_twist.erase(side)                                       # wracając na kuszę dłoń zaczyna od zwykłego zakresu skrętu, jak w tej nakładce
	var hand := _gp(_b[side + "Hand"])
	var arm := _gp(_b[side + "Arm"]).origin
	var elbow := _gp(_b[side + "ForeArm"]).origin - arm
	var line := (hand.origin - arm).normalized()
	var bend := elbow - line * elbow.dot(line)
	var pole_w := pole.normalized()
	if bend.length() > 0.01:
		pole_w = bend.normalized().lerp(pole_w, w)
	var clav: int = _b[side + "Shoulder"]
	if clav >= 0:
		_sk.set_bone_pose_rotation(clav, _sk.get_bone_pose_rotation(clav).slerp(_sk.get_bone_rest(clav).basis.get_rotation_quaternion(), w))
	var pos := hand.origin.lerp(to.origin, w)
	var shoulder := _grip_shoulder(side, pos, 0.0)
	_reach_clavicle(side, pos, float(shoulder[1]) * w)
	_arm_ik(side, pos, pole_w)
	_set_hand(side, hand.basis.orthonormalized().slerp(to.basis.orthonormalized(), w), lerpf(1.0, hand_w, w))
	_curl[side] = lerpf(_curl[side], curl, w)

## Dłoń otwarta albo zaciśnięta w układzie postaci: środek `palm`, palce `fw`, grzbiet `bw`.
func _palm_at(side: String, palm: Vector3, fw: Vector3, bw: Vector3, off := 0.0) -> Transform3D:
	return _hand_target(side, Transform3D.IDENTITY, palm, fw, bw.normalized(), off)

## Lewa ręka zdjęta z broni: krawędź pomostu, podciągnięcie, osłona twarzy przy ogłuszeniu, skaner.
func _free_left_hand(sl: Vector3, two: bool, stun: float) -> void:
	var reach_l: float = float(_arm_len["Left"][0]) + float(_arm_len["Left"][1])
	if two:                                                       # bez broni oburęcznej krawędzi sięga `_pose_relaxed_arm`
		var mhw := _mantle_hand_w()
		if mhw > 0.0:
			var fw := Vector3(0.15, -0.25, -0.95).normalized()
			var edge := _palm_at("Left", Vector3.ZERO, fw, Vector3.UP)
			_reach("Left", Transform3D(edge.basis, _mantle_hand(sl, reach_l)), Vector3(-0.30, -0.90, -0.35), mhw, 0.84, 0.92)
		elif climb_t >= 0.0:
			_reach("Left", Transform3D(Basis.IDENTITY, sl + Vector3(0.20, -reach_l * 0.97, 0.08)), Vector3(-0.22, -0.95, -0.58), sin(PI * clampf(climb_t, 0.0, 1.0)), 0.5, 0.0)
	if stun > 0.0:
		var brow := _palm_at("Left", Vector3.ZERO, Vector3(0.12, 0.94, 0.32).normalized(), Vector3(0.95, -0.18, -0.25))
		_reach("Left", Transform3D(brow.basis, _gp(_b["Head"]).origin + Vector3(0.082, 0.052, 0.020)), Vector3(0.55, -0.35, -0.75), stun, 0.42, 0.90)
	if _scan_w > 0.0:
		var sway := Vector3(0.0, sin(_time * 1.3) * 0.008, sin(_time * 2.4) * 0.014)
		_reach("Left", Transform3D(Basis.IDENTITY, sl + Vector3(0.36, 0.02, -0.06) + sway), Vector3(-0.22, -0.94, -0.38), _scan_w, 0.86, 0.05)

# ---------------------------------------------------------------- dobycie w dwóch fazach

const DRAW_UP := 0.80                        ## faza `draw_t`, w której krótka broń jest już w pozycji strzeleckiej
const DRAW_POLE_HIP := Vector3(-0.90, -0.44, 0.05)       ## łokieć przy sięganiu do kabury: do tyłu, przy żebrach
const DRAW_POLE_BACK := Vector3(-0.30, -0.60, 0.75)      ## łokieć przy sięganiu za prawy bark (układ klatki): w dół i na zewnątrz
## Fazy `draw_t` toru broni długiej: [odkładanie od, do, wyjmowanie od, do]; druga czwórka — zamiana dwóch broni długich (jedna ręka, po kolei).
const LONG_T := [[0.0, 0.68, 0.24, 0.88], [0.0, 0.48, 0.48, 0.97]]
## Tor broni długiej między pozycją strzelecką (0) a plecami (1): lewa dłoń zdejmuje ją przed lewy bark lufą w górę, niesie w opuszczonej ręce
## i wystawia za siebie po zewnętrznej stronie ciała; od LONG_LET broń idzie na plecy sama. Lufa mija rękę od strony tułowia, a łokieć zostaje
## pod barkiem i przy boku wskazuje do tyłu: tak ramię się nie skręca. Układ klatki piersiowej (x przód, y góra, z prawo):
## [faza, środek chwytu od lewego barku (długości ręki), lufa, przyrządy, łokieć, palce, grzbiet dłoni].
const LONG_PATH := [
	[0.00, Vector3(0.86, 0.12, 0.24), Vector3(0.55, 0.83, 0.0), Vector3(-0.83, 0.55, 0.0), Vector3(0.0, -0.80, -0.60), Vector3(0.30, 0.20, 0.90), Vector3(0.40, -0.90, 0.0)],
	[0.16, Vector3(0.84, 0.06, 0.10), Vector3(0.38, 0.92, 0.02), Vector3(-0.92, 0.38, 0.10), Vector3(-0.05, -0.75, -0.65), Vector3(0.45, 0.20, 0.85), Vector3(0.60, -0.50, -0.45)],
	[0.26, Vector3(0.66, -0.12, -0.22), Vector3(0.18, 0.98, 0.06), Vector3(-0.88, 0.22, 0.30), Vector3(-0.10, -0.70, -0.70), Vector3(0.60, 0.20, 0.75), Vector3(0.70, -0.10, -0.70)],
	[0.45, Vector3(0.36, -0.77, -0.32), Vector3(0.78, 0.62, 0.04), Vector3(-0.50, 0.66, 0.55), Vector3(-0.60, -0.05, -0.80), Vector3(0.55, -0.60, 0.37), Vector3(0.10, -0.45, -0.88)],
	[0.52, Vector3(0.03, -0.96, -0.23), Vector3(0.92, 0.37, 0.15), Vector3(-0.45, 0.60, 0.66), Vector3(-0.75, 0.60, -0.27), Vector3(0.45, -0.86, 0.25), Vector3(0.05, -0.25, -0.96)],
	[0.68, Vector3(-0.44, -0.85, -0.33), Vector3(0.36, 0.78, 0.51), Vector3(-0.20, -0.10, 0.96), Vector3(-0.53, 0.27, -0.81), Vector3(-0.40, -0.90, 0.10), Vector3(0.26, 0.44, -0.86)],
	[0.80, Vector3(-0.80, -0.72, -0.36), Vector3(-0.32, 0.94, 0.10), Vector3(0.0, -0.05, 1.00), Vector3(-0.71, 0.42, -0.56), Vector3(-0.85, -0.48, 0.15), Vector3(-0.10, 0.0, -0.99)],
]

## Chwyt lewej dłoni na broni w drodze między barkiem a plecami: [x przy boku, x na plecach, dół, góra, połowa grubości łoża pod dłonią] —
## samo łoże, bez przewodów i linek (układ broni, metry, zmierzone na modelach); części, które je zmieniają, mają własne wiersze. Przy boku
## dłoń leży bliżej lufy, żeby długa broń mijała bark i mieściła się pod pachą; na LR-7 przed zwisającym przewodem, bo przedramię idzie wzdłuż lufy.
const LONG_GRIP := {
	"m83": [0.344, 0.324, 0.115, 0.184, 0.020], "spread12": [0.437, 0.302, 0.115, 0.191, 0.020], "srut8": [0.52, 0.35, 0.073, 0.153, 0.028],
	"sokol6": [0.40, 0.35, 0.097, 0.177, 0.026], "hkm9": [0.46, 0.31, 0.030, 0.183, 0.045], "lr7": [0.50, 0.50, 0.11, 0.18, 0.036],
	"widmo1": [0.568, 0.35, 0.060, 0.195, 0.043], "ciegno6": [0.60, 0.50, 0.080, 0.154, 0.040],
	"m83_rpkbar": [0.344, 0.324, 0.081, 0.175, 0.020], "hkm_tank": [0.46, 0.31, 0.016, 0.183, 0.051],
}

const LONG_CURL := 0.78                                ## zgięcie palców na łożu: opuszki obejmują je z wierzchu, nie przechodzą przez nie
const LONG_LET := 0.80                                 ## w tej fazie toru dłoń puszcza odkładaną broń i chwyta dobywaną: za plecak ręka sięga tylko ze skręconym ramieniem
const FREE_HAND := Vector3(-0.10, -1.30, -0.55)        ## przez ten punkt przy udzie pusta lewa ręka idzie na plecy i z powrotem (od barku, długości ręki); leży poza zasięgiem, więc ręka mija bok prawie prosta
const FREE_POLE := Vector3(-0.3, -0.5, -0.8)           ## łokieć pustej lewej ręki: w dół i do tyłu, przy boku

## Broń biała nad prawym barkiem: ostrze w górę, rękojeść w zasięgu dłoni. Bark w spoczynku, bo ręka na innej broni wysuwa obojczyk do przodu.
func _over_shoulder(info: Dictionary) -> Transform3D:
	var c := _chest_basis()
	var b := c * Basis(Vector3.BACK, deg_to_rad(104.0))
	var arm := _gp(_b["Spine2"]) * _sk.get_bone_rest(_b["RightShoulder"]) * _sk.get_bone_rest(_b["RightArm"]).origin
	return Transform3D(b, arm + c * Vector3(0.02, 0.18, 0.12) - b * (info["grip"] as Vector3))

func _chest_basis() -> Basis:
	return _gp(_b["Spine2"]).basis.orthonormalized() * _acc_back_inv

## Miejsce na broni długiej, które lewa dłoń trzyma w fazie `k`: chwyt pionowy (`hold_v`) albo środek przekroju łoża (LONG_GRIP).
func _long_grab(info: Dictionary, k: float) -> Vector3:
	var hold: Vector3 = info["hold"]
	if info["hold_v"]:                                            # na plecach niżej: ładowarka przy rurze sięga górnej połowy chwytu
		return hold + Vector3.DOWN * (0.03 * smoothstep(0.25, 0.55, k))
	var row: Array = LONG_GRIP[info["forend"]]
	return Vector3(lerpf(lerpf(hold.x, row[0], smoothstep(0.25, 0.55, k)), row[1], smoothstep(0.55, 1.0, k)), (float(row[2]) + float(row[3])) * 0.5, 0.0)

## Układ toru LONG_PATH w fazie `k`: przed ciałem i przy boku pion jest pionem świata (pochylenie tułowia w biegu i kucaniu nie kładzie broni
## na udach), za plecami — pionem pleców.
func _long_frame(k: float) -> Basis:
	var c := _chest_basis()
	return Basis(Quaternion(c.y, c.y.lerp(Vector3.UP, 1.0 - smoothstep(0.42, 0.92, k)).normalized())) * c

## Broń długa w fazie `k` toru LONG_PATH; `mount` — jej miejsce na plecach. Przed ciałem dłoń unosi ją o tyle, żeby długa kolba przeszła nad udem
## (w kucaniu wyżej), a przy boku kolba nie schodzi pod ziemię. Broń z chwytem pionowym leży na prawym boku ręki: chwyt w poprzek, w pięści.
func _long_xf(info: Dictionary, mount: Transform3D, sl: Vector3, k: float) -> Transform3D:
	var c := _long_frame(k)
	var low := _run_shares().z
	var x := _keyed(LONG_PATH, 2, k)
	x.z += 0.3 * low * smoothstep(0.45, 0.68, k)                  # w kucaniu kolba sięga ziemi: pochylona broń mniej unosi łokieć i mija ramię
	x = x.normalized()
	var y := _keyed(LONG_PATH, 3, k)
	if info["hold_v"]:
		y = y.lerp(Vector3.BACK, smoothstep(0.0, 0.34, k))
	y = (y - x * y.dot(x)).normalized()
	var b := c * Basis(x, y, x.cross(y))
	var reach: float = float(_arm_len["Left"][0]) + float(_arm_len["Left"][1])
	var butt := float(info["butt"])
	var lift := 0.8 * maxf((info["hold"] as Vector3).x - butt - 0.60, 0.0) + 0.16 * low
	var at := sl + c * _keyed(LONG_PATH, 1, k) * reach - b * _long_grab(info, k)
	at.y += lift * smoothstep(0.0, 0.14, k) * (1.0 - smoothstep(0.28, 0.60, k))
	at -= c.z * (0.07 * low * smoothstep(0.14, 0.30, k) * (1.0 - smoothstep(0.60, 0.80, k)))
	if info["hold_v"]:                                            # broń leży między pięścią a udem
		at += c * Vector3(0.0, 0.10, -0.13) * (smoothstep(0.14, 0.34, k) * (1.0 - smoothstep(0.62, 0.85, k)))
	at.y += maxf(0.05 - (at + b * Vector3(butt, 0.05, 0.0)).y, 0.0)
	return _mix(Transform3D(b, at), mount, smoothstep(LONG_LET, 1.0, k))

## Lewa dłoń na broni długiej w fazie `k`: od chwytu strzeleckiego przechodzi na zewnętrzny bok łoża i obraca się na nim razem z ręką —
## palce w przód, przy boku w dół, za plecami do tyłu. Chwyt pionowy (pół grubości 2,1 cm) zostaje w pięści, a dłoń obraca się wokół jego osi,
## kciukiem do lufy.
func _long_hand(xf: Transform3D, info: Dictionary, k: float, wp: Dictionary) -> Transform3D:
	var c := _long_frame(k)
	var fingers := (c * _keyed(LONG_PATH, 5, k)).normalized()
	var back := (c * _keyed(LONG_PATH, 6, k)).normalized()
	var at := Transform3D(Basis.IDENTITY, xf * _long_grab(info, k))
	var w := smoothstep(0.0, 0.34 if info["hold_v"] else 0.25, k)
	if info["hold_v"]:
		fingers = (xf.basis * _wrist_dir(wp)).slerp(fingers, w)
		back = xf.basis.y.cross(fingers).normalized()
		return _hand_target("Left", at, Vector3.ZERO, fingers.lerp(back.cross(xf.basis.y), w), back, lerpf(GRIP_HALF, 0.021, w))
	var row: Array = LONG_GRIP[info["forend"]]
	var off := Vector2((float(row[3]) - float(row[2])) * 0.5 * back.dot(xf.basis.y), float(row[4]) * back.dot(xf.basis.z)).length()
	return _mix(_left_hold(xf, info, wp), _hand_target("Left", at, Vector3.ZERO, fingers, back, off), w)

## Faza toru broni długiej w oknie `draw_t` od `a` (0) do `b` (1): prawie stałe tempo, bo dłoń obraca się na całej drodze, a zamiana dwóch broni trwa 13 klatek.
func _long_k(a: float, b: float) -> float:
	var u := clampf(inverse_lerp(a, b, draw_t), 0.0, 1.0)
	return lerpf(u, smoothstep(0.0, 1.0, u), 0.25)

## Zamiana broni w tej klatce: {from, to — klucze, out, into — fazy toru broni długiej odkładanej i dobywanej (−1 = to nie broń długa),
## at — okna LONG_T}.
func _draw_phase() -> Dictionary:
	var first := draw_t < STOW_AT
	var from := _gun_key if first else _put_away
	var to := draw_to if first else _gun_key
	var out := _long_gun(from) and (first or from == _stowed_key)
	var into := _long_gun(to)
	var at: Array = LONG_T[1 if out and into else 0]
	return {"from": from, "to": to, "out": _long_k(at[0], at[1]) if out else -1.0, "into": _long_k(at[3], at[2]) if into else -1.0, "at": at}

## Miejsce broni długiej na plecach. Odkładana kładzie się na tej, która jeszcze tam wisi, i zajmuje jej miejsce, gdy tamta schodzi.
func _long_mount(box: AABB, other: AABB, ph: Dictionary) -> Transform3D:
	return _back_on(box, other, smoothstep(0.6, 1.0, float(ph["into"])) if float(ph["out"]) >= 0.0 else 0.0)

## Prawa dłoń na broni krótkiej `key` tam, gdzie postać ją nosi: pistolet w kaburze, biała za prawym barkiem.
func _carry_grip(key: String) -> Transform3D:
	var info := gun_info(key)
	return _grip_target(_holster_xform() if key == "p64" else _over_shoulder(info), info, WEAPON_POSE.get(key, {}), key)

## Broń w dłoniach podczas dobycia: długa idzie w lewej dłoni po LONG_PATH, pistolet między kaburą a pozycją strzelecką, biała łukiem przed prawym
## barkiem — gdy dłoń mija staw barkowy o kilka centymetrów, łokieć przeskakuje w górę albo w tułów.
func _draw_gun(gx: Transform3D, sl: Vector3) -> Transform3D:
	if _long_gun(_gun_key):
		var ph := _draw_phase()
		var first := draw_t < STOW_AT
		var k := float(ph["out"] if first else ph["into"])
		var w := smoothstep(0.0, 0.20, k)
		var xf := _mix(gx, _long_xf(_gun_info, _long_mount(_gun_box, _stowed_box, ph) if first else _back_mount(_gun_box), sl, k), w)
		xf.origin += _chest_basis().x * (0.08 * sin(PI * w))          # kolba schodzi z barku przed ładownicami, nie przez nie
		return xf
	var hip := _gun_key == "p64"
	var back := smoothstep(0.02, 0.27 if hip else 0.30, draw_t) if draw_t < STOW_AT else 1.0 - smoothstep(STOW_AT, DRAW_UP, draw_t)
	var xf := _mix(gx, _holster_xform() if hip else _over_shoulder(_gun_info), back)
	# pistolet uniesiony do strzału w górę wraca do kabury szerszym łukiem: na skróty dłoń mijałaby bark o kilka centymetrów
	xf.origin += (Vector3(0.05, 0.03, 0.08) + Vector3(0.30, 0.0, 0.30) * maxf(gx.basis.x.y, 0.0) if hip else _chest_basis() * Vector3(0.16, 0.04, 0.10)) * sin(PI * back)
	return xf

## Lewa dłoń na broni długiej odkładanej (`out`) albo dobywanej: [dłoń, kierunek łokcia, odwiedzenie kciuka]. Od LONG_LET broń idzie dalej
## sama, a dłoń zostaje tam, gdzie ją puściła albo na nią czeka.
func _long_left(ph: Dictionary, out: bool, sl: Vector3) -> Array:
	var k := minf(float(ph["out" if out else "into"]), LONG_LET)
	var key := String(ph["from" if out else "to"])
	var held := out == (draw_t < STOW_AT)                         # `_gun`; druga broń wisi na plecach albo się tam nie zmieściła (wisi inna)
	var info := _gun_info if held else gun_info(key) if _swing.is_empty() else _stowed_info
	var xf := _gun_hold_xf if held and k < LONG_LET else _long_xf(info, Transform3D.IDENTITY, sl, k)
	return [_long_hand(xf, info, k, WEAPON_POSE.get(key, {})), _long_frame(0.0) * _keyed(LONG_PATH, 4, k), smoothstep(0.0, 0.25, k) if info["hold_v"] else 0.0]

## Pusta lewa dłoń między bronią na plecach (`on` z `_long_left`, s = 0) a bieżącą pozą (s = 1): na zewnątrz plecaka w dół i przy udzie do przodu.
## W połowie drogi palce wskazują ziemię, a grzbiet jest na zewnątrz, więc obrót idzie zawsze w tę samą stronę.
func _free_left(sl: Vector3, on: Array, s: float) -> void:
	var on_gun: Transform3D = on[0]
	var up := _long_frame(0.0)
	var side := _palm_at("Left", sl + up * FREE_HAND * (float(_arm_len["Left"][0]) + float(_arm_len["Left"][1])), -up.y, -up.z)
	var w := smoothstep(0.0, 0.65, s)
	var at := sl + (on_gun.origin - sl).slerp(side.origin - sl, w)
	_thumb_out = float(on[2]) * (1.0 - w)
	_reach("Left", Transform3D(on_gun.basis.slerp(side.basis, w), at), (on[1] as Vector3).lerp(up * FREE_POLE, w), 1.0 - smoothstep(0.35, 1.0, s), lerpf(LONG_CURL, 0.35, smoothstep(0.0, 0.25, s)))

## Ręce podczas dobycia. Lewa prowadzi broń długą między pozycją strzelecką a LONG_LET; prawa odkłada broń krótką i czeka
## przed piersią, aż chwyt dobywanej broni do niej wróci, albo puszcza chwyt odkładanej i sięga po krótką.
func _draw_hands(sl: Vector3, env: float) -> void:
	var ph := _draw_phase()
	var at: Array = ph["at"]
	var first := draw_t < STOW_AT
	var k_out := float(ph["out"])
	var k_in := float(ph["into"])
	var c := _chest_basis()
	_swing = {}
	if _stowed != null and _stowed_key == String(ph["to"] if first else ph["from"]):
		var mount := _back_mount(_stowed_box) if first else _long_mount(_stowed_box, _gun_box, ph)
		var k := k_in if first else k_out
		_swing = {"k": k, "xf": _long_xf(_stowed_info, mount, sl, k)}
	# lewa: na broni długiej, która jest w ruchu; zanim ją chwyci i po odłożeniu idzie tą samą drogą sama
	var put := lerpf(at[0], at[1], LONG_LET)
	var take := lerpf(at[3], at[2], LONG_LET)
	if k_out < 0.0 and k_in < 0.0:
		_reach("Left", _palm_at("Left", sl + Vector3(0.34, -0.36, 0.16), Vector3(0.80, 0.05, 0.60).normalized(), Vector3(0.50, 0.30, -0.80)), Vector3(-0.22, -0.95, -0.50),
			smoothstep(0.02, 0.24, draw_t) * (1.0 - smoothstep(0.60, 0.88, draw_t)), 0.45)
	elif k_in < 0.0 and draw_t > put:
		_free_left(sl, _long_left(ph, true, sl), inverse_lerp(put, 0.98, draw_t))
	elif k_out < 0.0 and draw_t < take:
		_free_left(sl, _long_left(ph, false, sl), 1.0 - draw_t / take)
	else:                                                         # między dwiema broniami długimi dłoń przechodzi z jednej na drugą
		var m := smoothstep(put, take, draw_t) if k_out >= 0.0 and k_in >= 0.0 else float(k_out < 0.0)
		var on := _long_left(ph, m < 1.0, sl)
		if m > 0.0 and m < 1.0:
			var next := _long_left(ph, false, sl)
			on = [_mix(on[0], next[0], m), (on[1] as Vector3).lerp(next[1], m), lerpf(on[2], next[2], m)]
		_thumb_out = on[2]
		_reach("Left", on[0], on[1], env, lerpf(LONG_CURL, 0.35, sin(PI * m)))
	# prawa
	var from := String(ph["from"])
	var to := String(ph["to"])
	if k_in >= 0.0:
		var ready := _palm_at("Right", _gp(_b["RightArm"]).origin + c * Vector3(0.30, -0.22, -0.12), c * Vector3(0.82, 0.30, -0.48).normalized(), c * Vector3(0.45, 0.10, 0.88))
		var w := smoothstep(0.10, 0.34, draw_t)
		if not _long_gun(from) and from != "":
			ready = _mix(_carry_grip(from), ready, smoothstep(0.32, 0.58, draw_t))
			w = smoothstep(0.26, 0.44, draw_t)
		_reach("Right", ready, DRAW_POLE_HIP, w * (1.0 - smoothstep(float(at[3]) - 0.30, float(at[3]) - 0.12, draw_t)), 0.55)
	elif first and to != "":
		# z kabury na plecy jest na to 3–4 klatki: dłoń rusza równym tempem, zanim pistolet na dobre osiądzie
		var r := clampf(inverse_lerp(0.20, STOW_AT, draw_t), 0.0, 1.0) if from == "p64" else smoothstep(0.10 if k_out >= 0.0 else 0.26, STOW_AT, draw_t)
		# przez pozę pośrednią na zewnątrz ciała: dłoń mija staw barkowy i obraca się zawsze tą samą drogą
		var grip := _carry_grip(to)
		var mid := _palm_at("Right", Vector3.ZERO, Vector3(0.7, -0.6, -0.3).normalized(), Vector3(0.2, -0.1, 0.97))
		mid.origin = grip.origin + Vector3(0.20, -0.15, 0.55)
		_reach("Right", _mix(mid, grip, r), DRAW_POLE_HIP if to == "p64" else c * DRAW_POLE_BACK, r, 0.75)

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

const RELOAD_HAND := {
	"m83": [Vector3(0.74, 0.22, 0.64), Vector3(0.0, -0.35, -0.94)], "lr7": [Vector3(0.74, 0.22, 0.64), Vector3(0.0, -0.35, -0.94)],
	"sokol6": [Vector3(0.68, 0.22, 0.70), Vector3.DOWN], "spread12": [Vector3(0.68, 0.22, 0.70), Vector3.DOWN],
	"hkm9": [Vector3(0.56, 0.24, 0.79), Vector3(0.0, -0.84, -0.54)], "widmo1": [Vector3(0.56, 0.26, 0.78), Vector3(0.0, -0.82, -0.57)],
	"gniew4": [Vector3(-0.18, 0.24, 0.95), Vector3(0.0, -0.78, -0.62)], "srut8": [Vector3(0.68, 0.42, 0.60), Vector3(0.0, -0.78, -0.62)],
	"p64": [Vector3(0.74, 0.22, 0.64), Vector3(0.0, -0.25, -0.97)],
}

## Punkt lewej dłoni dla chwytu, przeładowania i cyklu: [dłoń, ile orientacji chwytu zostaje dłoni, zacisk palców].
func _left_weapon_pose(gx: Transform3D, wp: Dictionary, pistol: bool) -> Array:
	var lh := _left_hold(gx, _gun_info, wp)
	var hold_curl := 0.98 if pistol else CURL_HOLD
	# kusza: naciąga prawa dłoń, lewa trzyma łoże od spodu i przesuwa się po nim do przodu dopiero przy biodrze, w zasięgu ręki
	if _gun_key == "ciegno6":
		return [_mix(lh, _hand_target("Left", gx, Vector3(0.46, 0.092, -0.015), Vector3(0.24, 0.34, 0.91).normalized(), Vector3.DOWN, 0.004), pow(bow.brace, 3.0)), 1.0, hold_curl]
	if reload_t < 0.0:
		if cycle_t >= 0.0 and String(wp.get("cycle", "")) == "pump":
			lh.origin += gx.basis.x * (-0.17 * sin(clampf((cycle_t - 0.12) / 0.6, 0.0, 1.0) * PI))
		return [lh, 1.0, hold_curl]
	var u := clampf(reload_t, 0.0, 1.0)
	if reload_variant == Motion.CLEAR:
		return _left_clear(gx, lh, u, hold_curl)
	var kind := String(wp.get("reload", "mag"))
	var spent := reload_variant == Motion.EMPTY and kind in ["mag", "cell", "rail"]
	var empty := spent and kind == "mag"
	# po wsunięciu magazynka do pustej broni dłoń wraca na łoże od razu: prawa odciąga wtedy zamek
	var w := smoothstep(0.0, 0.10 if spent else 0.14, u) * (1.0 - (smoothstep(0.76, 0.86, u) if empty else smoothstep(0.78, 0.96, u)))
	var fit: Array = RELOAD_HAND.get(_gun_key, RELOAD_HAND["m83"])
	var palm := _left_path("gniew" if _gun_key == "gniew4" else kind, u, _gun_info["hold"] as Vector3, _pouch(gx, kind))
	var to := _hand_target("Left", gx, palm, (fit[0] as Vector3).normalized(), (fit[1] as Vector3).normalized(), 0.0)
	var open := smoothstep(0.23, 0.27, u) * (1.0 - smoothstep(0.33, 0.39, u)) if spent else 0.0      # dłoń puszcza pusty magazynek
	return [_mix(lh, to, w), lerpf(1.0, 0.94, w), lerpf(lerpf(hold_curl, 0.88, w), 0.35, open)]

## Ładownica z zapasowym magazynkiem (nabojami) w układzie broni.
func _pouch(gx: Transform3D, kind: String) -> Vector3:
	var at := _gp(_b["Spine2"]).origin + Vector3(0.27, -0.30, 0.08)
	if kind == "pistol":
		at = _gp(_b["LeftArm"]).origin + Vector3(0.14, -0.27, 0.06)
	return gx.affine_inverse() * at

## Zacięcie: karabinki i pistolet dostają uderzenie w stopkę magazynka, potem zamek odciąga prawa dłoń (pistolet — lewa, SRUT-8 — pompka).
func _left_clear(gx: Transform3D, lh: Transform3D, u: float, hold_curl: float) -> Array:
	if _gun_key == "srut8":
		lh.origin += gx.basis.x * (-0.17 * PartsPose.rack(u, Motion.CLEAR))
		return [lh, 1.0, hold_curl]
	if not CLEAR_TAP.has(_gun_key):
		return [lh, 1.0, hold_curl]
	var k := clampf((u - 0.14) / 0.20, 0.0, 1.0)
	var away := 0.07 * (1.0 - smoothstep(0.0, 0.45, k)) + 0.05 * smoothstep(0.65, 1.0, k)
	var tap := _hand_target("Left", gx, (CLEAR_TAP[_gun_key] as Vector3) + Vector3(0.0, 0.014 * sin(PI * k) - away, 0.0),
		Vector3(0.70, 0.35, 0.62).normalized(), Vector3.DOWN, 0.0)
	var w := _win(u, 0.03, 0.42)
	var out := _mix(lh, tap, w)
	var curl := lerpf(hold_curl, 0.12, w)
	if _gun_key == "p64":
		var slide := _hand_target("Left", gx, Vector3(0.004 - 0.056 * PartsPose.rack(u, Motion.CLEAR), 0.180, -0.004), Vector3(0.28, -0.05, 0.96).normalized(), Vector3.UP, 0.0)
		var s := _win(u, 0.34, 0.90)
		out = _mix(out, slide, s)
		curl = lerpf(curl, 0.80, s)
	return [out, 1.0, curl]

## Stopka magazynka, w którą uderza dłoń przy zacięciu (układ broni).
const CLEAR_TAP := {"m83": Vector3(0.200, -0.077, 0.0), "sokol6": Vector3(0.188, -0.084, 0.0), "p64": Vector3(-0.002, 0.050, 0.0)}

## Okno ruchu dłoni w przeładowaniu: wejście i zejście trwa ok. 0,07 s przy każdym czasie przeładowania.
func _win(u: float, from: float, to: float) -> float:
	return smoothstep(from, from + _rl_ramp, u) * (1.0 - smoothstep(to - _rl_ramp, to, u))

## Najmniejsza odległość dłoni od barku: łokieć zgięty o 145°.
func _arm_fold(side: String) -> float:
	var la: float = _arm_len[side][0]
	var lb: float = _arm_len[side][1]
	return sqrt(la * la + lb * lb + 2.0 * la * lb * cos(deg_to_rad(145.0)))

## Dopasowanie widocznej broni do obu rąk bez rozciągania kości. Rozgrywka nadal korzysta z nominalnego `_gun_origin`.
func _grip_shift(side: String, hand: Transform3D, pistol: bool) -> Vector3:
	var start: Vector3 = _grip_shoulder(side, hand.origin, 1.0 if pistol else 0.0)[0]
	var la: float = _arm_len[side][0]
	var lb: float = _arm_len[side][1]
	var delta := hand.origin - start
	var distance := clampf(delta.length(), _arm_fold(side), (la + lb) * 0.985)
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
	if _gun_key == "ciegno6":                                     # dopasowanie dotyczy kuszy przy barku: na biodrze położenie daje `_bow_brace`, a ręce idą za nią
		return _grip_target(gx, _gun_info, wp, _gun_key) if side == "Right" else _left_hold(gx, _gun_info, wp)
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
	best.origin.z = reference
	if _grip_cost(best, wp, pistol, sides) < 1e-12:               # poprzednia głębokość nadal pasuje: koszt zerowy, siatka nie znajdzie lepszej
		return _settle_depth(best, original, wp, pistol, sides)
	best = gx
	var score := _grip_cost(gx, wp, pistol, sides) + _depth_cost(gx.origin.z - reference)
	# siatka zaczyna się od głębokości ciągłości (1.7.738): wyśrodkowana na `original` co 5 cm omijała wąski obszar, w którym ręce sięgają,
	# blisko `reference` i przerzucała broń na dalsze rozwiązanie (HKM-9 przy przeciąganiu celownika: korekta 0,097 → 0,061 m, łokieć 5,8 cm)
	var center := reference
	var span := 0.4
	for pass_index in 3:
		for i in 17:
			var candidate := gx
			candidate.origin.z = center + span * (float(i) / 8.0 - 1.0)
			var cost := _grip_cost(candidate, wp, pistol, sides) + _depth_cost(candidate.origin.z - reference)
			if cost < score:
				score = cost
				best = candidate
		center = best.origin.z
		span /= 8.0
	return _settle_depth(best, original, wp, pistol, sides)

## Koszt odejścia od poprzedniej głębokości. Kilof u niższych postaci mieści się w rękach w dwóch miejscach: przed prawym barkiem albo o 25 cm
## głębiej, gdzie ręce przecinają tułów; w połowie dobycia oba są tak samo blisko, więc droga w głąb kosztuje więcej.
func _depth_cost(shift: float) -> float:
	return shift * shift * (0.02 if shift < 0.0 and _gun_key == "kilof" else 0.001)

func _settle_depth(best: Transform3D, original: Vector3, wp: Dictionary, pistol: bool, sides: Array) -> Transform3D:
	# w trakcie obrotu modelu (oraz po strzale z kuszy i gdy schodzi ona do ładowania na biodro albo z niego wraca) korekta głębokości zmienia się najwyżej
	# z prędkością GRIP_DEPTH_SPEED (1.7.738): w połowie zwrotu bark cofał się tak, że dłoni brakowało 1 cm, a tani koszt głębokości (×0,001)
	# przerzucał broń od razu o 6–12 cm w głąb (test_weapon_grips „turn”); resztę niedosięgu wyrównują przesunięcia rąk poniżej. Poza zwrotem
	# bez limitu — przy przeciąganiu celownika szybka zmiana głębokości trzyma łokieć przed głową (limit dawał łokieć za głową i skok 0,47 m
	# przy PELLET-8). Przeskok czasu — bez limitu.
	var off := best.origin.z - original.z
	if (absf(_face - px_flip) > 0.001 or _grip_turn_t > 0.0) and _pose_dt > 0.0 and _pose_dt < 0.1:
		var lim := GRIP_DEPTH_SPEED * _pose_dt
		off = clampf(off, _grip_depth_offset - lim, _grip_depth_offset + lim)
	var gx := best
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

## Rączka zamka po prawej stronie komory (układ broni): prawa dłoń odciąga ją po wsunięciu magazynka do pustej broni i przy zacięciu,
## a lewa trzyma wtedy łoże.
const RACK := {"m83": Vector3(0.186, 0.146, 0.044), "sokol6": Vector3(0.186, 0.146, 0.044), "spread12": Vector3(0.194, 0.156, 0.046)}

func _rack_reach() -> float:
	if reload_t < 0.0 or not RACK.has(_gun_key) or (reload_variant != Motion.EMPTY and reload_variant != Motion.CLEAR):
		return 0.0
	var from := 0.76 if reload_variant == Motion.EMPTY else 0.44
	var to := 0.94 if reload_variant == Motion.EMPTY else 0.80
	return smoothstep(from - 0.09, from, reload_t) * (1.0 - smoothstep(to, to + 0.06, reload_t))

## Ładowanie kuszy: stopka stoi na pasie przy prawym biodrze, przed kamizelką, a łoże idzie skosem w górę przed pierś — prawa ręka ściąga gumy
## ku sobie nad kolbą. W kuckach przed pasem unoszą się kolana, więc stopka idzie na zewnątrz uda od strony kamery. Punkt stopki od kości Spine
## (m; w postoju z poprawką na oporządzenie modelu) i kąty broni (°): wznos, odchylenie od kamery, przechył. `_L` — postać zwrócona w lewo:
## lewy bark jest wtedy cofnięty, więc łoże odchyla się ku niemu, a przy lewym udzie szyna przechyla się ku prawej dłoni.
const BOW_BUTT := Vector3(0.112, -0.060, 0.090)
const BOW_WEAR := {"female_scav": Vector3(0.008, 0.0, 0.0), "male_hazmat": Vector3(0.016, 0.0, 0.012), "female_hazmat": Vector3(0.045, 0.0, 0.0), "male_medic": Vector3(-0.022, 0.0, 0.0)}
const BOW_LOW_R := Vector3(0.062, 0.070, 0.300)
const BOW_LOW_L := Vector3(0.060, -0.060, -0.285)
const BOW_AIM := Vector3(52.0, 8.0, 10.0)
const BOW_AIM_L := Vector3(52.0, 20.0, 10.0)
const BOW_AIM_LOW_L := Vector3(52.0, 8.0, 35.0)
const BOW_TILT := 60.0                       ## °: przy lewym udzie prawa dłoń obejmuje poprzeczkę i bełt od przodu
const BOW_LEAN := 0.14                       ## m: w kuckach i w biegu przodem tułów pochyla się nad pasem, więc broń stoi przed nim
const BOW_TWIST := {"Right": Vector2(-205.0, 205.0), "Left": Vector2(-250.0, 135.0)}      ## °: zakres skrętu dłoni na kuszy (`_set_hand`), bo w kroku i w ładowaniu skręt często mija ±180; lewa pracuje zwykle w -210…-30
const BOW_ARC := 0.16                        ## m: w drodze z barku na biodro broń omija przód kamizelki
const BOW_OVER := 0.11                       ## m: przy zwrocie w lewo stopka przechodzi z góry nad lewym udem
const BOW_OUT := Vector2(0.06, 0.12)         ## m: w biegu w lewo prawy bark wychodzi do przodu, więc broń stoi dalej od tułowia (x) i mija bark bliżej kamery (y)
const BOW_POLE := Vector3(-0.35, -0.45, 0.95)           ## biegun prawego łokcia
const BOW_QUIVER := Vector3(0.03, -0.02, 0.24)          ## kołczan przy prawym biodrze, od kości Hips
const BOW_VIA := Vector3(0.23, -0.29, 0.13)             ## od prawego obojczyka: ku temu punktowi wygina się droga dłoni do kołczana i z powrotem, żeby nie szła przez bark

var _hand_twist := {}                        ## skręt dłoni na kuszy i broni białej z poprzedniej klatki (rad)
var _bow_phase := Vector2.ZERO               ## (`reload_t`, `cycle_t`) z ostatniej klatki ładowania kuszy: po przerwaniu dłoń wraca na chwyt z miejsca tej fazy
var _bow_from := 1.0                         ## … i `bow.brace` z tej klatki
var _bow_left := 0.0                         ## 0..1 kusza przy lewym udzie

## Kusza w drodze z barku (`gx`) na biodro i z powrotem; `low` 0..1 — kucnięcie. Położenie przy biodrze wynika tylko z tułowia i zwrotu:
## ręce dopasowują się do broni, a nie odwrotnie.
func _bow_brace(gx: Transform3D, moving: Vector3) -> Transform3D:
	var low := moving.z
	var wear: Vector3 = BOW_WEAR.get(_char_name, Vector3.ZERO)
	var left := 0.5 - 0.5 * _cam_c
	_bow_left = left * low
	var a := BOW_AIM.lerp(BOW_AIM_L.lerp(BOW_AIM_LOW_L, low), left)
	var b := Basis(Vector3.UP, deg_to_rad(a.y)) * Basis(Vector3.BACK, deg_to_rad(a.x)) * Basis(Vector3.RIGHT, deg_to_rad(a.z))
	var spine := _gp(_b["Spine"]).origin
	var at := spine + (BOW_BUTT + wear).lerp(BOW_LOW_R.lerp(BOW_LOW_L, left), low)
	at.x += BOW_LEAN * minf(low + moving.x * (1.0 - _back_w), 1.0) + BOW_OUT.x * left * moving.x
	var out := _mix(gx, Transform3D(b, at - b * Vector3(float(_gun_info["butt"]), 0.125, 0.0)), bow.brace)
	out.origin.x += (BOW_ARC + wear.x) * sin(PI * bow.brace)
	out.origin.y += BOW_OVER * left * sin(PI * low * bow.brace)
	out.origin.z -= BOW_OUT.y * left * moving.x * sin(PI * bow.brace)
	out.origin += _grip_shift("Left", _left_weapon_pose(out, {}, false)[0], false)      # lewa ręka nie puszcza łoża: przy krótszym zasięgu łuk jest płytszy
	return out

## Prawa dłoń przy ładowaniu kuszy: z chwytu na poprzeczkę, z nią do zaczepu, po bełt do kołczana, z bełtem na łoże i z powrotem na chwyt.
func _bow_hand(gx: Transform3D, grip: Transform3D) -> Transform3D:
	var fw := Vector3(0.62, -0.10, -0.78).normalized()
	var bw := Basis(fw, deg_to_rad(BOW_TILT) * _bow_left) * Vector3(0.12, 0.97, 0.05).normalized()
	var back := 0.0
	if reload_t >= 0.0 or cycle_t >= 0.0:
		_bow_phase = Vector2(reload_t, cycle_t)
		_bow_from = bow.brace
	else:
		back = 1.0 - smoothstep(0.0, _bow_from, bow.brace)
	var u := _bow_phase.x
	var cyc := _bow_phase.y
	var bar := _hand_target("Right", gx, Vector3(bow.bar_x(), 0.159, 0.022), fw, bw, 0.012)
	var over := _hand_target("Right", gx, PartsPose.BOLT_HOLD, fw, bw, 0.0)
	var under := _hand_target("Right", gx, PartsPose.SPARE_HOLD, Vector3(0.80, 0.10, -0.59).normalized(), Vector3(0.45, 0.45, 0.77).normalized(), 0.0)
	if u < 0.0:
		var swap := smoothstep(PartsPose.Bow.SWAP.x, PartsPose.Bow.SWAP.y, cyc)
		over.origin += gx.basis * Vector3(0.0, 0.02, 0.07) * sin(PI * swap)      # bełt mija łoże z boku
		var took := _mix(_mix(grip, bar, smoothstep(0.16, 0.34, cyc)), under, smoothstep(0.55, PartsPose.Bow.SWAP.x, cyc))
		return _mix(_mix(took, over, swap), grip, lerpf(smoothstep(PartsPose.Bow.SWAP.y, 0.95, cyc), 1.0, back))
	var quiver := _palm_at("Right", _gp(_b["Hips"]).origin + BOW_QUIVER, Vector3(0.45, -0.85, -0.28).normalized(), Vector3(0.15, 0.20, 0.96))
	var rail := over if bow.empty else under
	rail.origin += gx.basis * Vector3(0.0, 0.10, 0.05) * sin(PI * clampf(remap(u, PartsPose.Bow.TAKE, PartsPose.Bow.SEAT, 0.0, 1.0), 0.0, 1.0))
	var away := smoothstep(0.57 if bow.empty else 0.30, PartsPose.Bow.TAKE, u)
	var lay := smoothstep(PartsPose.Bow.TAKE, PartsPose.Bow.SEAT, u)
	var from := _mix(grip, bar, smoothstep(0.10, 0.24, u)) if bow.empty else grip
	var out := _mix(_mix(from, quiver, away), rail, lay)
	var via := _gp(_b["RightShoulder"]).origin + BOW_VIA
	out.origin += (2.0 * via - from.origin - quiver.origin) * away * (1.0 - away) + (2.0 * via - quiver.origin - rail.origin) * lay * (1.0 - lay)
	return _mix(out, grip, lerpf(smoothstep(0.82, 0.96, u), 1.0, back))

## Prawa dłoń na chwycie broni `key` stojącej w `gx`.
func _grip_target(gx: Transform3D, info: Dictionary, wp: Dictionary, key: String) -> Transform3D:
	var off := GRIP_HALF if key == "maczeta" or key == "kilof" else 0.009
	var pt := (info["grip"] as Vector3) + Vector3(float(wp.get("grip_dx", 0.0)), float(wp.get("grip_dy", 0.0)), 0.0)
	return _haft_target("Right", gx, pt, wp, off)

func _right_weapon_hand(gx: Transform3D, wp: Dictionary) -> Transform3D:
	var rh := _grip_target(gx, _gun_info, wp, _gun_key)
	if _gun_key == "srut8" and (reload_t >= 0.0 or cycle_t >= 0.0):
		# szyjka kolby strzelby przy pracy pompką: prosty nadgarstek
		var t := reload_t if reload_t >= 0.0 else cycle_t
		var neck := _hand_target("Right", gx, (_gun_info["grip"] as Vector3) + Vector3(-0.014, -0.008, 0.0), Vector3(cos(0.21), sin(0.21), 0.0), Vector3.BACK, 0.009)
		return _mix(rh, neck, smoothstep(0.0, 0.14, t) * (1.0 - smoothstep(0.86, 1.0, t)))
	var rack := _rack_reach()
	if rack > 0.0:
		var pull := PartsPose.rack(reload_t, reload_variant) * PartsPose.slide_travel(_gun_key, _gun_info)
		var hook := _hand_target("Right", gx, (RACK[_gun_key] as Vector3) - Vector3(pull, 0.0, 0.0), Vector3(0.12, 0.92, -0.37).normalized(), Vector3(0.10, 0.20, 0.97).normalized(), 0.010)
		return _mix(rh, hook, rack)
	if bow.brace > 0.0:
		rh = _bow_hand(gx, rh)
		for i in 3:                                               # dłoń zostaje w zasięgu ramienia (bark idzie za nią, stąd powtórki), broń za nią nie idzie
			rh.origin += _grip_shift("Right", rh, false)
	return rh

func _pickaxe_hand(gx: Transform3D) -> Transform3D:
	return _haft_target("Left", gx, (_gun_info["grip"] as Vector3) + Vector3(float(_mc.get("slide", 0.20)), 0.0, 0.0), WEAPON_POSE[_gun_key], GRIP_HALF)

## Dłoń grzbietem na zewnątrz, obrócona wokół osi broni o `roll` (°) palcami ku drugiej ręce: na trzonku kilofa bez tego obrotu przedramię w zamachu
## skręcało się o 180°, a zgięty do granicy nadgarstek odciągał dłoń od trzonka.
func _haft_target(side: String, gx: Transform3D, point: Vector3, wp: Dictionary, off: float) -> Transform3D:
	var out := 1.0 if side == "Right" else -1.0
	var roll := Basis(Vector3.RIGHT, deg_to_rad(float(wp.get("roll", 0.0))) * out)
	return _hand_target(side, gx, point, roll * _wrist_dir(wp), roll * Vector3(0.0, 0.0, out), off)

# ---------------------------------------------------------------- rzut, podkładanie, praca

## Prawa ręka w rzucie znad głowy względem barku: [faza, przesunięcie, łokieć, palce, grzbiet dłoni]. Zamach za głowę i na zewnątrz hełmu,
## wyrzut w fazie HandRelease.THROW, dłoń opada po łuku przed ciało.
const THROW_KEYS := [
	[0.00, Vector3(0.10, -0.38, 0.16), Vector3(-0.35, -0.85, 0.40), Vector3(0.45, -0.85, 0.20), Vector3(-0.10, -0.25, 0.96)],
	[0.16, Vector3(-0.10, -0.15, 0.32), Vector3(-0.55, -0.55, 0.62), Vector3(0.10, 0.55, 0.30), Vector3(-0.60, 0.00, 0.80)],
	[0.32, Vector3(-0.28, 0.23, 0.37), Vector3(-0.30, 0.10, 0.95), Vector3(-0.30, 0.90, 0.30), Vector3(-0.78, -0.05, 0.62)],
	[0.50, Vector3(0.32, 0.27, 0.14), Vector3(0.10, -0.15, 0.98), Vector3(0.78, 0.58, -0.22), Vector3(-0.50, 0.84, 0.20)],
	[0.62, Vector3(0.44, -0.02, 0.02), Vector3(-0.20, -0.35, 0.90), Vector3(0.86, -0.46, -0.22), Vector3(0.40, 0.88, 0.25)],
	[0.84, Vector3(0.28, -0.26, -0.04), Vector3(-0.28, -0.68, 0.68), Vector3(0.75, -0.64, -0.18), Vector3(0.48, 0.72, 0.50)],
]

const THROW_CURL := {"flare": 0.94}           ## zacisk palców: flara w pięści, granaty (Ø 5–6 cm) w palcach

## Gładka krzywa przez klucze `keys` ([faza, wartości…]): kolumna `col` w fazie `u`.
static func _keyed(keys: Array, col: int, u: float) -> Vector3:
	var n := keys.size()
	if u <= float(keys[0][0]):
		return keys[0][col]
	for i in range(1, n):
		var b: Array = keys[i]
		if u <= float(b[0]):
			var a: Array = keys[i - 1]
			var pre: Array = keys[maxi(i - 2, 0)]
			var post: Array = keys[mini(i + 1, n - 1)]
			var span := float(b[0]) - float(a[0])
			return (a[col] as Vector3).cubic_interpolate_in_time(b[col], pre[col], post[col], (u - float(a[0])) / span,
				span, float(pre[0]) - float(a[0]), float(post[0]) - float(a[0]))
	return keys[n - 1][col]

## Tułów w rzucie: skręt za ręką w zamachu i przeciwny przy wyrzucie. Wołać przed pozą rąk — barki idą z kręgosłupem.
func _throw_body() -> void:
	var t := _throw_u
	for bn in ["Spine", "Spine1", "Spine2"]:
		var bi: int = _b[bn]
		if bi >= 0:
			_sk.set_bone_pose_rotation(bi, _sk.get_bone_pose_rotation(bi).slerp(_sk.get_bone_rest(bi).basis.get_rotation_quaternion(), 0.55 * _throw_w))
	var rel_k := smoothstep(0.32, 0.54, t)
	var twist_ang := lerpf(-42.0, 22.0, rel_k) * _throw_w
	_rot_world(_b["Spine1"], Vector3.UP, deg_to_rad(twist_ang * 0.45))
	_rot_world(_b["Spine2"], Vector3.UP, deg_to_rad(twist_ang * 0.55))
	_rot_world(_b["Spine2"], Vector3.BACK, deg_to_rad(lerpf(8.0, -8.0, rel_k) + 4.0 * _run_shares().x) * _throw_w)
	_rot_world(_b["Neck"], Vector3.BACK, deg_to_rad(lerpf(2.0, 10.0, rel_k)) * _throw_w)
	_rot_world(_b["Head"], Vector3.BACK, deg_to_rad(8.0 * rel_k) * _throw_w)
	_rot_world(_b["Head"], Vector3.UP, deg_to_rad(-twist_ang * 0.68))

func _throw_arm(theta: float) -> void:
	var at := _gp(_b["RightArm"]).origin + _keyed(THROW_KEYS, 1, _throw_u)
	at.y += clampf(theta, -0.35, 0.35) * 0.22 * smoothstep(0.38, 0.50, _throw_u)
	var hand := _palm_at("Right", Vector3.ZERO, _keyed(THROW_KEYS, 3, _throw_u).normalized(), _keyed(THROW_KEYS, 4, _throw_u))
	_reach("Right", Transform3D(hand.basis, at), _keyed(THROW_KEYS, 2, _throw_u), _throw_w, THROW_CURL.get(throw_prop, 0.62) if _throw_u < HandRelease.THROW else 0.30, 0.90)

var _place_size := Vector3(0.18, 0.10, 0.14)         ## m: wymiary podkładanego przedmiotu
## Podkładanie: obie dłonie trzymają ładunek z boków przed piersią, kładą go na ziemi, prawa uzbraja go z góry i ręce wracają.
func _place_arms() -> void:
	var u := _place_u
	var hips := _gp(_b["Hips"]).origin
	var chest := _gp(_b["Spine2"]).origin
	if _hand_prop != null and place_t >= 0.0:
		_place_size = Props.bounds(_hand_prop).size
	var size := _place_size                                       # po odłożeniu dłonie wracają z tego samego rozstawu
	var half := clampf(size.z * 0.5, 0.03, 0.14)
	var down := smoothstep(0.14, 0.42, u)
	var rise := smoothstep(HandRelease.PLACE, 0.86, u)
	var ground := Vector3(hips.x + 0.42, maxf(size.y * 0.5, 0.045), 0.0)
	var at := (chest + Vector3(0.30, -0.10, 0.0)).lerp(ground, down)
	var arm := smoothstep(0.46, 0.54, u) * (1.0 - smoothstep(0.62, 0.70, u))
	var top := ground + Vector3(-0.01, size.y * 0.5 + 0.004 + 0.02 * (1.0 - arm), 0.02)
	for side in ["Right", "Left"]:
		var z := 1.0 if side == "Right" else -1.0
		var palm := at + Vector3(0.0, 0.0, half * z)
		var fw := Vector3(0.72, lerpf(-0.10, -0.62, down), -0.10 * z)
		var bw := Vector3(-0.05, 0.10, z)
		if side == "Right" and arm > 0.0:
			palm = palm.lerp(top, arm)
			fw = fw.lerp(Vector3(0.75, -0.45, -0.48), arm)
			bw = bw.lerp(Vector3(0.35, 0.90, 0.20), arm)
		palm += Vector3(-0.14, 0.34, 0.05 * z) * rise
		_reach(side, _palm_at(side, palm, fw.normalized(), bw), Vector3(-0.25, -0.62, 0.74 * z), _place_w, 0.34 if side == "Right" and arm > 0.4 else 0.62)

## Czyszczenie: długa broń leży na uniesionym kolanie, kolbą przy prawym biodrze; pistolet w lewej dłoni przed piersią.
## Magazynek jest wyjęty (`PartsPose.hide_mag`), więc komora jest pusta.
const CLEAN_TILT := 13.0                     ## °: lufa lekko w górę

func _clean_gun(pistol: bool) -> Transform3D:
	var hips := _gp(_b["Hips"]).origin
	if pistol:
		var pb := Basis(Vector3.BACK, deg_to_rad(24.0))
		return Transform3D(pb, hips + Vector3(0.33, 0.36, -0.02) - pb * (_gun_info["grip"] as Vector3))
	var b := Basis(Vector3.UP, deg_to_rad(9.0)) * Basis(Vector3.BACK, deg_to_rad(CLEAN_TILT)) * Basis(Vector3.RIGHT, deg_to_rad(-16.0))
	return Transform3D(b, hips + Vector3(0.17, -0.005, 0.07) - b * (_gun_info["grip"] as Vector3))

## Ręce przy pracy (`work_kind`): każda ma swoją pozę i rekwizyt w dłoni (`_place_hand_prop`). Punkty w układzie postaci; to, co leży przed nią
## na ziemi, liczy `_ground_xf`.
func _act_arms() -> void:
	var w := _act_w * (1.0 - _fire_hold)                          # strzał przerywa pracę: dłonie od razu na broni
	var hips := _gp(_b["Hips"]).origin
	var sr := _gp(_b["RightArm"]).origin
	var sl := _gp(_b["LeftArm"]).origin
	var pole_r := Vector3(-0.20, -0.74, 0.64)
	var pole_l := Vector3(-0.20, -0.74, -0.64)
	match _act_kind:
		"self_heal":
			# lewe przedramię przed piersią, prawa dłoń z rolką obwija je bandażem
			_reach("Left", _palm_at("Left", sl + Vector3(0.36, -0.20, 0.16), Vector3(0.80, 0.28, 0.53).normalized(), Vector3.DOWN), Vector3(-0.15, -0.90, -0.42), w, 0.55)
			var fa := _gp(_b["LeftForeArm"]).origin
			var axis := (_gp(_b["LeftHand"]).origin - fa).normalized()
			var side := axis.cross(Vector3.UP).normalized()
			var turn := deg_to_rad(80.0) + deg_to_rad(74.0) * sin(_time * 4.6)
			var out := side * cos(turn) + side.cross(axis).normalized() * sin(turn)
			var at := fa + axis * _gp(_b["LeftHand"]).origin.distance_to(fa) * 0.52 + out * 0.088
			_reach("Right", _palm_at("Right", at, (Vector3(0.45, -0.10, -0.88) - out * out.dot(Vector3(0.45, -0.10, -0.88))).normalized(), out), pole_r, w, 0.80)
		"heal_ally", "revive":
			var c := _time * 3.6
			var spot := _care_point()
			var along := Basis(Vector3.UP, -model_yaw) * Vector3(px_flip, 0.0, 0.0)
			if care_limb.origin.is_finite():
				# stojący kolega: bandaż na udzie, lewa dłoń trzyma koniec, prawa prowadzi rolkę wokół nogi
				var limb := _care_limb_xf()
				var hold := _limb_side(limb, deg_to_rad(-12.0), 0.008)
				_reach("Left", _palm_at("Left", (hold[0] as Vector3) + limb.basis.y * 0.085, ((hold[2] as Vector3) + limb.basis.y * 0.30).normalized(), hold[1]), pole_l, w, 0.36)
				var turn := _limb_side(limb, deg_to_rad(84.0) + deg_to_rad(18.0) * sin(c * 0.8), 0.060)
				_reach("Right", _palm_at("Right", (turn[0] as Vector3) + limb.basis.y * 0.012 * cos(c * 0.8), ((turn[2] as Vector3) + limb.basis.y * 0.20).normalized(), turn[1]), pole_r, w, 0.74)
			else:
				# rolka krąży nad tułowiem rannego, lewa dłoń przytrzymuje opatrunek
				_reach("Left", _palm_at("Left", spot - along * 0.075, Vector3(0.80, -0.52, 0.30).normalized(), Vector3(0.45, 0.88, 0.0)), pole_l, w, 0.35)
				_reach("Right", _palm_at("Right", spot + along * (0.075 + 0.045 * cos(c)) + Vector3(0.0, 0.050 + 0.028 * sin(c), 0.0), Vector3(0.78, -0.50, -0.36).normalized(), Vector3(0.42, 0.90, 0.10)), pole_r, w, 0.80)
		"defib":
			if care_at.is_finite():
				# łyżki dociśnięte płasko do klatki rannego; przy impulsie dłonie odskakują
				var kick := pow(maxf(0.0, sin(_time * 2.6)), 10.0) * 0.022
				var spot := _care_point() + Vector3(0.0, 0.045 + kick, 0.0)
				var along := Basis(Vector3.UP, -model_yaw) * Vector3(px_flip, 0.0, 0.0)
				_reach("Right", _palm_at("Right", spot - along * 0.085 * care_legs, Vector3(0.62, -0.25, -0.70).normalized(), Vector3(0.10, 0.99, 0.0)), pole_r, w, 0.94)
				_reach("Left", _palm_at("Left", spot + along * 0.085 * care_legs, Vector3(0.62, -0.25, 0.70).normalized(), Vector3(0.10, 0.99, 0.0)), pole_l, w, 0.94)
			else:
				# ranny poza zasięgiem rąk: łyżki przed piersią, pocierane przed wyładowaniem
				var rub := 0.018 * sin(_time * 9.0)
				var mid := (sr + sl) * 0.5 + Vector3(0.36, -0.20, 0.0)
				_reach("Right", _palm_at("Right", mid + Vector3(rub, 0.0, 0.062), Vector3(0.86, 0.42, 0.0).normalized(), Vector3(0.0, 0.0, 1.0)), pole_r, w, 0.94)
				_reach("Left", _palm_at("Left", mid + Vector3(-rub, 0.0, -0.062), Vector3(0.86, 0.42, 0.0).normalized(), Vector3(0.0, 0.0, -1.0)), pole_l, w, 0.94)
		"cleankit":
			# prawa dłoń ze szmatką przeciera wierzch broni od komory po lufę; broń trzyma lewa (`_clean_gun`)
			var stroke := 0.5 + 0.5 * sin(_time * 5.4)
			var pistol := _gun_key == "p64"
			var top := Vector3(lerpf(0.02, 0.10, stroke) if pistol else lerpf(0.10, 0.30, stroke), (_gun_info["muzzle"] as Vector3).y + (0.030 if pistol else 0.046), 0.022)
			var gb := _gun_hold_xf.basis
			_reach("Right", _palm_at("Right", _gun_hold_xf * top, (gb * Vector3(0.72, -0.10, -0.68)).normalized(), gb * Vector3(0.05, 0.86, 0.50), 0.010), Vector3(-0.42, -0.62, 0.66), w, 0.42)
		"barricade":
			# lewa dłoń dociska deskę do framugi, prawa wbija gwóźdź: uniesienie, uderzenie, krótki odskok
			_reach("Left", _palm_at("Left", Vector3(hips.x + 0.47, 1.08, -0.10), Vector3(0.10, 0.96, 0.24).normalized(), Vector3.LEFT), Vector3(-0.22, -0.82, -0.54), w, 0.10)
			var c := fposmod(_time * 1.55, 1.0)
			var raise := smoothstep(0.10, 0.62, c) * (1.0 - smoothstep(0.66, 0.78, c))
			var ang := lerpf(deg_to_rad(-6.0), deg_to_rad(52.0), raise)
			var at := Vector3(hips.x + 0.36, 0.98, 0.17).lerp(Vector3(hips.x + 0.20, 1.03, 0.31), raise)      # młotek nie wchodzi przed twarz
			_reach("Right", _palm_at("Right", at, Vector3(cos(ang), sin(ang), 0.0), Vector3.BACK), Vector3(-0.35, -0.60, 0.72), w, 0.98)
		"generator":
			# lewa dłoń oparta o przód maszyny, prawa szarpie linkę rozrusznika za biodro
			var out := Basis(Vector3.UP, -model_yaw) * Vector3(0.0, 0.0, 1.0)      # od maszyny ku kamerze
			var brace := is_finite(work_dx) and work_dx < GEN_HALF + 0.35
			var lean_on := _world_pt(0.38, 1.12, GEN_FRONT + 0.015) if brace else hips + Vector3(0.20, -0.14, -0.13)
			_reach("Left", _palm_at("Left", lean_on, Vector3(0.20, 0.95, -0.10).normalized() if brace else Vector3(0.60, -0.76, 0.20).normalized(), out if brace else Vector3(0.70, 0.60, -0.38)),
				Vector3(-0.25, -0.80, -0.54), w, 0.12)
			var y := _yank()
			var from := _gen_anchor()
			var pull := Vector3(hips.x + 0.18, 1.02, 0.12) - from
			from += pull * clampf((from - Vector3(sr.x, from.y, sr.z)).length() - 0.46, 0.06, 1.0) / maxf(pull.length(), 0.01)      # dłoń sięga tyle, ile pozwala ramię
			var to := Vector3(hips.x - 0.14, 1.12, 0.34)
			_reach("Right", _palm_at("Right", from.lerp(to, y), Vector3(0.62, -0.62, -0.48).lerp(Vector3(0.90, -0.30, -0.30), y).normalized(), Vector3(0.45, 0.70, 0.55)),
				Vector3(-0.72, -0.62, 0.42), w, 0.98)
		"safe", "tape", "corpse":
			var fidget := sin(_time * 6.2) * 0.030
			_reach("Right", _palm_at("Right", sr + Vector3(0.36, -0.20 + fidget, -0.08), Vector3(0.80, 0.10, -0.58).normalized(), Vector3(0.30, 0.55, 0.78)), pole_r, w, 0.72)
			_reach("Left", _palm_at("Left", sl + Vector3(0.36, -0.22 - fidget, 0.08), Vector3(0.80, 0.10, 0.58).normalized(), Vector3(0.30, 0.55, -0.78)), pole_l, w, 0.66)

## Pochylenie broni (rad, + = lufa w dół względem celowania) w trakcie przeładowania: lewa ręka bywa zasłonięta tułowiem, więc rodzaj przeładowania
## widać głównie po ruchu samej broni. mag — opuszcza się, szarpnięcie przy wsunięciu magazynka i klepnięcie zamka; shell — nachylona, kołysze się
## przy każdym naboju; cell / rail — poziom / lekko w górę; clear — klepnięcie i rączka; pistol — przechylony ku drugiej ręce.
func _reload_tilt(kind: String, u: float) -> float:
	var env := smoothstep(0.0, 0.18, u) * (1.0 - smoothstep(0.82, 1.0, u))
	match kind:
		"shell":
			return 0.24 * env + 0.04 * sin(TAU * u) * env
		"cell":
			return -0.06 * env + 0.04 * sin(TAU * 2.0 * u) * env
		"rail":
			return -0.28 * env + 0.04 * sin(TAU * 7.0 * u) * env
		"clear":
			var tap_k := -0.08 * sin(PI * clampf((u - 0.14) / 0.20, 0.0, 1.0))
			var rack_k := 0.14 * sin(PI * clampf((u - 0.44) / 0.36, 0.0, 1.0))
			return 0.18 * env + tap_k + rack_k
		"bolt":                                                   # kusza: całe położenie broni daje `_bow_brace`
			return 0.0
		"pistol":
			return 0.42 * sin(PI * u)
		_:
			var jolt := 0.10 * sin(PI * clampf((u - 0.64) / 0.12, 0.0, 1.0))
			var slap := -0.09 * sin(PI * clampf((u - 0.84) / 0.08, 0.0, 1.0))
			return 0.45 * env + jolt + slap

## Tor środka lewej dłoni przy przeładowaniu w układzie broni (względem początku układu modelu); u ∈ 0..1 to postęp przeładowania, fore_l = punkt
## chwytu łoża, `belt` — ładownica. Magazynek: dłoń chwyta go w gnieździe (pusty wyciąga i puszcza), wymienia w ładownicy i wsuwa nowy od dołu;
## chwyt magazynka `PartsPose.mag_palm` jest wspólny z ruchem części, więc magazynek siedzi w dłoni.
func _left_path(kind: String, u: float, fore_l: Vector3, belt := Vector3(-0.08, -0.50, 0.0)) -> Vector3:
	match kind:
		"shell":                                                  # SRUT-8: nabój z ładownicy pod okno ładowania i do środka
			return _path_eval([[0.0, fore_l], [0.20, belt], [0.44, Vector3(0.175, -0.010, 0.0)], [0.60, Vector3(0.180, 0.036, 0.0)], [0.74, Vector3(0.185, 0.020, 0.0)], [1.0, fore_l]], u)
		"gniew":                                                  # GNIEW-4: granat 40 mm z przodu do otwartej komory
			return _path_eval([[0.0, fore_l], [0.26, belt], [0.50, Vector3(0.330, 0.160, 0.040)], [0.66, Vector3(0.290, 0.180, 0.044)], [0.80, Vector3(0.36, 0.06, 0.0)], [1.0, fore_l]], u)
	var seat := _parts_pose.mag_palm() if _parts_pose != null else Vector3(0.19, -0.035, -0.014)
	if kind == "cell" or kind == "rail":                          # zbiornik i ogniwa: wyjęte pod gniazdo i wsunięte z powrotem
		var low := seat + Vector3(0.0, -0.11, 0.0)
		if reload_variant == Motion.EMPTY:                        # pusty zbiornik leci na ziemię: nowy z ładownicy
			return _path_eval([[0.0, fore_l], [0.10, seat], [0.24, _mag_out(seat)], [0.37, belt], [0.44, belt], [0.60, low], [0.74, seat], [0.94, fore_l]], u)
		return _path_eval([[0.0, fore_l], [0.15, seat], [0.36, low], [0.52, low], [0.74, seat], [0.94, fore_l]], u)
	var below := seat + (Vector3(-0.030, -0.095, 0.0) if kind == "pistol" else Vector3(0.012, -0.10, 0.0))
	if reload_variant == Motion.EMPTY:
		var out: Array = [[0.0, fore_l], [0.30, belt]] if kind == "pistol" else [[0.0, fore_l], [0.10, seat], [0.24, _mag_out(seat)], [0.37, belt]]      # z chwytu pistoletu magazynek wypada sam
		return _path_eval(out + [[0.44, belt], [0.62, below], [0.75, seat], [0.90, fore_l]], u)
	return _path_eval([[0.0, fore_l], [0.14, seat], [0.25, below], [0.38, belt], [0.47, belt], [0.63, below], [0.75, seat], [0.94, fore_l]], u)

## Punkt chwytu `seat` pustego magazynka w chwili wypuszczenia: ten sam obrót i zjazd co w PartsPose (faza 0,10–0,24).
func _mag_out(seat: Vector3) -> Vector3:
	if _parts_pose == null or _parts_pose._mag_center.is_empty():
		return seat
	var piv: Vector3 = _parts_pose._mag_center[0] + Vector3(0.04, 0.07, 0.0)
	return piv + Basis(Vector3.BACK, deg_to_rad(-18.0)) * (seat - piv) + Vector3(0.0, -0.082, 0.0)

func _path_eval(P: Array, u: float) -> Vector3:
	for i in range(P.size() - 1):
		var a: Array = P[i]
		var b: Array = P[i + 1]
		if u <= float(b[0]):
			var t := (u - float(a[0])) / maxf(float(b[0]) - float(a[0]), 0.0001)
			return (a[1] as Vector3).lerp(b[1], t * t * (3.0 - 2.0 * t))
	return P[P.size() - 1][1]

## Cios bronią białą: krzywe ruchu. Pochylenie tułowia (°), zapadnięcie bioder i krok (m) działają bez klipów; tor broni i dłoni jest w `CombatMotion`.
## Trafienie liczy gra w 45% czasu ciosu (`MELEE_HIT_AT`), więc uderzenie jest w u = 0,45.
## slash (maczeta): zamach obok hełmu, cięcie z wyprostem ręki, wybieg; chop (kilof): wzniesienie przed hełmem, rąbnięcie, przytrzymanie, powrót.
func _melee_curve(u: float, style: String) -> Dictionary:
	var K: Dictionary
	if style == "chop":
		K = {
			"lean": [[0.0, 0.0], [0.28, -12.0], [0.45, 12.0], [0.65, 8.0], [1.0, 0.0]],
			"drop": [[0.0, 0.0], [0.28, -0.04], [0.45, 0.045], [0.7, 0.025], [1.0, 0.0]],
			"step": [[0.0, 0.0], [0.28, 0.04], [0.45, 0.07], [0.75, 0.04], [1.0, 0.0]],
		}
	else:
		K = {
			"lean": [[0.0, 0.0], [0.18, -6.0], [0.45, 20.0], [0.65, 13.0], [1.0, 0.0]],
			"drop": [[0.0, 0.0], [0.18, -0.01], [0.45, 0.07], [0.7, 0.04], [1.0, 0.0]],
			"step": [[0.0, 0.0], [0.18, 0.0], [0.45, 0.22], [0.75, 0.14], [1.0, 0.0]],
		}
	var o := {"style": style}
	if _combat_motion.has(style):
		K.merge(_combat_motion[style], true)
	for k in K:
		o[k] = _keyed(K[k], 1, u) if K[k][0][1] is Vector3 else _keyframes(K[k], u)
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
func _pose_left_melee(gx: Transform3D, style: String, theta: float) -> void:
	if style == "chop":
		var lh := _pickaxe_hand(gx)
		_grip_arm("Left", lh, Vector3(0.40, -1.0, -1.0))
		_set_hand("Left", lh.basis, 1.0, 0.55, MELEE_TWIST)
		_curl["Left"] = 1.0                                       # kilof oburącz: druga dłoń też obejmuje trzonek
		return
	# przeciwwaga: z ręki luźnej przed pierś w zamachu, w cięciu przy boku z dala od plecaka i z powrotem
	_pose_left_relaxed()
	var sl := _gp(_b["LeftArm"]).origin
	var el := _gp(_b["LeftForeArm"]).origin
	var hand := _gp(_b["LeftHand"])
	var w := smoothstep(0.0, 0.16, swing_t) * (1.0 - smoothstep(0.78, 1.0, swing_t))
	var to := (hand.origin - sl).lerp(Basis(Vector3.BACK, theta * MELEE_AIM.y) * (_mc["left"] as Vector3), w)
	_arm_ik("Left", sl + to, (el - sl).normalized().lerp(Vector3(-0.55, -0.75, -0.55), w))
	if _hand.has("Left"):                                         # dłoń idzie za kierunkiem przedramienia, nie za jego skrętem (podział skrętu zależy od `twist`)
		var fore := (_gp(_b["LeftHand"]).origin - _gp(_b["LeftForeArm"]).origin).normalized()
		_set_hand("Left", Basis(Quaternion((hand.origin - el).normalized(), fore)) * hand.basis)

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
	var cw := 0.0                                                 # waga chwytu krawędzi: obrót dłoni i palce wchodzą razem z jej położeniem
	var mhw := _mantle_hand_w()
	if mhw > 0.001:
		# Podciąganie bez broni: obie dłonie chwytają górną krawędź murku, w rozstawie 38 cm
		var mh := _mantle_hand(s, reach)
		mh.x += (0.14 if side == "Right" else -0.14)
		cw = mhw
		tgt = tgt.lerp(mh, cw)
	elif side == "Left" and climb_t >= 0.0:
		cw = sin(PI * clampf(climb_t, 0.0, 1.0))
		tgt = tgt.lerp(s + Vector3(0.22, -reach * 0.98, 0.08), cw)
	_arm_ik(side, tgt, Vector3(-0.42, -0.78, 0.48 * sgn).lerp(Vector3(-0.32, -0.86, 0.40 * sgn), cw))
	if _hand.has(side):
		var fw := Vector3(0.10, -0.990, 0.04 * sgn).normalized()
		var bw := Vector3(0.28, 0.04, 0.96 * sgn)
		bw = (bw - fw * bw.dot(fw)).normalized()
		var hb := Basis(fw, bw, fw.cross(bw)).orthonormalized()
		if cw > 0.0:
			var fc := Vector3(0.10, -0.22, -0.96).normalized()
			var bc := (Vector3.UP - fc * fc.y).normalized()
			hb = hb.slerp(Basis(fc, bc, fc.cross(bc)).orthonormalized(), minf(cw, 1.0))
		_set_hand(side, hb * (_hand[side]["fix"] as Basis), lerpf(0.85, 0.92, cw))
		_curl[side] = lerpf(0.36, 0.85, cw)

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
