extends RefCounted
## Klucze grafik komunikatów (NOTIFY_ICONS_PLAN.md §3.1–3.2): same dane i rozwiązywanie klucza → plik / znak, bez UI i autoloadów
## (test_messages.gd ładuje to bez gry). Rysowanie: notify_icons.gd.

const HUD_PATH := "res://art/hud/%s.png"
const PART_PATH := "res://art/hud/parts/%s.png"
const BEAST_PATH := "res://art/portraits/%s.png"

const GLYPHS := ["ear", "flag", "heart", "skull", "radio", "radio_off", "check", "warn", "reel", "dot", "chevron", "lock", "crack", "question"]
## Styl (Msg.Style: INFO, ACTION, SUCCESS, WARN, DANGER, LORE) → znak zapasowy.
const STYLE_GLYPH := ["dot", "dot", "check", "warn", "skull", "reel"]
## Przedrostek id → klucz (gdy producent nie podał `icon`). `%s` dostaje resztę id po przedrostku.
const PREFIX := {
	"find.": "part:%s", "banked.": "part:%s", "learned.": "part:%s", "machined.": "part:%s",
	"bestiary.": "beast:%s", "level.tape.": "hud:tape", "dig.tape_broken.": "hud:tape", "level.token.": "hud:tag",
	"sample.": "hud:specimen", "geode.": "hud:geode", "dig.ore.": "hud:scrap", "strongbox.": "hud:strongbox",
	"corpse.": "hud:tag", "dig.chamber.": "beast:cma", "net.": "glyph:radio_off", "hud.close_call": "glyph:heart",
	"mission.checkpoint": "glyph:flag", "hud.breath": "glyph:ear", "mission.silent": "glyph:ear", "hud.wipe": "glyph:skull",
	"hud.lured": "hud:lure", "hud.lure.": "hud:lure", "battery_pickup": "hud:battery", "press.": "hud:ammo", "level.planks": "hud:plank",
	"hud.noise.": "beast:stalker", "hud.finale": "glyph:radio", "hud.hub": "none",
}
## Broń i długie części: kafelek szeroki (WIDE_K × wysokości).
const WIDE_HUD := ["m83", "p64", "spread12", "srut8", "lr7", "hkm9", "gniew4", "sokol6", "widmo1", "ciegno6", "maczeta", "kilof", "plank"]
const WIDE_K := 1.6
const WIDE_ASPECT := 1.9            ## część szersza niż wyższa o tyle → kafelek szeroki

## Klucz grafiki wiadomości: `icon` z wiadomości, potem przedrostek id, na końcu znak stylu.
static func key_of(m: Dictionary) -> String:
	var k := String(m.get("icon", ""))
	if k != "":
		return k
	var id := String(m.get("id", ""))
	for p in PREFIX:
		if id.begins_with(p):
			var v := String(PREFIX[p])
			return v % id.substr(String(p).length()).get_slice(".", 0) if v.contains("%s") else v
	return "glyph:" + String(STYLE_GLYPH[clampi(int(m.get("style", 0)), 0, STYLE_GLYPH.size() - 1)])

## Rozwiązanie klucza: {kind: "tex" | "glyph" | "code" | "none", path, glyph, text, mode: "item" | "beast" | "look", wide}.
## Klucz tekstury bez pliku → znak zapasowy `fallback` (nie biały prostokąt).
static func resolve(key: String, fallback := "dot") -> Dictionary:
	if key == "none":
		return {"kind": "none"}
	var ns := key.get_slice(":", 0)
	var k := key.substr(ns.length() + 1)
	match ns:
		"glyph":
			return {"kind": "glyph", "glyph": k if k in GLYPHS else fallback}
		"code":
			return {"kind": "code", "text": k}
		"hud", "part", "beast", "look":
			var path := k if ns == "look" else (HUD_PATH if ns == "hud" else (PART_PATH if ns == "part" else BEAST_PATH)) % k
			if not ResourceLoader.exists(path):
				return {"kind": "glyph", "glyph": fallback, "missing": path}
			var mode := "item" if ns in ["hud", "part"] else ("look" if ns == "look" else "beast")
			var wide := ns == "hud" and k in WIDE_HUD
			if ns == "part":
				wide = _part_wide(path)
			return {"kind": "tex", "path": path, "mode": mode, "wide": wide}
	return {"kind": "glyph", "glyph": fallback}

static var _aspect := {}
static func _part_wide(path: String) -> bool:
	if not _aspect.has(path):
		var t := load(path) as Texture2D
		_aspect[path] = float(t.get_width()) / maxf(1.0, float(t.get_height())) if t != null else 1.0
	return float(_aspect[path]) > WIDE_ASPECT
