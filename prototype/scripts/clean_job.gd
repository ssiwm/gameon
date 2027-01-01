extends RefCounted
## Czyszczenie broni w fazach (WORKSHOP_HANDS_PLAN.md I3, SERVICE_WORK_PLAN.md E1) — sama logika, bez węzłów sceny: kolejność rozbiórki,
## wagi rozłożenia podzespołów, kolejne czynności (wycior, szczotka, szmatka, oliwiarka), brud i olej podzespołów, progi dźwięków.
## Wszystko jest funkcją postępu 0..1, więc testy próbkują go deterministycznie. Rysuje to clean_table.gd (stół konserwacji w świecie).
## Czas, wynik i zapis czyszczenia zostają w service_view.gd / Profile — tu jest tylko prezentacja.

const Parts := preload("res://scripts/parts.gd")
const Weapons := preload("res://scripts/weapons.gd")

## Dźwięk przedmiotu przy stole (zdjęcie podzespołu, zamek, suchy strzał); gra go stanowisko tylko u czyszczącego (`_station_sound`).
signal foley(key: String, variants: int, vol_db: float, pitch: float)

## Granice faz w ułamku całego czasu czyszczenia (`Profile.clean_time` — bez zmian).
const CLEAN_STRIP := 0.15                     ## koniec rozbiórki
const CLEAN_SCRUB := 0.75                     ## koniec pracy wyciorem, szczotką i szmatką
const CLEAN_OIL := 0.83                       ## koniec oliwienia; dalej składanie w odwrotnej kolejności
const CLEAN_BUILT := 0.9                      ## broń złożona; dalej sprawdzenie zamka
const CLEAN_CHECK := [[0.91, "mech_bolt_back", 2, -9.0], [0.945, "mech_bolt_fwd", 3, -8.0], [0.975, "dry_fire", 0, -10.0]]
const CLEAN_CANCEL := 0.4                     ## s — szybkie złożenie po przerwaniu
const PHASE_ENDS := [CLEAN_STRIP, CLEAN_SCRUB, CLEAN_OIL, 1.0]           ## rozbiórka, czyszczenie, oliwienie, składanie (pasek faz)
## Dźwięki narzędzi czyszczenia (I7, nagrania z odsłuchu 2026-12-01): czynność → [klucz, warianty]
const TOOL_SOUNDS := {"rod": ["clean_rod", 2], "brush": ["clean_brush", 3], "rag": ["clean_rag", 2]}
const TOOL_GAP := 0.7
## Kolejność rozbiórki wg rodzaju podzespołu (nazwa po „__” albo gniazdo części): mniejsza — wcześniej. Spust zostaje w korpusie.
const STRIP_RANK := {"foregrip": -1, "feed": 0, "mag": 0, "tube": 0, "tank": 0, "action": 1, "bolt": 1, "pump": 1, "optic": 2, "muzzle": 3, "tip": 3,
	"barrel": 4, "front": 4, "special": 5, "saddle": 5, "stock": 6, "grip": 6}
const STRIP_FEED := ["feed", "mag", "tube", "tank"]
const STRIP_ACTION := ["action", "bolt", "pump"]

