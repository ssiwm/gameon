extends Node3D
## Woda areny Pijawki (tylko mapa ze znacznikiem „K”, czyli B1): wszystko, co boss robi z wodą. Czysty obraz, bez wpływu na symulację.
##  - `LOOK`: kręgi, smuga płynięcia, sylwetka pod wodą, plusk, piana i krew liczone w shaderze tafli. Wstawia je `Liquid3D.liquid_top_code(true, true)`
##    w taflę basenu, a ten skrypt w taflę fali. Woda na innych mapach dostaje shader bez tej części.
##  - fala przypływu: tafla od ściany do krawędzi przed graczami, przekrój wody od kamery i cienka zasłona przed postaciami. Woda nie świeci:
##    pokazuje to, co za nią, i zawiesinę w świetle sceny. Świeci tylko piana na linii wody i na brzegu, bo falę ma być widać także w ciemności.
##  - mokry ślad na brzegach po fali, woda wylewająca się na brzeg, gdy uderzy tam drugi punkt zasadzki, i korona wody przy wynurzeniu.
## Stan przychodzi z `leech.gd` (`fx_state`, `surge_level`), węzeł prowadzi `view3d.gd` (`_sync_leech_fx`).

const SmoothPos := preload("res://scripts/smooth_pos.gd")
const PipeWarm := preload("res://scripts/pipe_warm.gd")

const PX := 1.8 / 22.0                   ## m na piksel świata (jak Level3D.PX)
const LAYER_WORLD := 1                   ## warstwy jak w view3d.gd
const LAYER_ACTORS := 2

const BODY_EV := 8                       ## plusków ciała naraz w shaderze (początek fali daje cztery, a pluski ciała sprzed niego mają zostać)…
const HIT_EV := 8                        ## …i trafień kul: osobne miejsca, więc długa seria nie wypycha plusków ciała (najstarszy znika pierwszy)
const EVENTS := BODY_EV + HIT_EV
const GORE := 6                          ## obłoków krwi naraz
const FLARES := 3                        ## flar rozjaśniających wodę naraz
const FLARE_H := 2.4                     ## m: wyżej nad taflą flara świeci na wodę zwykłym światłem sceny
const EVENT_LIFE := 3.0                  ## s
const GORE_LIFE := 14.0                  ## s: krew rozchodzi się w wodzie i znika
const HIT_GAP := 0.1                     ## s: salwa śrutu i seria z karabinu to najwyżej tyle kręgów, ile widać osobno
const BODY_HALF := 2.35                  ## m: pół długości sylwetki
const RING_SEEN := 0.5                   ## o tyle słabsze kręgi płynącej, której cień widać w świetle: zasłaniały go, a w ciemności to jedyny ślad
const FADE_RATE := 5.0                   ## /s: sylwetka i oczy pojawiają się i gasną w ok. 0,2 s
const WIND_RATE := 14.0                  ## /s: w zapowiedzi szybciej, bo ma ją być widać od razu (`WIND_SHADE_IN` w leech.gd)
const RING_REACH := 2.6                  ## m: tak daleko dochodzą kręgi; przy końcu basenu odbijają się od brzegu, więc zapowiedź z jego skraju jest równie jasna
const TRAIL_MAX := 3.4                   ## m: najdłuższa smuga za płynącą

const TIDE_Z0 := -2.04                   ## woda fali: od ściany w głębi…
const TIDE_Z1 := 0.95                    ## …do krawędzi przed graczami [m]
const TIDE_MIN := 0.004                  ## poniżej tej części wysokości fali nie ma
const TIDE_EDGE := 1.7                   ## m: czoło fali na brzegu wznosi się na takiej drodze (ćwierć elipsy, nie klin)
const WET_RUN := 0.55                    ## m: tyle dalej niż fala sięga mokry ślad
const WET_DRY := 20.0                    ## s: schnięcie po fali
const SPILL_MAX := 90.0                  ## px: najdalej tyle brzegu obejmuje ugryzienie drugiego punktu (SHORE_REACH + STRIKE_HALF_X + SHORE_LUNGE)
const SPILL_LIP := 0.16                  ## m: …a z drugiej strony zachodzi na taflę, żeby między nimi nie było suchego paska
const SPILL_IN := 5.0                    ## /s: w zapowiedzi woda dobiega tam w 0,2 s (najkrótsza zapowiedź trwa 0,31 s)…
const SPILL_OUT := 1.8                   ## …a po ciosie spływa z powrotem
const FLASH_S := 0.45                    ## s: błysk piany w chwili ciosu drugiego punktu, jedyny jego ślad w ciemności
const CROWN_LIFE := 0.8                  ## s
const GEYSER_LEAN := 3.4                  ## m/s: czubek gejzeru leci na brzeg, do gracza stojącego najdalej
const GEYSER_LIFE := 1.25                ## s: słup wody w drugim punkcie zasadzki jest wyższy, więc dłużej opada
const CROWNS := 9                        ## koron naraz: jak plusków ciała i jeden gejzer
const CROWN_FOLLOW := 0.35               ## s: nurkując, płynie od razu, więc korona i piana idą za ciałem, dopóki jest nad taflą…
const FOOT_V := 9.0                      ## m/s: tak szybko kręgi i korona idą za podstawą ciała
const CROWN_NEAR := 30.0                 ## …o ile plusk powstał przy nim [px], a nie w drugim punkcie zasadzki albo na początku fali
const TIDE_RISE := 0.8                   ## /s: woda zapowiedzi wzbiera, a nie pojawia się
const TIDE_DROP := 4.0                   ## /s: najszybszy spadek poziomu na obrazie (opadanie fali ma ok. 1,1 /s)
const WARM_FRAMES := 12                  ## tyle pierwszych klatek fala, korona i ślad są w scenie z zerową siłą: karta przygotowuje potoki pod planszą wczytywania

