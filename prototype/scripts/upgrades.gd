extends RefCounted
## Jeden słownik ulepszeń broni (UPGRADES_CLARITY_PLAN.md §6.1, E0): etap części, tekst, kolor, stanowisko i łączny koszt w jednym
## miejscu — ława, pracownia, tokarka, szafa strzelnicy, raport i teczka ROZWÓJ biorą napis stąd, więc ten sam stan części ma wszędzie
## tę samą nazwę. Statyczny, bez własnego stanu: czyta Scrap (drużyna: odblokowania, zlecenia, bank, próbki), Profile (mój montaż)
## i Parts (katalog). Teksty po angielsku, tłumaczenie przez TranslationServer (ui.csv / plural.csv).
##
## Klasa wymiany (D11, wzór DRG): część zawsze ma minus, ale karta mówi jednym słowem, czy koszt jest lekki, czy ciężki. Drobny minus
## (masa < 0,5 kg, czas < 0,2 s) nie liczy się; każdy inny = 1 punkt, +1 przy ≥ 30%, ≥ 0,5 s, ≥ 3 m albo ≥ 1,5 kg. 0 pkt — LEKKI,
## 1–2 — WYRAŹNY, 3+ — CIĘŻKI. Zmiany pól liczy `changes` — ta sama tabela, z której rysuje karta ławy (bench_view.gd).

const Parts := preload("res://scripts/parts.gd")
const Weapons := preload("res://scripts/weapons.gd")
const UiTheme := preload("res://scripts/ui_theme.gd")
const WeaponDefinition := preload("res://scripts/weapon_def.gd")

enum Stage { LOCKED, BUY, ORDER, SHORT, FOUND, RESEARCH, QUEUED, SCHEMATIC, MACHINING, OWNED, FITTED }
enum Trade { LIGHT, MARKED, HEAVY }

## Nazwy etapów (dziennik, testy) w kolejności Stage.
const STAGE_IDS := ["locked", "buy", "order", "short", "found", "research", "queued", "schematic", "machining", "owned", "fitted"]
## Napis etapu (wielkie litery, jak tabliczki kart).
const STAGE_LABELS := ["WEAPON LOCKED", "TO BUY", "TO ORDER", "NOT ENOUGH", "FOUND", "IN RESEARCH", "WAITING FOR THE LATHE", "SCHEMATIC",
	"ON THE LATHE", "PART READY", "MOUNTED"]
## Ikona etapu (klucz dla widoków; kształt odróżnia etapy także bez koloru — ryzyko „za dużo kolorów” w §6.3).
const STAGE_ICONS := ["lock", "coin", "coin", "dash", "star", "clock", "clock", "sheet", "clock", "ring", "dot"]
const TRADE_LABELS := ["LIGHT COST", "MARKED COST", "HEAVY COST"]
## Progi klasy wymiany (D11): drobny minus poniżej `trivial_*`, dodatkowy punkt od `big_*`.
const TRADE_LIMITS := {"trivial_kg": 0.5, "trivial_s": 0.2, "big_pct": 30.0, "big_s": 0.5, "big_m": 3.0, "big_kg": 1.5, "marked": 1, "heavy": 3}
## Udanych misji od zlecenia części broni specjalnej do gotowej: badanie + toczenie.
const LAB_MISSIONS := 2
## Nazwy stanowisk w tekstach „następnego kroku”.
const STATIONS := {"bench": "BENCH", "lab": "LAB", "lathe": "LATHE"}