## Brud i nagar (WORKSHOP_PLAN.md W2): nakładka mnożąca kolor w plamach z szumu w układzie modelu; `amount` = 1 − stan broni.
## Parametr instancji — każdy podzespół ma własny brud (czyszczenie po kolei); jeden materiał na wszystkie siatki.
const DIRT_SHADER := """
shader_type spatial;
render_mode unshaded, blend_mul, depth_draw_never, cull_back;
instance uniform float amount : instance_index(0) = 0.0;
varying vec3 p;
void vertex() {
	p = VERTEX;
}
float h(vec3 q) {
	return fract(sin(dot(q, vec3(12.9898, 78.233, 37.719))) * 43758.5453);
}
float n3(vec3 q) {
	vec3 i = floor(q);
	vec3 f = fract(q);
	f = f * f * (3.0 - 2.0 * f);
	float a = mix(mix(h(i), h(i + vec3(1, 0, 0)), f.x), mix(h(i + vec3(0, 1, 0)), h(i + vec3(1, 1, 0)), f.x), f.y);
	float b = mix(mix(h(i + vec3(0, 0, 1)), h(i + vec3(1, 0, 1)), f.x), mix(h(i + vec3(0, 1, 1)), h(i + vec3(1, 1, 1)), f.x), f.y);
	return mix(a, b, f.z);
}
void fragment() {
	float g = n3(p * 38.0) * 0.6 + n3(p * 140.0) * 0.4;
	float d = smoothstep(0.62 - 0.4 * amount, 0.9, g) * clamp(amount * 1.4, 0.0, 1.0);
	ALBEDO = mix(vec3(1.0), vec3(0.42, 0.37, 0.3), d);
}
"""
## Połysk oleju (I3): druga przepustka nakładki brudu — ciepłe krawędzie na podzespole po oliwieniu, wygasa po czyszczeniu.
const OIL_SHADER := """
shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, cull_back;
instance uniform float oil : instance_index(1) = 0.0;
void fragment() {
	float rim = pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), 4.0);
	ALBEDO = vec3(0.5, 0.4, 0.16) * oil * (0.015 + 0.16 * rim);
}
"""

var kinds: Array = []                         ## rodzaje podzespołów w kolejności rozbiórki
var w: Array = []                             ## waga rozłożenia podzespołu 0 (w broni) … 1 (na płótnie)
var jobs: Array = []                          ## kolejne czynności: [{tool, target}] — target: indeks podzespołu, −1 korpus, −2 przewód w korpusie
var t := -1.0                                 ## postęp czyszczenia 0..1; −1 — broń nie jest czyszczona
var dirt0 := 0.0                              ## brud przed czyszczeniem (1 − stan / 100)
var dirt1 := 0.0                              ## brud po czyszczeniu (1 − limit sprężyn / 100)
var reduced := false                          ## „Reduce effects”: rozłożona / czysta / złożona cięciem, brud przenika
var oil_fade := 0.0                           ## połysk oleju po czyszczeniu: 1 → 0
var tool_gap := TOOL_GAP                      ## s między dźwiękami narzędzi (testy ustawiają 0 — przebieg w jednej klatce)
var _cancel_t := 0.0                          ## postęp, przy którym przerwano czyszczenie
var _cancel := 0.0                            ## 1 → 0 przez CLEAN_CANCEL s po przerwaniu: skala rozłożenia przy szybkim składaniu
var _last := -1.0                             ## postęp przy ostatnim `progress` — przejścia progów dźwięków
var _tool_last := 0                           ## ms — ostatni dźwięk narzędzia (TOOL_GAP)

## Rodzaj podzespołu: nazwa po „__” (`gun_m83__mag` → „mag”) albo gniazdo zamontowanej części (`gunpart_<id>`); "" — to nie podzespół.
static func comp_kind(n: Node, ids: Array) -> String:
	var name := String(n.name)
	if name.begins_with("gunpart_"):
		for id in ids:
			if name.begins_with("gunpart_" + String(id)):
				return String(Parts.get_part(String(id)).get("slot", "special"))
		return "special"
	return name.get_slice("__", 1) if name.contains("__") else ""

## Węzły podzespołów modelu broni w kolejności rozbiórki (bez spustu): [[węzeł, rodzaj], …].
static func strip_order(gun: Node3D, ids: Array) -> Array:
	var out: Array = []
	for n in gun.get_children():
		if not (n is Node3D):
			continue
		var k := comp_kind(n, ids)
		if k != "" and k != "trigger":
			out.append([n, k])
	out.sort_custom(func(a: Array, b: Array) -> bool:
		var ra := int(STRIP_RANK.get(a[1], 5))
		var rb := int(STRIP_RANK.get(b[1], 5))
		return ra < rb if ra != rb else String(a[0].name) < String(b[0].name))
	return out

