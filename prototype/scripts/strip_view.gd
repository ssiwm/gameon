extends Node3D
## Broń rozłożona na części w kadrze pracy (STRIP_VIEW_PLAN.md E1): u gracza, który sam pracuje przy stanowisku, broń ze stołu (albo z imadła
## ławy) wyjeżdża przed kamerę, rozchodzi się na wszystkie części w rzędach wzdłuż osi lufy i wraca złożona. Trzy tryby:
## - „clean” — czyszczenie: narzędzia pracują po kolei nad częściami, nagar schodzi (strip_job.gd; czas i wynik bez zmian);
## - „look” — oględziny: gracz wybiera część, obraca ją i przybliża;
## - „swap” — wymiana lufy na ławie (w laserze: stożka z soczewkami, w miotaczu: dyszy, w kuszy: grotu): rozchodzą się tylko części na drodze do gniazda, stara i nowa leżą obok siebie. Pistolet zdejmuje
##   zamek (`swap.kind` „slide”), karabin wymienia cały przód — lufę z łożem, nakładką i rurą gazową („front”), a pompka odkręca nakrętkę
##   magazynka i zsuwa lufę z rury („tube”), a granatnik zdejmuje chwyt przedni i wykręca lufę z pierścienia („screw”).
## Dane: `art/char3d/strip/gunstrip_<klucz>.glb` (bryły, tools/gun_strip.py) i `.json` (układ w mm: x wzdłuż lufy, y w górę, z ku kamerze).
## Długa broń stoi w kadrze pomniejszona (`_sc`), więc oko, lampy i ostrość są te same co przy pistolecie.
## Broń biała (E5): „clean” to ostrzenie na szlifierce — tarcza, osełka i olej; pełna rozbiórka od 6 s, krócej sama krawędź w zbliżeniu, które
##   jedzie za tarczą (`follow` układu). Szczerby, świeżą fazę i iskry rysuje strip_blade.gd. Wymiana ma kilka gniazd (`swaps`).
## Broń bez tych plików pokazuje stół jak dotąd (clean_table.gd). Koledzy widzą zwykłe czyszczenie na płótnie — ten widok jest tylko lokalny.
## Układ węzła: metry `holder` stanowiska (bez obrotu i skali).

const GunModel := preload("res://scripts/gun_model.gd")
const GunNotches := preload("res://scripts/gun_notches.gd")
const Parts := preload("res://scripts/parts.gd")
const StripSlot := preload("res://scripts/strip_slot.gd")
const StripJob := preload("res://scripts/strip_job.gd")
const StationShot := preload("res://scripts/station_shot.gd")
const StripBlade := preload("res://scripts/strip_blade.gd")
const StripTip := preload("res://scripts/strip_tip.gd")
const PipeWarm := preload("res://scripts/pipe_warm.gd")
const DIR := "res://art/char3d/strip/gunstrip_%s"
const MM := 0.001
const FOV := 14.0                             ## wąski kąt: części leżą w jednej płaszczyźnie i prawie nie mają skrótu (jak zdjęcie z instrukcji)
const EYE := Vector2(0.078, 0.10)             ## oko w prawo i w górę od środka kadru × odległość — widać wierzchy i grubość części
const CENTER := Vector3(0.0, 0.17, 0.325)     ## środek kadru względem środka broni na stole albo w imadle [m]
## Warstwa wizualna części: świecą na nią tylko lampy widoku. Własny bit — 1 … 1024 zajmują świat, gracze, las, wnęki i pierwszy plan
const LAYER_LIT := 1 << 12
const NEAR := 0.40                            ## m — najmniejsza odległość oka przy przybliżeniu
const WIDTH := 554.0                          ## mm — szerokość kadru w naturalnej wielkości; szerszy układ jest pomniejszony
const LEAD := 26.0                            ## mm — część w robocie wysuwa się ku kamerze
const PICK_LEAD := 34.0                       ## mm — część wybrana w oględzinach
const OPEN_TIME := 1.1                        ## s — rozłożenie i złożenie w oględzinach
const ZOOM_TIME := 0.35
const HOLD := 0.15                            ## s — kadr zostaje przy częściach, aż kamera na pewno wróci do karty
const TOOL_OFF := Vector3(150.0, -150.0, 70.0)  ## mm — skąd wchodzi narzędzie (prawy dół kadru)

## Materiały brył z kodu: [kolor, kolor startej krawędzi, metaliczność, chropowatość, ziarno wzdłuż części]
const MATS := {
	"blued": [Color(0.115, 0.12, 0.135), Color(0.42, 0.42, 0.43), 1.0, 0.46, 1.0], "park": [Color(0.17, 0.175, 0.175), Color(0.45, 0.45, 0.45), 1.0, 0.56, 0.4],
	"steel": [Color(0.47, 0.47, 0.48), Color(0.68, 0.68, 0.69), 1.0, 0.40, 1.0], "bright": [Color(0.52, 0.52, 0.54), Color(0.7, 0.7, 0.7), 1.0, 0.36, 1.0],
	"spring": [Color(0.44, 0.45, 0.48), Color(0.7, 0.7, 0.7), 1.0, 0.34, 0.2], "bore": [Color(0.012, 0.012, 0.013), Color(0.05, 0.05, 0.05), 0.6, 0.6, 0.0],
	"brass": [Color(0.74, 0.53, 0.22), Color(0.9, 0.72, 0.4), 1.0, 0.32, 0.4], "copper": [Color(0.68, 0.36, 0.21), Color(0.86, 0.56, 0.38), 1.0, 0.34, 0.4],
	"follower": [Color(0.42, 0.42, 0.42), Color(0.7, 0.7, 0.7), 1.0, 0.48, 0.4], "wood": [Color(0.17, 0.085, 0.045), Color(0.30, 0.18, 0.10), 0.0, 0.55, 1.0],
	"handle": [Color(0.17, 0.105, 0.06), Color(0.34, 0.23, 0.14), 0.0, 0.6, 1.0], "bristle": [Color(0.42, 0.33, 0.2), Color(0.5, 0.4, 0.25), 0.0, 0.85, 0.0],
	"cloth": [Color(0.40, 0.39, 0.36), Color(0.46, 0.45, 0.42), 0.0, 0.95, 0.0], "can": [Color(0.19, 0.24, 0.17), Color(0.5, 0.5, 0.48), 0.55, 0.42, 0.0],
	"hull": [Color(0.40, 0.035, 0.025), Color(0.55, 0.12, 0.09), 0.0, 0.40, 0.0], "paint": [Color(0.05, 0.052, 0.055), Color(0.30, 0.30, 0.30), 0.2, 0.62, 0.3],
	"yellow": [Color(0.60, 0.40, 0.045), Color(0.72, 0.60, 0.35), 0.0, 0.45, 0.0], "lens": [Color(0.035, 0.075, 0.11), Color(0.10, 0.16, 0.22), 1.0, 0.10, 0.0],
	"coat": [Color(0.030, 0.034, 0.105), Color(0.12, 0.15, 0.30), 0.7, 0.17, 0.0],          # soczewka z powłoką: fioletowoniebieski odblask
	"slate": [Color(0.145, 0.185, 0.215), Color(0.36, 0.38, 0.40), 0.25, 0.58, 0.2],
	"blue": [Color(0.035, 0.085, 0.215), Color(0.16, 0.24, 0.40), 0.15, 0.34, 0.0], "textolite": [Color(0.30, 0.155, 0.06), Color(0.44, 0.28, 0.14), 0.0, 0.50, 1.0],      # puszki kondensatorów, tekstolit
	"busbar": [Color(0.36, 0.175, 0.105), Color(0.62, 0.36, 0.24), 1.0, 0.58, 1.0],          # miedź szyn i zacisków: ściemniała, bez połysku drutu nawojowego
	"ceramic": [Color(0.56, 0.53, 0.46), Color(0.68, 0.65, 0.58), 0.0, 0.38, 0.0],
	"ruby": [Color(0.40, 0.012, 0.045), Color(0.62, 0.10, 0.14), 0.35, 0.10, 0.0], "quartz": [Color(0.36, 0.43, 0.46), Color(0.62, 0.68, 0.70), 0.55, 0.10, 0.0],      # pręt lasera, szkło lampy i pryzmatów
	"olive": [Color(0.112, 0.105, 0.048), Color(0.34, 0.33, 0.27), 0.25, 0.50, 0.4],         # lakier zbiornika miotacza: pod obejmami i w środku
	"latex": [Color(0.50, 0.275, 0.055), Color(0.64, 0.42, 0.16), 0.0, 0.40, 0.0], "cord": [Color(0.40, 0.34, 0.23), Color(0.50, 0.44, 0.32), 0.0, 0.85, 0.3],      # cięgna i linka kuszy
	"stone": [Color(0.150, 0.142, 0.132), Color(0.24, 0.23, 0.21), 0.0, 0.95, 0.0], "hone": [Color(0.40, 0.355, 0.275), Color(0.50, 0.46, 0.38), 0.0, 0.85, 0.0],      # tarcza i gruba strona osełki, drobna strona
	"ash": [Color(0.185, 0.128, 0.078), Color(0.34, 0.25, 0.16), 0.0, 0.62, 1.0], "iron": [Color(0.27, 0.27, 0.275), Color(0.50, 0.50, 0.50), 0.55, 0.50, 1.0], "beech": [Color(0.40, 0.29, 0.175), Color(0.52, 0.40, 0.26), 0.0, 0.60, 1.0],      # czop i klin kilofa: świeże drewno
	"fibre": [Color(0.085, 0.026, 0.018), Color(0.20, 0.09, 0.06), 0.0, 0.62, 0.6], "paper": [Color(0.42, 0.37, 0.27), Color(0.42, 0.37, 0.27), 0.0, 0.9, 0.0],      # fibra przekładek, etykieta tarczy
	"gold": [Color(0.56, 0.35, 0.09), Color(0.86, 0.66, 0.34), 1.0, 0.27, 0.2],                # złocony odbłyśnik i zwierciadło
}
## Stal z kodu: ślady obróbki wzdłuż części, plamy oksydy i starte krawędzie (COLOR.r z generatora). Współrzędne w mm części.
const STEEL_SHADER := """
shader_type spatial;
uniform vec3 base : source_color;
uniform vec3 edge : source_color;
uniform float metal;
uniform float rough;
uniform float grain;
uniform float weave = 0.0;                    // flanela: splot nitek i plamy smaru
varying vec3 p;
void vertex() { p = VERTEX * 1000.0; }
float h(vec3 q) { q = fract(q * vec3(0.1031, 0.1030, 0.0973)); q += dot(q, q.yzx + 33.33); return fract((q.x + q.y) * q.z); }
float n3(vec3 q) { vec3 i = floor(q); vec3 f = fract(q); f = f * f * (3.0 - 2.0 * f);
	float a = mix(mix(h(i), h(i + vec3(1,0,0)), f.x), mix(h(i + vec3(0,1,0)), h(i + vec3(1,1,0)), f.x), f.y);
	float b = mix(mix(h(i + vec3(0,0,1)), h(i + vec3(1,0,1)), f.x), mix(h(i + vec3(0,1,1)), h(i + vec3(1,1,1)), f.x), f.y);
	return mix(a, b, f.z); }
void fragment() {
	float blot = n3(p * 0.22 + 7.0) * 0.6 + n3(p * 0.9) * 0.4;
	float line = n3(p * vec3(mix(3.0, 0.12, grain), 4.5, 4.5));
	float w = smoothstep(0.30, 0.80, COLOR.r * (0.55 + 0.75 * n3(p * 0.7 + 3.0)));
	ALBEDO = mix(base * (0.80 + 0.32 * blot), edge, w);
	METALLIC = metal;
	ROUGHNESS = clamp(mix(rough, rough * 0.72, w) * (0.80 + 0.20 * line + 0.28 * blot), 0.12, 1.0);
	SPECULAR = 0.5;
	if (weave > 0.0) {
		float smear = n3(p * 0.13 + 11.0) * 0.5 + n3(p * 0.41 + 5.0) * 0.3 + n3(p * 1.1) * 0.2;
		ALBEDO *= (1.0 - weave * (0.5 - 0.25 * sin(p.x * 7.0) - 0.25 * sin(p.z * 7.0))) * mix(0.55, 1.0, smoothstep(0.32, 0.55, smear));
		SPECULAR = 0.1;
	}
}
"""
## Nagar, olej i podświetlenie części — jedna nakładka, wartości per część. Nagar gęstnieje przy komorze, wylocie i wargach magazynka.
const SOOT_SHADER := """
shader_type spatial;
render_mode blend_mix, depth_draw_never, cull_back, shadows_disabled;
instance uniform float amount : instance_index(0) = 0.0;
instance uniform float glow : instance_index(1) = 0.0;
instance uniform float oil : instance_index(2) = 0.0;
instance uniform vec3 org : instance_index(3) = vec3(0.0);
uniform vec2 bore = vec2(90.0, 191.0);          // komora i wylot
uniform vec2 lips = vec2(64.0, -24.0);          // wargi magazynka
varying vec3 p;
void vertex() { p = VERTEX * 1000.0 + org; }
float h(vec3 q) { q = fract(q * vec3(0.1031, 0.1030, 0.0973)); q += dot(q, q.yzx + 33.33); return fract((q.x + q.y) * q.z); }
float n3(vec3 q) { vec3 i = floor(q); vec3 f = fract(q); f = f * f * (3.0 - 2.0 * f);
	float a = mix(mix(h(i), h(i + vec3(1,0,0)), f.x), mix(h(i + vec3(0,1,0)), h(i + vec3(1,1,0)), f.x), f.y);
	float b = mix(mix(h(i + vec3(0,0,1)), h(i + vec3(1,0,1)), f.x), mix(h(i + vec3(0,1,1)), h(i + vec3(1,1,1)), f.x), f.y);
	return mix(a, b, f.z); }
float near(vec3 c, vec3 k) { vec3 d = (p - c) * k; return exp(-dot(d, d)); }
void fragment() {
	float hot = 0.9 * near(vec3(bore.x, 0.0, 0.0), vec3(0.030, 0.045, 0.045)) + 0.7 * near(vec3(bore.y, 0.0, 0.0), vec3(0.055, 0.06, 0.06))
		+ 0.35 * near(vec3(lips, 0.0), vec3(0.04, 0.07, 0.05));
	float a = clamp(amount * (0.62 + hot), 0.0, 1.0);
	float g = n3(p * 0.09) * 0.45 + n3(p * 0.31) * 0.33 + n3(p * 0.95) * 0.22;
	float d = smoothstep(0.70 - 0.52 * a, 0.88 - 0.32 * a, g) * clamp(a * 1.5, 0.0, 0.94);
	float rim = pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), 2.5);
	ALBEDO = mix(vec3(0.034, 0.029, 0.024), vec3(0.008, 0.0075, 0.007), n3(p * 0.2));
	ROUGHNESS = mix(0.95, 0.12, oil * (1.0 - d));
	METALLIC = 0.0;
	SPECULAR = mix(0.15, 0.6, oil * (1.0 - d));
	EMISSION = vec3(1.0, 0.55, 0.18) * glow * (0.04 + 0.85 * rim) + vec3(0.55, 0.42, 0.15) * oil * (0.01 + 0.22 * rim);
	ALPHA = clamp(max(max(d, glow * (0.08 + 0.7 * rim)), oil * (0.10 + 0.30 * rim)), 0.0, 1.0);
}
"""
## Arkusz za częściami: przyciemnia warsztat, środek jaśniejszy (jak tło zdjęcia w instrukcji); `k` — pokazanie widoku
const SHEET_SHADER := """
shader_type spatial;
render_mode unshaded, depth_draw_never, blend_mix, shadows_disabled, fog_disabled;
uniform float k = 0.0;
void fragment() {
	float r = length((UV - vec2(0.5, 0.47)) * vec2(2.4, 2.0));
	ALBEDO = mix(vec3(0.030, 0.036, 0.034), vec3(0.004), smoothstep(0.1, 0.75, r));
	ALPHA = mix(0.90, 0.97, smoothstep(0.05, 0.6, r)) * k;
}
"""
## Lampy części (tylko LAYER_LIT): kluczowa z lewej z cieniem, chłodna kontra zza prawej, ciepła krawędź z lewej [miejsce, kolor, moc, kąt, cień].
## Barwy prawie białe: kolor części ma pochodzić z materiału (oksyda, stal, mosiądz), nie z lampy.
const LAMPS := [[Vector3(-0.55, 0.75, 1.0), Color(1.0, 0.96, 0.90), 1.3, 30.0, true], [Vector3(0.75, 0.5, -0.25), Color(0.74, 0.86, 1.0), 2.2, 50.0, false],
	[Vector3(-0.8, 0.1, -0.2), Color(1.0, 0.8, 0.6), 0.9, 50.0, false]]
