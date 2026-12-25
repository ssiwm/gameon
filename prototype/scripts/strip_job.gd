extends RefCounted
## Czyszczenie broni w widoku rozłożonym (STRIP_VIEW_PLAN.md E1) — sama logika, bez węzłów sceny: które części rozchodzą się i kiedy, jakie
## narzędzie nad którą pracuje, nagar i olej części, ruch zamka przy sprawdzeniu, progi dźwięków. Wszystko jest funkcją postępu 0..1
## (`Profile.clean_time` — czas i wynik czyszczenia bez zmian), więc testy próbkują je deterministycznie. Rysuje strip_view.gd.
## Interfejs jak clean_job.gd (start / progress / tick / stop / settled), żeby station_state3d.gd prowadził oba tak samo.
## Dane układu: `art/char3d/strip/gunstrip_<klucz>.json` (tools/gun_strip.py).

signal foley(key: String, variants: int, vol_db: float, pitch: float)

const CleanJob := preload("res://scripts/clean_job.gd")

const FULL_FROM := 5.9                        ## s — od tylu trwa pełna rozbiórka; krótsze czyszczenie: cztery zespoły (magazynek, zamek, sprężyna, szkielet)
const QUICK := 3.0                            ## s — poniżej tylko dwie czynności (lufa i zamek)
const ENDS_FULL := [0.24, 0.72, 0.80, 1.0]   ## końce faz: rozbiórka, czyszczenie, oliwienie, składanie
const ENDS_FIELD := [0.28, 0.66, 0.74, 1.0]
const BUILT := 0.93                           ## broń złożona; dalej sprawdzenie zamka
const CHECK := [[0.1, "mech_bolt_back", 2, -9.0], [0.45, "mech_bolt_fwd", 3, -8.0], [0.78, "dry_fire", 0, -10.0]]     ## ułamek czasu od BUILT do końca; pompka ma własne w układzie (`action.check`)
const CANCEL := 0.4                           ## s — szybkie złożenie po przerwaniu
const SPREAD := 0.62                          ## część fazy, w której ruszają kolejne części (reszta — droga ostatniej)
const PART_GAP := 0.11                        ## s między dźwiękami części
## Dźwięki zdejmowania i zakładania; części bez wpisu są za drobne — milczą
const SOUNDS := {"mag_tube": [["mech_mag_release", 2, -10.0], ["mech_mag_in", 3, -10.0]], "slide": [["mech_bolt_back", 2, -10.0], ["mech_bolt_fwd", 3, -10.0]],
	"barrel": [["strip_click", 8, -6.0], ["strip_click", 8, -6.0]], "hammer": [["strip_click", 8, -9.0], ["strip_click", 8, -9.0]],
	"trigger": [["strip_click", 8, -10.0], ["strip_click", 8, -10.0]], "recoil_spring": [["strip_click", 8, -12.0], ["strip_click", 8, -12.0]],
	"cover": [["strip_click", 8, -5.0], ["strip_click", 8, -5.0]], "carrier": [["mech_bolt_back", 2, -10.0], ["mech_bolt_fwd", 3, -10.0]],
	"bolt": [["strip_click", 8, -8.0], ["strip_click", 8, -8.0]], "gas_tube": [["lever_clamp", 2, -9.0], ["lever_clamp", 2, -9.0]],
	"brake": [["thread_turn", 2, -10.0], ["thread_turn", 2, -10.0]], "stock": [["strip_click", 8, -8.0], ["strip_click", 8, -8.0]],
	"cleaning_rod": [["strip_click", 8, -11.0], ["strip_click", 8, -11.0]], "drum_cover": [["lever_clamp", 2, -8.0], ["lever_clamp", 2, -8.0]],
	"drum_rotor": [["strip_click", 8, -9.0], ["strip_click", 8, -9.0]], "mag_cap": [["thread_turn", 2, -7.0], ["thread_turn", 2, -7.0]],
	"mag_spring": [["strip_click", 8, -11.0], ["strip_click", 8, -11.0]], "trigger_plate": [["strip_click", 8, -6.0], ["strip_click", 8, -6.0]],
	"drum": [["strip_click", 8, -4.0], ["strip_click", 8, -4.0]], "foregrip": [["lever_clamp", 2, -8.0], ["lever_clamp", 2, -8.0]],
	"muzzle_ring": [["thread_turn", 2, -9.0], ["thread_turn", 2, -9.0]], "scope": [["lever_clamp", 2, -9.0], ["lever_clamp", 2, -9.0]],
	"front_frame": [["strip_click", 8, -6.0], ["strip_click", 8, -6.0]], "breech": [["strip_click", 8, -7.0], ["strip_click", 8, -7.0]],
	"rammer": [["mech_bolt_back", 2, -10.0], ["mech_bolt_fwd", 3, -10.0]], "barrel_nut": [["thread_turn", 2, -9.0], ["thread_turn", 2, -9.0]],
	"coil_7": [["strip_click", 8, -8.0], ["strip_click", 8, -8.0]], "coil_4": [["strip_click", 8, -10.0], ["strip_click", 8, -10.0]], "coil_1": [["strip_click", 8, -8.0], ["strip_click", 8, -8.0]],
	"cone": [["thread_turn", 2, -8.0], ["thread_turn", 2, -8.0]], "lens_out": [["strip_click", 8, -11.0], ["strip_click", 8, -11.0]],
	"cell_cover": [["lever_clamp", 2, -9.0], ["lever_clamp", 2, -9.0]], "cells": [["strip_click", 8, -8.0], ["strip_click", 8, -8.0]],
	"radiator": [["strip_click", 8, -5.0], ["strip_click", 8, -5.0]], "rod": [["strip_click", 8, -11.0], ["strip_click", 8, -11.0]],
	"tank": [["lever_clamp", 2, -7.0], ["lever_clamp", 2, -7.0]], "tank_cap": [["thread_turn", 2, -7.0], ["thread_turn", 2, -7.0]],
	"valve": [["thread_turn", 2, -9.0], ["thread_turn", 2, -9.0]], "nozzle": [["thread_turn", 2, -8.0], ["thread_turn", 2, -8.0]],
	"shroud": [["strip_click", 8, -5.0], ["strip_click", 8, -5.0]], "gas_bottle": [["strip_click", 8, -8.0], ["strip_click", 8, -8.0]],
	"harpoon": [["strip_click", 8, -6.0], ["mech_bolt_fwd", 3, -10.0]], "tip": [["thread_turn", 2, -9.0], ["thread_turn", 2, -9.0]],
	"band_lower": [["lever_clamp", 2, -8.0], ["lever_clamp", 2, -8.0]], "head": [["strip_click", 8, -6.0], ["strip_click", 8, -6.0]],
	"housing": [["strip_click", 8, -6.0], ["strip_click", 8, -6.0]], "reel": [["thread_turn", 2, -9.0], ["thread_turn", 2, -9.0]],
	"crank": [["thread_turn", 2, -10.0], ["thread_turn", 2, -10.0]], "grip": [["strip_click", 8, -7.0], ["strip_click", 8, -7.0]],
	"pump": [["mech_bolt_back", 2, -9.0], ["mech_bolt_fwd", 3, -9.0]], "magazine": [["thread_turn", 2, -10.0], ["thread_turn", 2, -10.0]]}