## Wspólna część shaderów. Wymaga `vn` i `h21i` z `Liquid3D.LIQUID_COMMON`.
const LOOK := """
uniform vec4 lx_a = vec4(0.0, 0.0, 1.0, 0.0);      // środek ciała x, z [m]; zwrot −1…1; faza falowania ciała
uniform vec4 lx_b = vec4(0.0);                     // siła kręgów; faza kręgów; sylwetka 0…1; zapowiedź 0…1 (garb i bąble)
uniform vec4 lx_c = vec4(0.0, 0.0, 2.35, 2.35);    // drugi punkt zasadzki (wir): x [m], siła; pół długości ciała w lewo i w prawo [m]
uniform vec4 lx_d = vec4(0.0);                     // długość smugi [m]; oczy 0…1; wzburzenie wokół wynurzonej 0…1; fala nad basenem 0…1
uniform vec4 lx_e = vec4(0.0);                     // kręgi odbite od końca basenu: x [m] i siła; błysk piany gejzeru: x [m] i siła
uniform vec4 lx_ev[EVENTS_C];                      // plusk: x [m], czas, siła, 0 kula … 1 ciało
uniform vec4 lx_gore[GORE_C];                      // krew: x, z [m], czas, promień [m]
uniform vec4 lx_fl[FLARES_C];                      // flara na wodzie: x [m], wysokość nad taflą [m], jasność 0…1
uniform float lx_now = 0.0;
struct Lx { vec2 tilt; vec3 glow; float crest; float foam; float sil; float silt; float eye; float gore; };
// Trzy rozchodzące się kręgi: x — jasność grzbietu, yz — nachylenie. Spłaszczone w głąb, żeby domykały się w pasie wody; obrys nierówny i miejscami
// przerwany. Szerokość nie schodzi poniżej piksela (z kamery gry tafla leży pod kątem ok. 11°).
vec3 lx_ring(vec2 p, vec2 c) {
	vec2 d = vec2(p.x - c.x, (p.y - c.y) * 1.9);
	float r = length(d);
	if (r > 3.0) { return vec3(0.0); }
	vec2 dir = d / max(r, 0.05);
	r += (vn(p * vec2(3.1, 4.3) + vec2(0.0, lx_now * 0.7)) - 0.5) * 0.085 * smoothstep(0.2, 1.0, r);
	float px = fwidth(r);
	float gap = mix(0.30, 1.30, smoothstep(0.22, 0.72, vn(dir * 1.7 + vec2(lx_now * 0.30, c.x))));
	vec3 o = vec3(0.0);
	for (int i = 0; i < 3; i++) {
		float ph = fract(lx_b.y + float(i) / 3.0);
		float w = 0.020 + 0.024 * ph;
		float we = sqrt(w * w + px * px * 0.6);
		float d0 = r - 0.42 - ph * 2.18;
		if (abs(d0) > 0.45) { continue; }
		float s = d0 / we;
		float s2 = (d0 + 0.13 + 0.05 * ph) / (we * 1.5);                    // drobniejsza zmarszczka za grzbietem
		float k = (1.0 - ph) * smoothstep(0.0, 0.10, ph) * mix(0.62, 1.12, dir.y * dir.y);     // grzbiet w poprzek wzroku łapie więcej światła
		float e1 = exp(-s * s);
		float e2 = exp(-s2 * s2);
		o += vec3(k * gap * (e1 + e2 * 0.28) * mix(1.0, w / we, 0.35), dir * (-s * e1 - s2 * e2 * 0.5) * k);
	}
	return o;
}
// Wir drugiego punktu zasadzki: trzy ramiona piany wciągane do ciemnego leja. Kręgi rozchodzą się od Pijawki, wir się zwija, więc widać, z którego
// miejsca wyjdzie ona, a z którego uderzy sama woda. x — jasność ramienia, yz — nachylenie, w — lej 0…1
vec4 lx_whirl(vec2 p, float cx) {
	vec2 d = vec2(p.x - cx, (p.y - lx_a.y) * 1.9);
	vec2 gx = dFdx(d);
	vec2 gy = dFdy(d);
	float r = length(d);
	if (r > 2.1) { return vec4(0.0); }
	float rr = max(r, 0.10);
	float u = atan(d.y, d.x) * 3.0 + log(rr) * 5.2 + lx_now * 9.0 + (vn(p * vec2(2.3, 3.1)) - 0.5) * 1.1;
	vec2 g = vec2(5.2 * d.x - 3.0 * d.y, 5.2 * d.y + 3.0 * d.x) / (rr * rr);
	float px = abs(dot(g, gx)) + abs(dot(g, gy));                            // rad na piksel, bez skoku kąta na szwie
	float s = (fract(u / 6.28318) - 0.5) * 6.28318;
	float w = 0.62;
	float we = sqrt(w * w + px * px * 0.5);
	s /= we;
	float k = smoothstep(0.16, 0.42, r) * (1.0 - smoothstep(1.15, 2.0, r)) * exp(-s * s) * mix(1.0, w / we, 0.5);
	float hole = 1.0 - smoothstep(0.16, 0.50, r);
	return vec4(k * 1.25, d / rr * (-s * k * 0.7 - (1.0 - smoothstep(0.2, 1.1, r)) * smoothstep(0.02, 0.2, r) * 1.6), hole);
}
// Ciało pod wodą widziane z góry: ogon cienki, tułów gruby, głowa zaokrąglona; falują tułów i ogon. x — sylwetka, y — zmącona woda wokół, z — oczy
vec3 lx_body(vec2 p) {
	float side = p.x - lx_a.x;
	float hl = (side < 0.0 ? lx_c.z : lx_c.w) * max(abs(lx_a.z), 0.35);
	float u = side / hl * (lx_a.z < 0.0 ? -1.0 : 1.0);                      // −1 ogon … 1 pysk
	if (abs(u) > 1.5) { return vec3(0.0); }
	float wave = 1.0 - smoothstep(-0.5, 0.9, u);
	float dz = p.y - lx_a.y - sin(u * 3.6 - lx_a.w) * 0.20 * wave;
	float w = mix(0.07, 0.50, smoothstep(-1.0, 0.15, u)) * (1.0 - 0.26 * smoothstep(0.30, 0.58, u) * (1.0 - smoothstep(0.62, 0.86, u)));
	w *= sqrt(max(1.0 - pow(max(u, 0.0), 6.0), 0.0)) * smoothstep(-1.02, -0.55, u);
	float e = abs(dz) / max(w, 0.03);
	float inside = 1.0 - smoothstep(0.98, 1.02, abs(u));
	float halo = exp(-max(abs(dz) - w, 0.0) * 1.1 / max(w, 0.24)) * (1.0 - smoothstep(0.86, 1.32, abs(u)));      // odległość od boku, nie od osi: bez kreski za ogonem i przed pyskiem
	vec2 q = vec2((u - 0.80) * hl, abs(dz) - 0.19);
	float eye = (1.0 - smoothstep(0.5, 1.0, length(q / vec2(0.060, 0.11)))) * step(0.0, u);
	return vec3((1.0 - smoothstep(0.80, 1.15, e)) * inside, halo, eye) * lx_b.z;
}
// Smuga za płynącą: dwa ramiona rozchodzące się od pyska i drobne fale między nimi. xy — nachylenie, z — grzbiet. Bez własnego światła
vec3 lx_trail(vec2 p) {
	float len = lx_d.x;
	float u = (lx_a.x - p.x) * (lx_a.z < 0.0 ? -1.0 : 1.0) + 1.7;            // m za pyskiem
	if (len < 0.1 || u < 0.0 || u > len + 1.7) { return vec3(0.0); }
	float fade = smoothstep(0.0, 0.5, u) * (1.0 - smoothstep(len * 0.3, len + 1.7, u)) * min(len, 1.0);
	float dz = p.y - lx_a.y;
	float arm = abs(dz) - 0.12 - u * 0.26;
	float k = exp(-arm * arm * 45.0) * fade;
	float mid = (1.0 - smoothstep(-0.10, 0.05, arm)) * fade * 0.4;
	return vec3(cos(u * 8.0) * mid, sign(dz) * cos(arm * 15.0) * k, k * smoothstep(0.35, 0.75, vn(p * vec2(3.0, 6.0))));
}
// Pluski: x — piana, y — grzbiet kręgu, zw — nachylenie
vec4 lx_splash(vec2 p) {
	vec4 o = vec4(0.0);
	float n = -1.0;
	for (int i = 0; i < EVENTS_C; i++) {
		vec4 e = lx_ev[i];
		float age = lx_now - e.y;
		if (e.z <= 0.0 || age < 0.0 || age > EVENT_LIFE_C) { continue; }
		vec2 d = vec2(p.x - e.x, p.y * 1.5);
		float r = length(d);
		if (r > 4.0) { continue; }
		float run = mix(0.12 + 0.75 * age, 0.55 + 2.6 * (1.0 - exp(-age * 1.1)), e.w);        // czoło kręgu [m]
		float w = mix(0.05, 0.16, e.w) + age * 0.05;
		float s = (r - run) / w;
		float k = min(e.z, 1.2) * exp(-age * mix(2.4, 1.3, e.w)) * exp(-s * s);
		float disc = mix(0.17, 1.25 * e.z, e.w) * (1.0 - exp(-age * mix(12.0, 5.0, e.w)));    // plama piany rośnie, potem dziurawi się od szumu
		if (n < 0.0) { n = vnr(p * 4.7) * 0.55 + vnr(p * 13.0 + 7.0) * 0.45; }                // siatki obrócone: `vn` wzdłuż osi dawał prostokątne płaty piany
		float thr = age / mix(0.8, EVENT_LIFE_C, e.w);
		o.x = max(o.x, (1.0 - smoothstep(disc * 0.55, max(disc, 0.01), r)) * smoothstep(thr - 0.12, thr + 0.18, n) * (1.0 - thr));
		o.y += k;
		o.zw += d / max(r, 0.05) * -s * k;
	}
	return o;
}
float lx_blood(vec2 p) {
	float o = 0.0;
	for (int i = 0; i < GORE_C; i++) {
		vec4 g = lx_gore[i];
		float age = lx_now - g.z;
		if (g.w <= 0.0 || age < 0.0 || age > GORE_LIFE_C) { continue; }
		float rad = g.w * (0.7 + 1.8 * (1.0 - exp(-age * 0.45)));
		float r = length((p - g.xy) * vec2(1.0, 1.3)) / rad;
		if (r > 1.3) { continue; }
		float n = vn(p * 4.0 + vec2(lx_now * 0.12, g.x)) * 0.6 + vn(p * 9.0 - vec2(lx_now * 0.10, g.x)) * 0.4;
		o = max(o, (1.0 - smoothstep(0.25, 1.0, r + (n - 0.5) * 0.9)) * (1.0 - smoothstep(GORE_LIFE_C * 0.35, GORE_LIFE_C, age)));
	}
	return o;
}
// Flara pływa na tafli i świeci równo z nią, więc zwykłe światło ledwo muska wodę. Tu rozjaśnia muł pod powierzchnią, a cień Pijawki zostaje czarny.
vec3 lx_flare(vec2 p, float y) {      // y — wysokość tafli nad basenem [m]
	float o = 0.0;
	for (int i = 0; i < FLARES_C; i++) {
		vec4 f = lx_fl[i];
		if (f.z <= 0.0) { continue; }
		vec3 d = vec3(p.x - f.x, f.y - y, p.y);
		float r2 = dot(d, d);
		o += f.z / (1.0 + r2 * 0.35) * (1.0 - smoothstep(9.0, 36.0, r2)) * (0.90 + 0.10 * sin(lx_now * 17.0 + f.x) * sin(lx_now * 5.1));
	}
	return FLARE_MURK_C * o * (0.70 + 0.60 * vn(p * vec2(1.3, 2.4) + vec2(lx_now * 0.10, 0.0)));
}
Lx lx_all(vec2 p) {
	Lx o;
	vec3 body = lx_b.z > 0.01 ? lx_body(p) : vec3(0.0);
	vec3 ring = lx_b.x > 0.01 ? lx_ring(p, lx_a.xy) * lx_b.x : vec3(0.0);
	if (lx_e.y > 0.01) { ring += lx_ring(p, vec2(lx_e.x, lx_a.y)) * lx_e.y; }
	float hole = 0.0;
	if (lx_c.y > 0.01) {
		vec4 wh = lx_whirl(p, lx_c.x) * lx_c.y;
		ring += wh.xyz;
		hole = wh.w;
	}
	vec3 tr = lx_trail(p);
	vec4 sp = lx_splash(p);
	// wokół wynurzonego ciała woda kipi: kołnierz piany zakrywa miejsce, w którym ciało przechodzi przez taflę
	float churn = 0.0;
	if (lx_d.z > 0.01) {
		float r = length(vec2(p.x - lx_a.x, (p.y - lx_a.y) * 1.25));
		float n = vnr(p * 6.0 + vec2(lx_now * 0.9, -lx_now * 0.5)) * 0.6 + vnr(p * 14.0 - vec2(0.0, lx_now * 1.3)) * 0.4;
		churn = lx_d.z * (1.0 - smoothstep(0.55, 1.25, r)) * smoothstep(0.34, 0.62, n);
	}
	o.tilt = ring.yz * 0.10 + tr.xy * 0.16 + sp.zw * 0.16;
	float burst = 0.0;                                                           // cios drugiego punktu: plama wzburzonej piany rozchodzi się i gaśnie
	if (lx_e.w > 0.01) {
		float r = length(vec2(p.x - lx_e.z, (p.y - lx_a.y) * 1.7));
		float run = 0.7 + 1.5 * (1.0 - lx_e.w);
		burst = lx_e.w * exp(-r * r / (run * run) * 1.6) * (0.25 + 0.75 * smoothstep(0.28, 0.80, vnr(p * vec2(2.6, 5.0) + vec2(0.0, lx_now * 2.0)) * 0.6 + vnr(p * vec2(6.0, 11.0)) * 0.4));
	}
	o.glow = vec3(RING_GLOW_C) * (ring.x * (1.0 + 0.45 * lx_b.w) + burst * 1.3);  // w zapowiedzi mocniej: przy końcu basenu widać tylko połowę kręgów
	o.crest = ring.x + tr.z * 0.7 + sp.y * 0.9;
	o.foam = clamp(max(max(sp.x, churn), burst), 0.0, 1.0);
	o.sil = max(body.x, hole * 0.85);
	o.silt = body.y;
	o.eye = body.z * lx_d.y;
	o.gore = lx_blood(p);
	return o;
}
// kolor wody z tym, co w niej pływa. Jaśniejszy muł wokół ciała widać tylko w świetle, jak samą wodę
vec3 lx_albedo(vec3 wat, Lx o) {
	wat += vec3(0.250, 0.218, 0.150) * o.silt * (1.0 - o.sil) + vec3(0.10, 0.092, 0.072) * o.crest;
	wat = mix(wat, vec3(0.038, 0.0035, 0.0030), o.gore * 0.85);
	wat = mix(wat, vec3(0.0035, 0.0040, 0.0035), o.sil * 0.95);
	wat = mix(wat, vec3(0.46, 0.52, 0.46), o.eye);
	return mix(wat, vec3(0.36, 0.35, 0.30), o.foam);
}
"""
const FLARE_MURK := "vec3(1.0, 0.44, 0.22)"        ## × kolor wody: barwa światła flary (jak `flare.gd`)
const RING_GLOW := "0.36, 0.47, 0.44"    ## kręgi mają słabe własne światło, bo w ciemności to jedyny ślad Pijawki (tak samo jasne jak obręcze do 1.7.1013)