## Pola porównania części (BENCH_CLARITY_PLAN.md C1): pole → [etykieta, zapis różnicy, rola przy zysku]. Zapis: "pct" — zmiana względna,
## "s" — sekundy, "kg", "n" — sztuki, "m" — metry z pikseli (÷16), "m1" — metry, "rate" — tempo ognia z `cooldown`, "bool" — bez oceny.
## Pola spoza tabeli bierzemy z `workshop_ui.PART_METRICS` (zapis z formatu: „ s” → s, „ m” → m, „%d” → n, inaczej pct; rola „special”).
## `dmg` i `range` to pola złożone: obrażenia z pociskami / wybuchem, zasięg z `range_m()` (u broni białej — `reach`).
const DELTA_FIELDS := {
	"dmg": ["Damage", "pct", "power"], "cooldown": ["Fire rate", "rate", "fire rate"], "mag": ["Magazine", "n", "capacity"],
	"range": ["Range", "m1", "range"], "falloff_start": ["Full-damage range", "m", "range"], "speed": ["Projectile speed", "pct", "range"],
	"jitter_deg": ["Spread", "pct", "accuracy"], "spread_deg": ["Spread", "pct", "accuracy"], "bloom_per_shot": ["Bloom", "pct", "accuracy"],
	"bloom_max": ["Bloom", "pct", "accuracy"], "cam_kick": ["Recoil", "pct", "control"], "shake": ["Camera shake", "pct", "control"],
	"n_max": ["Noise", "pct", "stealth"], "n_min": ["Noise", "pct", "stealth"], "flash_size": ["Flash radius", "pct", "stealth"],
	"flash_light": ["Flash radius", "pct", "stealth"], "draw_time": ["Draw", "s", "speed"], "reload_time": ["Reload", "s", "speed"],
	"charge_time": ["Charge time", "s", "speed"], "mass": ["Mass", "kg", "speed"], "pierce": ["Penetration", "n", "piercing"],
	"wall_pierce": ["Wall penetration", "m", "piercing"], "heat_gain": ["Heating", "pct", "special"], "barrel_heat": ["Heating", "pct", "special"],
	"stun": ["Stun duration", "s", "power"], "knock": ["Impact push speed", "pct", "power"], "ignite": ["Burn duration", "s", "power"],
	"blast_radius": ["Blast radius", "pct", "power"], "arc_deg": ["Swing half arc", "pct", "range"], "cluster": ["Cluster bomblets", "n", "power"], "auto": ["Automatic fire", "bool", ""],
}
## Pola bez własnego wiersza: liczą się w polu złożonym (`dmg`, `range`) albo w innym wierszu (tłumik → hałas).
const DELTA_SKIP := ["suppressor"]
const DELTA_DMG := ["damage", "pellets", "blast_damage"]
const DELTA_RANGE := ["range_px", "reach"]

static var _metrics: Dictionary = {}
static var _trade_cache: Dictionary = {}

static func _tr(s: String) -> String:
	return String(TranslationServer.translate(s))

static func _trn(one: String, many: String, n: int) -> String:
	return String(TranslationServer.translate_plural(one, many, n)) % n

## Broń części `id` (indeks Weapons; -1 — nieznana).
static func weapon_of(id: String) -> int:
	return Weapons.index_of(String(Parts.get_part(id).get("weapon", "")))

## Krótka nazwa części do węzłów i list (pole `short`, ≤ 16 znaków po angielsku i po polsku; bez pola — pełna nazwa), przetłumaczona.
static func short_name(id: String) -> String:
	var p := Parts.get_part(id)
	return _tr(String(p.get("short", p.get("name", id))))

## Pełna nazwa części, przetłumaczona.
static func part_name(id: String) -> String:
	return _tr(String(Parts.get_part(id).get("name", id)))

## Łączny koszt drogi części dla `peer_id` (perk Kowala jak dziś): {scrap, samples, missions}. Ława — cena części; broń specjalna —
## badanie + toczenie (próbki, ½ + ¼ ceny, 2 misje); znaleziony schemat — samo toczenie.
static func total_cost(id: String, peer_id := -1) -> Dictionary:
	if not Scrap.is_lab_part(id):
		return {"scrap": Scrap.part_cost(id, peer_id), "samples": 0, "missions": 0}
	if Scrap.schematics.has(id):
		return {"scrap": Scrap.machine_price(id, peer_id), "samples": 0, "missions": 1}
	var rc: Vector2i = Scrap.research_cost(id, peer_id)
	return {"scrap": rc.y + Scrap.machine_price(id, peer_id), "samples": rc.x, "missions": LAB_MISSIONS}

## Etap części `id` dla gracza `peer_id` (-1 — lokalny; montaż zawsze lokalny — Profile.fits). Pierwszy pasujący od najdalszego:
## zamontowana > gotowa > na tokarce > czeka na tokarkę > schemat > badanie > znaleziona > zablokowana broń > stać cię / brakuje.
static func stage(id: String, peer_id := -1) -> int:
	var p := Parts.get_part(id)
	if p.is_empty():
		return Stage.LOCKED
	var key := String(p["weapon"])
	if Scrap.has_part(id):
		return Stage.FITTED if Profile.fitted(key, String(p["slot"])) == id else Stage.OWNED
	if Scrap.lathe.has(id):
		return Stage.MACHINING
	if Scrap.schematics.has(id):
		return Stage.QUEUED if _chained(id) else Stage.SCHEMATIC
	if Scrap.research.has(id):
		return Stage.RESEARCH
	if Scrap.found.has(id):
		return Stage.FOUND
	var w := weapon_of(id)
	if w < 0 or not Scrap.is_unlocked(w):
		return Stage.LOCKED
	var c := total_cost(id, peer_id)
	if Scrap.bank < int(c["scrap"]) or Scrap.samples < int(c["samples"]):
		return Stage.SHORT
	return Stage.ORDER if Scrap.is_lab_part(id) else Stage.BUY