var data: Dictionary
var info := {}                                ## nazwa → wpis układu: bryły generatora i części z montażu (`extra`)
var full := true
var names: Array = []                         ## części, które się rozchodzą, w kolejności rozbiórki (bez szkieletu)
var works: Array = []                         ## [[narzędzie, część], …]
var oils: Array = []                          ## części dostające kroplę oleju
var ends: Array = ENDS_FULL
var built := BUILT                             ## broń złożona od tego postępu (krótkie ostrzenie broni białej: rozbiórki nie ma, praca trwa do końca)
var total := 99.0                             ## s — czas całej czynności
var core := "frame"                           ## część, która zostaje na miejscu (`core` układu; w broni białej głownia z trzpieniem)
var t := -1.0
var dirt0 := 0.0
var dirt1 := 0.0
var reduced := false
var oil_fade := 0.0                           ## połysk oleju po czyszczeniu: 1 → 0
var tool_gap := CleanJob.TOOL_GAP             ## s między dźwiękami narzędzi (testy ustawiają 0)
var part_gap := PART_GAP                      ## s między dźwiękami części (testy ustawiają 0)
var _rank := {}                               ## nazwa → numer w `names`
var _turn := {}                               ## nazwa → numer czynności w `works`, która ją czyści (brak — czyści się z całą fazą)
var _spun := false                            ## bęben po próbie stoi o komorę dalej — zostaje tak, aż widok zniknie
var _cancel_t := 0.0
var _cancel := 0.0
var _last := -1.0
var _sound_ms := {}                           ## "tool" / "part" → ms ostatniego dźwięku