## Wstawki w kod tafli basenu (znaczniki w `Liquid3D.LIQUID_TOP`).
const POOL_IN := "Lx lx = lx_all(p);"
const POOL_TILT := " + lx.tilt"
const POOL_OUT := """
		ALBEDO = lx_albedo(wat, lx);
		EMISSION = EMISSION * (1.0 - 0.88 * lx.sil) * (1.0 - 0.8 * lx.foam) * mix(vec3(1.0), vec3(0.8, 0.25, 0.22), lx.gore) + lx.glow * (1.0 - lx_d.w) + ALBEDO * lx_flare(p, 0.0);
		ROUGHNESS = mix(ROUGHNESS, 0.75, lx.foam);
"""

## Kształt fali, wspólny dla tafli, przekroju i zasłony.
const TIDE := """
uniform float tide_y0 = 0.0;           // dno: poziom brzegu [m]
uniform float tide_h0 = 0.0;           // wysokość wody [m]
uniform float tide_x0 = 0.0;
uniform float tide_x1 = 1.0;
uniform float tide_glow = 1.0;         // jasność piany w ciemności: słabsza w zapowiedzi
varying vec3 v_w;
float tide_edge(float x) {
	float k = 1.0 - clamp(min(x - tide_x0, tide_x1 - x) / TIDE_EDGE_C, 0.0, 1.0);
	return sqrt(max(1.0 - k * k, 0.0));
}
// garb nad zaczajoną i lej wiru w drugim punkcie: zapowiedź widać także z kamery na wysokości tafli
float tide_hump(float x) {
	float a = (x - lx_a.x) / 0.85;
	float b = (x - lx_c.x) / 0.85;
	return lx_b.w * exp(-a * a) * (0.34 + 0.10 * sin(lx_now * 18.0)) - lx_c.y * exp(-b * b * 2.2) * (0.42 + 0.05 * sin(lx_now * 11.0));
}
float tide_top(float x) {
	float px = x / PX_C;
	float wv = (sin(px * 0.07 + lx_now * 3.2) * 1.6 + sin(px * 0.13 - lx_now * 2.1)) * PX_C;
	float e = tide_edge(x);                      // na skraju fala schodzi do zera razem ze swoim falowaniem, bez stopnia na betonie
	return max(tide_h0 * e - wv * e * clamp(tide_h0 * 1.2, 0.0, 1.0) + tide_hump(x) * clamp(tide_h0, 0.0, 1.0), 0.0);
}
"""

const TIDE_TOP := """
shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_disabled, specular_schlick_ggx, diffuse_burley;
uniform float wind = 0.0;
//COMMON
//WATER
//LOOK
//TIDE
void vertex() {
	v_w = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	v_w.y = tide_y0 + tide_top(v_w.x);
	VERTEX.y += v_w.y - (MODEL_MATRIX * vec4(VERTEX, 1.0)).y;
}
void fragment() {
	vec2 p = v_w.xz;
	float h = tide_top(p.x);
	float slope = (tide_top(p.x + 0.06) - tide_top(p.x - 0.06)) / 0.12;
	Lx lx = lx_all(p);
	vec2 tl = calm_tilt(p) * 1.8 + lx.tilt + vec2(clamp(-slope, -1.5, 1.5) * 0.35, 0.0);
	vec3 n = normalize(vec3(tl.x, 1.0, tl.y));
	vec3 vd = normalize(v_w - CAMERA_POSITION_WORLD);
	float ed = min(p.x - tide_x0, tide_x1 - p.x);
	float nz = vnr(p * vec2(2.6, 3.4) + vec2(lx_now * 0.8, 0.0)) * 0.5 + vnr(p * vec2(6.7, 8.3) - vec2(lx_now * 0.6, lx_now * 0.3)) * 0.3 + vnr(p * 19.0 + lx_now * 0.5) * 0.2;
	float roll = (1.0 - smoothstep(0.2, 2.6, ed + (nz - 0.5) * 1.6)) * smoothstep(0.34, 0.66, nz);   // spienione czoło na brzegu
	float drift = smoothstep(0.66, 0.80, nz) * 0.5;                                                  // płaty piany na tafli
	lx.foam = clamp(max(lx.foam, max(roll, drift)), 0.0, 1.0);
	NORMAL = normalize((VIEW_MATRIX * vec4(n, 0.0)).xyz);
	ALBEDO = lx_albedo(vec3(0.030, 0.027, 0.018), lx);
	EMISSION = mirror_at(v_w, vd, n, PROJECTION_MATRIX * VIEW_MATRIX) * (1.0 - 0.8 * lx.foam) + lx.glow * 0.8 + ALBEDO * lx_flare(p, h) + vec3(0.085, 0.105, 0.105) * roll * tide_glow * mix(0.10, 1.0, smoothstep(-1.7, 0.7, p.y));      // świeci przy linii wody, w głębi tonie w ciemności
	ROUGHNESS = mix(0.16, 0.7, lx.foam);
	SPECULAR = 0.6;
	ALPHA = smoothstep(0.03, 0.15, h) * mix(0.90, 1.0, lx.foam);
}
"""