## Podzespoły do rozbiórki (rodzaje w kolejności) i czynności: wycior w lufie (łoże z lufą albo przewód w korpusie), szczotka po zdjętych
## podzespołach, szmatka po korpusie.
func setup(comp_kinds: Array) -> void:
	kinds = comp_kinds
	w.clear()
	jobs.clear()
	t = -1.0
	_cancel = 0.0
	oil_fade = 0.0
	var bore := -2
	for i in kinds.size():
		w.append(0.0)
		if bore < 0 and String(kinds[i]) in ["front", "barrel"]:
			bore = i
	jobs.append({"tool": "rod", "target": bore})
	for i in kinds.size():
		if i != bore:
			jobs.append({"tool": "brush", "target": i})
	jobs.append({"tool": "rag", "target": -1})

## Czyszczenie od brudu `d0` do `d1`, od postępu `at` (dołączający w trakcie — progi dźwięków sprzed niego już minęły).
func start(d0: float, d1: float, at := 0.0) -> void:
	dirt0 = clampf(d0, 0.0, 1.0)
	dirt1 = minf(dirt0, clampf(d1, 0.0, 1.0))
	t = clampf(at, 0.0, 1.0)
	_last = t
	_cancel = 0.0
	oil_fade = 0.0

## Koniec albo przerwanie (puszczenie klawisza, odejście): niezłożona broń składa się w CLEAN_CANCEL s.
func stop() -> void:
	if t < 0.0:
		return
	if t < CLEAN_BUILT:
		_cancel_t = t
		_cancel = 1.0
		foley.emit("mech_regrip", 2, -14.0, 1.0)
	else:
		dirt0 = dirt1
	oil_fade = 1.0 if t >= CLEAN_OIL else 0.0
	t = -1.0

func active() -> bool:
	return t >= 0.0

## Broń w całości złożona i nic się nie składa (wolno ją podmienić na stole).
func settled() -> bool:
	return t < 0.0 and _cancel <= 0.0

## Postęp czyszczenia 0..1; progi dźwięków od razu (ostatni krok, t = 1, przychodzi tuż przed `stop`).
func progress(x: float) -> void:
	if t < 0.0:
		return
	t = clampf(x, 0.0, 1.0)
	var m := jobs.size()
	for j in m:                                                  # praca narzędzia (I7): na początku i w połowie czynności, oliwienie — kropla
		var span := (CLEAN_SCRUB - CLEAN_STRIP) / float(maxi(m, 1))
		for q: float in [0.0, 0.5]:
			var at: float = CLEAN_STRIP + (float(j) + q) * span
			if _last < at and t >= at:
				var s: Array = TOOL_SOUNDS.get(String(jobs[j]["tool"]), ["", 0])
				_tool_sound(String(s[0]), int(s[1]))
		var drop := CLEAN_SCRUB + (float(j) + 0.5) * (CLEAN_OIL - CLEAN_SCRUB) / float(maxi(m, 1))
		if _last < drop and t >= drop:
			foley.emit("oil_drip", 2, -4.0, 1.0)
	for chk in CLEAN_CHECK:                                      # sprawdzenie: zamek w tył, w przód, suchy strzał
		if _last < float(chk[0]) and t >= float(chk[0]):
			foley.emit(String(chk[1]), int(chk[2]), float(chk[3]), 1.0)
	_last = t