## Świecące ekrany (AreaLight3D), których odbicia rysują kształt stali: [miejsce, rozmiar, jasność, kolor]; ostatni, słaby, przy kamerze — płaskie
## blaszki nie giną w tle. Bez sondy odbić: jej pierwszy przebieg kompilował dodatkowy wariant każdego materiału gry (92 potoki przy otwarciu
## widoku i o 1/3 więcej przy następnym wczytaniu 1.1; test_pipeline_features.gd)
const CARDS := [[Vector3(-0.5, 0.75, 0.9), Vector2(0.9, 0.5), 0.5, Color(1.0, 0.98, 0.95)], [Vector3(0.7, 0.35, 0.9), Vector2(0.25, 0.9), 0.42, Color(0.8, 0.9, 1.0)],
	[Vector3(0.0, 0.9, -0.1), Vector2(1.2, 0.18), 1.1, Color(0.95, 0.98, 1.0)], [Vector3(-0.95, 0.0, 0.3), Vector2(0.12, 0.9), 0.36, Color(1.0, 0.86, 0.7)],
	[Vector3(-0.2, -0.12, 1.15), Vector2(0.9, 0.5), 0.1, Color(0.95, 0.98, 1.0)]]
## Wymiana lufy: dźwięki przy fazie montażu 0..1 (te same klucze co montaż, mount_job.gd), osobno dla każdego rodzaju wymiany
const SWAP_SOUNDS := {"slide": [[0.03, "mech_bolt_back", 2, -9.0], [0.21, "pin_punch", 3, -5.0], [0.27, "pin_punch", 3, -4.0], [0.40, "strip_click", 8, -8.0],
	[0.74, "pin_punch", 3, -5.0], [0.79, "pin_punch", 3, -4.0], [0.95, "mech_bolt_fwd", 3, -8.0]],
	"front": [[0.01, "thread_turn", 2, -5.0], [0.10, "lever_clamp", 2, -7.0], [0.16, "pin_punch", 3, -5.0], [0.22, "pin_punch", 3, -4.0], [0.42, "strip_click", 8, -8.0],
	[0.75, "pin_punch", 3, -5.0], [0.80, "pin_punch", 3, -4.0], [0.86, "lever_clamp", 2, -6.0], [0.90, "thread_turn", 2, -5.0]],
	"tube": [[0.01, "thread_turn", 2, -5.0], [0.06, "thread_turn", 2, -6.0], [0.20, "strip_click", 8, -5.0], [0.44, "strip_click", 8, -9.0],
	[0.77, "strip_click", 8, -4.0], [0.88, "thread_turn", 2, -5.0], [0.94, "thread_turn", 2, -5.0]],
	"screw": [[0.01, "thread_turn", 2, -7.0], [0.08, "lever_clamp", 2, -6.0], [0.14, "thread_turn", 2, -4.0], [0.21, "thread_turn", 2, -5.0], [0.44, "strip_click", 8, -8.0],
	[0.70, "thread_turn", 2, -5.0], [0.77, "thread_turn", 2, -4.0], [0.86, "lever_clamp", 2, -6.0], [0.93, "thread_turn", 2, -7.0]],
	"coil": [[0.01, "thread_turn", 2, -6.0], [0.08, "strip_click", 8, -8.0], [0.14, "strip_click", 8, -8.0], [0.20, "strip_click", 8, -8.0], [0.26, "strip_click", 8, -8.0],
	[0.34, "pin_punch", 3, -5.0], [0.48, "strip_click", 8, -8.0], [0.68, "pin_punch", 3, -4.0], [0.76, "strip_click", 8, -8.0], [0.82, "strip_click", 8, -8.0], [0.88, "strip_click", 8, -8.0],
	[0.94, "thread_turn", 2, -5.0]],
	"hilt": [[0.02, "thread_turn", 2, -7.0], [0.06, "pin_punch", 3, -5.0], [0.09, "pin_punch", 3, -4.0], [0.12, "pin_punch", 3, -5.0], [0.20, "strip_click", 8, -5.0], [0.40, "strip_click", 8, -8.0],
	[0.62, "strip_click", 8, -5.0], [0.78, "strip_click", 8, -6.0], [0.88, "pin_punch", 3, -5.0], [0.91, "pin_punch", 3, -4.0], [0.95, "thread_turn", 2, -6.0]],
	"wedge": [[0.02, "pin_punch", 3, -5.0], [0.05, "pin_punch", 3, -5.0], [0.08, "pin_punch", 3, -6.0], [0.18, "strip_click", 8, -4.0], [0.42, "strip_click", 8, -8.0], [0.77, "strip_click", 8, -3.0],
	[0.86, "pin_punch", 3, -4.0], [0.90, "pin_punch", 3, -3.0], [0.94, "pin_punch", 3, -2.0]],
	"edge": [[0.16, "clean_brush", 3, -3.0], [0.29, "clean_brush", 3, -2.0], [0.42, "clean_brush", 3, -3.0], [0.55, "clean_brush", 3, -2.0], [0.68, "clean_brush", 3, -3.0]]}

static var _data := {}                        ## klucz → układ z JSON ({} — broń bez widoku)
static var _mats := {}
static var names_on := true                   ## podpisy części ([V]); zostaje do końca sesji gry

signal foley(key: String, variants: int, vol_db: float, pitch: float)

var key := ""
var ids: Array = []
var data := {}
var job := StripJob.new()
var mode := ""                                ## tryb teraz; "" — zamknięty (k schodzi do 0)
var k := 0.0                                  ## pokazanie widoku 0..1 (jak najazd kamery, StationShot.TIME)
var sel := ""                                 ## oględziny: wybrana część
var turn := Vector2.ZERO                      ## oględziny: obrót wybranej części [rad]
var zoomed := false
var parts := {}                               ## nazwa → {node, d (wpis układu), mm (środek w broni), size, meshes}
var tools := {}                               ## „rod” / „brush” / „rag” / „oil” → węzeł
var swap_t := 0.0                             ## faza wymiany 0..1
var swap_old := ""
var swap_new := ""
var _was := ""                                ## ostatni tryb — układ, w którym widok się zamyka
var _open := 0.0                              ## oględziny: rozłożenie 0..1
var _zoom := 0.0
var _hold := 0.0
var _swap_last := -1.0
var blade: StripBlade                         ## krawędź broni białej (null — broń palna)
var _soot: ShaderMaterial                     ## nagar i olej na częściach
var _sws := {}                                ## część → jej układ, gdy naraz zmieniają się dwa miejsca broni (`by`: stopka PELLET-8 i rozłącznik)
var _sw := {}                                 ## układ trwającej wymiany (`swap` broni palnej albo gniazdo z `swaps`)
var _dull := 0.0                              ## stępienie na początku ostrzenia
var _to_honed := false                        ## wymiana krawędzi: na „Honed edge” (false — z powrotem na fabryczną)
var _roll := 0.0                              ## kilof: obrót wokół trzonka, żeby drugi szpic stanął przy tarczy [rad]
var _follow := 0.0                            ## zbliżenie: miejsce krawędzi w środku kadru [mm]
var _edge_done := false                       ## ostrzenie skończone: świeża krawędź zostaje, aż widok zniknie
var _reach := Vector2.ZERO                    ## ostrzony odcinek krawędzi [mm]
var _notches := 0                            ## nacięcia za elity i bossów: wszystkie + 16 × głębokie
var _asm: Node3D                              ## wszystkie części, układ broni gry [m]
var _sc := 1.0                                ## pomniejszenie części w kadrze tego trybu
var _olds: Array = []                         ## wymiana: bryły starego i nowego zestawu
var _news: Array = []
var _moves := {}                              ## miejsca części przesunięte przez wariant (dłuższa lufa spycha kompensator)
var _skins := {}                              ## id montażu → materiał z jego modelu (`ext_<id>`)
var _tones := {}                              ## przygaszone kopie skór (`tone` części)
var _from := Transform3D.IDENTITY             ## broń na stole / w imadle
var _to := Transform3D.IDENTITY               ## broń przed kamerą
var _feed := Transform3D.IDENTITY             ## magazynek na płótnie względem miejsca w broni
var _ext: Array = []                          ## [siatka, powierzchnia] z teksturami broni
var _near := false                            ## tekstury 4K już podstawione
var _origin := Vector3.ZERO                   ## początek układu broni gry w milimetrach układu części
var _center := Vector3.ZERO
var _dist := 1.28                             ## odległość oka w ostatnim kadrze [m]
var _rect: Array = []
var _sheet: ShaderMaterial
var _lamps: Array = []
var _drop: MeshInstance3D
var _pose_mm := {}                            ## nazwa → [środek teraz (mm), miejsce bez wysunięcia (mm), waga]
var _set := {}
var _pick_w := {}                             ## oględziny: nazwa → wysunięcie 0..1
var _turns := {}                              ## oględziny: nazwa → obrót teraz
var _wk := {}                                 ## czynność narzędzia w tej klatce (`job.work()`)
var _names := {}                              ## podpisy w języku `_names_in`
var _names_in := ""