## `have` — części obecne w tej broni (wariant lufy wg montażu); `total` — czas czyszczenia w sekundach (wybiera rozbiórkę).
func setup(layout: Dictionary, have: Array, secs := 99.0) -> void:
	data = layout
	total = secs
	full = total >= FULL_FROM
	ends = data.get("ends", ENDS_FULL) if full else data.get("field_ends", ENDS_FIELD)
	built = 1.0 if not full and bool(data.get("whole", false)) else BUILT
	core = String(data.get("core", "frame"))
	info = (data["parts"] as Dictionary).duplicate()
	info.merge(data.get("extra", {}))
	names = have.filter(func(n: String) -> bool: return not is_core(n) and (full or not (info[n] as Dictionary).has("with")))
	names.sort_custom(func(a: String, b: String) -> bool:
		var oa := int(info[a]["order"])
		var ob := int(info[b]["order"])
		return oa < ob if oa != ob else a < b)
	_rank.clear()
	for r in names.size():
		_rank[names[r]] = r
	works = []
	for e in (data["work"] if full else data["field_work"]):
		works.append([String(e[0]), _in(String(e[1]), have)])
	if not full and total < QUICK and not data.has("split"):
		works = works.slice(0, 2)
	oils = (data["oil"] if full else data["field_oil"]).map(func(n: String) -> String: return _in(n, have))
	_turn.clear()
	for n in info:                                               # własna czynność, a przy krótkiej rozbiórce czynność jej zespołu
		for who in ([n] if full else [n, String((info[n] as Dictionary).get("with", ""))]):
			for j in works.size():
				if String(works[j][1]) == who and not _turn.has(n):
					_turn[n] = j

## Część, od której odchodzą pozostałe: `core` układu albo jej wariant z montażu (inna głownia).
func is_core(n: String) -> bool:
	return n == core or String((info[n] as Dictionary).get("base", "")) == core

## Początek i koniec czynności `j` w fazie pracy 0..1: po równo albo wg `split` układu (tarcza dłużej niż osełka).
func share(j: int) -> Vector2:
	var sp: Array = data.get("split", [])
	if sp.size() != works.size():
		return Vector2(float(j), float(j + 1)) / float(maxi(1, works.size()))
	var a := 0.0
	for i in j:
		a += float(sp[i])
	return Vector2(a, a + float(sp[j]))

## Postęp całej czynności, przy którym czynność `j` ma postęp `q` (0..1).
func moment(j: int, q: float) -> float:
	var s := share(j)
	return lerpf(float(ends[0]), float(ends[1]), lerpf(s.x, s.y, q))

## Część `n` albo to, co stoi na jej miejscu w tej broni: wariant z montażu (`base`) albo część z własnym modelem (`replaces`).
func _in(n: String, have: Array) -> String:
	if not have.has(n):
		for h in have:
			if String((info[h] as Dictionary).get("base", "")) == n or (info[h].get("replaces", []) as Array).has(n):
				return h
	return n

func start(d0: float, d1: float, at := 0.0) -> void:
	dirt0 = clampf(d0, 0.0, 1.0)
	dirt1 = minf(dirt0, clampf(d1, 0.0, 1.0))
	t = clampf(at, 0.0, 1.0)
	_last = t if t > 0.0 else -1.0                           # od początku: pierwsza część (magazynek) też brzmi
	_cancel = 0.0
	_spun = false
	oil_fade = 0.0

func stop() -> void:
	if t < 0.0:
		return
	if t < BUILT:                                            # ostatnia klatka przed końcem ma ok. 0,99 — to już skończona czynność
		_cancel_t = t
		_cancel = 1.0
		foley.emit("mech_regrip", 2, -14.0, 1.0)
	else:
		dirt0 = dirt1
	_spun = t >= built and not reduced
	oil_fade = 1.0 if t >= float(ends[2]) else 0.0
	t = -1.0

func active() -> bool:
	return t >= 0.0

func settled() -> bool:
	return t < 0.0 and _cancel <= 0.0