## Czy schemat `id` należy do zlecenia łączonego (E3: tokarka bierze go sama). Do E3 — zawsze nie.
static func _chained(id: String) -> bool:
	var chain = Scrap.get("chain")
	return chain is Dictionary and (chain as Dictionary).has(id)

## Stanowisko następnego kroku części w etapie `st`: "bench" / "lab" / "lathe" / "" (misja, nic do zrobienia).
static func station_of(id: String, st: int) -> String:
	match st:
		Stage.BUY, Stage.OWNED, Stage.FITTED, Stage.LOCKED:
			return "bench"
		Stage.ORDER, Stage.RESEARCH:
			return "lab"
		Stage.SCHEMATIC, Stage.QUEUED, Stage.MACHINING:
			return "lathe"
		Stage.SHORT:
			return "lab" if Scrap.is_lab_part(id) else "bench"
	return ""

## Kolor etapu (UiTheme; na papierze stanowiska): zielony — mam, bursztyn — mogę teraz, mgła — w toku, wyblakły tusz — brakuje / zablokowane.
static func color_of(st: int) -> Color:
	match st:
		Stage.FITTED, Stage.OWNED:
			return UiTheme.INK_GAIN
		Stage.BUY, Stage.ORDER, Stage.FOUND, Stage.SCHEMATIC:
			return UiTheme.ACCENT
		Stage.RESEARCH, Stage.QUEUED, Stage.MACHINING:
			return UiTheme.CALM
	return UiTheme.INK_MUTED

## Koszt jako tekst: „2 próbki · 200 złomu · 2 misje” (pomija zera).
static func cost_text(c: Dictionary) -> String:
	var bits: Array[String] = []
	if int(c.get("samples", 0)) > 0:
		bits.append(_trn("%d sample", "%d samples", int(c["samples"])))
	bits.append(_tr("%d scrap") % int(c.get("scrap", 0)))
	if int(c.get("missions", 0)) > 0:
		bits.append(_trn("%d mission", "%d missions", int(c["missions"])))
	return "  ·  ".join(bits)

## Czego brakuje: „20 złomu i 1 próbki” — tylko brakujące waluty.
static func short_text(short_scrap: int, short_samples: int) -> String:
	if short_scrap > 0 and short_samples > 0:
		return _tr("%s and %s") % [_tr("%d scrap") % short_scrap, _trn("%d sample", "%d samples", short_samples)]
	if short_samples > 0:
		return _trn("%d sample", "%d samples", short_samples)
	return _tr("%d scrap") % short_scrap

## Pełny stan części `id` dla `peer_id`: {stage, id (nazwa etapu), station, scrap, samples, missions (łączny koszt drogi), short_scrap,
## short_samples, label (napis etapu), next (następny krok z miejscem i ceną), color, icon}.
static func state(id: String, peer_id := -1) -> Dictionary:
	var st := stage(id, peer_id)
	var c := total_cost(id, peer_id) if Parts.is_valid(id) else {"scrap": 0, "samples": 0, "missions": 0}
	var short_scrap := maxi(0, int(c["scrap"]) - Scrap.bank)
	var short_samples := maxi(0, int(c["samples"]) - Scrap.samples)
	var next := next_text(id, st, peer_id)
	return {"stage": st, "id": String(STAGE_IDS[st]), "station": station_of(id, st), "scrap": int(c["scrap"]), "samples": int(c["samples"]),
		"missions": int(c["missions"]), "short_scrap": short_scrap, "short_samples": short_samples, "label": _tr(String(STAGE_LABELS[st])),
		"next": next, "color": color_of(st), "icon": String(STAGE_ICONS[st])}