## Przekrój wody od kamery: obraz sceny za wodą, stłumiony i lekko falujący, plus zawiesina w świetle. Światło liczy bez kąta padania, bo lampy
## i latarki stoją za tą płaszczyzną, a świeci cała objętość wody. `//VEIL` — zasłona przed postaciami: sama zawiesina i linia wody.
const TIDE_FRONT := """
shader_type spatial;
render_mode blend_mix, depth_draw_never, cull_disabled, fog_disabled, shadows_disabled;
//VEIL
//COMMON
//LOOK
//TIDE
uniform sampler2D screen_tex : hint_screen_texture, repeat_disable, filter_linear_mipmap;
void vertex() {
	v_w = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	float y = mix(tide_y0 - 0.05, tide_y0 + tide_top(v_w.x) + 0.10, UV.y);
	VERTEX.y += y - v_w.y;
	v_w.y = y;
}
// płynąca pod falą, z boku, nisko nad dnem: x — ciało (głowa, węższa szyja, gruby tułów, ogon zwężony do końca), y — oko
vec2 lx_side(vec2 q) {
	float side = q.x - lx_a.x;
	float hl = (side < 0.0 ? lx_c.z : lx_c.w) * max(abs(lx_a.z), 0.35);
	float u = side / hl * (lx_a.z < 0.0 ? -1.0 : 1.0);
	if (abs(u) > 1.05) { return vec2(0.0); }
	float w = mix(0.05, 0.36, smoothstep(-1.0, 0.05, u)) * (1.0 - 0.30 * smoothstep(0.32, 0.60, u) * (1.0 - smoothstep(0.62, 0.84, u)));
	w *= sqrt(max(1.0 - pow(max(u, 0.0), 8.0), 0.0)) * smoothstep(-1.05, -0.70, u);
	float bend = smoothstep(-1.15, -0.45, u) * (1.0 - smoothstep(-0.3, 0.9, u));                // tułów faluje, sam koniec ogona ciągnie się za nim
	float dy = q.y - tide_y0 - 0.48 - sin(u * 5.2 - lx_a.w) * 0.12 * bend;
	float soft = 0.16 + 0.10 * vn(q * vec2(5.0, 7.0) + vec2(lx_now * 0.4, 0.0));                // brzeg rozmyty mętną wodą, nierówno
	float body = 1.0 - smoothstep(w - soft * 0.55, w + soft * 0.45, abs(dy));
	vec2 e = vec2((u - 0.80) * hl, dy - 0.10);
	return vec2(body * smoothstep(0.0, 0.05, w), 1.0 - smoothstep(0.030, 0.062, length(e))) * lx_b.z * lx_d.y;
}
// bąble nad zaczajoną: kołyszący się strumień, puszczane porcjami, małe wolniejsze od dużych. Każda kolumna kratki ma własne przesunięcie,
// więc nie układają się w rzędy; duży bąbel ma jasną obwódkę i ciemniejszy środek, mniejszy od piksela tylko słabnie.
float lx_bubbles(vec2 q, float cx, float k) {
	float up = q.y - tide_y0;
	float dx = q.x - cx + (vn(vec2(up * 1.3 - lx_now * 1.1, cx)) - 0.5) * 0.55;
	float wide = 0.38 + 0.15 * up;
	if (k < 0.02 || abs(dx) > wide) { return 0.0; }
	float o = 0.0;
	for (int j = 0; j < 2; j++) {
		float f = float(j);
		float s = 7.0 + 6.0 * f;                                                      // kratek na metr
		vec2 c = vec2(dx * s + f * 3.7, up * s * 0.8 - lx_now * (7.6 + 1.8 * f));
		c.y += h21i(vec2(floor(c.x), 17.0 + f * 5.0)) * 7.0;
		float pw = fwidth(q.y) * s;
		float h = h21i(floor(c) + 91.0 + f * 31.0);
		vec2 off = vec2((fract(h * 13.7) - 0.5) * 0.36 + 0.06 * sin(lx_now * 5.0 + h * 40.0), (fract(h * 29.3) - 0.5) * 0.44);
		float r = mix(0.07, 0.24, fract(h * 7.1) * fract(h * 7.1));
		float re = max(r, pw * 0.8);
		float d = length(fract(c) - 0.5 - off);
		float disc = 1.0 - smoothstep(re - pw * 0.6, re + pw * 0.6, d);
		o += disc * mix(1.0, 0.25 + 0.75 * smoothstep(re * 0.4, re * 0.95, d), step(pw * 2.5, re)) * (r / re) * (r / re) * step(0.40, h);
	}
	float puff = smoothstep(0.30, 0.66, vn(vec2(dx * 2.2 + 5.0, up * 0.8 - lx_now * 1.3)));
	return min(o, 1.0) * puff * (1.0 - smoothstep(0.55 * wide, wide, abs(dx))) * k;
}
// lej wiru w przekroju fali: skręcony słup powietrza od tafli w dół, z jasnymi zwojami na ściance
float lx_funnel(vec2 q, float dep) {
	if (lx_c.y < 0.02) { return 0.0; }
	float w = 0.05 + 0.34 * exp(-max(dep, 0.0) * 1.9);
	float dx = q.x - lx_c.x - sin(dep * 4.2 - lx_now * 7.0) * 0.07 * smoothstep(0.0, 0.8, dep);
	float s = dx / w;
	if (abs(s) > 1.3) { return 0.0; }
	float band = 0.5 + 0.5 * sin(dep * 17.0 + asin(clamp(s, -1.0, 1.0)) * 1.6 + lx_now * 15.0);
	float wall = smoothstep(0.35, 0.95, abs(s));
	return (1.0 - smoothstep(0.95, 1.25, abs(s))) * (wall * 0.55 + band * 0.55) * (1.0 - smoothstep(1.6, 3.0, dep)) * lx_c.y;
}
void fragment() {
	vec2 q = v_w.xy;
	float dep = tide_y0 + tide_top(q.x) - q.y;                                     // m pod linią wody
	float px = fwidth(q.y);
	float n1 = 0.0;
	if (dep < 0.17 + px * 1.5) {                                                   // tylko przy samej linii wody
		n1 = vn(vec2(q.x * 2.3 + lx_now * 0.7, lx_now * 0.9)) * 0.55 + vn(vec2(q.x * 8.3 - lx_now * 0.8, lx_now * 1.3)) * 0.30 + vn(vec2(q.x * 23.0, q.y * 19.0 + lx_now * 1.7)) * 0.15;
	}
	float lw = max(0.022 + 0.13 * n1 * n1 * n1, px * 1.3);
	float line = 1.0 - smoothstep(lw * 0.35, lw, dep);
	float ed = min(q.x - tide_x0, tide_x1 - q.x);
	float n2 = 0.0;
	if (dep < 1.3 || ed < 3.2) {                                                   // głębiej i dalej od brzegu piany nie ma, a to najdroższa część tego kodu
		n2 = vnr(q * vec2(4.3, 6.1) + vec2(lx_now * 0.3, lx_now * 0.8)) * 0.42 + vnr(q * vec2(10.7, 12.3) + vec2(5.0, lx_now * 1.4)) * 0.33
			+ vnr(q * vec2(27.0, 25.0) + vec2(3.0, lx_now * 2.1)) * 0.25;      // siatki obrócone: `vn` wzdłuż osi dawał schodki na brzegu piany
	}
	float under = exp(-dep * 5.5) * smoothstep(0.42, 0.85, n2);                    // bąble wciągnięte pod pianę
	float lip = clamp(1.0 - dep / 1.1, 0.0, 1.0);
	float far = ed / 2.6;
	float roll = smoothstep(0.30 + 0.40 * far, 0.66 + 0.46 * far, n2 + 0.22 * lip) * (1.0 - smoothstep(0.6, 1.2, far)) * mix(0.30, 1.0, lip * lip);   // rwie się w głąb fali
	float foam = clamp(line + under * 0.55 + roll * 0.85, 0.0, 1.0);
	float bub = lx_bubbles(q, lx_a.x, lx_b.w) + lx_funnel(q, dep);
	float murk = vn(q * vec2(0.7, 1.0) + vec2(lx_now * 0.10, 0.0)) * 0.65 + vn(q * vec2(2.1, 2.6) - vec2(lx_now * 0.12, lx_now * 0.05)) * 0.35;
	vec2 sd = lx_side(q);
	float sil = sd.x;
	vec3 scat = vec3(0.106, 0.100, 0.076) * (0.55 + 0.9 * murk) * (1.0 - 0.9 * sil);
	float k = smoothstep(0.0, max(px * 1.2, 0.008), dep);
	ALBEDO = mix(scat, vec3(0.42, 0.43, 0.38), max(foam * (1.0 - 0.9 * line), bub * 0.5));       // linia wody ma własne światło, więc od latarki bierze mniej
	ALBEDO = mix(ALBEDO, vec3(0.46, 0.52, 0.46), sd.y);
	EMISSION = vec3(LINE_GLOW_C) * (line * (0.55 + 0.38 * n1 * n1) + roll * 0.10 + under * 0.05) * tide_glow + vec3(0.10, 0.13, 0.125) * bub;
	//BODY
}
// Snop świeci w całej objętości wody, a ta płaszczyzna tnie go w jednym miejscu: odpowiedź rośnie miękko od zera (bez ostrej krawędzi stożka),
// ma sufit (latarka i flara tuż przy wodzie jej nie wypalają) i nie bierze cieni ciał, które na płaszczyźnie wychodziły jak wycięte z papieru.
void light() {
	if (!LIGHT_IS_DIRECTIONAL) {
		vec3 l = ATTENUATION * LIGHT_COLOR;
		float s = max(l.r, max(l.g, l.b));
		float k = s / (s + FRONT_KNEE_C);
		DIFFUSE_LIGHT += l / max(s, 0.0001) * k * sqrt(k) * FRONT_LIT_C;
	}
}
"""
const LINE_GLOW := "0.62, 0.80, 0.82"    ## piana na linii wody i na brzegu: tylko ona świeci
const FULL_GLOW := 1.6                   ## linia pełnej fali: w ciemności co najmniej 70% jasności dawnej, przy domyślnej jasności gry
const FRONT_KNEE := 60.0                 ## siła światła, przy której przekrój wody świeci trzecią częścią sufitu
const FRONT_LIT := 0.8                   ## sufit rozświetlenia przekroju jednym światłem
const CROWN_KNEE := 24.0                 ## korona jest cienka i jasna: bliżej światła niż przekrój, więc kolano niżej
const CROWN_LIT := 1.1
const FRONT_BODY := """
	vec2 wob = vec2(vn(q * 2.3 + vec2(0.0, -lx_now * 0.7)), vn(q * 2.6 + vec2(9.0, lx_now * 0.5))) - 0.5;
	vec3 back = textureLod(screen_tex, SCREEN_UV + wob * 0.0075, 1.2).rgb;
	vec3 tr = exp(-vec3(0.62, 0.66, 0.98) * (0.55 + 0.5 * murk + dep * 0.16));      // mętna woda torfowa: błękit gaśnie pierwszy
	EMISSION *= 1.0 - 0.75 * clamp(max(back.r, max(back.g, back.b)), 0.0, 1.0);      // na jasnym tle linii wody wystarczy mniej światła
	EMISSION += back * tr * (1.0 - 0.85 * sil) * (1.0 - max(0.85 * foam, line));
	ALPHA = k;
"""
const VEIL_BODY := """
	ALPHA = k * mix(0.24, 0.34, line);
"""