static func layout(gun_key: String) -> Dictionary:
	if not _data.has(gun_key):
		var path := DIR % gun_key + ".json"
		var j := load(path) as JSON if ResourceLoader.exists(path) else null
		_data[gun_key] = j.data if j != null and j.data is Dictionary else {}
	return _data[gun_key]

static func has(gun_key: String) -> bool:
	return not layout(gun_key).is_empty()

## Bryły widoku i modele części `part_ids`, z których bierze materiał albo całą bryłę, w pamięci (zlecane w tle, 3–8 MB bez tekstur). Materiał `ext` jest od razu z broni gry (2K — leży na stole), a z `fp/` (4K),
## gdy się wczyta: gracz, który zaraz po otwarciu karty zaczyna czyścić, dostaje ten widok, a nie zapasowy.
static func is_ready(gun_key: String, part_ids: Array = []) -> bool:
	var ok := GunModel.is_ready(DIR % gun_key + ".glb")
	for id in part_ids:
		if GunModel.has_model(String(id)):
			ok = GunModel.is_ready(GunModel.DIR + "gunpart_%s.glb" % id) and ok
	GunModel.warm(near_path(gun_key))
	return ok

static func near_path(gun_key: String) -> String:
	return GunModel.DIR + "fp/gun_%s.glb" % gun_key

static func _mat(name: String) -> ShaderMaterial:
	if not _mats.has(name):
		var m := ShaderMaterial.new()
		m.shader = PipeWarm.shader(STEEL_SHADER)
		var d: Array = MATS.get(name, MATS["steel"])
		m.set_shader_parameter("base", d[0])
		m.set_shader_parameter("edge", d[1])
		m.set_shader_parameter("metal", d[2])
		m.set_shader_parameter("rough", d[3])
		m.set_shader_parameter("grain", d[4])
		m.set_shader_parameter("weave", 0.45 if name == "cloth" else 0.0)
		_mats[name] = m
	return _mats[name]

## Bryła części z montażu `id`, która nie ma modelu gunpart (lufa wyborowa) — podgląd na filcu ławy; null — brak albo jeszcze się wczytuje.
static func part_node(gun_key: String, id: String) -> Node3D:
	if not has(gun_key) or not is_ready(gun_key):
		return null
	var made := String((layout(gun_key).get("finish", {}) as Dictionary).get(id, ""))       # „Honed edge” nie jest bryłą: na filcu leży pilnik, który ją robi
	for n in (["tool_" + made] if made != "" else layout(gun_key)["parts"].keys()):
		if made == "" and String(layout(gun_key)["parts"][n].get("opt", "")) != id:
			continue
		var src := GunModel.scene(DIR % gun_key + ".glb").instantiate() as Node3D
		var mi := src.find_child(n, true, false) as MeshInstance3D
		mi.get_parent().remove_child(mi)
		mi.owner = null
		mi.position = Vector3.ZERO
		for i in mi.mesh.get_surface_count():
			mi.set_surface_override_material(i, _mat(String(mi.mesh.surface_get_material(i).resource_name)))
		src.free()
		var out := Node3D.new()
		out.add_child(mi)
		return out
	return null

## Buduje widok broni `gun_key` z częściami `part_ids`; `aim` — środek broni na stanowisku w układzie rodzica, `notch` — nacięcia
## (Profile.notch_code). Schowany do pierwszego użycia.
func setup(gun_key: String, part_ids: Array, aim: Vector3, notch := 0) -> void:
	key = gun_key
	_notches = notch
	ids = part_ids
	data = layout(gun_key)
	_origin = Vector3(data["origin"][0], -float(data["origin"][1]), 0.0)
	_center = aim + CENTER
	name = "StripView"
	visible = false
	job.foley.connect(func(a: String, b: int, c: float, d: float) -> void: foley.emit(a, b, c, d))
	if data.has("edge"):
		blade = StripTip.new() if (data["edge"] as Dictionary).values()[0].has("tip") else StripBlade.new()      # szpice kilofa albo krawędź wzdłuż głowni
		blade.setup(data)
	_asm = Node3D.new()
	add_child(_asm)
	var ext := _skin(GunModel.DIR + "gun_%s.glb" % gun_key)
	var soot := ShaderMaterial.new()
	_soot = soot
	soot.shader = PipeWarm.shader(SOOT_SHADER)
	var bore: Array = data["bore"]
	soot.set_shader_parameter("bore", Vector2(bore[0], float(bore[1]) + _shift(ids)))
	soot.set_shader_parameter("lips", Vector2(data["lips"][0], data["lips"][1]))
	var src := GunModel.scene(DIR % gun_key + ".glb").instantiate() as Node3D
	for mi: MeshInstance3D in src.find_children("*", "MeshInstance3D", true, false):
		var n := String(mi.name)
		mi.get_parent().remove_child(mi)
		mi.owner = null
		for i in mi.mesh.get_surface_count():
			var mn := String(mi.mesh.surface_get_material(i).resource_name)
			mi.set_surface_override_material(i, _outer(ext, n) if mn == "ext" and ext != null else _mat(mn))
			if mn == "ext":
				_ext.append([mi, i])
		if n.begins_with("tool_"):
			_dress(mi)
			mi.visible = false
			add_child(mi)
			tools[n.trim_prefix("tool_")] = mi
			continue
		_asm.add_child(mi)
		mi.material_overlay = soot if blade == null or not blade.data.has(n) else null      # nakładka zamalowałaby szczerby; głownia ma olej i podświetlenie w swoim shaderze
		_dress(mi)
		var d: Dictionary = data["parts"][n]
		var mm := _to_mm(mi.position)
		mi.set_instance_shader_parameter("org", mm)
		var muz := bool(d.get("muzzle", false))
		parts[n] = {"node": mi, "d": d, "mm": mm + Vector3(_shift(ids) if muz else 0.0, 0.0, 0.0), "size": _vec(d["size"]), "meshes": [mi], "basis": mi.basis, "muzzle": muz}
	src.free()
	for id in ids:                                               # części z montażu z własnym modelem (tłumik, przedłużka, kolba)
		var e: Dictionary = (data.get("extra", {}) as Dictionary).get(id, {})
		if not e.is_empty() and GunModel.has_model(id):
			_add_extra(id, e, soot)
	_notch(ids)
	_stage_set()
	_drop = MeshInstance3D.new()
	var sm := SphereMesh.new()
	sm.radius = 0.0014
	sm.height = 0.0034
	sm.radial_segments = 10
	sm.rings = 5
	_drop.mesh = sm
	var dm := StandardMaterial3D.new()
	dm.albedo_color = Color(0.55, 0.38, 0.08)
	dm.roughness = 0.08
	_drop.material_override = dm
	_drop.visible = false
	_dress(_drop)
	add_child(_drop)
	if blade != null:
		blade.dress(self, LAYER_LIT)
		blade.honed = ids.any(func(id: String) -> bool: return (data["finish"] as Dictionary).has(id))
	_show_variant([])
	job.setup(data, _have([]))
	_near_skin()

## Nacięcia broni z częściami `list` na części, na której leżą w broni gry (gun_notches.gd `part`). Zdejmowana kolba ma swoje.
func _notch(list: Array) -> void:
	if _notches == 0:
		return
	var rows := GunNotches.rows_of(key, list)
	for side in rows.size():
		var p: Dictionary = parts.get(String(rows[side]["part"]), {})
		if p.is_empty() or p.has("notch%d" % side):
			continue
		p["notch%d" % side] = true
		GunNotches.lay(p["node"], Transform3D(p["basis"], _to_m(p["mm"])), rows[side], side, _notches % 16, _notches / 16)

## O ile dalej (+) albo bliżej (−) niż fabryczny leży wylot broni z częściami `list` [mm]: nagar, wycior, tłumik i kompensator.
func _shift(list: Array) -> float:
	var out := 0.0
	for n in data["parts"]:
		var d: Dictionary = data["parts"][n]
		if d.has("dx") and list.has(d.get("opt", "")):
			out += float(d["dx"])
	return out

## Nazwa fabrycznej części, na której miejscu stoi `n` (wariant z montażu) — albo samo `n`.
func _base(n: String) -> String:
	var b := String((parts[n]["d"] as Dictionary).get("base", ""))
	return b if b != "" else n

## Materiał `ext_<id>` z modelu części z montażu; wczytany dopiero, gdy ta część jest w broni.
func _part_skin(id: String) -> Material:
	if not _skins.has(id):
		_skins[id] = _skin(GunModel.DIR + "gunpart_%s.glb" % id) if GunModel.has_model(id) else null
	return _skins[id]

## Materiał zewnętrznych brył z broni w pliku `path`.
static func _skin(path: String) -> Material:
	var src := GunModel.scene(path).instantiate() as Node3D
	var out: Material = null
	for mi: MeshInstance3D in src.find_children("*", "MeshInstance3D", true, false):
		if mi.mesh != null and out == null:
			out = mi.get_active_material(0)
	src.free()
	return out

## Materiał zewnętrznej bryły `n`: skóra broni albo głownia z krawędzią (strip_blade.gd).
func _outer(m: Material, n: String) -> Material:
	return blade.material(n, m) if blade != null and blade.data.has(n) else _toned(m, n)

## Skóra broni `m` przygaszona o `tone` części `n`: jasne drewno w świetle lamp widoku byłoby prześwietlone.
func _toned(m: Material, n: String) -> Material:
	var tone := float((data["parts"].get(n, {}) as Dictionary).get("tone", 1.0))
	if tone >= 1.0 or not m is BaseMaterial3D:
		return m
	var at := "%d %s" % [m.get_instance_id(), tone]
	if not _tones.has(at):
		var out := m.duplicate() as BaseMaterial3D
		out.albedo_color = Color(out.albedo_color.r * tone, out.albedo_color.g * tone, out.albedo_color.b * tone, out.albedo_color.a)
		_tones[at] = out
	return _tones[at]

## Tekstury 4K zewnętrznych brył, gdy wczytały się w tle.
func _near_skin() -> void:
	if _near or not GunModel.is_ready(near_path(key)):
		return
	_near = true
	if not ResourceLoader.exists(near_path(key)):
		return
	var m := _skin(near_path(key))
	for e in _ext:
		(e[0] as MeshInstance3D).set_surface_override_material(int(e[1]), _outer(m, String((e[0] as Node).name)))