## Następny krok części `id` w etapie `st` (z miejscem i ceną; `state` dla etapu bieżącego). Toasty podają etap jawnie — u klienta
## stan banku może dojść po komunikacie.
static func next_text(id: String, st: int, peer_id := -1) -> String:
	var c := total_cost(id, peer_id) if Parts.is_valid(id) else {"scrap": 0, "samples": 0, "missions": 0}
	match st:
		Stage.LOCKED:
			var w := weapon_of(id)
			return Scrap.lock_text(w) if w >= 0 else ""
		Stage.BUY:
			return _tr("Buy at the bench  ·  %s") % cost_text(c)
		Stage.ORDER:
			return _tr("Order at the lab  ·  %s") % cost_text(c)
		Stage.SHORT:
			return _tr("Missing: %s") % short_text(maxi(0, int(c["scrap"]) - Scrap.bank), maxi(0, int(c["samples"]) - Scrap.samples))
		Stage.FOUND:
			return _tr("Schematic after extraction") if Scrap.is_lab_part(id) else _tr("Yours after extraction")
		Stage.RESEARCH:
			return _tr("Schematic after the mission")
		Stage.QUEUED:
			return _tr("The lathe takes it when a slot is free")
		Stage.SCHEMATIC:
			return _tr("Order machining at the lathe  ·  %s") % (_tr("%d scrap") % Scrap.machine_price(id, peer_id))
		Stage.MACHINING:
			return _tr("Ready after the mission")
		Stage.OWNED:
			return _tr("Fit it at the bench for free")
		Stage.FITTED:
			return _tr("On your weapon")
	return ""

## Etap i następny krok jednym wierszem („Znaleziona · Schemat po ekstrakcji”) — podpisy toastów części.
static func stage_line(id: String, st: int) -> String:
	return "%s  ·  %s" % [stage_word(st), next_text(id, st)]

## Napis etapu `st` w zdaniu („Na tokarce”) — listy stanowisk, szafa strzelnicy i toasty mówią tym samym słowem co teczka (E2).
static func stage_word(st: int) -> String:
	var s := _tr(String(STAGE_LABELS[clampi(st, 0, STAGE_LABELS.size() - 1)])).to_lower()
	return s.left(1).to_upper() + s.substr(1)

## Krótki stan części `id` w wierszu listy (E2): napis etapu, a gdy jest co zapłacić — koszt („Do kupienia · 160 złomu”,
## „Do zlecenia · 2 próbki · 200 złomu”, „Schemat · 65 złomu”, „Brakuje · 20 złomu”).
static func tag(id: String, peer_id := -1) -> String:
	var s := state(id, peer_id)
	var st := int(s["stage"])
	var word := stage_word(st)
	match st:
		Stage.BUY, Stage.SCHEMATIC:
			return "%s  ·  %s" % [word, _tr("%d scrap") % int(s["scrap"])]
		Stage.ORDER:
			return "%s  ·  %s" % [word, cost_text({"samples": int(s["samples"]), "scrap": int(s["scrap"])})]
		Stage.SHORT:
			return "%s  ·  %s" % [word, short_text(int(s["short_scrap"]), int(s["short_samples"]))]
	return word

## Kolor tekstu etapu na papierze stanowiska (tusz, nie farba z teczki): mam — zysk, mogę teraz — cena, w toku — tusz, reszta — wyblakły.
static func ink_of(st: int) -> Color:
	match st:
		Stage.FITTED, Stage.OWNED:
			return UiTheme.INK_GAIN
		Stage.BUY, Stage.ORDER, Stage.SCHEMATIC, Stage.FOUND:
			return UiTheme.INK_PRICE
		Stage.RESEARCH, Stage.QUEUED, Stage.MACHINING:
			return UiTheme.INK
	return UiTheme.INK_MUTED

## Zmiany listy `rows` bez drobnych minusów (D11: karta pokazuje je zwinięte w jednym wierszu „drobne: …”).
static func without_trivial(rows: Array) -> Array:
	return rows.filter(func(c: Dictionary) -> bool: return not is_trivial(c))

## Grupa stanowiska kryjówki, przy którym cel `id` można teraz posunąć (E4, P4: bursztynowy klawisz [E] i podpis paska akcji):
## "workshop" (kup / zamontuj), "lab_bench" (zleć), "lathe_bench" (toczenie ze schematu, gdy stać); "" — nic do zrobienia (brakuje, w toku).
static func goal_station(id: String, peer_id := -1) -> String:
	if id == "" or not Parts.is_valid(id):
		return ""
	match stage(id, peer_id):
		Stage.BUY, Stage.OWNED:
			return "workshop"
		Stage.ORDER:
			return "lab_bench"
		Stage.SCHEMATIC:
			return "lathe_bench" if Scrap.bank >= Scrap.machine_price(id, peer_id) else ""
	return ""