## Klatka: wagi rozłożenia, wygasanie składania po przerwaniu i połysku oleju, dźwięki zdejmowania i zakładania.
func tick(delta: float) -> void:
	if t < 0.0:
		_cancel = maxf(0.0, _cancel - delta / CLEAN_CANCEL)
		oil_fade = maxf(0.0, oil_fade - delta / 1.5)
	var n := kinds.size()
	for r in n:
		var v := 0.0
		if t >= 0.0:
			v = strip_weight(t, r, n)
			if reduced:
				v = 1.0 if t > 0.0 and t < CLEAN_OIL else 0.0
		elif _cancel > 0.0 and not reduced:
			v = strip_weight(_cancel_t, r, n) * smoothstep(0.0, 1.0, _cancel)
		var prev := float(w[r])
		w[r] = v
		if t >= 0.0:
			if prev < 0.05 and v >= 0.05 and t < CLEAN_OIL:
				_strip_sound(String(kinds[r]), true)
			elif prev >= 0.05 and v < 0.05 and t >= CLEAN_OIL:
				_strip_sound(String(kinds[r]), false)

## Waga rozłożenia podzespołu (0 — w broni, 1 — na płótnie) o miejscu `r` z `n` w kolejności rozbiórki przy postępie `x`.
## Rozbiórka po kolei w CLEAN_STRIP, składanie w odwrotnej kolejności od CLEAN_OIL do CLEAN_BUILT.
static func strip_weight(x: float, r: int, n: int) -> float:
	if x < 0.0 or n <= 0:
		return 0.0
	if x < CLEAN_OIL:
		var s := 0.6 * float(r) / float(n)
		return smoothstep(s, s + 0.4, clampf(x / CLEAN_STRIP, 0.0, 1.0))
	var rs := 0.6 * float(n - 1 - r) / float(n)
	return 1.0 - smoothstep(rs, rs + 0.4, clampf((x - CLEAN_OIL) / (CLEAN_BUILT - CLEAN_OIL), 0.0, 1.0))

## Postęp czynności `j` z `m` w fazie od `a` do `b` przy postępie `x`: 0 — przed nią, 1 — po niej.
static func job_progress(x: float, j: int, m: int, a: float, b: float) -> float:
	if m <= 0:
		return 1.0 if x >= b else 0.0
	var len := (b - a) / float(m)
	return clampf((x - a - float(j) * len) / len, 0.0, 1.0)

## Faza (0 rozbiórka … 3 składanie) przy postępie `x`.
static func phase(x: float) -> int:
	for i in PHASE_ENDS.size():
		if x < float(PHASE_ENDS[i]):
			return i
	return PHASE_ENDS.size() - 1

## Postęp fazy `i` (0..1) przy postępie `x` — wypełnienie segmentu paska faz.
static func phase_progress(i: int, x: float) -> float:
	var a := 0.0 if i == 0 else float(PHASE_ENDS[i - 1])
	return clampf((x - a) / (float(PHASE_ENDS[i]) - a), 0.0, 1.0)

## Czynność trwająca teraz: {tool, target, j, m, q} — wycior / szczotka / szmatka, potem oliwiarka po wszystkim; {} poza pracą narzędzi.
func work() -> Dictionary:
	if t < CLEAN_STRIP or t >= CLEAN_OIL or reduced or jobs.is_empty():
		return {}
	var m := jobs.size()
	var scrub := t < CLEAN_SCRUB
	var a := CLEAN_STRIP if scrub else CLEAN_SCRUB
	var b := CLEAN_SCRUB if scrub else CLEAN_OIL
	var j := clampi(int((t - a) / (b - a) * float(m)), 0, m - 1)
	return {"tool": String(jobs[j]["tool"]) if scrub else "oiler", "target": int(jobs[j]["target"]), "j": j, "m": m,
		"q": job_progress(t, j, m, a, b)}

## Brud podzespołu `i` (−1 korpus) teraz: przed jego czynnością — brud sprzed czyszczenia, po niej — brud po czyszczeniu.
func dirt(i: int) -> float:
	if t < 0.0:
		return dirt0
	var q := 0.0
	for j in jobs.size():
		if int(jobs[j]["target"]) == i:
			q = maxf(q, job_progress(t, j, jobs.size(), CLEAN_STRIP, CLEAN_SCRUB))
	if reduced:
		q = smoothstep(CLEAN_STRIP, CLEAN_SCRUB, t)
	return lerpf(dirt0, dirt1, smoothstep(0.1, 0.9, q))