func _dress(mi: MeshInstance3D) -> void:
	mi.layers = LAYER_LIT                                        # bez warstwy świata: ciepłe lampy pokoju nie żółcą stali
	mi.gi_mode = GeometryInstance3D.GI_MODE_DISABLED

func _add_extra(id: String, e: Dictionary, soot: Material) -> void:
	var pn := GunModel.scene(GunModel.DIR + "gunpart_%s.glb" % id).instantiate() as Node3D
	var muz := String(GunModel.part_info(id).get("mount", "")) == "muzzle"
	if muz:
		var mz := float(data["muzzle"]) + _shift(ids)
		pn.position = Vector3((mz - float(data["origin"][0])) * MM, float(data["origin"][1]) * MM, 0.0)
	var box := AABB()
	var list: Array = []
	for mi: MeshInstance3D in ([pn] if pn is MeshInstance3D else []) + pn.find_children("*", "MeshInstance3D", true, false):
		var xf := GunModel._xf_in(mi, pn)
		var b: AABB = pn.transform * xf * mi.get_aabb() if mi != pn else pn.transform * mi.get_aabb()
		box = b if list.is_empty() else box.merge(b)
		list.append(mi)
	# środek części w początku węzła, jak u brył generatora
	var c := box.get_center()
	var holder := Node3D.new()
	holder.name = id
	holder.position = c
	pn.position -= c
	holder.add_child(pn)
	_asm.add_child(holder)
	for mi: MeshInstance3D in list:
		mi.material_overlay = soot
		_dress(mi)
		mi.set_instance_shader_parameter("org", _to_mm(c + (pn.transform * (GunModel._xf_in(mi, pn) if mi != pn else Transform3D.IDENTITY)).origin))
	parts[id] = {"node": holder, "d": e, "mm": _to_mm(c), "size": box.size / MM, "meshes": list, "basis": Basis.IDENTITY, "extra": true, "muzzle": muz}

## Arkusz tła, lampy i świecące ekrany (świecą tylko na części).
func _stage_set() -> void:
	var dark := MeshInstance3D.new()
	var dq := QuadMesh.new()
	dq.size = Vector2(3.2, 1.9)
	dark.mesh = dq
	_sheet = ShaderMaterial.new()
	_sheet.shader = PipeWarm.shader(SHEET_SHADER)
	_sheet.render_priority = -10
	dark.material_override = _sheet
	dark.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(dark)
	dark.position = _center + Vector3(0.0, 0.0, -0.10)
	for l in LAMPS:
		var s := SpotLight3D.new()
		s.light_color = l[1]
		s.light_energy = 0.0
		s.set_meta("e", float(l[2]))
		s.spot_angle = l[3]
		s.spot_range = 3.0
		s.spot_attenuation = 0.5
		s.shadow_enabled = l[4]
		s.shadow_blur = 1.5
		s.light_cull_mask = LAYER_LIT
		s.shadow_caster_mask = LAYER_LIT
		s.light_volumetric_fog_energy = 0.0
		add_child(s)
		s.transform = _look(_center + (l[0] as Vector3), _center)
		_lamps.append(s)
	for c in CARDS:
		var q := AreaLight3D.new()
		q.area_size = c[1]
		q.area_normalize_energy = false
		q.area_range = 3.0
		q.area_attenuation = 0.0
		q.light_color = c[3]
		q.light_energy = 0.0
		q.set_meta("e", float(c[2]))
		q.light_specular = 1.0
		q.light_cull_mask = LAYER_LIT
		q.light_volumetric_fog_energy = 0.0
		add_child(q)
		q.transform = _look(_center + (c[0] as Vector3), _center)
		_lamps.append(q)

static func _look(at: Vector3, to: Vector3) -> Transform3D:
	var up := Vector3.UP if absf((to - at).normalized().y) < 0.95 else Vector3.RIGHT
	return Transform3D(Basis.looking_at(to - at, up), at)

static func _vec(a: Array) -> Vector3:
	return Vector3(a[0], a[1], a[2])

## Punkt w układzie broni gry [m] → milimetry układu części i z powrotem.
func _to_mm(p: Vector3) -> Vector3:
	return p / MM + _origin

func _to_m(mm: Vector3) -> Vector3:
	return (mm - _origin) * MM

## Części obecne w broni z montażem `ids` + `more`: wariant zastępuje swoją `base` i zdejmuje `drops` (krótka lufa nie ma wycioru),
## część z własnym modelem zastępuje `replaces` (bęben — cały magazynek).
func _have(more: Array) -> Array:
	var out: Array = []
	var all: Array = ids + more
	var gone := {}
	for n in parts:
		var d: Dictionary = parts[n]["d"]
		if parts[n].has("extra"):
			if not all.has(n):                                   # właśnie zdejmowana
				gone[n] = true
				continue
			for r in d.get("replaces", []):
				gone[r] = true
		elif d.has("opt") and all.has(d["opt"]):
			gone[d["base"]] = true
			for r in d.get("drops", []):
				gone[r] = true
	for n in parts:
		var o := String(parts[n]["d"].get("opt", ""))
		if not gone.has(n) and (o == "" or all.has(o)):
			out.append(n)
	return out

func _show_variant(more: Array) -> void:
	var have := _have(more)
	_moves.clear()
	for n in parts:
		var p: Dictionary = parts[n]
		var on := have.has(n) or _olds.has(n) or _news.has(n)
		if blade != null and have.has(n) and blade.data.has(n):
			blade.part = n
		(p["node"] as Node3D).visible = on and not (_was == "swap" and n.begins_with("cartridge") and not _olds.has(n) and not _news.has(n))      # w imadle broń jest rozładowana
		if have.has(n):
			_moves.merge(p["d"].get("move", {}))
		if on and p["d"].has("opt") and not p.has("skinned"):
			p["skinned"] = true
			var mi := p["node"] as MeshInstance3D
			for i in mi.mesh.get_surface_count():
				var mn := String(mi.mesh.surface_get_material(i).resource_name)
				var m := _part_skin(mn.trim_prefix("ext_")) if mn.begins_with("ext_") else null
				if m != null:
					mi.set_surface_override_material(i, _outer(m, n))

# ---------------------------------------------------------------- tryby

## Skąd broń wyjeżdża: transform broni na stole (układ rodzica) i magazynek leżący obok niej (układ broni).
func bind(gun_xf: Transform3D, feed := Transform3D.IDENTITY) -> void:
	_from = gun_xf
	_feed = feed

func _begin(m: String, view: Array) -> void:
	mode = m
	_was = m
	_rect = view
	sel = ""
	turn = Vector2.ZERO
	zoomed = false
	var c := _to_m(Vector3((float(view[0]) + float(view[2])) * 0.5, (float(view[1]) + float(view[3])) * 0.5, 0.0))
	_sc = minf(1.0, WIDTH / (float(view[2]) - float(view[0])))
	_to = Transform3D(Basis.from_scale(Vector3.ONE * _sc), _center - c * _sc)
	swap_old = ""
	swap_new = ""
	_olds = []
	_news = []

## Czyszczenie od brudu `d0` do `d1`, `total` s (wybiera pełną albo krótką rozbiórkę), od postępu `at`.
func begin_clean(d0: float, d1: float, total: float, at := 0.0) -> void:
	job.setup(data, _have([]), total)
	_begin("clean", data["view"] if job.full else data["field_view"] if data.get("follow", false) else _fit(data["field_view"]))
	_show_variant([])
	job.start(d0, d1, at)
	_dull = job.dirt0
	_edge_done = false
	if blade != null:
		_reach = blade.reach(total)

## Kadr krótkiej rozbiórki poszerzony w prawo, gdy lufa albo tłumik wystaje dalej niż fabryczna broń (szkielet zostaje złożony).
func _fit(view: Array) -> Array:
	var right := float(view[2])
	var at := float(data["parts"]["frame"]["field"][0]) - float(parts["frame"]["mm"].x)
	for n in _have([]):
		if String(parts[n]["d"].get("with", "")) == "frame":
			right = maxf(right, float(parts[n]["mm"].x) + float(parts[n]["size"].x) * 0.5 + at + 30.0)
	return [view[0], view[1], right, view[3]]

func begin_look() -> void:
	job.setup(data, _have([]))
	_begin("look", data["view"])
	_open = 0.0
	_show_variant([])

## Wymiana części `before` → `after` w gnieździe `slot` (broń palna ma jedno: lufę albo to z SWAP_SLOT); `at` — faza montażu 0..1.
func begin_swap(before: String, after: String, at := 0.0, slot := "") -> void:
	_sw = (data.get("swaps", {}) as Dictionary).get(slot, data.get("swap", {}))
	_sws = {}
	var by: Dictionary = _sw.get("by", {})
	var pair := by.has(before) and by.has(after)                 # oba moduły tego gniazda, każdy w swoim miejscu broni: wymiany idą naraz
	if not by.is_empty():
		var one: Dictionary = by[after if after != "" else before]
		_sw = one if not pair else one.merged({"view": _sw["both"]}, true)
	var view: Array = (_sw.get("view", data.get("swap_view", [])) as Array).duplicate()
	if String(_sw.get("kind", "")) == "thread":                  # wylot: kadr idzie za końcem krótszej albo dłuższej lufy
		view[0] = float(view[0]) + _shift(ids)
		view[2] = float(view[2]) + _shift(ids)
	_begin("swap", view)
	if _part_extra(before) and not parts.has(before):            # zdejmowana część z własnym modelem: broń jest już złożona z nową
		_add_extra(before, data["extra"][before], _soot)
	_notch([before] if before != "" else [])
	swap_old = _barrel(before, by[before] if pair else _sw)
	swap_new = _barrel(after, _sw)
	_olds = _kit_of(before, after)
	_news = _kit_of(after, before)
	if pair:
		var had := _kit_of("", before)
		var lost := _kit_of("", after)
		for n in parts:
			_sws[n] = by[before] if _olds.has(n) or had.has(n) or (by[before].get("out", {}) as Dictionary).has(n) else _sw
		_olds += lost
		_news += had
	swap_t = at
	_swap_last = at if at > 0.0 else -1.0
	_show_variant([])
	if blade != null:
		_reach = blade.reach(99.0)
		if _by_tool():
			swap_old = blade.part                                # nowa faza na tej samej głowni: nic nie schodzi
			swap_new = blade.part
			_to_honed = (data["finish"] as Dictionary).has(after)

## Część z montażu z własnym modelem (`extra` układu).
func _part_extra(id: String) -> bool:
	return (data.get("extra", {}) as Dictionary).has(id) and GunModel.has_model(id)

## Wymiana bez zdejmowania części: narzędzie zmienia samą krawędź („Honed edge”).
func _by_tool() -> bool:
	return _was == "swap" and String(_sw.get("kind", "")) == "edge"

## Kadr jedzie za narzędziem wzdłuż krawędzi, a broń zostaje złożona.
func following() -> bool:
	return bool(data.get("follow", false)) and (_was == "clean" and not job.full or _by_tool())

## Bryła lufy (albo innej części z `part` wymiany) z montażu `id` ("" — fabryczna).
func _barrel(id: String, sw: Dictionary) -> String:
	var main := String(sw.get("part", "barrel"))
	var piece := ""                                              # komplet bez jednej głównej bryły (uzwojenia): ta, która zastępuje główną
	if id != "" and parts.has(id):
		return id
	for n in parts:
		if id != "" and String(parts[n]["d"].get("opt", "")) == id and _base(n) == main:
			if not bool(parts[n]["d"].get("piece", false)):
				return n
			piece = n
	if piece != "":
		return piece
	return main if parts.has(main) and not (parts[main]["d"] as Dictionary).has("opt") else ""                       # gniazdo puste w fabrycznej broni (tłumik P-83, drugi bełt kuszy)

## Bryły zestawu lufy `id`; fabryczny ("") to te, które zastąpił i zdjął `other`.
func _kit_of(id: String, other: String) -> Array:
	var out: Array = []
	if id != "" and _part_extra(id):
		return [id]
	if id == "" and _part_extra(other):
		return (data["extra"][other].get("replaces", []) as Array).filter(func(b: String) -> bool: return parts.has(b))
	for n in parts:
		var d: Dictionary = parts[n]["d"]
		if id != "" and d.get("opt", "") == id:
			out.append(n)
		elif id == "" and other != "" and d.get("opt", "") == other:
			out += ([d["base"]] + d.get("drops", [])).filter(func(b: String) -> bool: return parts.has(b))
	return out