## Podpis paska akcji przy stanowisku celu („CEL · Soczewka skupiająca — zleć tutaj”); "" — cel nie posuwa się przy tym stanowisku.
static func goal_caption(id: String, group: String) -> String:
	if group == "" or goal_station(id) != group:
		return ""
	var verb := ""
	match stage(id):
		Stage.BUY:
			verb = _tr("buy it here")
		Stage.OWNED:
			verb = _tr("fit it here")
		Stage.ORDER:
			verb = _tr("order it here")
		Stage.SCHEMATIC:
			verb = _tr("machine it here")
	return _tr("TARGET  ·  %s  —  %s") % [part_name(id), verb]

## Wiersz odprawy (karta tytułowa misji, E4): cel i to, czego mu brakuje albo co go czeka („CEL — Soczewka: Brakuje: 1 próbka · próbki dają
## elity, bossowie i cele poboczne”).
static func briefing_line(id: String) -> String:
	if id == "" or not Parts.is_valid(id):
		return ""
	var s := state(id)
	var line := _tr("TARGET — %s: %s") % [part_name(id), String(s["next"])]
	if int(s["short_samples"]) > 0 and int(s["stage"]) == Stage.SHORT:
		line += "  ·  " + _tr("Elites, bosses and side goals drop samples.")
	return line

## Podsumowanie broni `key` (wiersz teczki, kafel): {owned (drużyna ma), fitted (u mnie), total, can_now (stać cię teraz: BUY / ORDER /
## SCHEMATIC przy dość złomu), busy (w toku), locked_reason ("" — dostępna)}.
static func weapon_summary(key: String, peer_id := -1) -> Dictionary:
	var out := {"owned": 0, "fitted": 0, "total": 0, "can_now": 0, "busy": 0, "locked_reason": ""}
	var w := Weapons.index_of(key)
	if w >= 0 and not Scrap.is_unlocked(w):
		out["locked_reason"] = Scrap.lock_text(w)
	for p in Parts.of(key):
		var id := String(p["id"])
		var st := stage(id, peer_id)
		out["total"] = int(out["total"]) + 1
		if st == Stage.OWNED or st == Stage.FITTED:
			out["owned"] = int(out["owned"]) + 1
		if st == Stage.FITTED:
			out["fitted"] = int(out["fitted"]) + 1
		if st == Stage.BUY or st == Stage.ORDER or (st == Stage.SCHEMATIC and Scrap.bank >= int(total_cost(id, peer_id)["scrap"])):
			out["can_now"] = int(out["can_now"]) + 1
		if st == Stage.RESEARCH or st == Stage.QUEUED or st == Stage.MACHINING:
			out["busy"] = int(out["busy"]) + 1
	return out

## Postęp celu (P4): {scrap: [mam, trzeba], samples: [mam, trzeba], ready (stać na następny krok albo już w drodze / gotowa)}.
static func target_progress(id: String, peer_id := -1) -> Dictionary:
	var c := total_cost(id, peer_id)
	var st := stage(id, peer_id)
	var done := st in [Stage.FOUND, Stage.RESEARCH, Stage.QUEUED, Stage.MACHINING, Stage.OWNED, Stage.FITTED]
	return {"scrap": [mini(Scrap.bank, int(c["scrap"])), int(c["scrap"])], "samples": [mini(Scrap.samples, int(c["samples"])), int(c["samples"])],
		"ready": done or st in [Stage.BUY, Stage.ORDER] or (st == Stage.SCHEMATIC and Scrap.bank >= int(c["scrap"])), "stage": st}

# ---------------------------------------------------------------- zmiany pól i klasa wymiany (D11)

static func _part_metrics() -> Dictionary:
	if _metrics.is_empty():
		_metrics = load("res://scripts/workshop_ui.gd").PART_METRICS      # load, nie preload: workshop_ui wciąga panele, które wołają Upgrades
	return _metrics