const WET := """
shader_type spatial;
render_mode blend_mix, depth_draw_never, cull_back, specular_schlick_ggx, diffuse_burley;
//COMMON
uniform float wet = 0.0;
uniform float edge_x = 0.0;            // skraj śladu od strony suchej podłogi [m]
uniform float edge_s = 1.0;            // kierunek od skraju do basenu
uniform float shore_w = 1.0;           // m od skraju do krawędzi basenu
uniform vec4 spill = vec4(0.0);        // woda przelana przez krawędź: siła 0…1, dokąd sięga i gdzie padnie cios [m od krawędzi], błysk 0…1
uniform float now = 0.0;
varying vec2 v_p;
void vertex() { v_p = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xz; }
void fragment() {
	float n = fbm(v_p * 1.7) * 0.75 + vn(v_p * 7.0) * 0.25;
	float d = (v_p.x - edge_x) * edge_s;
	float run = smoothstep(0.0, 0.9, d + (n - 0.5) * 1.1);                      // poszarpany skraj
	float k = run * smoothstep(1.0 - wet, 1.35 - wet, n + 0.45 * wet);          // schnie od wypukłości, w zagłębieniach zostają kałuże
	float foam = 0.0;
	float sheet = 0.0;
	if (spill.x > 0.01) {
		float o = shore_w - d;                                                       // m od krawędzi basenu
		float f = spill.x * spill.y + (vn(vec2(v_p.y * 1.9, now * 0.7)) - 0.5) * 0.7 + (vn(v_p * 6.0) - 0.5) * 0.24 - o;      // m za czołem wody
		sheet = smoothstep(0.0, 0.07, f);
		float cells = vnr(v_p * vec2(1.7, 4.2) + vec2(edge_s * now * 2.6, 0.0)) * 0.62 + vnr(v_p * vec2(5.0, 9.0) + vec2(edge_s * now * 1.8, 0.0)) * 0.38;      // smugi piany wzdłuż spływu
		float r = length(vec2(o - spill.z, v_p.y * 1.5));
		float ring = exp(-pow((fract(r * 1.1 + now * 2.2) - 0.5) / 0.13, 2.0)) * (1.0 - smoothstep(0.9, 2.1, r));      // fale zbiegają się tam, gdzie uderzy
		foam = sheet * max(exp(-f * f * 26.0) * (0.45 + 0.55 * cells), max(ring * (0.55 + 0.45 * cells), smoothstep(0.50, 0.92, cells) * 0.30)) * smoothstep(0.0, 0.35, spill.x);
		foam = max(foam, sheet * spill.w * (0.25 + 0.75 * smoothstep(0.28, 0.80, cells)) * exp(-r * r * 0.55));      // cios: piana wybucha pod graczem i gaśnie ku brzegom
	}
	k *= step(d, shore_w);
	NORMAL = normalize((VIEW_MATRIX * vec4((vn(v_p * 9.0) - 0.5) * 0.10, 1.0, (vn(v_p * 9.0 + 5.0) - 0.5) * 0.10, 0.0)).xyz);
	ALBEDO = mix(vec3(0.012, 0.011, 0.009), vec3(0.36, 0.36, 0.32), foam);
	EMISSION = vec3(RING_GLOW_C) * foam;
	ROUGHNESS = mix(0.10, 0.6, foam);
	SPECULAR = 0.6;
	ALPHA = max(max(k, sheet * smoothstep(0.0, 0.25, spill.x)) * 0.66, foam * 0.92);
}
"""

## Korona: cienka ściana wody wyrzucona w górę i na boki, rwie się od góry na strzępy. Zaczyna się na obrysie ciała w tafli, a nie w jego środku,
## więc z przodu zasłania miejsce, z którego ono wychodzi.
const CROWN := """
shader_type spatial;
render_mode blend_mix, depth_draw_never, cull_disabled, shadows_disabled;
//COMMON
uniform float age = 10.0;
uniform float str = 1.0;
uniform float seed = 0.0;
uniform float tall = 0.0;              // 1 — gejzer: wąski słup, wyższy i wolniej opadający
uniform float lean = 0.0;              // gejzer przy końcu basenu wali się na brzeg: m/s w bok
varying vec2 v_q;
varying float v_up;
varying float v_rad;
varying vec3 v_out;
varying vec3 v_w;
vec3 crown_at(vec2 q) {
	float a = q.x * 6.28318;
	vec2 c = vec2(cos(a), sin(a));
	float n = vn(c * 2.6 + seed) * 0.6 + vn(c * 7.0 + seed) * 0.4;
	float rise = max(age * mix(4.6 + 3.4 * n, 8.2 + 2.2 * n, tall) * sqrt(str) - 7.5 * age * age, 0.0);    // m: rzut pionowy, każdy strzęp inaczej
	float rad = mix(0.95 + age * (0.5 + 1.7 * q.y), 0.24 + age * (0.16 + 0.75 * q.y * q.y), tall) * sqrt(str);
	return vec3(c.x * rad + lean * age * q.y, rise * q.y, c.y * rad * 0.62);
}
void vertex() {
	VERTEX = crown_at(UV);
	vec3 nr = cross(crown_at(UV + vec2(0.004, 0.0)) - VERTEX, crown_at(UV + vec2(0.0, 0.02)) - VERTEX);      // prawdziwa normalna płata, razem z rozchyleniem i strzępami
	v_out = nr / max(length(nr), 0.000001);
	v_w = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	v_q = UV;
	v_up = VERTEX.y;
	v_rad = length(vec2(VERTEX.x - lean * age * UV.y, VERTEX.z / 0.62));
}
void fragment() {
	float t = age / mix(CROWN_LIFE_C, GEYSER_LIFE_C, tall);
	vec2 c = vec2(cos(v_q.x * 6.28318), sin(v_q.x * 6.28318));
	// szum w metrach w poprzek kadru i w górę: strzępy i krople tej samej wielkości w obu kierunkach, nie pionowe wstążki
	vec2 s = vec2(c.x * v_rad + step(0.0, c.y) * 11.0, v_up - age * 1.6) + seed;
	float n = vn(c * 3.0 + vec2(seed, v_up * 2.0)) * 0.34 + vnr(s * 7.0) * 0.34 + vnr(s * 19.0 + 3.0) * 0.32;
	float thr = t * 0.70 + v_q.y * 0.34;
	float tear = smoothstep(thr, thr + 0.16, n);
	float tip = smoothstep(0.35, 1.0, v_q.y);
	float edge = 1.0 - smoothstep(thr + 0.08, thr + 0.30, n);                     // jasna piana na rozdarciach, w środku płata przejrzysta mętna woda
	ALBEDO = mix(vec3(0.085, 0.078, 0.056), vec3(0.36, 0.36, 0.32), max(tip * 0.55, edge * 0.8));
	EMISSION = vec3(RING_GLOW_C) * tall * max(edge, 0.35 * (1.0 - v_q.y)) * mix(0.95, 0.30, v_q.y) * smoothstep(0.25, 0.70, n) * exp(-age * 2.6);      // piana gejzeru jaśnieje jak kręgi: w ciemności widać, gdzie uderzyło
	float side = smoothstep(0.12, 0.55, abs(dot(v_out, normalize(v_w - CAMERA_POSITION_WORLD))));      // z profilu płat jest cienki: bez pionowej krawędzi z boku
	ALPHA = clamp(side * tear * mix(0.42, 0.66, max(edge, tip)) * smoothstep(0.0, mix(0.22, 0.04, tall), v_q.y) * smoothstep(0.0, 0.06, age) * (1.0 - smoothstep(0.55, 1.0, t)), 0.0, 1.0);
}
void light() {
	if (!LIGHT_IS_DIRECTIONAL) {
		vec3 l = ATTENUATION * LIGHT_COLOR;
		float s = max(l.r, max(l.g, l.b));                                        // jak przekrój fali: rośnie miękko od zera, więc brzeg snopa nie tnie korony, i ma sufit, więc nie świeci jak papier
		float k = s / (s + CROWN_KNEE_C);
		DIFFUSE_LIGHT += l / max(s, 0.0001) * k * CROWN_LIT_C;
	}
}
"""