## Czy ten widok pokaże zmianę części `changed` ([[gniazdo, stara, nowa], …]): jedno gniazdo, którego bryły są w pliku.
static func can_swap(gun_key: String, changed: Array) -> bool:
	if not has(gun_key) or changed.size() != 1:
		return false
	var slot := String(changed[0][0])
	var many: Dictionary = layout(gun_key).get("swaps", {})
	return many.has(slot) or layout(gun_key).has("swap") and slot == String(SWAP_SLOT.get(gun_key, "barrel"))

## Koniec trybu: czyszczenie składa broń (przerwane — szybko), potem widok wraca na stół.
func end() -> void:
	if mode == "clean":
		job.stop()
	mode = ""

func active() -> bool:
	return mode != ""

## Broń jest (choć częściowo) w tym widoku — stół chowa swoją.
func shown() -> bool:
	return k > 0.0

## Kadr pracy prowadzi ten widok (także przez chwilę po zamknięciu, aż kamera wróci do karty).
func framing() -> bool:
	return mode != "" or k > 0.0 or _hold > 0.0

# ---------------------------------------------------------------- klatka

func tick(delta: float, cut := false) -> void:
	_near_skin()
	job.reduced = cut
	k = StationShot.step(k, 1.0 if mode != "" else 0.0, minf(delta, 1.0 / 30.0), cut)
	_hold = HOLD if k > 0.0 else maxf(0.0, _hold - delta)
	job.tick(delta)
	if _was == "look":
		_open = StationShot.step(_open, 1.0 if mode == "look" else 0.0, minf(delta, 1.0 / 30.0) * StationShot.TIME / (OPEN_TIME if mode == "look" else StationShot.TIME), cut)
	_zoom = StationShot.step(_zoom, 1.0 if zoomed and mode == "look" else 0.0, delta * StationShot.TIME / ZOOM_TIME, cut)
	visible = k > 0.0
	if not visible:
		return
	var e := smoothstep(0.0, 1.0, k)
	_sheet.set_shader_parameter("k", e)
	for l in _lamps:
		(l as Light3D).light_energy = float(l.get_meta("e")) * e
	if blade != null:
		_tick_edge(delta)
	_asm.transform = _from.interpolate_with(_to, e)
	_wk = job.work() if _was == "clean" else {}
	if _was == "swap":
		_pose_swap()
	else:
		_pose_strip(delta, cut)
	_place(e)
	_tick_tools()
	if blade != null:
		var at := _tool_pose("disc", blade.part, float(_wk["q"])) if grinding() else Transform3D.IDENTITY
		blade.tick(delta, _asm.transform * _to_m(at.origin), grinding() and not cut, _sc, at.basis.get_euler().z)

## Krawędź tej klatki (strip_blade.gd): stępienie, droga tarczy i osełki, a w zbliżeniu — środek kadru przy narzędziu.
func _tick_edge(delta: float) -> void:
	var dull := job.dirt0
	_roll = 0.0
	if _was == "clean":
		if job.t >= 0.0:
			_edge_done = job.t >= StripJob.BUILT
		var u := 0.0
		var s := 0.0
		if job.works.size() == 2 and not (job.settled() and not _edge_done):
			u = blade.way(job.through(0))
			s = blade.way(job.through(1))
			_roll = blade.rolled(job.through(0), job.through(1))
			if job.undoing() > 0.0:                              # przerwane: postęp przepada, szczerby wracają
				u *= job.undoing()
				s *= job.undoing()
				_roll *= job.undoing()
			elif _edge_done:
				u = 1.0
				s = 1.0
			if job.reduced and job.t >= 0.0:                     # „Ogranicz efekty”: bez drogi narzędzia, sama zmiana krawędzi
				u = 1.0 if job.t >= job.moment(0, 1.0) else 0.0
				s = 1.0 if job.t >= job.moment(1, 1.0) else 0.0
				_roll = 0.0
		blade.paint(_dull, u, s, _reach)
		if not job.full and (job.t >= 0.0 or _edge_done):
			_aim_at(blade.along(u, s, _reach))
	elif _by_tool():
		var u := blade.way(swap_t if mode == "swap" else 1.0)
		if job.reduced:
			u = 1.0 if swap_t >= 0.5 else 0.0
		blade.honed = not _to_honed
		blade.paint(dull, u, u, _reach, 1.0 if _to_honed else 0.0)
		blade.honed = _to_honed
		_wk = {}
		if mode == "swap" and not job.reduced:                   # po drugim szpicu kilof wraca do pozycji z imadła
			_roll = blade.rolled(swap_t, clampf(inverse_lerp(0.88, 1.0, swap_t), 0.0, 1.0))
		_aim_at(blade.along(u, 0.0, _reach))
	else:
		blade.paint(dull)
	blade.spin += delta * 26.0

## Zbliżenie: broń przesuwa się tak, żeby miejsce `x` krawędzi stało pośrodku kadru.
func _aim_at(x: float) -> void:
	var at := blade.focus(x)
	var mid := Vector3(at.x + (float(_rect[0]) + float(_rect[2])) * 0.5, at.y + (float(_rect[1]) + float(_rect[3])) * 0.5, 0.0)
	_to.origin = _center - _to_m(mid) * _sc
	_follow = x

## Tarcza dotyka krawędzi: iskry w widoku, pętla szlifowania na stanowisku (station_state3d.gd).
func grinding() -> bool:
	return mode == "clean" and String(_wk.get("tool", "")) == "disc" and blade.touching(float(_wk["q"]))

## Ile krawędzi jest już ostre: 0 — jak przed ostrzeniem, 1 — cała (liczba pod nazwą głowni).
func sharpened() -> float:
	return 1.0 if _edge_done else 0.7 * blade.way(job.through(0)) + 0.3 * blade.way(job.through(1)) if blade != null and _was == "clean" else 0.0

## Sekundy do zetknięcia krawędzi z tarczą (ujemne — już po nim): wcześniej rusza silnik.
func wheel_in() -> float:
	return (job.moment(0, StripBlade.IN) - job.t) * job.total if mode == "clean" and blade != null else INF

## Wymiana: faza montażu od stanowiska; dźwięki przy progach.
func swap_progress(f: float) -> void:
	swap_t = f
	var kind := String(_sw.get("kind", "slide"))
	for s in StripSlot.SOUNDS[kind] if StripSlot.KINDS.has(kind) else SWAP_SOUNDS[kind]:
		if _swap_last < float(s[0]) and f >= float(s[0]):
			foley.emit(String(s[1]), int(s[2]), float(s[3]), 0.8 if _by_tool() else 1.0)
	_swap_last = f

## Część, z którą jedzie `n` (krótka rozbiórka); sama siebie — gdy rozchodzi się osobno.
func _root(n: String) -> String:
	if _was != "clean" or job.full:
		return n
	var w := String((parts[n]["d"] as Dictionary).get("with", ""))
	return w if w != "" else n

func _spot(n: String) -> Vector3:
	var d: Dictionary = parts[n]["d"]
	var at: Array = d["field"] if _was == "clean" and not job.full and d.has("field") else _moves.get(n, d["at"])
	return Vector3(at[0], at[1], 0.0)

## Rozłożenie części teraz: nazwa → 0..1; szkielet przesuwa się o parę milimetrów razem z resztą.
func _weights() -> Dictionary:
	var out := {}
	var s := 0.0
	for r in job.names.size():
		var n := String(job.names[r])
		var w := job.weight_at(_open * float(job.ends[0]), r) if _was == "look" else job.weight(n)
		out[n] = w
		s += w
	for n in parts:
		if job.is_core(n):
			out[n] = s / float(job.names.size()) if not job.names.is_empty() else 1.0      # nic nie odchodzi: cała broń jest „rozłożona” w zbliżeniu
	return out

func _pose_strip(delta: float, cut: bool) -> void:
	var ws := _weights()
	var lead := _root(String(_wk.get("part", ""))) if not _wk.is_empty() and parts.has(String(_wk.get("part", ""))) else ""
	var fwd := 0.0
	if lead != "":
		var q := float(_wk["q"])
		fwd = LEAD / _sc * smoothstep(0.0, 0.16, q) * (1.0 - smoothstep(0.86, 1.0, q))
	var back := job.slide() if _was == "clean" else 0.0
	var action: Dictionary = data["action"]
	var spin: Dictionary = action.get("spin", {})                # rewolwer: przy próbie obraca się bęben z granatami, a kurek odchodzi i spada
	var cock: Dictionary = action.get("cock", {})
	var spun := job.spin() if _was == "clean" and not spin.is_empty() else 0.0
	var cocked := job.cock() if _was == "clean" and not cock.is_empty() else 0.0
	for n in parts:
		var p: Dictionary = parts[n]
		var root := _root(n)
		var a: Vector3 = parts[root]["mm"]
		var w: float = ws.get(root, 0.0)
		var spot := _spot(root)
		var off := (spot - a) * w if not job.names.is_empty() else Vector3.ZERO      # przesunięcie całego zespołu; w zbliżeniu na krawędź nic nie odchodzi
		var lay: Dictionary = parts[root]["d"]
		var turned := Basis(Vector3.UP, deg_to_rad(float(lay.get("yaw", 0.0))) * w) * Basis(Vector3.RIGHT, deg_to_rad(float(lay.get("tilt", 0.0))) * w) * Basis(Vector3.BACK, deg_to_rad(float(lay.get("roll", 0.0))) * w)     # zespół obraca się w całości
		var place: Vector3 = a + off + turned * ((p["mm"] as Vector3) - a)
		var now := place
		if root == lead:
			now.z += fwd
		if back > 0.0 and (action["parts"] as Array).has(n):
			now.x += back if bool(action.get("forward", false)) else -back      # kusza: bełt wysuwa się z gniazda do przodu i wraca na zaczep
		var b := turned
		if back > 0.0 and n == String(action["spring"]):         # ściśnięta w zamku: tylny koniec stoi na szkielecie
			now.x -= back * 0.5
			b = Basis.from_scale(Vector3(1.0 - back / (p["size"] as Vector3).x, 1.0, 1.0))
		if spun > 0.0 and (spin["parts"] as Array).has(n):
			var q := Basis(Vector3.RIGHT, deg_to_rad(float(spin["deg"])) * spun)
			var axis := Vector3(now.x, float(spin["y"]), 0.0)
			now = axis + q * (now - axis)
			b = q * b
		if cocked > 0.0 and n == String(cock["part"]):
			var q := Basis(Vector3.BACK, deg_to_rad(float(cock["deg"])) * cocked)
			var pin := Vector3(cock["pivot"][0], cock["pivot"][1], 0.0)
			now = pin + q * (now - pin)
			b = q * b
		if _was == "look":
			var want := 1.0 if n == sel and mode == "look" else 0.0
			var pw := want if cut else move_toward(float(_pick_w.get(n, 0.0)), want, delta / 0.18)
			_pick_w[n] = pw
			var t: Vector2 = _turns.get(n, Vector2.ZERO)
			t = turn if n == sel else t.lerp(Vector2.ZERO, 1.0 if cut else 1.0 - exp(-10.0 * delta))
			_turns[n] = t
			now.z += PICK_LEAD / _sc * smoothstep(0.0, 1.0, pw)
			b = Basis(Vector3.RIGHT, t.y) * Basis(Vector3.UP, t.x) * b
		if _roll != 0.0 and (job.names.is_empty() or job.is_core(n)):
			var q := Basis(Vector3.RIGHT, _roll)
			now = q * now
			b = q * b
		_pose_mm[n] = [now, place, w, b]