## Zmiany między definicjami `before` i `after` na polach części broni `key` (+ masa, obrażenia, zasięg): lista {field, label, text,
## kind (−1 / 0 / 1), size (względna wielkość 0..1), role, a / b (wartości przed i po), lower (mniej = lepiej), bool, how (zapis)},
## malejąco wg wielkości; jedna pozycja na etykietę — większa zmiana wygrywa.
static func changes(key: String, before: RefCounted, after: RefCounted) -> Array:
	var metrics := _part_metrics()
	var fields := {"dmg": true, "range": true, "mass": true}
	for part in Parts.of(key):
		for modifier in part.get("mods", []):
			var f := String(modifier[0])
			if DELTA_RANGE.has(f):
				f = "range"
			elif DELTA_DMG.has(f):
				f = "dmg"
			if not DELTA_SKIP.has(f):
				fields[f] = true
	var by_label := {}
	for f: String in fields:
		var spec: Array = DELTA_FIELDS.get(f, [])
		if spec.is_empty():
			if not metrics.has(f) or String(metrics[f][1]) == "bool":
				continue
			var fmt := String(metrics[f][1])
			spec = [String(metrics[f][0]), "s" if fmt.ends_with(" s") else ("m" if fmt.ends_with(" m") else ("n" if fmt == "%d" else "pct")), "special"]
		var a := field_value(before, f)
		var b := field_value(after, f)
		if is_equal_approx(a, b):
			continue
		var how := String(spec[1])
		var lower: bool = Parts.LOWER_IS_BETTER.has(f) or f == "ammo_per_shot"
		var kind := 0
		if how != "bool":
			kind = int(signf((b - a) * (-1.0 if lower else 1.0)))
		var size := minf(absf(b - a) / maxf(absf(a), 0.0001), 1.0)
		if how == "rate":
			size = minf(absf(a / maxf(b, 0.0001) - 1.0), 1.0)
		var label := _tr(String(spec[0]))
		if f == "range" and before.is_melee():
			label = _tr("Reach")
		var row := {"field": f, "label": label, "text": delta_text(how, a, b), "kind": kind, "size": size, "role": String(spec[2]),
			"a": a, "b": b, "lower": lower, "bool": how == "bool", "how": how}
		if not by_label.has(label) or float(by_label[label]["size"]) < size:
			by_label[label] = row
	var out: Array = by_label.values()
	out.sort_custom(func(x: Dictionary, y: Dictionary) -> bool: return float(x["size"]) > float(y["size"]))
	return out

## Wartość pola `f` definicji `d` (pola złożone `dmg`, `range`; tryb ognia jako 0 / 1).
static func field_value(d: RefCounted, f: String) -> float:
	match f:
		"dmg":
			return float(d.blast_damage) if d.kind == WeaponDefinition.Kind.LAUNCHER else float(d.damage) * float(maxi(int(d.pellets), 1))
		"range":
			return float(d.range_m())
		"auto":
			return 1.0 if d.get("auto") else 0.0
	return float(d.get(f))

## Różnica z `a` do `b` jako tekst karty: „−40%”, „+0,10 s”, „−0,15 kg”, „+2”, „−3 m”, „Tak” (liczby przez `UiTheme.num_text`).
static func delta_text(how: String, a: float, b: float) -> String:
	var d := b - a
	var text := ""
	match how:
		"pct":
			text = ("%+d%%" % roundi((b / a - 1.0) * 100.0)) if absf(a) > 0.0001 else "%+.2f" % d
		"rate":
			text = "%+d%%" % roundi((a / maxf(b, 0.0001) - 1.0) * 100.0)
		"s":
			text = "%+.2f s" % d
		"kg":
			text = "%+.2f kg" % d
		"n":
			text = "%+d" % roundi(d)
		"m":
			text = "%+.2f m" % (d / 16.0)
		"m1":
			text = ("%+d m" % roundi(d)) if absf(d - roundf(d)) < 0.05 else "%+.1f m" % d
		"bool":
			text = _tr("Yes") if b != 0.0 else _tr("No")
	return UiTheme.num_text(text.replace("-", "−"))

## Wielkość minusa w jednostce zapisu: [wartość, jednostka "pct" / "s" / "m" / "kg" / ""] (do progów D11).
static func _minus_size(c: Dictionary) -> Array:
	var a := float(c["a"])
	var b := float(c["b"])
	match String(c["how"]):
		"pct":
			return [absf(b / a - 1.0) * 100.0, "pct"] if absf(a) > 0.0001 else [absf(b - a), ""]
		"rate":
			return [absf(a / maxf(b, 0.0001) - 1.0) * 100.0, "pct"]
		"s":
			return [absf(b - a), "s"]
		"kg":
			return [absf(b - a), "kg"]
		"m":
			return [absf(b - a) / 16.0, "m"]
		"m1":
			return [absf(b - a), "m"]
	return [absf(b - a), ""]