## Połysk oleju podzespołu `i` teraz.
func oil(i: int) -> float:
	if t < CLEAN_SCRUB:
		return oil_fade
	for j in jobs.size():
		if int(jobs[j]["target"]) == i:
			return smoothstep(0.3, 0.7, job_progress(t, j, jobs.size(), CLEAN_SCRUB, CLEAN_OIL))
	return oil_fade

## Dźwięk zdjęcia (`out`) albo założenia podzespołu danego rodzaju.
func _strip_sound(kind: String, out: bool) -> void:
	if kind in STRIP_FEED:
		foley.emit("mech_mag_release" if out else "mech_mag_in", 2 if out else 3, -10.0, 1.0)
	elif kind in STRIP_ACTION:
		foley.emit("mech_bolt_back" if out else "mech_bolt_fwd", 2 if out else 3, -10.0, 1.0)
	else:
		foley.emit("strip_click", 8, -6.0, 0.95 if out else 1.05)      # nagranie rozbiórki AK-74 (I7)

## Dźwięk narzędzia (I7) najwyżej raz na TOOL_GAP s czasu rzeczywistego — przy krótkim czyszczeniu czynności trwają ułamki sekundy.
func _tool_sound(key: String, variants: int) -> void:
	var now := Time.get_ticks_msec()
	if key == "" or (now - _tool_last < int(tool_gap * 1000.0) and _tool_last > 0):
		return
	_tool_last = now
	foley.emit(key, variants, -2.0, 1.0)

# ---------------------------------------------------------------- `player.station_act`

## Zapis czynności przy stole konserwacji: „clean|<broń>|<czas całkowity>|<upłynęło>|<brud przed>|<brud po>”. Wysyłany raz na start (i gdy
## ktoś dołącza) — odbiorca liczy postęp własnym zegarem.
static func act_string(weapon: int, total: float, elapsed: float, d0: float, d1: float) -> String:
	return "clean|%d|%.2f|%.2f|%.2f|%.2f" % [weapon, total, elapsed, d0, d1]

## Broń `weapon` wybrana na karcie konserwacji leży na stole (bez czyszczenia): „gun|<broń>”.
static func gun_act(weapon: int) -> String:
	return "gun|%d" % weapon

## Broń z `gun_act` albo −1.
static func parse_gun(act: String) -> int:
	var p := act.left(64).split("|")
	if p.size() != 2 or p[0] != "gun" or not Weapons.is_valid(int(p[1])) or Weapons.def(int(p[1])).is_melee():
		return -1
	return int(p[1])

## Broń ostrzona przy szlifierce („grind|<broń>”, service_view.gd `_send_act`) albo −1.
static func grind_weapon(act: String) -> int:
	var p := act.left(32).split("|")
	if p.size() != 2 or p[0] != "grind" or not Weapons.is_valid(int(p[1])) or not Weapons.def(int(p[1])).is_melee():
		return -1
	return int(p[1])

## Czynność z `station_act`: {weapon, total, elapsed, d0, d1}; {} — nic się nie dzieje albo zapis nie ma sensu (pole ustawia właściciel).
static func parse_act(act: String) -> Dictionary:
	var p := act.left(64).split("|")
	if p.size() != 6 or p[0] != "clean" or not Weapons.is_valid(int(p[1])) or Weapons.def(int(p[1])).is_melee():
		return {}
	return {"weapon": int(p[1]), "total": clampf(float(p[2]), 0.1, 120.0), "elapsed": clampf(float(p[3]), 0.0, 120.0),
		"d0": clampf(float(p[4]), 0.0, 1.0), "d1": clampf(float(p[5]), 0.0, 1.0)}