func _pose_swap() -> void:
	var f := swap_t if mode == "swap" else 1.0
	var sw := _sw
	var ss := func(a: float, b: float) -> float: return smoothstep(a, b, f)
	if job.reduced:
		ss = func(a: float, b: float) -> float: return 1.0 if f >= (a + b) * 0.5 else 0.0
	if StripSlot.KINDS.has(String(sw.get("kind", "slide"))):
		for n in parts:
			var side := -1 if _olds.has(n) else 1 if _news.has(n) else 0
			sw = _sws.get(n, _sw)
			var ps := StripSlot.pose(sw, parts[n]["mm"], side, (sw.get("out", {}) as Dictionary).get(n, [0.0, 0.0]), (sw.get("row", {}) as Dictionary).get(_base(n), []), _olds.is_empty() or _news.is_empty(), ss)
			_pose_mm[n] = [ps[0], ps[0], ps[1] if side != 0 or (sw.get("tags", {}) as Dictionary).has(n) else 0.0, ps[2]]
			if side != 0:
				(parts[n]["node"] as Node3D).visible = bool(ps[3])
			elif (sw.get("inside", []) as Array).has(n):
				(parts[n]["node"] as Node3D).visible = false
		return
	match String(sw.get("kind", "slide")):
		"slide":
			pass
		"hilt":
			_pose_hilt(f, sw, ss)
			return
		"wedge":
			_pose_wedge(f, sw, ss)
			return
		"edge":
			for n in parts:
				var q := Basis(Vector3.RIGHT, _roll)
				_pose_mm[n] = [q * (parts[n]["mm"] as Vector3), parts[n]["mm"], 1.0 if n == blade.part else 0.0, q]
			_wk = {"tool": "file", "part": blade.part, "q": f, "j": 0, "m": 1} if mode == "swap" and not job.reduced else {}
			return
		_:
			_pose_front(f, sw, ss)
			return
	var apart: float = ss.call(0.0, 0.14) * (1.0 - ss.call(0.86, 0.99))
	var up: float = ss.call(0.03, 0.17) * (1.0 - ss.call(0.83, 0.96))
	var fr := Vector3(sw["frame"][0], sw["frame"][1], 0.0) * apart
	var sl := Vector3(sw["slide"][0], sw["slide"][1], 0.0)
	for n in parts:
		var p: Dictionary = parts[n]
		var a: Vector3 = p["mm"]
		var pos := a + fr
		var w := 0.0
		if p["muzzle"]:                                          # na starej lufie stoi tam, gdzie był jej wylot
			a = _at_muzzle(p, f < 0.5)
		if n == "slide" or String(p["d"].get("with", "")) == "slide":
			pos = a + fr.lerp(sl, up)
		elif n == "recoil_spring":
			w = ss.call(0.10, 0.24) * (1.0 - ss.call(0.75, 0.88))
			pos = pos.lerp(Vector3(sw["recoil_spring"][0], sw["recoil_spring"][1], 0.0), w)
		elif p["d"].has("swap"):                                 # nakręcone na lufę (tłumik) schodzi przed zamkiem i wraca ostatnie
			w = ss.call(0.0, 0.10) * (1.0 - ss.call(0.90, 0.99))
			pos = a.lerp(Vector3(p["d"]["swap"][0], p["d"]["swap"][1], 0.0), w)
		elif n == swap_old:
			w = ss.call(0.22, 0.38)
			pos = pos.lerp(Vector3(sw["old"][0], sw["old"][1], 0.0), w) + Vector3(60.0, -170.0, 0.0) * float(ss.call(0.64, 0.82))
			(p["node"] as Node3D).visible = f < 0.82
		elif n == swap_new:
			var rest := Vector3(sw["new"][0], sw["new"][1], 14.0)
			w = 1.0 - float(ss.call(0.66, 0.80))
			pos = Vector3(lerpf(pos.x, rest.x, w), lerpf(pos.y, rest.y, 1.0 - float(ss.call(0.62, 0.70))), 14.0 * w)
			pos += Vector3(40.0, 190.0, 60.0) * (1.0 - float(ss.call(0.26, 0.44)))      # z góry, nad sprężyną
			(p["node"] as Node3D).visible = f > 0.26
		_pose_mm[n] = [pos, pos, w, Basis.IDENTITY]

## Miejsce części z wylotu w złożonej broni przy wymianie: na starej (`old`) albo nowej lufie. `mm` liczy się dla nowej (`ids`).
func _at_muzzle(p: Dictionary, old: bool) -> Vector3:
	var a: Vector3 = p["mm"]
	if old:
		a.x += _shift([parts[swap_old]["d"].get("opt", "")]) - _shift([parts[swap_new]["d"].get("opt", "")])
	return a

## Wymiana całego przodu karabinu: urządzenie wylotowe schodzi na bok, stary zestaw rozluźnia się (rura gazowa z nakładką w górę, łoże w dół),
## lufa wychodzi z komory do przodu i zestaw kładzie się pod osią; nowy wjeżdża z prawej, siada w komorze i składa się w odwrotnej kolejności.
## W pompce pod lufą stoi rura magazynka: najpierw schodzi nakrętka (`swap` części), a stara lufa odjeżdża nad nową, w górę (`gone`).
## W granatniku tak samo schodzi chwyt przedni, a lufa z pierścieniem wylotu wykręca się obrotem wokół swojej osi („screw”).
## Kiedy co się rusza przy wymianie rury: [początek, koniec] fazy. `coil` — z rury najpierw zjeżdżają uzwojenia, więc na samą rurę zostaje mniej czasu.
const SWAP_TIMES := {"": {"off": [0.0, 0.12], "on": [0.86, 0.98], "old_x": [0.18, 0.32], "old_y": [0.24, 0.36], "gone": [0.62, 0.80], "come": [0.26, 0.48], "new_y": [0.60, 0.70], "new_x": [0.66, 0.78]},
	"coil": {"off": [0.0, 0.07], "on": [0.93, 0.995], "old_x": [0.34, 0.44], "old_y": [0.38, 0.47], "gone": [0.54, 0.63], "come": [0.36, 0.48], "new_y": [0.57, 0.64], "new_x": [0.61, 0.69]}}
const SWAP_SLOT := {"lr7": "muzzle", "hkm9": "muzzle", "ciegno6": "special"}  ## broń, w której ten widok pokazuje wymianę innego gniazda niż lufa: laser ma stożek z soczewkami, miotacz — dyszę, kusza — grot
const SLIP := [0.06, 0.68, 0.028, 0.10]       ## uzwojenia: początek zdejmowania i zakładania, odstęp między kolejnymi, czas jednego

## Uzwojenie `k`-te od wylotu: 0 — na rurze, 1 — odłożone. Schodzą od wylotu, wracają od zamka.
static func slip_at(f: float, k: int, many: int) -> float:
	var off := float(SLIP[0]) + float(SLIP[2]) * k
	var on := float(SLIP[1]) + float(SLIP[2]) * (many - 1 - k)
	return clampf((f - off) / float(SLIP[3]), 0.0, 1.0) - clampf((f - on) / float(SLIP[3]), 0.0, 1.0)

func _pose_front(f: float, sw: Dictionary, ss: Callable) -> void:
	var fr := Vector3(sw["frame"][0], sw["frame"][1], 0.0) * float(ss.call(0.0, 0.12)) * (1.0 - float(ss.call(0.88, 0.99)))
	var out: Dictionary = sw["out"]
	var tm: Dictionary = SWAP_TIMES.get(String(sw["kind"]), SWAP_TIMES[""])
	var at := func(k: String) -> float: return ss.call(float(tm[k][0]), float(tm[k][1]))
	var side: float = at.call("off") * (1.0 - at.call("on"))
	var o_loose: float = ss.call(0.06, 0.20)
	var n_loose: float = 1.0 - ss.call(0.72, 0.86)
	var gone := float(sw.get("gone", -300.0))                    # którędy stary zestaw schodzi z kadru
	var screw := String(sw["kind"]) == "screw"
	for n in parts:
		var p: Dictionary = parts[n]
		var pos: Vector3 = (p["mm"] as Vector3) + fr
		var w := 0.0
		var node := p["node"] as Node3D
		var loose: Array = out.get(_base(n).trim_suffix("_rpk"), [0.0, 0.0])
		var turned := 0.0                                        # wkręcana lufa: kąt wokół osi lufy (y = 0)
		if p["muzzle"]:
			w = side
			pos = (_at_muzzle(p, f < 0.5) + fr).lerp(Vector3(sw["brake"][0], sw["brake"][1], 0.0), w)
		elif p["d"].has("slip"):                                 # nawleczone na rurę: najpierw wzdłuż osi za wylot, dopiero potem na swoje miejsce
			w = slip_at(f, int(p["d"]["slip"]), int(sw["slips"]))
			pos.x = lerpf(pos.x, float(sw["clear"]), smoothstep(0.0, 0.6, w))
			pos = pos.lerp(Vector3(p["d"]["swap"][0], p["d"]["swap"][1], 0.0), smoothstep(0.5, 1.0, w))
		elif p["d"].has("swap"):
			w = side
			pos = pos.lerp(Vector3(p["d"]["swap"][0], p["d"]["swap"][1], 0.0), w)
		elif _olds.has(n):
			w = at.call("old_y")
			turned = -TAU * float(ss.call(0.12, 0.28)) if screw else 0.0
			pos += Vector3(loose[0], loose[1], 0.0) * o_loose
			pos += Vector3(float(sw["old"][0]) * float(at.call("old_x")), float(sw["old"][1]) * w + gone * float(at.call("gone")), 0.0)
			node.visible = f < float(tm["gone"][1])
		elif _news.has(n):
			var y: float = 1.0 - at.call("new_y")
			w = y
			turned = -TAU * (1.0 - float(ss.call(0.68, 0.84))) if screw else 0.0
			pos += Vector3(loose[0], loose[1], 0.0) * n_loose
			pos += Vector3(float(sw["new"][0]) * (1.0 - float(at.call("new_x"))) + 720.0 * (1.0 - float(at.call("come"))), float(sw["new"][1]) * y, 0.0)
			node.visible = f > float(tm["come"][0])
		var q := Basis(Vector3.RIGHT, turned)
		var arm := Vector3(0.0, (p["mm"] as Vector3).y, 0.0)
		pos += q * arm - arm
		_pose_mm[n] = [pos, pos, w, q]

## Kiedy co się rusza przy wymianie w rękojeści broni białej: [początek, koniec] fazy.
const HILT := {"pins_off": [0.02, 0.12], "pins_on": [0.84, 0.94], "open": [0.12, 0.22], "shut": [0.70, 0.80], "off": [0.18, 0.36], "on": [0.58, 0.74],
	"old": [0.18, 0.36], "gone": [0.58, 0.74], "come": [0.28, 0.46], "seat": [0.56, 0.72]}
const HILT_BLADE := {"old": [0.32, 0.46], "gone": [0.54, 0.68], "come": [0.30, 0.46], "seat": [0.48, 0.60]}      ## wymiana głowni: dopiero gdy zsunie się rękojeść
const PIN_GAP := 0.02                         ## odstęp między kolejnymi nitami
const APART := {"scale_l": 26.0, "liner_l": 13.0, "liner_r": -13.0, "scale_r": -26.0}      ## mm — okładziny rozchylają się, zanim zsuną się z trzpienia