## Czy minus `c` (wiersz `changes`) jest drobny: masa < 0,5 kg albo czas < 0,2 s.
static func is_trivial(c: Dictionary) -> bool:
	if int(c["kind"]) >= 0:
		return false
	var sz := _minus_size(c)
	return (String(sz[1]) == "kg" and float(sz[0]) < float(TRADE_LIMITS["trivial_kg"])) or (String(sz[1]) == "s" and float(sz[0]) < float(TRADE_LIMITS["trivial_s"]))

## Punkty kosztu listy zmian (D11): każdy niedrobny minus 1, +1 przy dużym.
static func trade_points(rows: Array) -> int:
	var pts := 0
	for c: Dictionary in rows:
		if int(c["kind"]) >= 0 or is_trivial(c):
			continue
		var sz := _minus_size(c)
		var v := float(sz[0])
		var big := false
		match String(sz[1]):
			"pct":
				big = v >= float(TRADE_LIMITS["big_pct"]) - 0.001
			"s":
				big = v >= float(TRADE_LIMITS["big_s"]) - 0.001
			"m":
				big = v >= float(TRADE_LIMITS["big_m"]) - 0.001
			"kg":
				big = v >= float(TRADE_LIMITS["big_kg"]) - 0.001
		pts += 2 if big else 1
	return pts

## Zmiany samej części `id` względem fabrycznej broni (naboje zwykłe) — podstawa klasy wymiany i roli.
static func part_changes(id: String) -> Array:
	var p := Parts.get_part(id)
	var w := weapon_of(id)
	if p.is_empty() or w < 0:
		return []
	var key := String(p["weapon"])
	var before := Weapons.def_build(w, Weapons.build_of(0, Parts.encode(key, {})))
	var after := Weapons.def_build(w, Weapons.build_of(0, Parts.encode(key, {String(p["slot"]): id})))
	return changes(key, before, after)

## Klasa wymiany części `id` (Trade.LIGHT / MARKED / HEAVY).
static func trade_class(id: String) -> int:
	if _trade_cache.has(id):
		return int(_trade_cache[id])
	var pts := trade_points(part_changes(id))
	var cls := Trade.LIGHT if pts < int(TRADE_LIMITS["marked"]) else (Trade.MARKED if pts < int(TRADE_LIMITS["heavy"]) else Trade.HEAVY)
	_trade_cache[id] = cls
	return cls

## Napis klasy wymiany („LEKKI KOSZT”).
static func trade_label(cls: int) -> String:
	return _tr(String(TRADE_LABELS[clampi(cls, 0, TRADE_LABELS.size() - 1)]))

## Kolor klasy wymiany na papierze: lekki — zysk, wyraźny — cena, ciężki — koszt.
static func trade_color(cls: int) -> Color:
	var inks: Array[Color] = [UiTheme.INK_GAIN, UiTheme.INK_PRICE, UiTheme.INK_COST]
	return inks[clampi(cls, 0, 2)]

## Drobne minusy listy zmian jako jeden wiersz: „masa +0,45 kg, dobycie +0,05 s” ("" — brak).
static func trivial_text(rows: Array) -> String:
	var bits: Array[String] = []
	for c: Dictionary in rows:
		if is_trivial(c):
			bits.append("%s %s" % [String(c["label"]).to_lower(), String(c["text"])])
	return ", ".join(bits)

# ---------------------------------------------------------------- zalecane zestawy (E6, D6)

## Zmiany zestawu `ids` broni `key` względem fabrycznej (Upgrades.changes; nabój standardowy).
static func build_changes(key: String, ids: Array) -> Array:
	var w := Weapons.index_of(key)
	if w < 0:
		return []
	var before := Weapons.def_build(w, Weapons.build_of(0, Parts.encode(key, {})))
	var after := Weapons.def_build(w, Weapons.build_of(0, Parts.encode_ids(key, ids)))
	return changes(key, before, after)

## Słowa roli zestawu w kolejności zysków (bez powtórzeń, nieprzetłumaczone).
static func build_roles(key: String, ids: Array) -> Array:
	var out: Array = []
	for c: Dictionary in build_changes(key, ids):
		var r := String(c["role"])
		if int(c["kind"]) > 0 and r != "" and r != "special" and not out.has(r):
			out.append(r)
	return out