func progress(x: float) -> void:
	if t < 0.0:
		return
	t = clampf(x, 0.0, 1.0)
	var m := works.size()
	for j in m:
		var own: Array = (data.get("tool_sounds", {}) as Dictionary).get(String(works[j][0]), [])
		for q: float in ([0.05, 0.5] if own.is_empty() else [0.2, 0.35, 0.5, 0.65, 0.8]):
			if _passed(moment(j, q)):
				var s: Array = CleanJob.TOOL_SOUNDS.get(String(works[j][0]), ["", 0])
				if own.is_empty():
					_play("tool", tool_gap, String(s[0]), int(s[1]), -2.0, 1.0)
				else:
					_play("tool", minf(tool_gap, 0.35), String(own[0]), int(own[1]), float(own[2]), float(own[3]))
	for j in oils.size():
		if _passed(float(ends[1]) + (float(j) + 0.45) * (float(ends[2]) - float(ends[1])) / float(oils.size())):
			foley.emit("oil_drip", 2, -4.0, 1.0)
	for r in names.size():
		var n := String((info[names[r]] as Dictionary).get("base", names[r]))
		if (info[names[r]].get("replaces", []) as Array).has("mag_tube"):
			n = "mag_tube"
		var pair: Array = (data.get("sounds", {}) as Dictionary).get(n, SOUNDS.get(n, []))
		if pair.is_empty():
			continue
		var out: Array = pair[0]
		var back: Array = pair[1]
		if _passed(float(ends[0]) * _start_of(r)):
			_play("part", part_gap, String(out[0]), int(out[1]), float(out[2]), 0.95)
		elif _passed(float(ends[2]) + (built - float(ends[2])) * (_start_of(names.size() - 1 - r) + 1.0 - SPREAD)):
			_play("part", part_gap, String(back[0]), int(back[1]), float(back[2]), 1.05)
	for c in (data["action"].get("check", CHECK) if built < 1.0 else []):
		if _passed(built + (1.0 - built) * float(c[0])):
			foley.emit(String(c[1]), int(c[2]), float(c[3]), 1.0)
	_last = t

func tick(delta: float) -> void:
	if t < 0.0:
		_cancel = maxf(0.0, _cancel - delta / CANCEL)
		oil_fade = maxf(0.0, oil_fade - delta / 1.5)

func _passed(at: float) -> bool:
	return _last < at and t >= at

func _play(slot: String, gap: float, key: String, variants: int, vol: float, pitch: float) -> void:
	var now := Time.get_ticks_msec()
	if key == "" or (_sound_ms.has(slot) and now - int(_sound_ms[slot]) < int(gap * 1000.0)):
		return
	_sound_ms[slot] = now
	foley.emit(key, variants, vol, pitch)

## Początek ruchu części nr `r` w fazie rozbiórki (0..1).
func _start_of(r: int) -> float:
	return SPREAD * float(r) / float(maxi(1, names.size()))

## Rozłożenie części `n` teraz: 0 — w broni, 1 — na swoim miejscu.
func weight(n: String) -> float:
	var r: int = _rank.get(n, -1)
	if r < 0:
		return 0.0
	if t < 0.0:
		return weight_at(_cancel_t, r) * smoothstep(0.0, 1.0, _cancel) if _cancel > 0.0 and not reduced else 0.0
	if reduced:
		return 1.0 if t > 0.0 and t < float(ends[2]) else 0.0
	return weight_at(t, r)

func weight_at(x: float, r: int) -> float:
	if x < float(ends[2]):
		var s := _start_of(r)
		return smoothstep(s, s + 1.0 - SPREAD, clampf(x / float(ends[0]), 0.0, 1.0))
	var rs := _start_of(names.size() - 1 - r)
	return 1.0 - smoothstep(rs, rs + 1.0 - SPREAD, clampf((x - float(ends[2])) / (built - float(ends[2])), 0.0, 1.0))

## Ile z układu jest rozłożone (podpisy, sprawdzenia): 0 — broń złożona, 1 — wszystko na miejscach.
func open() -> float:
	var w := 1.0
	for n in names:
		w = minf(w, weight(n))
	return w if not names.is_empty() else 0.0