var _pool: Array = []                    ## materiały tafli basenu (`LiquidTop_~_*`)
var _mats: Array = []                    ## …i fali: dostają te same parametry
var _top: MeshInstance3D
var _front: MeshInstance3D
var _veil: MeshInstance3D
var _wet_mi: Array = []
var _wet := 0.0
var _spill := 0.0                        ## woda wylana na brzeg w zapowiedzi drugiego punktu 0…1…
var _spill_to := 0.0                     ## …dokąd sięga (px od końca basenu; − zachodni brzeg) i gdzie padnie cios…
var _spill_at := 0.0
var _flash := 0.0                        ## błysk piany gejzeru 0…1 i jego miejsce [px]
var _flash_x := 0.0
var _crowns: Array = []                  ## [węzeł, wiek w s, czas życia w s]
var _ev := PackedVector4Array()          ## najpierw BODY_EV plusków ciała, potem HIT_EV trafień
var _ev_body := 0
var _ev_hit := 0
var _ev_hit_t := -10.0
var _gore := PackedVector4Array()
var _gore_i := 0
var _now := 0.0
var _frame := 0
var _phase := 0.0
var _ring := 0.0
var _turn := 1.0
var _swim := 0.0
var _trail := 0.0
var _churn := 0.0
var _sil := 0.0                          ## sylwetka, oczy, zapowiedź i drugi punkt zasadzki: dochodzą do stanu bossa w ułamku sekundy, bez skoku
var _eyes := 0.0
var _wind := 0.0
var _second := 0.0
var _second_x := 0.0
var foot := 0.0                          ## m: tyle od miejsca w symulacji ciało wychodzi z wody (widok pyta model); wynurzona cofa podstawę, żeby sięgnąć pyskiem
var _foot := 0.0
var _cx := 0.0                           ## środek ciała na wodzie [m], jak `lx_a.x`
var _lvl := 0.0                          ## poziom fali na obrazie 0…1: `surge_level` bez skoków (w chwili uderzenia wraca do zera, a woda już stoi)
var _tide_h := 0.0                       ## wysokość wody fali [m], jak `tide_h0`
var _follow: Array = []                  ## [miejsce w `_ev`, korona, chwila] plusku, który idzie za nurkującą
var _state := -1                         ## ostatni stan bossa
var _last_x := INF
var _x0 := 0.0                           ## zasięg fali [m]
var _x1 := 1.0
var _y0 := 0.0                           ## dno brzegu [m]

static func look() -> String:
	return LOOK.replace("EVENTS_C", str(EVENTS)).replace("EVENT_LIFE_C", "%.2f" % EVENT_LIFE).replace("GORE_LIFE_C", "%.2f" % GORE_LIFE) \
		.replace("GORE_C", str(GORE)).replace("RING_GLOW_C", RING_GLOW).replace("FLARES_C", str(FLARES)).replace("FLARE_MURK_C", FLARE_MURK)

static func tide_code(kind: String, common: String, water: String) -> String:
	var src: String = {"top": TIDE_TOP, "front": TIDE_FRONT, "veil": TIDE_FRONT, "wet": WET, "crown": CROWN}[kind]
	if kind == "front":
		src = src.replace("//VEIL", "").replace("//BODY", FRONT_BODY)
	elif kind == "veil":
		src = src.replace("//VEIL", "").replace("//BODY", VEIL_BODY).replace("uniform sampler2D screen_tex : hint_screen_texture, repeat_disable, filter_linear_mipmap;", "")
	return src.replace("//COMMON", common).replace("//WATER", water).replace("//LOOK", look()) \
		.replace("//TIDE", TIDE.replace("TIDE_EDGE_C", "%.2f" % TIDE_EDGE).replace("PX_C", "%.7f" % PX)) \
		.replace("LINE_GLOW_C", LINE_GLOW).replace("RING_GLOW_C", RING_GLOW).replace("CROWN_LIFE_C", "%.2f" % CROWN_LIFE).replace("GEYSER_LIFE_C", "%.2f" % GEYSER_LIFE).replace("CROWN_KNEE_C", "%.2f" % CROWN_KNEE).replace("CROWN_LIT_C", "%.2f" % CROWN_LIT).replace("FRONT_KNEE_C", "%.2f" % FRONT_KNEE).replace("FRONT_LIT_C", "%.2f" % FRONT_LIT)

## `common`, `water` — wspólny kod cieczy z Level3D; `pool` — materiały tafli basenu; `x0`, `x1` — zasięg fali [px], `floor_px` — dno brzegu [px].
func setup(common: String, water: String, pool: Array, x0: float, x1: float, floor_px: float) -> void:
	_pool = pool
	_x0 = x0 * PX
	_x1 = x1 * PX
	_ev.resize(EVENTS)
	_gore.resize(GORE)
	var y0 := -floor_px * PX
	_y0 = y0
	var xs := _columns()
	_top = _part("TideTop", _grid(xs, [TIDE_Z0, -1.4, -0.8, -0.3, 0.15, 0.55, TIDE_Z1], true), "top", common, water, 1)
	_front = _part("TideFront", _grid(xs, [0.0, 0.5, 1.0], false), "front", common, water, 2)
	_veil = _part("TideVeil", _front.mesh, "veil", common, water, 2)
	_veil.layers = LAYER_ACTORS
	for mi: MeshInstance3D in [_top, _front, _veil]:
		mi.position.y = y0
		var m := mi.material_override as ShaderMaterial
		m.set_shader_parameter("tide_y0", y0)
		m.set_shader_parameter("tide_x0", _x0)
		m.set_shader_parameter("tide_x1", _x1)
		_mats.append(m)
	_mats.append_array(_pool)
	for side in [-1.0, 1.0]:
		var shore := 56.0 * PX + WET_RUN
		var w := maxf(shore, SPILL_MAX * PX + 0.6) + SPILL_LIP              # za śladem fali jest sucho; dalej dobiega tylko woda drugiego punktu
		var pm := PlaneMesh.new()
		pm.size = Vector2(w, 1.09 - TIDE_Z0)
		var mi := _part("Wet%s" % ("W" if side < 0.0 else "E"), pm, "wet", common, water, -1)
		var ex := _x0 - WET_RUN if side < 0.0 else _x1 + WET_RUN
		mi.position = Vector3(ex - side * (shore + SPILL_LIP) + side * w * 0.5, y0 + 0.012, (1.09 + TIDE_Z0) * 0.5)
		(mi.material_override as ShaderMaterial).set_shader_parameter("shore_w", shore)
		(mi.material_override as ShaderMaterial).set_shader_parameter("edge_x", ex)
		(mi.material_override as ShaderMaterial).set_shader_parameter("edge_s", -side)
		_wet_mi.append(mi)
	var cm := _crown_mesh()
	for i in CROWNS:
		var mi := _part("Crown%d" % i, cm, "crown", common, water, 1)
		mi.position = Vector3((x0 + x1) * 0.5 * PX, y0, 0.0)
		_crowns.append([mi, CROWN_LIFE, CROWN_LIFE])

