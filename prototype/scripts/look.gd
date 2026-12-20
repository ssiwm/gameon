extends RefCounted
## Wygląd gracza (kosmetyka, bez wpływu na rozgrywkę). Kod to jedna liczba (replikowana zmienna `player.look`, zapis w profilu):
##   bity 0–2  strój (OUTFITS)           bit 3   płeć (GENDERS)
##   bity 4–7  nakrycie głowy (HEADS)    bity 8–10 plecy / ekwipunek (BACKS)
##   bity 11–13 paleta kolorów (PALETTES) bity 14–16 karnacja / twarz operatora (FACES)
## Dolne bity są zgodne wstecz, więc zapisy z poprzednich wersji nadal działają, a nowe pola mają wartość 0 = domyślny.
## Arkusze HD 2D: `playerhd3h_<płeć>[_<strój>]` (tylko płeć i strój); paleta, głowa i plecy dotyczą modelu 3D (char3d.gd).
## Stroje, nakrycia i palety odblokowuje poziom profilu.

const GENDERS := ["male", "female"]
const OUTFITS := ["scavenger", "hazmat", "medic"]
const OUTFIT_NAMES := {"scavenger": "SCAVENGER '87", "hazmat": "HAZMAT TECH", "medic": "FIELD MEDIC"}
const OUTFIT_TEXT := {
	"scavenger": "Olive field jacket, cargo trousers, a canvas pack with a bedroll, a gas mask round the neck. What the patrol wore when it went into the trees.",
	"hazmat": "Yellow coverall with reflective strips, a hooded respirator and goggles, a small air tank and a geiger counter on the belt. Built for the stations nobody cleaned up.",
	"medic": "Navy field uniform, a white helmet with a red cross, a stethoscope and a heavy medical pack. The one you look for when the lights go out.",
}
## Poziom profilu potrzebny do stroju (Scavenger od początku).
const UNLOCK_LEVEL := {"scavenger": 1, "hazmat": 3, "medic": 5}

## Nakrycia głowy i plecy: dodatki 3D (GLB `art/char3d/acc_head_<id>.glb` / `acc_back_<id>.glb`, `tools/gen_char_acc.py`).
const HEADS := ["none", "goggles", "headlamp", "nvg"]
const BACKS := ["none", "radio", "flares", "lantern"]
const HEAD_INFO := {
	"none":     {"name": "NONE", "level": 1},
	"goggles":  {"name": "GOGGLES", "level": 2},
	"headlamp": {"name": "HEADLAMP", "level": 4},
	"nvg":      {"name": "PNV-57E", "level": 6},
}
const BACK_INFO := {
	"none":    {"name": "NONE", "level": 1},
	"radio":   {"name": "R-107 RADIO", "level": 2},
	"flares":  {"name": "FLARES", "level": 4},
	"lantern": {"name": "LANTERN", "level": 6},
}

## Palety kolorów stroju (model 3D): docelowa barwa (0..1 po kole; −1 = bez zmiany barwy), mnożnik nasycenia i jasności — tylko dla
## nasyconych, nie-skórnych pikseli tekstury, więc ten sam wybór daje spójny kolor na każdym stroju. Zostaje ~35% oryginalnych różnic barwy.
## id, nazwa, barwa docelowa, mnożnik nasycenia, mnożnik jasności, kolor próbki, poziom odblokowania.
const PALETTES := [
	{"id": "standard", "name": "STANDARD", "hue": -1.0, "sat": 1.0, "val": 1.0, "swatch": Color(0.42, 0.45, 0.28), "level": 1},
	{"id": "dusk", "name": "DUSK", "hue": -1.0, "sat": 0.7, "val": 0.72, "swatch": Color(0.24, 0.3, 0.36), "level": 1},
	{"id": "dust", "name": "DUST", "hue": -1.0, "sat": 0.5, "val": 1.15, "swatch": Color(0.68, 0.62, 0.5), "level": 2},
	{"id": "rust", "name": "RUST", "hue": 0.065, "sat": 0.85, "val": 0.92, "swatch": Color(0.58, 0.34, 0.18), "level": 3},
	{"id": "frost", "name": "FROST", "hue": 0.55, "sat": 0.7, "val": 1.05, "swatch": Color(0.4, 0.56, 0.64), "level": 4},
	{"id": "ember", "name": "EMBER", "hue": 0.99, "sat": 0.8, "val": 0.85, "swatch": Color(0.52, 0.18, 0.16), "level": 5},
]
## Karnacja / twarz operatora (niezależna od stroju — zmiana stroju nie zmienia tożsamości; wszystkie od poziomu 1).
## Tekstury skóry: `art/char3d/faces/skin_<płeć>_<id>.webp`; `hair` przyciemnia bazowe jasnobrązowe włosy/warkocz/brwi.
const FACES := [
	{"id": "fair",  "name": "FAIR",  "swatch": Color(0.76, 0.58, 0.46), "hair": Color(1.0, 1.0, 1.0), "level": 1},
	{"id": "olive", "name": "OLIVE", "swatch": Color(0.62, 0.45, 0.34), "hair": Color(0.68, 0.58, 0.48), "level": 1},
	{"id": "deep",  "name": "DEEP",  "swatch": Color(0.32, 0.21, 0.15), "hair": Color(0.28, 0.26, 0.25), "level": 1},
	{"id": "asian", "name": "ASIAN", "swatch": Color(0.73, 0.59, 0.44), "hair": Color(0.30, 0.29, 0.28), "level": 1},
]
const DEFAULT := 0