## Postęp czynności `j` (0..1): 0 przed nią, 1 po niej; po przerwaniu cofa się razem ze składaniem.
func through(j: int) -> float:
	var x := t if t >= 0.0 else (_cancel_t if _cancel > 0.0 else 0.0)
	var a := moment(j, 0.0)
	var b := moment(j, 1.0)
	return clampf((x - a) / maxf(b - a, 0.0001), 0.0, 1.0)

## Szybkie złożenie po przerwaniu: 1 → 0; 0 — nic się nie cofa.
func undoing() -> float:
	return _cancel if t < 0.0 else 0.0

## Końce faz ostrzenia z rozbiórką: rozbiórka, tarcza, osełka, olej, składanie (work_bar.gd).
func sharpen_ends() -> Array:
	return [ends[0], moment(0, 1.0), moment(1, 1.0), ends[2], 1.0]

## Czynność narzędzia teraz: {tool, part, q, j, m} albo {}.
func work() -> Dictionary:
	if t < float(ends[0]) or t >= float(ends[2]) or reduced:
		return {}
	var scrub := t < float(ends[1])
	var list: Array = works if scrub else oils
	if list.is_empty():
		return {}
	var a := float(ends[0]) if scrub else float(ends[1])
	var b := float(ends[1]) if scrub else float(ends[2])
	var f := (t - a) / (b - a) * float(list.size())
	var j := clampi(int(f), 0, list.size() - 1)
	if scrub and data.has("split"):
		j = 0
		while j < list.size() - 1 and (t - a) / (b - a) >= share(j).y:
			j += 1
		f = float(j) + inverse_lerp(share(j).x, share(j).y, (t - a) / (b - a))
	return {"tool": String(works[j][0]) if scrub else "oil", "part": String(works[j][1]) if scrub else String(oils[j]), "q": clampf(f - float(j), 0.0, 1.0),
		"j": j, "m": list.size()}

## Postęp czyszczenia części `n` 0..1: własna czynność, przy krótkiej rozbiórce czynność jej zespołu, a drobnica — razem z całą fazą.
func cleaned(n: String) -> float:
	if t < 0.0:
		return 0.0
	var all := clampf((t - float(ends[0])) / (float(ends[1]) - float(ends[0])), 0.0, 1.0)
	if reduced:
		return all
	var j: int = _turn.get(n, -1)
	return all if j < 0 else clampf(inverse_lerp(share(j).x, share(j).y, all), 0.0, 1.0)

## Nagar części `n` teraz (0..1): stan broni × ile go zbiera część (`soot`; reszta — sam kurz i olej).
func dirt(n: String) -> float:
	var k := float((info[n] as Dictionary).get("soot", 0.35))
	return k * (dirt0 if t < 0.0 else lerpf(dirt0, dirt1, smoothstep(0.08, 0.92, cleaned(n))))

func done(n: String) -> bool:
	return t >= 0.0 and cleaned(n) >= 1.0

## Olej na części `n`.
func oil(n: String) -> float:
	if t < 0.0 or t >= float(ends[2]):
		return maxf(oil_fade, 1.0 if t >= 0.0 else 0.0)
	var j := oils.find(n)
	if j < 0 or t < float(ends[1]):
		return 0.0
	return smoothstep(0.4, 0.9, (t - float(ends[1])) / (float(ends[2]) - float(ends[1])) * float(oils.size()) - float(j))

## Zamek cofnięty przy sprawdzeniu [mm] (0 — zamknięty).
func slide() -> float:
	if t < built or built >= 1.0 or reduced:
		return 0.0
	var f := (t - built) / (1.0 - built)
	return float(data["action"]["travel"]) * smoothstep(0.1, 0.28, f) * (1.0 - smoothstep(0.43, 0.5, f))

## Obrót bębna rewolweru przy sprawdzeniu: 0 → 1 (o jedną komorę, `action.spin.deg`).
func spin() -> float:
	if t < 0.0:
		return 1.0 if _spun else 0.0
	return smoothstep(0.08, 0.40, (t - built) / (1.0 - built)) if t >= built and built < 1.0 and not reduced else 0.0

## Kurek odwiedziony przy sprawdzeniu: razem z bębnem w tył, przed końcem spada.
func cock() -> float:
	if t < built or built >= 1.0 or reduced:
		return 0.0
	var f := (t - built) / (1.0 - built)
	return smoothstep(0.08, 0.40, f) * (1.0 - smoothstep(0.75, 0.80, f))