func _part(nm: String, mesh: Mesh, kind: String, common: String, water: String, prio: int) -> MeshInstance3D:
	var sh := PipeWarm.shader(tide_code(kind, common, water))
	var m := ShaderMaterial.new()
	m.shader = sh
	m.render_priority = prio
	var mi := MeshInstance3D.new()
	mi.name = nm
	mi.mesh = mesh
	mi.material_override = m
	mi.layers = LAYER_WORLD
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mi)
	return mi

## Kolumny siatki fali [m]: gęsto na obu brzegach, gdzie woda się zawija, dalej co 0,14 m (garb nad zaczajoną i kręgi na nim bez kantów).
func _columns() -> PackedFloat32Array:
	var near := [0.0, 0.02, 0.06, 0.12, 0.2, 0.3, 0.42, 0.56, 0.72, 0.9, 1.1, 1.35, TIDE_EDGE]
	var xs := PackedFloat32Array()
	for d: float in near:
		xs.append(_x0 + d)
	var a := _x0 + TIDE_EDGE
	var b := _x1 - TIDE_EDGE
	var n := maxi(int(ceil((b - a) / 0.14)), 1)
	for i in range(1, n):
		xs.append(lerpf(a, b, float(i) / float(n)))
	for i in range(near.size() - 1, -1, -1):
		xs.append(_x1 - float(near[i]))
	return xs

## Siatka x × rząd: `flat` — rzędy to z [m] (tafla), inaczej ułamek wysokości w UV.y (przekrój w płaszczyźnie TIDE_Z1).
func _grid(xs: PackedFloat32Array, rows: Array, flat: bool) -> ArrayMesh:
	var v := PackedVector3Array()
	var uv := PackedVector2Array()
	var nm := PackedVector3Array()
	var idx := PackedInt32Array()
	var nr := rows.size()
	for x in xs:
		for r: float in rows:
			v.append(Vector3(x, 0.0, r) if flat else Vector3(x, 0.0, TIDE_Z1))
			uv.append(Vector2(0.0, r))
			nm.append(Vector3.UP if flat else Vector3.BACK)
	for i in xs.size() - 1:
		for j in nr - 1:
			var a := i * nr + j
			idx.append_array(PackedInt32Array([a, a + nr, a + nr + 1, a, a + nr + 1, a + 1]))
	var arr := []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = v
	arr[Mesh.ARRAY_TEX_UV] = uv
	arr[Mesh.ARRAY_NORMAL] = nm
	arr[Mesh.ARRAY_INDEX] = idx
	var am := ArrayMesh.new()
	am.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	am.custom_aabb = AABB(Vector3(_x0, -0.2, TIDE_Z0), Vector3(_x1 - _x0, 6.0, TIDE_Z1 - TIDE_Z0))
	return am

func _crown_mesh() -> ArrayMesh:
	var v := PackedVector3Array()
	var uv := PackedVector2Array()
	var idx := PackedInt32Array()
	const SEG := 56
	const ROW := 7
	for i in SEG + 1:
		for j in ROW:
			v.append(Vector3.ZERO)
			uv.append(Vector2(float(i) / float(SEG), float(j) / float(ROW - 1)))
	for i in SEG:
		for j in ROW - 1:
			var a := i * ROW + j
			idx.append_array(PackedInt32Array([a, a + ROW, a + ROW + 1, a, a + ROW + 1, a + 1]))
	var arr := []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = v
	arr[Mesh.ARRAY_TEX_UV] = uv
	arr[Mesh.ARRAY_INDEX] = idx
	var am := ArrayMesh.new()
	am.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	am.custom_aabb = AABB(Vector3(-3.0, 0.0, -2.0), Vector3(6.0, 4.5, 4.0))
	return am

## Plusk ciała: piana i krąg na tafli oraz korona wody. `x` w px mapy.
func splash(x: float, strength: float) -> void:
	var slot := _ev_body
	_push(slot, Vector4(x * PX, _now, clampf(strength * 0.62, 0.3, 1.3), 1.0))
	_ev_body = (_ev_body + 1) % BODY_EV
	var mi := _crown(x, clampf(strength * 0.62, 0.25, 1.3), 0.0)
	if absf(x - _last_x) < CROWN_NEAR:
		_follow = [slot, mi, _now]

## Gejzer w drugim punkcie zasadzki: słup wody ponad zwykłym pluskiem i błysk piany. `lean` −1…1: przy końcu basenu wali się na brzeg.
func geyser(x: float, lean := 0.0) -> void:
	(_crown(x, 1.0, 1.0).material_override as ShaderMaterial).set_shader_parameter("lean", lean * GEYSER_LEAN)
	_flash = 1.0
	_flash_x = x

func _crown(x: float, strength: float, tall: float) -> MeshInstance3D:
	var best := 0
	for i in _crowns.size():
		if float(_crowns[i][1]) > float(_crowns[best][1]):
			best = i
	var mi := _crowns[best][0] as MeshInstance3D
	_crowns[best][1] = 0.0
	_crowns[best][2] = GEYSER_LIFE if tall > 0.5 else CROWN_LIFE
	mi.position.x = x * PX
	mi.position.y = _y0 + top_at(x)
	var m := mi.material_override as ShaderMaterial
	m.set_shader_parameter("str", strength)
	m.set_shader_parameter("tall", tall)
	m.set_shader_parameter("lean", 0.0)
	m.set_shader_parameter("seed", randf() * 60.0)
	m.set_shader_parameter("age", 0.0)
	mi.visible = true
	return mi

## Kula albo odłamek w wodę: mały krąg i kropla piany.
func hit(x: float, strength: float) -> void:
	if _now - _ev_hit_t < HIT_GAP:
		return
	_ev_hit_t = _now
	_push(BODY_EV + _ev_hit, Vector4(x * PX, _now, clampf(strength, 0.25, 1.0), 0.0))
	_ev_hit = (_ev_hit + 1) % HIT_EV

func blood(x: float, z: float, radius: float) -> void:
	_gore[_gore_i] = Vector4(x * PX, z, _now, radius)
	_gore_i = (_gore_i + 1) % GORE
	for m: ShaderMaterial in _mats:
		m.set_shader_parameter("lx_gore", _gore)

func _push(i: int, e: Vector4) -> void:
	_ev[i] = e
	for m: ShaderMaterial in _mats:
		m.set_shader_parameter("lx_ev", _ev)

## Wysokość tafli fali nad dnem brzegu [m] w miejscu `x` [px]: ten sam wzór co `tide_top` w shaderze. Bez fali 0.
func top_at(x: float) -> float:
	if _tide_h <= 0.0:
		return 0.0
	var mx := x * PX
	var k := 1.0 - clampf(minf(mx - _x0, _x1 - mx) / TIDE_EDGE, 0.0, 1.0)
	var wave := (sin(x * 0.07 + _now * 3.2) * 1.6 + sin(x * 0.13 - _now * 2.1)) * PX
	var hump := _wind * exp(-pow((mx - _cx) / 0.85, 2.0)) * (0.34 + 0.10 * sin(_now * 18.0)) \
		- _second * exp(-pow((mx - _second_x * PX) / 0.85, 2.0) * 2.2) * (0.42 + 0.05 * sin(_now * 11.0))      # garb i lej, jak `tide_hump`
	var e := sqrt(maxf(1.0 - k * k, 0.0))
	return maxf(_tide_h * e - wave * e * clampf(_tide_h * 1.2, 0.0, 1.0) + hump * clampf(_tide_h, 0.0, 1.0), 0.0)

## Walka od nowa (porażka drużyny): pluski, krew, korony i mokry brzeg z poprzedniej próby znikają.
func clear() -> void:
	_ev.fill(Vector4.ZERO)
	_gore.fill(Vector4.ZERO)
	_ev_hit_t = -10.0
	for m: ShaderMaterial in _mats:
		m.set_shader_parameter("lx_ev", _ev)
		m.set_shader_parameter("lx_gore", _gore)
	for cr: Array in _crowns:
		cr[1] = float(cr[2])
	_follow = []
	_lvl = 0.0
	_wet = 0.0
	_trail = 0.0
	_churn = 0.0
	_sil = 0.0
	_eyes = 0.0
	_wind = 0.0
	_second = 0.0
	_spill = 0.0
	_flash = 0.0
	_last_x = INF