## Wymiana w broni białej: nity i nakrętki wychodzą na bok, okładziny się rozchylają. Rękojeść (`stock`): stara schodzi pod trzpień, nowa siada
## z góry. Głownia (`special`): rękojeść i jelec zsuwają się z trzpienia w lewo i czekają (`park`), stara głownia schodzi, nowa wchodzi
## na jej miejsce, reszta wraca. Nit, który ma w nowej rękojeści inne miejsce, to ta sama sztuka: w połowie zamienia się bryła wariantu.
func _pose_hilt(f: float, sw: Dictionary, ss: Callable) -> void:
	var special := String(sw["part"]) == job.core
	var at := func(k: String) -> float:
		var w: Array = HILT_BLADE[k] if special and HILT_BLADE.has(k) else HILT[k]
		return ss.call(float(w[0]), float(w[1]))
	var park: Dictionary = sw["park"]
	var gone := float(sw["gone"])
	var come := float(sw["come"])
	for n in parts:
		var p: Dictionary = parts[n]
		var b := _base(n)
		var node := p["node"] as Node3D
		var pos: Vector3 = p["mm"]
		var w := 0.0
		var turned := Basis.IDENTITY
		var kind := b.get_slice("_", 0)
		var side := float(APART.get(b, 0.0))
		if kind in ["rivet", "nut"]:
			var i := ["a", "b", "c"].find(b.get_slice("_", 1))
			var off := HILT["pins_off"] as Array
			var on := HILT["pins_on"] as Array
			w = float(ss.call(float(off[0]) + PIN_GAP * i, float(off[1]) + PIN_GAP * i)) - float(ss.call(float(on[0]) + PIN_GAP * i, float(on[1]) + PIN_GAP * i))
			var spot: Array = park[kind]
			pos = pos.lerp(Vector3(float(spot[0]) + float(spot[2]) * i, spot[1], 0.0), w) + Vector3(0.0, 0.0, (30.0 if kind == "rivet" else -30.0) * sin(PI * minf(1.0, w)))
			turned = Basis(Vector3.RIGHT, deg_to_rad(80.0) * w)
			var twin := func(list: Array) -> bool: return list.any(func(m: String) -> bool: return _base(m) == b)
			if _olds.has(n):
				if twin.call(_news):
					node.visible = f < 0.5
				else:                                            # krótka rękojeść ma o jeden nit mniej
					pos.y += gone * float(at.call("gone"))
					node.visible = f < float(HILT["gone"][1])
			elif _news.has(n):
				if twin.call(_olds):
					node.visible = f >= 0.5
				else:
					pos.y += gone * (1.0 - float(ss.call(0.44, 0.60)))
					node.visible = f > 0.44
		elif _olds.has(n):
			w = at.call("old")
			pos += Vector3(sw["old"][0], sw["old"][1], 0.0) * w + Vector3(0.0, gone * float(at.call("gone")), side * float(at.call("open")))
			node.visible = f < float((HILT_BLADE if special else HILT)["gone"][1])
		elif _news.has(n):
			w = 1.0 - at.call("seat")
			pos += Vector3(sw["new"][0], sw["new"][1], 0.0) * w + Vector3(0.0, come * (1.0 - float(at.call("come"))), side * (1.0 - float(at.call("shut"))))
			node.visible = f > float((HILT_BLADE if special else HILT)["come"][0])
		elif special and park.has(b):
			w = at.call("off") * (1.0 - float(at.call("on")))
			pos += Vector3(park[b][0], park[b][1], side * float(at.call("open")) * (1.0 - float(at.call("shut")))) * Vector3(w, w, 1.0)
		_pose_mm[n] = [pos, pos, w, turned]

## Kiedy co się rusza przy wymianie głowicy kilofa: [początek, koniec] fazy.
const WEDGE := {"out": [0.02, 0.12], "in": [0.80, 0.92], "off": [0.17, 0.32], "gone": [0.52, 0.64], "come": [0.30, 0.47], "seat": [0.62, 0.78]}
const WEDGE_GAP := 0.03                       ## odstęp między kolejnymi klinami

## Wymiana głowicy kilofa: kliny wychodzą z czoła trzonka i czekają nad nim, stara głowica zsuwa się z czopa i schodzi w dół, nowa przyjeżdża
## z prawej i siada. Każda głowica ma inny koniec trzonka: bryły zamieniają się w chwili, gdy oko nowej zakrywa oba końce naraz.
func _pose_wedge(f: float, sw: Dictionary, ss: Callable) -> void:
	var at := func(k: String) -> float: return ss.call(float(WEDGE[k][0]), float(WEDGE[k][1]))
	var ends: Dictionary = sw["ends"]
	var end_of := func(n: String) -> Array: return ends[n.trim_prefix(_base(n)) if n != _base(n) else "base"]
	var seat := float(sw["new"]) * (1.0 - float(at.call("seat")))
	var cover := maxf(float(end_of.call(swap_old)[0]), float(end_of.call(swap_new)[0])) - float(end_of.call(swap_new)[1]) + 1.0
	var changed := seat <= cover
	for n in parts:
		var p: Dictionary = parts[n]
		var b := _base(n)
		var node := p["node"] as Node3D
		var pos: Vector3 = p["mm"]
		var w := 0.0
		var turned := Basis.IDENTITY
		if n == swap_old:
			w = at.call("off")
			pos += Vector3(float(sw["off"]) * w, float(sw["gone"]) * float(at.call("gone")), 0.0)
			node.visible = f < float(WEDGE["gone"][1])
		elif n == swap_new:
			w = 1.0 - float(at.call("seat"))
			pos.x += seat + float(sw["come"]) * (1.0 - float(at.call("come")))
			node.visible = f > float(WEDGE["come"][0])
		else:
			if _olds.has(n):
				node.visible = not changed
			elif _news.has(n):
				node.visible = changed
			if (sw["park"] as Dictionary).has(b):
				var i := float(["pin_a", "pin_b", "wedge"].find(b))
				w = float(ss.call(float(WEDGE["out"][0]) + WEDGE_GAP * i, float(WEDGE["out"][1]) + WEDGE_GAP * i)) - float(ss.call(float(WEDGE["in"][0]) + WEDGE_GAP * (2.0 - i), float(WEDGE["in"][1]) + WEDGE_GAP * (2.0 - i)))
				var spot: Array = sw["park"][b]
				var go := smoothstep(0.35, 1.0, w)
				pos.x += 60.0 * smoothstep(0.0, 0.4, w)              # najpierw prosto z rzazu, potem łukiem przed głowicą na miejsce
				pos = pos.lerp(Vector3(spot[0], spot[1], 0.0), go) + Vector3(0.0, 0.0, 70.0 * sin(PI * go))
				turned = Basis(Vector3.RIGHT, deg_to_rad(float(p["d"].get("tilt", 0.0))) * go)
		_pose_mm[n] = [pos, pos, w, turned]

## Ustawia węzły z `_pose_mm`; magazynek jedzie z płótna razem z pokazaniem widoku (`e`).
func _place(e: float) -> void:
	var feed := _feed != Transform3D.IDENTITY and e < 1.0
	for n in parts:
		var p: Dictionary = parts[n]
		var ps: Array = _pose_mm[n]
		var xf := Transform3D((ps[3] as Basis) * (p["basis"] as Basis), _to_m(ps[0]))
		if feed and (_base(n) == "mag_tube" or String(p["d"].get("with", "")) == "mag_tube" or (p["d"].get("replaces", []) as Array).has("mag_tube")):
			xf = (_feed * xf).interpolate_with(xf, e)
		if _away(p["d"]):                      # kolba odjeżdża poza kadr przed rozbiórką i wraca na końcu
			xf.origin += Vector3(-0.45, -0.12, 0.0) * smoothstep(0.0, 1.0, minf(1.0, 3.0 * _opened()))
		(p["node"] as Node3D).transform = xf
		_tint(n, p)

## Część, która schodzi z kadru przed rozbiórką (kabura-kolba P-83); przy wymianie w gnieździe broń zostaje złożona i nic nie zasłania.
func _away(d: Dictionary) -> bool:
	return bool(d.get("away", false)) and not (_was == "swap" and StripSlot.KINDS.has(String(_sw.get("kind", ""))))

## Jak bardzo cokolwiek jest rozłożone (kolba schodzi z drogi pierwsza).
func _opened() -> float:
	var m := 0.0
	for n in parts:
		m = maxf(m, float((_pose_mm[n] as Array)[2])) if not _away(parts[n]["d"]) else m
	return m

## Nagar, olej i podświetlenie części `n`.
func _tint(n: String, p: Dictionary) -> void:
	var dirt := job.dirt(n)
	var oil := job.oil(n) if _was == "clean" else 0.0
	var glow := 0.0
	if not _wk.is_empty() and String(_wk["part"]) == n:
		glow = 0.30
	elif _was == "look":
		glow = 0.22 * float(_pick_w.get(n, 0.0))
	elif n == swap_new and _was == "swap":
		glow = 0.06 * float((_pose_mm[n] as Array)[2])
		dirt = 0.0
	var last: Array = _set.get(n, [-1.0, -1.0, -1.0])
	if absf(float(last[0]) - dirt) + absf(float(last[1]) - glow) + absf(float(last[2]) - oil) < 0.004:
		return
	_set[n] = [dirt, glow, oil]
	for mi: MeshInstance3D in p["meshes"]:
		mi.set_instance_shader_parameter("amount", dirt)
		mi.set_instance_shader_parameter("glow", glow)
		mi.set_instance_shader_parameter("oil", oil)

# ---------------------------------------------------------------- narzędzia

func _tick_tools() -> void:
	var wk := _wk
	var now := String(wk.get("tool", ""))
	_drop.visible = false
	for t in tools:
		var node: Node3D = tools[t]
		node.visible = t == now
		if t != now:
			continue
		var q := float(wk["q"])
		var j := int(wk["j"])
		var pose := _tool_pose(t, String(wk["part"]), q)
		var off := TOOL_OFF if t != "rod" else Vector3(330.0, 0.0, 0.0)
		if blade != null and t in ["stone", "file"] and blade.hand_from() != Vector3.ZERO:
			off = blade.hand_from()
		var away := Transform3D(pose.basis, pose.origin + off / _sc)
		var prev := _prev_same(t, j)
		var from := _tool_pose(t, prev, 1.0) if prev != "" else away
		var xf := from.interpolate_with(pose, smoothstep(0.0, 0.16, q))
		if not _next_same(t, j):
			xf = xf.interpolate_with(away, smoothstep(0.86, 1.0, q))
		if t == "disc":
			away = Transform3D(pose.basis, pose.origin + blade.away() / _sc)
			xf = away.interpolate_with(pose, smoothstep(0.0, StripBlade.IN, q)).interpolate_with(away, smoothstep(StripBlade.OUT, 1.0, q))
		var big := float(data.get("tool_scale", 1.0)) if t != "rod" else 1.0      # przy karabinie szczotka i szmatka ginęłyby w kadrze
		node.transform = _asm.transform * Transform3D(xf.basis.scaled_local(Vector3.ONE * big), _to_m(xf.origin))
		if t == "disc":
			node.transform *= blade.turned()
		if t == "oil" and q > 0.42 and q < 0.62:
			var fall := (q - 0.42) / 0.2
			_drop.visible = true
			_drop.position = _asm.transform * _to_m(xf.origin - Vector3(0.0, 9.0 * fall * fall, 0.0))

func _prev_same(t: String, j: int) -> String:
	if t == "oil":
		return String(job.oils[j - 1]) if j > 0 else ""
	return String(job.works[j - 1][1]) if j > 0 and String(job.works[j - 1][0]) == t else ""

func _next_same(t: String, j: int) -> bool:
	if t == "oil":
		return j + 1 < job.oils.size()
	return j + 1 < job.works.size() and String(job.works[j + 1][0]) == t