static func code(gender: int, outfit: int, head := 0, back := 0, palette := 0, face := 0) -> int:
	return outfit | (gender << 3) | (head << 4) | (back << 8) | (palette << 11) | (face << 14)

static func gender_of(c: int) -> int:
	return (c >> 3) & 1

static func outfit_of(c: int) -> int:
	return c & 7

static func head_of(c: int) -> int:
	return (c >> 4) & 15

static func back_of(c: int) -> int:
	return (c >> 8) & 7

static func palette_of(c: int) -> int:
	return (c >> 11) & 7

static func face_of(c: int) -> int:
	return (c >> 14) & 7

## Ten sam wygląd z inną paletą / twarzą / głową / plecami.
static func with_palette(c: int, p: int) -> int:
	return (c & ~(7 << 11)) | (p << 11)

static func with_face(c: int, f: int) -> int:
	return (c & ~(7 << 14)) | ((f & 7) << 14)

static func with_head(c: int, h: int) -> int:
	return (c & ~(15 << 4)) | (h << 4)

static func with_back(c: int, b: int) -> int:
	return (c & ~(7 << 8)) | (b << 8)

## Sama płeć i strój (bez dodatków, palety i twarzy): to, co ma arkusz 2D i kafelek w warsztacie.
static func base(c: int) -> int:
	return c & 15

static func is_valid(c: int) -> bool:
	return c >= 0 and c < (1 << 17) and gender_of(c) < GENDERS.size() and outfit_of(c) < OUTFITS.size() \
			and head_of(c) < HEADS.size() and back_of(c) < BACKS.size() and palette_of(c) < PALETTES.size() \
			and face_of(c) < FACES.size()

static func outfit_id(c: int) -> String:
	return String(OUTFITS[outfit_of(c)]) if is_valid(c) else "scavenger"

static func gender_id(c: int) -> String:
	return String(GENDERS[gender_of(c)]) if is_valid(c) else "male"

static func face_id(c: int) -> String:
	return String(FACES[face_of(c)]["id"]) if is_valid(c) else "fair"

static func face_name(f: int) -> String:
	return String(FACES[clampi(f, 0, FACES.size() - 1)]["name"])

static func head_id(c: int) -> String:
	return String(HEADS[head_of(c)]) if is_valid(c) else "none"

static func back_id(c: int) -> String:
	return String(BACKS[back_of(c)]) if is_valid(c) else "none"

static func head_name(h: int) -> String:
	var id := String(HEADS[clampi(h, 0, HEADS.size() - 1)])
	return String((HEAD_INFO.get(id, {}) as Dictionary).get("name", "NONE"))

static func back_name(b: int) -> String:
	var id := String(BACKS[clampi(b, 0, BACKS.size() - 1)])
	return String((BACK_INFO.get(id, {}) as Dictionary).get("name", "NONE"))

static func head_level(h: int) -> int:
	var id := String(HEADS[clampi(h, 0, HEADS.size() - 1)])
	return int((HEAD_INFO.get(id, {}) as Dictionary).get("level", 1))

static func back_level(b: int) -> int:
	var id := String(BACKS[clampi(b, 0, BACKS.size() - 1)])
	return int((BACK_INFO.get(id, {}) as Dictionary).get("level", 1))

static func head_model_path(h: int) -> String:
	var id := String(HEADS[clampi(h, 0, HEADS.size() - 1)])
	return "" if id == "none" else "res://art/char3d/acc_head_%s.glb" % id

static func back_model_path(b: int) -> String:
	var id := String(BACKS[clampi(b, 0, BACKS.size() - 1)])
	return "" if id == "none" else "res://art/char3d/acc_back_%s.glb" % id