## Nazwa zalecanego zestawu `i` broni `key`: słowo roli z największego zysku (CELNOŚĆ, CISZA…), wielkimi literami; drugi zestaw
## bierze następne słowo, gdy pierwsze powtarza nazwę pierwszego zestawu.
static func build_name(key: String, i: int) -> String:
	var bl := Parts.builds_of(key)
	if i < 0 or i >= bl.size():
		return ""
	var roles := build_roles(key, bl[i])
	if i == 1 and not roles.is_empty() and bl.size() > 1:
		var first := build_roles(key, bl[0])
		if not first.is_empty() and String(roles[0]) == String(first[0]) and roles.size() > 1:
			roles.pop_front()
	return _tr(String(roles[0])).to_upper() if not roles.is_empty() else _tr("Set %d") % (i + 1)

## Stan zalecanego zestawu `i` broni `key`: {ids, name, owned (drużyna ma), missing, scrap / samples (łączny koszt brakujących),
## fitted (cały zestaw zamontowany u mnie), complete (drużyna ma wszystko)}.
static func build_info(key: String, i: int) -> Dictionary:
	var bl := Parts.builds_of(key)
	if i < 0 or i >= bl.size():
		return {}
	var ids: Array = bl[i]
	var owned: Array = []
	var missing: Array = []
	var scrap := 0
	var samples := 0
	var fitted := true
	for id in ids:
		var sid := String(id)
		if Scrap.has_part(sid):
			owned.append(sid)
		else:
			missing.append(sid)
			var c := total_cost(sid)
			scrap += int(c["scrap"])
			samples += int(c["samples"])
		if Profile.fitted(key, String(Parts.get_part(sid)["slot"])) != sid:
			fitted = false
	return {"ids": ids, "name": build_name(key, i), "owned": owned, "missing": missing, "scrap": scrap, "samples": samples,
		"fitted": fitted, "complete": missing.is_empty()}

# ---------------------------------------------------------------- pierwsza wizyta i kodeks (E7, P7, D10)

## Znacznik w Profile.seen: karta „Jak ulepszać broń” była już pokazana tej postaci.
const GUIDE_KEY := "guide:upgrades"
## Testy headless (Profile.persist == false) nie dostają karty pierwszej wizyty — zasłaniałaby ławę i pracownię w testach,
## które jej nie dotyczą (geody, broń, zrzuty). Test karty (`workshop_test._upgrade_guide`) włącza ją tą flagą.
static var guide_in_tests := false
## Krótki opis etapu (słownik karty i kodeksu), w kolejności Stage.
const STAGE_HELP := ["the weapon itself is locked — unlock it at the bench first", "pay scrap at the bench — the part is the squad's at once",
	"the lab can study it: samples and scrap, then the lathe", "not enough scrap or samples yet",
	"picked up on a mission — the squad's after extraction; a special-weapon part gives a schematic",
	"the lab studies it during the next mission", "the lathe takes it by itself after the research", "a drawing for the lathe — pay scrap to make it",
	"the lathe makes it during the next mission", "ready — fit it at the bench", "on your weapon"]
## Kolejność słownika: droga części od zakupu do montażu, na końcu stany „nie teraz”.
const GUIDE_ORDER := [Stage.BUY, Stage.ORDER, Stage.FOUND, Stage.RESEARCH, Stage.QUEUED, Stage.SCHEMATIC, Stage.MACHINING, Stage.OWNED, Stage.FITTED,
	Stage.SHORT, Stage.LOCKED]

## Czy pokazać kartę pierwszej wizyty: jeszcze jej nie było, a drużyna ma próbkę w banku albo część z pracowni (gotową, znalezioną, w toku).
static func guide_due() -> bool:
	if Profile.seen.has(GUIDE_KEY) or (not Profile.persist and not guide_in_tests):
		return false
	if Scrap.samples > 0 or not Scrap.found.is_empty() or not Scrap.research.is_empty() or not Scrap.schematics.is_empty():
		return true
	for id in Scrap.parts:
		if Scrap.is_lab_part(String(id)):
			return true
	return false

## Dwie drogi części (karta i kodeks): [nagłówek, kroki], przetłumaczone.
static func guide_paths() -> Array:
	return [[_tr("BUY"), _tr("Bench: pay scrap, the part is the squad's at once — fit it.")],
		[_tr("ORDER"), _tr("Lab: samples + scrap → research during a mission → the lathe makes it by itself → bench: fit it.")]]

## Słownik etapów: [słowo etapu, kolor, opis] w kolejności GUIDE_ORDER, przetłumaczone.
static func guide_stages() -> Array:
	var out: Array = []
	for st: int in GUIDE_ORDER:
		out.append([stage_word(st), color_of(st), _tr(String(STAGE_HELP[st]))])
	return out