## Poza narzędzia nad częścią `part` przy postępie czynności `q` (położenie w mm układu części). Początek narzędzia = miejsce styku.
func _tool_pose(t: String, part: String, q: float) -> Transform3D:
	var c: Vector3 = (_pose_mm[part] as Array)[0]
	var s: Vector3 = parts[part]["size"]
	var front := c.z + s.z * 0.5
	var u := clampf((q - 0.12) / 0.76, 0.0, 1.0)
	match t:
		"disc", "stone", "file":                                # wzdłuż krawędzi broni białej (strip_blade.gd)
			var xf := blade.pose(t, q, job.total if _was == "clean" else 99.0)
			return Transform3D(xf.basis, xf.origin + c - (parts[part]["mm"] as Vector3) + Vector3(0.0, 0.0, 0.0 if t == "disc" else 3.0))
		"rod":                                                   # szczotka wyciora w przewodzie: od wylotu do komory i z powrotem, z obrotem
			var off := c - (parts[part]["mm"] as Vector3)
			var bore: Array = data["bore"]
			var mz := float(bore[1]) + _shift(ids) + off.x
			var n := 2.0 if job.dirt0 < 0.35 else 3.0
			var x := lerpf(mz + 24.0, float(bore[0]) + off.x + 4.0, 0.5 - 0.5 * cos(TAU * n * u))
			return Transform3D(Basis(Vector3.RIGHT, TAU * 2.0 * n * u), Vector3(x, off.y, c.z))
		"brush":                                                 # włosie w górę i w głąb (widać je z boku), trzonek ku kamerze i w prawy dół
			var a := TAU * u * (3.0 + roundf(3.0 * job.dirt0))
			var at := Vector3(c.x + 0.36 * s.x * sin(a), c.y + 0.16 * s.y * sin(a * 0.5 + 1.0) - 0.1 * s.y, front - 1.0)
			return Transform3D(Basis(Vector3.BACK, -0.42 + 0.08 * sin(a)) * Basis(Vector3.UP, -0.35) * Basis(Vector3.RIGHT, PI * 0.5 + 0.85), at)
		"rag":                                                   # szmatka krąży po boku części (`rub` — środek i zasięg, gdy część ma puste miejsca)
			var a := TAU * u * 2.5
			var rub: Array = parts[part]["d"].get("rub", [0.0, 0.0, 0.26 * s.x, 0.24 * s.y])
			var at := Vector3(c.x + float(rub[0]) + float(rub[2]) * cos(a), c.y + float(rub[1]) + float(rub[3]) * sin(a), front + 0.5)
			return Transform3D(Basis(Vector3.BACK, 0.35 * sin(a)) * Basis(Vector3.RIGHT, PI * 0.5), at)
		"oil":                                                   # igła oliwiarki tuż nad częścią
			var up := 7.0 + 5.0 * (1.0 - sin(PI * clampf(q, 0.0, 1.0)))
			return Transform3D(Basis.IDENTITY, Vector3(c.x + (q - 0.5) * 0.2 * s.x, c.y + s.y * 0.5 + up, c.z))
	return Transform3D(Basis.IDENTITY, c)

# ---------------------------------------------------------------- kadr i podpisy

## Kadr na cały układ dla proporcji ekranu `aspect` (StationShot.frame); w oględzinach przybliżenie na wybraną część.
func frame(aspect: float) -> Dictionary:
	var w := (float(_rect[2]) - float(_rect[0])) * MM * _sc
	var h := (float(_rect[3]) - float(_rect[1])) * MM * _sc
	var th := tan(deg_to_rad(FOV * 0.5))
	var d := maxf(h, w / aspect) * 0.5 / th
	var c := _center
	var see := d
	if _zoom > 0.0 and sel != "" and _pose_mm.has(sel):
		var z := smoothstep(0.0, 1.0, _zoom)
		var s: Vector3 = parts[sel]["size"]
		var roll := deg_to_rad(float(parts[sel]["d"].get("roll", 0.0)))      # część obrócona w układzie (granat stoi) ma inną wysokość
		s = Vector3(absf(s.x * cos(roll)) + absf(s.y * sin(roll)), absf(s.x * sin(roll)) + absf(s.y * cos(roll)), s.z)
		c = c.lerp(_to * _to_m((_pose_mm[sel] as Array)[1]), z)
		var tight := maxf(s.y, s.x / aspect) * 1.15 * MM * _sc * 0.5 / th        # część niemal na cały układ (bełt kuszy) też się przybliża, tylko z mniejszym zapasem
		see = lerpf(d, clampf(maxf(maxf(s.y, s.x / aspect) * 1.9 * MM, 0.07) * _sc * 0.5 / th, NEAR * _sc, maxf(d * 0.85, minf(tight, d))), z)
		d = maxf(see, NEAR)                                      # bliżej część ucięłaby przednia płaszczyzna kamery — dalej zwęża się kąt
	_dist = d
	var eye := c + Vector3(EYE.x * d, EYE.y * d, d)
	return {"eye": _world(eye), "basis": Basis.looking_at(c - eye, Vector3.UP), "fov": rad_to_deg(2.0 * atan(th * see / d))}

func _world(p: Vector3) -> Vector3:
	return global_transform * p if is_inside_tree() else p

## Odległość ostrości tła (view3d.gd): części ostre, warsztat za nimi rozmyty.
func focus_far() -> float:
	return _dist + 0.14

## Podpisy części: [{id, text, at (świat: środek części), tag (świat: miejsce napisu), state: "" / "now" / "done" / "sel", a, wear}].
## Jednakowe części (`twin` — granaty, kołki) mają jeden podpis; gdy gracz wybierze którąś z nich, kreska prowadzi do niej.
func labels() -> Array:
	var out: Array = []
	if not visible or _was == "":
		return out
	var wk := _wk
	var show_k := smoothstep(0.6, 1.0, k)
	for n in parts:
		var p: Dictionary = parts[n]
		var d: Dictionary = p["d"]
		if not (p["node"] as Node3D).visible or d.has("twin") or String(d.get("label", "")) == "" or _away(d):
			continue
		var ps: Array = _pose_mm[n]
		var a := smoothstep(0.86, 1.0, float(ps[2]))
		if _was == "swap":
			if String(_sw.get("kind", "")) == "wedge" and (_sw["park"] as Dictionary).has(_base(n)):
				pass                                             # kliny: widać tylko jeden zestaw naraz
			elif n == "slide" or n == "frame" or (_olds.has(n) and n != swap_old) or (_news.has(n) and n != swap_new):
				a = 0.0
			elif String(_sw.get("kind", "slide")) == "hilt" and n != swap_old and n != swap_new and not d.has("slabel") and not _base(n) in ["guard", "rivet_a"]:
				a = 0.0
		elif _root(n) != n:
			continue
		a *= show_k
		if a <= 0.01:
			continue
		var field := _was == "clean" and not job.full
		var tag: Array = d["ftag"] if field and d.has("ftag") else d["stag"] if _was == "swap" and d.has("stag") else d["tag"]
		var tags: Dictionary = _sws.get(n, _sw).get("tags", {})
		if _was == "swap" and tags.has(n):
			tag = tags[n]
		var at: Vector3 = ps[0]
		if d.has("aim"):                                        # wygięta część (głowica kilofa): kreska dochodzi do ramienia, nie do pustego środka
			at += Vector3(d["aim"][0], d["aim"][1], 0.0)
		var st := ""
		if not wk.is_empty() and String(wk["part"]) == n:
			st = "now"
		elif _was == "clean" and job.done(n):
			st = "done"
		elif _was == "look" and n == main_of(sel):
			st = "sel"
			at = (_pose_mm[sel] as Array)[0]
		if following():                                          # zbliżenie: podpis głowni przy narzędziu, nie w środku długiej części
			var m := blade.mark(_follow, d.get("ftag", []))
			at = Vector3(m[0].x, m[0].y, 0.0)
			var by := Vector3(m[1].x, m[1].y, 0.0)
			out.append({"id": n, "text": _label(n, true), "at": _world(_asm.transform * _to_m(at)), "tag": _world(_asm.transform * _to_m(by)), "state": st, "a": a, "wear": ""})
			continue
		var spot: Vector3 = (ps[0 if _was == "look" else 1] as Vector3) + Vector3(tag[0], tag[1], 0.0)
		if d.has("ztag") and st == "sel":                        # podpis całego rzędu: przy zbliżeniu staje pod wybraną sztuką
			spot = spot.lerp(at + Vector3(d["ztag"][0], d["ztag"][1], 0.0), smoothstep(0.0, 1.0, _zoom))
		elif st == "sel" and sel != n:                          # druga z pary leży daleko od podpisu: przy zbliżeniu podpis idzie za nią
			spot = spot.lerp(at + Vector3(tag[0], tag[1], 0.0), smoothstep(0.0, 1.0, _zoom))
		out.append({"id": n, "text": _label(n, field), "at": _world(_asm.transform * _to_m(at)), "tag": _world(_asm.transform * _to_m(spot)), "state": st, "a": a, "wear": String(d.get("wear", ""))})
	return out

## Nazwa części: z montażu — jak na ławie (parts.gd), reszta z układu (klucz EN w ui.csv).
func _label(n: String, field := false) -> String:
	if _names_in != TranslationServer.get_locale():
		_names_in = TranslationServer.get_locale()
		_names.clear()
	var id := n + "/" if field else n + _was
	if not _names.has(id):
		_names[id] = _name_of(n, field)
	return _names[id]

func _name_of(n: String, field: bool) -> String:
	var d: Dictionary = parts[n]["d"]
	if _was == "swap" and d.has("slabel") and not d.has("opt"):
		return tr(String(d["slabel"]))
	if _was == "swap" and StripSlot.KINDS.has(String(_sw.get("kind", ""))) and not d.has("opt") and d.has("flabel"):
		return tr(String(d["flabel"]))                           # schodzi cały magazynek, nie jego pudełko
	var main := _was == "swap" and (n == swap_old or n == swap_new)      # główna bryła kompletu nosi nazwę modułu
	var id := String("" if d.has("piece") and not main else d.get("opt", n if parts[n].has("extra") else ""))
	if id != "":
		var pt := Parts.get_part(id)
		return tr(String(pt.get("short", pt.get("name", id)))).to_upper()
	return tr(String(d["flabel"] if field and d.has("flabel") else d["label"]))

## Część, która nosi wspólny podpis jednakowych sztuk — albo samo `n`.
func main_of(n: String) -> String:
	return String((parts[n]["d"] as Dictionary).get("twin", n)) if parts.has(n) else n

## Nazwa rozłożonej części do tytułu oględzin.
func label_of(n: String) -> String:
	return _label(main_of(n)) if parts.has(n) else ""

func count() -> int:
	return _have([]).size()

## Obrys części `n` na ekranie [px panelu `size`] w kadrze `fr`.
func screen_rect(n: String, fr: Dictionary, size: Vector2) -> Rect2:
	var ps: Array = _pose_mm.get(n, [])
	if ps.is_empty():
		return Rect2()
	var h: Vector3 = parts[n]["size"] * 0.5
	var out := Rect2()
	for i in 8:
		var o := (ps[3] as Basis) * Vector3(h.x if i & 1 else -h.x, h.y if i & 2 else -h.y, h.z if i & 4 else -h.z)
		var q := StationShot.project(_world(_asm.transform * _to_m((ps[0] as Vector3) + o)), fr, size.x / maxf(size.y, 1.0))
		var s := Vector2((q.x + 1.0) * 0.5 * size.x, (1.0 - q.y) * 0.5 * size.y)
		out = Rect2(s, Vector2.ZERO) if i == 0 else out.expand(s)
	return out

# ---------------------------------------------------------------- oględziny

## Część pod kursorem `at` (px panelu): najmniejszy obrys, który go zawiera; "" — nic.
func pick(at: Vector2, fr: Dictionary, size: Vector2) -> String:
	var best := ""
	var area := INF
	for n in _have([]):
		if bool(parts[n]["d"].get("away", false)):
			continue
		var r := screen_rect(n, fr, size).grow(size.y * 0.012)
		if r.has_point(at) and r.get_area() < area:
			area = r.get_area()
			best = n
	return best

func select(n: String) -> void:
	if n == sel or (n != "" and not parts.has(n)):
		return
	if sel != "":
		_turns[sel] = turn
	sel = n
	turn = Vector2.ZERO
	if n == "":
		zoomed = false

## Następna część w kierunku `dir` (−1 / 0 / 1; y w górę) od wybranej wg położenia w układzie.
func step(dir: Vector2) -> void:
	var a: Vector3 = _spot(sel if sel != "" else String(data["action"]["parts"][0]))
	var from := Vector2(a.x, a.y)
	var best := ""
	var score := INF
	for n in _have([]):
		if n == sel or bool(parts[n]["d"].get("away", false)):
			continue
		var s := _spot(n)
		var d := Vector2(s.x, s.y) - from
		var along := d.dot(dir)
		if along <= 4.0 and sel != "":
			continue
		var cost := d.length() if sel == "" else along + 2.2 * absf(d.dot(Vector2(dir.y, dir.x)))
		if cost < score:
			score = cost
			best = n
	if best != "":
		select(best)

func rotate_sel(d: Vector2) -> void:
	if sel != "":
		turn = Vector2(wrapf(turn.x + d.x, -PI, PI), clampf(turn.y + d.y, -1.35, 1.35))