## Ścieżka portretu 2D (render 3D z tools/bake_look_portraits.gd): dla face==0 i hazmata wspólny plik bazowy,
## dla pozostałych twarzy wariant `look_<płeć>_<strój>_<twarz>.png` z bezpiecznym powrotem do bazowego.
static func portrait_path(c: int) -> String:
	var g := gender_id(c)
	var o := outfit_id(c)
	var f := face_of(c) if is_valid(c) else 0
	if f > 0 and o != "hazmat":
		var fp := "res://art/portraits/look_%s_%s_%s.png" % [g, o, face_id(c)]
		if ResourceLoader.exists(fp):
			return fp
	return "res://art/portraits/look_%s_%s.png" % [g, o]

## Nazwa arkusza w art/sprites (bez rozszerzenia): tylko płeć i strój.
static func sheet(c: int) -> String:
	var o := outfit_id(c)
	return "playerhd3h_" + gender_id(c) + ("" if o == "scavenger" else "_" + o)

static func display_name(c: int) -> String:
	return String(OUTFIT_NAMES[outfit_id(c)])

static func palette_name(p: int) -> String:
	return String(PALETTES[clampi(p, 0, PALETTES.size() - 1)]["name"])

static func unlock_level(c: int) -> int:
	var pal_lv := int(PALETTES[palette_of(c)]["level"]) if palette_of(c) < PALETTES.size() else 1
	var h_lv := head_level(head_of(c)) if head_of(c) < HEADS.size() else 1
	var b_lv := back_level(back_of(c)) if back_of(c) < BACKS.size() else 1
	return maxi(maxi(int(UNLOCK_LEVEL[outfit_id(c)]), pal_lv), maxi(h_lv, b_lv))

static func is_unlocked(c: int, level: int) -> bool:
	return is_valid(c) and level >= unlock_level(c)

## Shader 2D do nakładania wybranej palety barw stroju (`PALETTES`) na portrety 2D (`look_*.png`) na kartach operatorów,
## w szafce i na nieśmiertelnikach — omija odcienie skóry (w tym ciemną karnację `male_medic`) i szarości.
const PORTRAIT_SHADER := """
shader_type canvas_item;
uniform float hue_target = -1.0;
uniform float sat_mul = 1.0;
uniform float val_mul = 1.0;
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
void fragment() {
	vec4 src = texture(TEXTURE, UV) * COLOR;
	vec3 c = src.rgb;
	if (src.a > 0.01 && (hue_target >= 0.0 || sat_mul != 1.0 || val_mul != 1.0)) {
		vec3 h = rgb2hsv(c);
		// ochrona jasnej i ciemnej skóry oraz czerwonego krzyża medyka
		float skin = smoothstep(0.005, 0.025, h.x) * (1.0 - smoothstep(0.078, 0.102, h.x))
				* smoothstep(0.14, 0.24, h.y) * (1.0 - smoothstep(0.55, 0.72, h.y))
				* smoothstep(0.06, 0.14, h.z);
		float red_cross = (1.0 - smoothstep(0.02, 0.04, min(h.x, 1.0 - h.x))) * smoothstep(0.54, 0.66, h.y);
		float keep = max(skin, red_cross);
		float colored = smoothstep(0.12, 0.28, h.y);
		float k = colored * (1.0 - keep);
		float nh = h.x;
		if (hue_target >= 0.0) {
			float dh = fract(h.x - 0.17 + 0.5) - 0.5;
			nh = fract(hue_target + dh * 0.35);
		}
		vec3 t = vec3(nh, clamp(h.y * sat_mul, 0.0, 1.0), clamp(h.z * val_mul, 0.0, 1.0));
		c = mix(c, hsv2rgb(t), k);
		c *= mix(1.0, val_mul, (1.0 - keep) * (1.0 - colored));
	}
	COLOR = vec4(c, src.a);
}
"""
## Materiał palety dla portretu 2D (null dla domyślnej palety 0 — zero dodatkowego kosztu; bez statycznej pamięci podręcznej zasobów GPU,
## żeby zamykanie gry nie zostawiało niezwolnionych RID shadera).
static func portrait_material(c: int) -> ShaderMaterial:
	var p := palette_of(c) if is_valid(c) else 0
	if p <= 0 or p >= PALETTES.size():
		return null
	var d: Dictionary = PALETTES[p]
	var sh := Shader.new()
	sh.code = PORTRAIT_SHADER
	var sm := ShaderMaterial.new()
	sm.shader = sh
	sm.set_shader_parameter("hue_target", float(d["hue"]))
	sm.set_shader_parameter("sat_mul", float(d["sat"]))
	sm.set_shader_parameter("val_mul", float(d["val"]))
	return sm