## Stan z węzła 2D bossa. `now` — zegar widoku [s], ten sam co kręgów od graczy.
func sync(b: Node2D, delta: float, now: float) -> void:
	_now = now
	_frame += 1
	if int(b.state) == 0 and _state > 0:                       # uśpiona od nowa: po porażce drużyny i po własnej śmierci
		clear()
	_state = int(b.state)
	var fs: Array = b.call("fx_state")
	var shown := b.is_visible_in_tree()
	var x := float(b.call("fx_x"))
	var under: bool = shown and not bool(b.call("above_water"))
	var wind: bool = shown and bool(fs[3])
	var seen := 0.0 if wind else clampf(float(fs[2]), 0.0, 1.0)
	_ring = move_toward(_ring, float(fs[0]) * (1.0 - RING_SEEN * seen) if shown else 0.0, delta * 6.0)
	_phase = fposmod(_phase + delta * 0.9 * float(fs[1]), 1.0)
	_turn = move_toward(_turn, float(b.call("heading")), delta * 8.0)
	var v := absf(x - _last_x) / maxf(delta, 0.001) if is_finite(_last_x) else 0.0      # px/s
	if v > 600.0:
		v = 0.0                                                # skok pozycji (powrót na start), nie płynięcie
	_last_x = x
	_foot = move_toward(_foot, foot, delta * FOOT_V)
	_follow_body(x + _foot / PX, shown and bool(b.call("above_water")))
	_swim = fposmod(_swim + delta * (2.2 + v * 0.055), TAU)
	_trail = lerpf(_trail, clampf(v / 60.0, 0.0, 1.0) * TRAIL_MAX if under else 0.0, 1.0 - exp(-delta * 3.0))
	_churn = move_toward(_churn, 1.0 if shown and bool(b.call("above_water")) and not wind else 0.0, delta * 3.0)
	# ciało mieści się w basenie: przy krawędzi środek odsuwa się o najwyżej 12 px, a strona od brzegu jest krótsza
	var px0 := float(b.pool_x0)
	var px1 := float(b.pool_x1)
	var cx := clampf(x + _foot / PX, minf(px0 + 12.0, px1), maxf(px1 - 12.0, px0))
	_cx = cx * PX
	var want := sqrt(clampf(float(fs[2]), 0.0, 1.0)) if under or wind else 0.0
	_sil = move_toward(_sil, want, delta * (WIND_RATE if wind and want > _sil else FADE_RATE))
	_eyes = move_toward(_eyes, 1.0 if under and not wind else 0.0, delta * FADE_RATE)
	_wind = move_toward(_wind, 1.0 if wind else 0.0, delta * WIND_RATE)
	var second := float(b.second_x)
	if second >= 0.0:
		var spot := float(b.call("second_spot", second))
		_second_x = spot if _second <= 0.0 else move_toward(_second_x, spot, delta * 260.0)      # fala ruszyła w zapowiedzi: wir przesuwa się na brzeg, nie skacze
	_second = move_toward(_second, 1.0 if wind and bool(b.call("second_whirl", second)) else 0.0, delta * WIND_RATE)
	var shore := float(b.call("second_shore", second)) if wind else 0.0
	if shore != 0.0:
		_spill_to = shore
		_spill_at = maxf(px0 - second if shore < 0.0 else second - px1, 0.0)
	_spill = move_toward(_spill, 1.0 if shore != 0.0 else 0.0, delta * (SPILL_IN if shore != 0.0 else SPILL_OUT))      # fala ruszyła w zapowiedzi: gaśnie, zanim woda ją przykryje
	_flash = maxf(_flash - delta / FLASH_S, 0.0)
	var a := Vector4(_cx, 0.0, _turn if absf(_turn) > 0.02 else 0.02, _swim)
	var bb := Vector4(_ring, _phase, _sil, _wind)
	var c := Vector4(_second_x * PX, _second,
		clampf((cx - px0) * PX - 0.05, 0.5, BODY_HALF), clampf((px1 - cx) * PX - 0.05, 0.5, BODY_HALF))
	_sync_level(float(b.call("surge_level")), String(b.surge_state), delta)
	var lvl := _lvl
	_tide_h = lvl * float(b.SURGE_H) * PX if lvl > TIDE_MIN else 0.0
	var d := Vector4(_trail, _eyes, _churn, smoothstep(TIDE_MIN, 0.06, lvl))
	var m0 := _mirror(cx, px0, px1) if _ring > 0.0 else Vector2.ZERO
	var e := Vector4(m0.x, m0.y * _ring * (1.0 - d.w), _flash_x * PX, _flash)      # fala sięga za koniec basenu, więc na niej odbicia nie ma
	var fl := _flares(px0, px1, float(b.surf_y))
	for m: ShaderMaterial in _mats:
		m.set_shader_parameter("lx_a", a)
		m.set_shader_parameter("lx_b", bb)
		m.set_shader_parameter("lx_c", c)
		m.set_shader_parameter("lx_d", d)
		m.set_shader_parameter("lx_e", e)
		m.set_shader_parameter("lx_fl", fl)
		m.set_shader_parameter("lx_now", _now)
	_sync_tide(lvl, delta)
	for cr: Array in _crowns:
		cr[1] = float(cr[1]) + delta
		var mi := cr[0] as MeshInstance3D
		mi.visible = float(cr[1]) < float(cr[2]) or _frame <= WARM_FRAMES
		if mi.visible:
			mi.position.y = _y0 + top_at(mi.position.x / PX)       # w fali korona stoi na jej tafli, nie na dnie
			(mi.material_override as ShaderMaterial).set_shader_parameter("age", cr[1])

## Poziom fali na obrazie. W chwili uderzenia `surge_level` zaczyna od zera, a woda zapowiedzi już stoi: fala rośnie od niej, nie znika.
## Dołączający w środku fali widzi od razu pełną wodę.
func _sync_level(target: float, st: String, delta: float) -> void:
	if target > _lvl:
		_lvl = minf(_lvl + delta * TIDE_RISE, target) if st == "warn" else target
	elif st != "on":
		_lvl = maxf(_lvl - delta * TIDE_DROP, target)

## Nurkująca odpływa, zanim schowa się pod wodę: plusk idzie za nią, inaczej stał 1,5–2,5 m obok ciała.
func _follow_body(x: float, above: bool) -> void:
	if _follow.is_empty():
		return
	if not above or _now - float(_follow[2]) > CROWN_FOLLOW:
		_follow = []
		return
	var i := int(_follow[0])
	if absf(_ev[i].x - x * PX) > 0.001:
		_push(i, Vector4(x * PX, _ev[i].y, _ev[i].z, _ev[i].w))
		(_follow[1] as Node3D).position.x = x * PX

## Środek kręgów odbitych od bliższego końca basenu [m] i ich siła 0…1: kręgi dochodzą na RING_REACH, dalej odbicia nie widać.
func _mirror(x: float, px0: float, px1: float) -> Vector2:
	var end := px0 if x - px0 < px1 - x else px1
	return Vector2((2.0 * end - x) * PX, 1.0 - smoothstep(RING_REACH * 0.7, RING_REACH, absf(x - end) * PX))

## Najnowsze flary na wodzie i tuż nad nią (`flare.gd`): x i wysokość w metrach, jasność gaśnie z flarą w ostatnich 3 s.
func _flares(px0: float, px1: float, top: float) -> PackedVector4Array:
	var out := PackedVector4Array()
	out.resize(FLARES)
	var i := 0
	var all := get_tree().get_nodes_in_group("flares")
	for j in range(all.size() - 1, -1, -1):
		var n := all[j] as Node2D
		if n == null or n.is_queued_for_deletion():
			continue
		var pos := SmoothPos.of(n)
		var h := (top - pos.y) * PX
		var over := maxf(h - top_at(pos.x), 0.0)           # nad taflą fali liczy się od niej: na dnie pod nią świeci z głębi
		if pos.x < px0 or pos.x > px1 or h < -1.0 or over > FLARE_H:
			continue
		var life_v = n.get("life")                         # goły węzeł w grupie (testy) nie ma `life`
		var a := clampf(float(life_v) / 3.0, 0.0, 1.0) if life_v != null else 1.0
		out[i] = Vector4(pos.x * PX, maxf(h, 0.0), a * (1.0 - smoothstep(FLARE_H * 0.5, FLARE_H, over)), 0.0)
		i += 1
		if i >= FLARES:
			break
	return out

func _sync_tide(lvl: float, delta: float) -> void:
	var on := lvl > TIDE_MIN
	for mi: MeshInstance3D in [_top, _front, _veil]:
		mi.visible = on or _frame <= WARM_FRAMES
		if mi.visible:
			var m := mi.material_override as ShaderMaterial
			m.set_shader_parameter("tide_h0", _tide_h)
			m.set_shader_parameter("tide_glow", lerpf(0.64, FULL_GLOW, smoothstep(0.12, 0.4, lvl)))
	_wet = maxf(_wet - delta / WET_DRY, clampf(lvl * 6.0, 0.0, 1.0))
	for i in _wet_mi.size():
		var mi := _wet_mi[i] as MeshInstance3D
		var spill := _spill if (_spill_to < 0.0) == (i == 0) else 0.0
		mi.visible = _wet > 0.01 or spill > 0.01 or _frame <= WARM_FRAMES
		var m := mi.material_override as ShaderMaterial
		m.set_shader_parameter("wet", _wet)
		m.set_shader_parameter("spill", Vector4(spill, absf(_spill_to) * PX, _spill_at * PX, _flash))
		m.set_shader_parameter("now", _now)
