extends RefCounted
## Kodeks (menu pauzy): bestiariusz i opisy broni. Liczby bierzemy Z KODU (Enemy.KINDS, WeaponDef) — tabela
## nie rozjedzie się z grą; tutaj są tylko opisy i wskazówki. Pozycje mają wspólny format dla codex_page.gd:
##   {title, tag, portrait: {type, ...}, stats: [[etykieta, wartość], ...], text, tip}
## Portrety: "image" (render modelu 3D gry, tools/bake_portraits.gd → art/portraits/), "sprite" (arkusz — zapas, gdy brak renderu),
## "gun" (render broni), "vein" / "leech" (rysowane w kodzie — zapas). Bestiariusz z odkrywaniem (od 1.7.407): wpis z `beast` jest zakryty,
## dopóki gracz nie spotka tego wroga (Profile.knows, bestiary_watch.gd); `group` — nagłówek na liście kodeksu.

const Enemy := preload("res://scripts/enemy.gd")
const Leech := preload("res://scripts/leech.gd")
const Boss := preload("res://scripts/boss.gd")
const Nest := preload("res://scripts/nest.gd")
const Flare := preload("res://scripts/flare.gd")
const Sprites := preload("res://scripts/sprites.gd")
const Weapons := preload("res://scripts/weapons.gd")
const Parts := preload("res://scripts/parts.gd")
const Upgrades := preload("res://scripts/upgrades.gd")
const WeaponDef := preload("res://scripts/weapon_def.gd")
const Throwables := preload("res://scripts/throwables.gd")
const Perks := preload("res://scripts/perks.gd")
const EnemyDefs := preload("res://scripts/enemy_defs.gd")
const Mimic := preload("res://scripts/enemy_mimic.gd")
const Moth := preload("res://scripts/enemy_moth.gd")
const Tapes := preload("res://scripts/tapes.gd")
const LampTokens := preload("res://scripts/lamp_tokens.gd")

const PX_PER_M := 16.0               ## lights.gd: 1 m projektowy = 16 px (w świecie 3D ok. 1,31 m)
const PORTRAITS := "res://art/portraits/"

# ---------------------------------------------------------------- bestiariusz

## [klucz w Enemy.KINDS, arkusz, animacja, nazwa, etykieta, opis, wskazówka]; elity (bez arkusza 2D) mają ósmy element — ścieżkę portretu z konceptu modelu 3D.
const ENEMIES := [
	["lupacz", "", "idle", "SHALEBREAKER", "Tunnel burrower",
		"Scratching behind the rock warns you that a Shalebreaker is digging toward you. Its pale claws come through first. A pit won't hold it — it claws through earth and rock to reach you. Its back is a shell of shale plates fused with what it dug up, and bullets ring off it. It is nearly deaf to the air but feels the ground through rock: running, digging and hard landings lead it to you. Hurt or lost, it sinks back into the rock and comes out next to whoever it feels, with a new plate. It rears up on its hind legs before striking, and its squeal rises until the paw comes down.",
		"Crouch and stop digging — it feels the ground, not the air. When the ground cracks under your feet, jump or step aside; if it grabs your leg, hit it with the pickaxe. Claws scratching in the roof above mean it is undermining it — run out or prop it. Shoot the belly when it rears up, then back away from the paw. A broken plate falls off: shoot the bare flesh under it before a new one grows. A pickaxe cracks a plate in one blow, a blast strips the shell, and fire gets through.", "res://art/portraits/lupacz.png"],
	["trzosek", "trzosek", "idle", "CUTPURSE", "Pack hunter",
		"Fast and cowardly alone, vicious in a pack of three to six. Sleeps until a shot or a close step wakes it. The oldest of the pack leads — when it dies, the rest panic. Flares make them curious.",
		"Continuous fire or the machete. Kill the leader first and the pack scatters."],
	["wolek", "wolek", "idle", "BULLOCK", "Bruiser",
		"Slow, huge and hard to kill. Winds up a charge that smashes crates and barrels — and stuns itself against a wall. Also hurls loose crates from a distance.",
		"Sidestep the charge and let it hit a wall, then shoot. Its hide is armored: weak bullets and pellets lose damage, heavy hits do not. A shot to the head hurts more. Drops field dressings."],
	["skoczek", "skoczek", "idle", "LEAPER", "Ambusher",
		"Hangs from the ceiling above a passage and drops on whoever walks under it.",
		"Look up before you cross a gap, and keep moving."],
	["slepiec", "slepiec", "idle", "BLIND ONE", "Blind hunter",
		"Cannot see — only hears. Walks to the source of the last noise and searches around it. Every so often it stops, clicks and listens. A click and the head jerks up: it heard something quiet. Head drops fast: it is about to charge. A shriek: it is already running.",
		"Crouch ({crouch}) and walk past, but keep two meters away. Activate the lure here ({overcharge}) and move away. Loud guns and the lure bring it running: if it charges into a wall, it is stunned for a moment."],
	["podsluchacz", "podsluchacz", "idle", "EAVESDROPPER", "Listener",
		"Stands motionless and listens; a few of them doze, hunched and snoring with their eyes almost out, until light or noise wakes them. If it sees or hears you, it draws a breath and screams, and enemies nearby converge on the scream. Repeat screams carry less far, and after a few it goes silent until things calm down.",
		"Watch its eyes and ears. Both ears prick up and the head holds still on a sound: freeze. Eyes flare up: it noticed you. Ears fold back: the scream is a blink away. Kill it before that. While it screams, a shield stops {shield}% of the damage; only a melee hit gets through in full. A machete in the back kills it without a sound, asleep or not. It sees in every direction and turns to face you, so go for a dozing one, or strike while it is staring at a teammate. Crouch: it notices you later."],
	["mimik", "mimik", "idle", "MIMIC", "Mimic",
		"Poses as a teammate calling for help, or as a body to search. Grabs at whoever comes close. Exposed, it hunches, its neck and fingers stretch and its skin goes livid.",
		"Standing: no hearts above its head, weapon never raised. Lying: no blood under the body. Downed (co-op): its timer sticks at 0; check the team panel. In your flashlight its eyes gleam, then its chest rises. Scream: it answers with your own scream, a little too low. Hold the beam on it or shoot to expose it; while it changes it takes {extra}% more damage. Both hands low: it will grab. One arm high: it will claw. Grabbed: your melee hit, a PELLET-8 or a harpoon frees you, and so does {free} damage from a teammate."],
	["cma", "cma", "idle", "MOTH", "Light moth",
		"Nests in swarms under the ceiling until it sees light, then flies at the source. It does not bite: it smothers your flashlight — a shorter, dimmer beam, a draining battery and loud fluttering that carries.",
		"Only a machete or a pickaxe kills them — bullets, beams, blasts and fire pass straight through. A flare or fire pulls the whole swarm off you for as long as it burns; switching the flashlight off shakes them loose. Kill them at your face and their dust makes you cough, and a cough is noise. Wipe out a whole nest and it always drops a battery and scrap."],
	["kaplan", "", "idle", "THE PRIEST", "Elite — support",
		"Leads the pack. Walks at you and stands his ground, heals wounded Cutpurses in sight, and when his wail is ready he closes in to unleash it: everyone caught in the wave is stunned — no shooting, jumping or melee. Up close he claws, and while he lives he keeps calling more Cutpurses out of the dark.",
		"Kill him first: whatever he called falls with him and the rest of the pack loses its nerve. Step out of the ring while the wind-up shows. Enough damage while his arms are raised stops the call. Armored — heavy hits and the head work best.",
		"res://art/portraits/kaplan.png"],
	["rzeznik", "", "idle", "THE BUTCHER", "Elite — bruiser",
		"A Bullock turned up to eleven. Charges harder and further, smashes through bricked-up passages and does not stagger from hits or stuns. Hurls nothing — all he needs is his cleaver.",
		"Leave the charge line and let him run past, then shoot his back. A wall stuns him for a long moment. Armor −4 per bullet: bring heavy weapons.",
		"res://art/portraits/rzeznik.png"],
	["zerca", "", "idle", "THE DEVOURER", "Elite — abductor",
		"Invisible and immune to bullets until he grabs someone or an explosion exposes him. Smells a downed player from afar and drags them to his lair. {seconds} s after the grab the victim is devoured: back to the mission start with starting gear, and he hides again. Shots do not slow him.",
		"Never leave a downed teammate alone. A faint breath nearby means he is coming: use explosives, or bar his way with fire. Follow the blood trail and his glowing eyes; he sniffs faster as time runs out, and feeding means the last seconds. Kill him and pick the victim up at once: they are bleeding out.",
		"res://art/portraits/zerca.png"],
]

static func bestiary() -> Array:
	var out: Array = []
	for e in ENEMIES:
		var d: Dictionary = Enemy.KINDS[e[0]]
		var stats: Array = [
			["HP", "%d" % int(d["hp"])],
			["Speed", "%.1f m/s" % (float(d["speed"]) / PX_PER_M) if float(d["speed"]) > 0.0 else "stationary"],
			["Damage", TranslationServer.translate_plural("%d heart", "%d hearts", int(d["damage"])) % int(d["damage"]) if int(d["damage"]) > 0 else "—"],
			["Hearing", "%d m" % int(float(d["hear"]) / PX_PER_M) if float(d["hear"]) > 0.0 else "—"],
			["Sight", "%d m" % int(float(d["sight"]) / PX_PER_M) if float(d["sight"]) > 0.0 else "—"],
		]
		if e[0] == "cma":
			stats[4][1] = _t("%d m (light)") % int(Moth.MOTH_SEEK_R / PX_PER_M)      # gracza nie widzi (`sight` 0), ale widzi światło
		if bool(d.get("fly", false)):
			stats.append(["Movement", "flies"])
		if float(d.get("armor", 0.0)) > 0.0:
			stats.append(["Armor", TranslationServer.translate("−%d per bullet") % int(d["armor"])])
		if float(d.get("head", 0.0)) > 0.0:
			stats.append(["Weak spot", "head"])
		var col: Color = (d["color"] as Color).lerp(Color(1.0, 0.85, 0.7), 0.35)
		var portrait := _portrait_of(String(e[0]), {"type": "image", "path": e[7]} if e.size() > 7 else {"type": "sprite", "sheet": e[1], "anim": e[2]})
		out.append({"title": e[3], "tag": e[4], "accent": col, "portrait": portrait, "beast": String(e[0]),
			"group": "ELITES" if EnemyDefs.is_elite(String(e[0])) else "COMMON", "stats": stats, "text": e[5], "tip": e[6]})
		if e[0] == "mimik":
			out.back()["tip_values"] = {"extra": _pc(Mimic.MORPH_DMG - 1.0), "free": roundi(Mimic.GRAB_FREE_DMG)}
		if d.has("shield"):
			out.back()["tip_values"] = {"shield": _pc(float((d["shield"] as Dictionary)["reduce"]))}      # Podsłuchacz: pole ochronne w krzyku
		if d.has("devour"):
			out.back()["text_values"] = {"seconds": roundi(float((d["devour"] as Dictionary)["time"]))}      # Żerca: czas od porwania do posiłku
	out.append({"title": "STALKER", "tag": "Cannot be killed", "accent": Color(0.55, 0.75, 1.0), "beast": "stalker", "group": "SPECIAL",
		"portrait": _portrait_of("stalker", {"type": "sprite", "sheet": "stalker", "anim": "idle"}),
		"stats": [["HP", "∞"], ["Hunting", "5.5 m/s"], ["Lurking", "3.4 m/s"], ["Wakes at", "60% noise"], ["Sleeps at", "30% noise"], ["Reach", "0.9 m (0.5 m crouched)"]],
		"text": "He tracks loud sounds and listens where they came from. Light draws him to a player. His attacks are silent, but he winds up before striking and you can outrun him.",
		"tip": "Activate the lure here ({overcharge}) and move away. He follows the sound for up to {seconds} s. If he sees light, he abandons the lure. Crouch in the dark and let noise drop below 30%.",
		"tip_values": {"seconds": ceili(NoiseMgr.LURE_LOCK)}})
	out.append({"title": "NEST", "tag": "Mission objective", "accent": Color(1.0, 0.5, 0.2), "beast": "nest", "group": "SPECIAL",
		"portrait": _portrait_of("nest", {"type": "sprite", "sheet": "nest", "anim": "pulse"}),
		"stats": [["HP", str(int(Nest.MAX_HP))], ["Noise when destroyed", "+%d" % int(Nest.N_DESTROY)]],
		"text": "The Vein's limbs. As long as one lives, the mother sleeps and cannot be hurt. A nest does not attack and bots will not shoot it; destroying one is the squad's decision. It is loud, and it bursts with acid.",
		"tip": "Clear the area first, destroy nests one at a time and let the noise settle between them. When a nest swells, jump back: the acid burns within {acid} m. Fire eats a nest fast, but scorches everyone next to it.",
		"tip_values": {"acid": roundi(Nest.SCORCH_R / PX_PER_M)}})
	out.append({"title": "THE VEIN", "tag": "Boss — Mother of Nests", "accent": Color(0.85, 0.28, 0.22), "beast": "vein", "group": "BOSSES",
		"portrait": _portrait_of("vein", {"type": "sprite", "sheet": "vein", "anim": "idle"} if Sprites.has("vein") else {"type": "vein"}),
		"stats": [["HP", _t("%d (+%d per extra player)") % [int(Boss.BASE_HP), int(Boss.HP_PER_EXTRA_HUMAN)]],
			["Maw closed", _t("%d%%, blasts %d%%") % [_pc(Boss.CLOSED_MULT), _pc(Boss.BLAST_CLOSED_MULT)]], ["Phase 2", _t("below %d%% — enraged") % _pc(Boss.PHASE_2)],
			["Maw open", _t("100%%, pellets %d%%") % _pc(Boss.PELLET_MULT)], ["Phase 3", _t("below %d%% — scream") % _pc(Boss.PHASE_3)]],      # długie wartości w jednej kolumnie: siatka mieści się w karcie
		"text": "Wakes once the last nest is gone and someone is in her hall; then roots seal the gate. Her armored maw opens after every attack and when she surfaces. Lash up close, a slam that sends a wave along the floor, acid spit at range. After a few attacks she sinks and surfaces elsewhere. She spawns young. In phase 3 she screams: noise goes to 100%, the gate opens and the Stalker wakes.",
		"tip": "Jump the wave, then shoot the open maw. A flashlight to her maw during a wind-up blinds her for {stun} s. Under the floor, a lit hump takes {hump}% damage. Step off cracking floor. The lure ({overcharge}) diverts her for {lure} s: she only spits at it. Steep shots from above always do {above}%; blasts have no direction.",
		"tip_values": {"stun": roundi(Boss.STUN_TIME), "hump": _pc(Boss.HUMP_MULT), "lure": roundi(Boss.DIVERT_TIME), "above": _pc(Boss.CLOSED_MULT)}})
	out.append({"title": "THE LEECH", "tag": "Boss — hides under water", "accent": Color(0.35, 0.68, 0.62), "beast": "leech", "group": "BOSSES",
		"portrait": _portrait_of("leech", {"type": "leech"}).merged({"on_water": true}),
		"stats": [["HP", _t("%d (+%d per extra player)") % [int(Leech.BASE_HP), int(Leech.HP_PER_EXTRA_HUMAN)]],
			["Hidden", _t("%d%% (lit %d%%)") % [_pc(Leech.SUB_MULT), _pc(Leech.LIT_MULT)]], ["Phase 2", _t("below %d%% — acid, tide") % _pc(Leech.PHASE_HP[1])], ["Phase 3", _t("below %d%% — scream") % _pc(Leech.PHASE_HP[2])],
			["Surfaced", "full damage"], ["Grab", _t("%.1f s — free: %d%% HP") % [Leech.GRAB_TIME, _pc(Leech.GRAB_FRAC)]]],   # krótkie etykiety i wartości: siatka 4-kolumnowa nie może być szersza niż DETAIL_W (jak u Żyły)
		"text": "Lives in the flooded hall's pool. In the dark only ripples betray it, and except on EASY it heals. It swims under anyone in the water, on a low catwalk or near the shore and bursts out, even through planks. After {grab} s a grabbed player is dragged under and downed. From phase 2 the Leech spits acid if nobody is within reach, and a tidal wave hits low catwalks and the shore every half a minute or so. In phase 3 it strikes in two places at once. It has minions.",
		"text_values": {"grab": Upgrades.UiTheme.num_text("%.1f" % Leech.GRAB_TIME)},
		"tip": "High catwalks stop its bite and the tide, but not the acid. A flare ({flare}) or a flashlight shows its shadow, but until it surfaces only {lit}% of your damage lands: bait it, then shoot. If it grabs someone, shoot it; the victim can too, and their melee counts double. In phase 3 a whirlpool, or water on the shore, marks the second bite. A flare burns {burn} s in the water.",
		"tip_values": {"lit": _pc(Leech.LIT_MULT), "burn": roundi(Flare.WATER_LIFE)}})
	return out

## Portret wpisu: render modelu 3D z art/portraits/, a gdy go brak — dotychczasowy rysunek (`fallback`).
static func _portrait_of(id: String, fallback: Dictionary) -> Dictionary:
	var path := PORTRAITS + id + ".png"
	return {"type": "image", "path": path, "shadow": SHADOWS.get(id, Vector2(0.5, 0.9))} if ResourceLoader.exists(path) else fallback

## Cień pod stopami: środek i szerokość w ułamkach szerokości portretu. Ślepiec i Mimik wyciągają ręce przed siebie, więc stoją z lewej.
const SHADOWS := {"slepiec": Vector2(0.33, 0.59), "mimik": Vector2(0.4, 0.62)}

## Nazwa wpisu bestiariusza (klucz tłumaczenia) — komunikat o nowym wpisie.
static func beast_name(id: String) -> String:
	for e in ENEMIES:
		if e[0] == id:
			return String(e[3])
	return {"stalker": "STALKER", "nest": "NEST", "vein": "THE VEIN", "leech": "THE LEECH"}.get(id, id.to_upper())

## Wpis bestiariusza taki, jak go widzi gracz: nieznany — sylwetka, „???” i bez opisu; znany — z licznikiem zabójstw tego gracza.
static func beast_view(e: Dictionary) -> Dictionary:
	var id := String(e.get("beast", ""))
	if id == "":
		return e
	var v := e.duplicate()
	if not Profile.knows(id):
		var p: Dictionary = (e["portrait"] as Dictionary).duplicate()
		p["unknown"] = true
		v["title"] = "???"
		v["tag"] = "Not encountered yet"
		v["accent"] = Color(0.45, 0.45, 0.42)
		v["portrait"] = p
		v["stats"] = []
		v["text"] = "You have not met it yet. The entry fills in after the first encounter — or the first kill."
		v["tip"] = ""
		return v
	if _counts_kills(id):
		var stats: Array = (e["stats"] as Array).duplicate()
		stats.append(["Your kills", "%d" % Profile.beast_kills(id)])
		v["stats"] = stats
	return v

# ---------------------------------------------------------------- archiwum (taśmy, DIG_LOOT_PLAN.md K4)

const TAPE_ACCENT := Color(0.95, 0.62, 0.86)
const TAPE_PORTRAIT := "res://art/items/tape.png"

## Karta ARCHIWUM: taśmy z tapes.gd w kolejności map, pogrupowane po misji; zakryte, dopóki gracz ich nie podniesie (tape_view).
static func archive() -> Array:
	var out: Array = []
	for id in Tapes.ORDER:
		var t: Dictionary = Tapes.TAPES[id]
		out.append({"title": t["title"], "tag": "", "accent": TAPE_ACCENT, "portrait": {"type": "image", "path": TAPE_PORTRAIT}, "tape": String(id),
			"group": String(Tapes.MAP_GROUP.get(t["map"], "")), "stats": [], "text": t["text"], "tip": "", "plain_stats": true})
	for id in LampTokens.ORDER:                                  # marki lampowe (lamp_tokens.gd) — po taśmach, osobna grupa
		var k: Dictionary = LampTokens.TOKENS[id]
		out.append({"title": k["title"], "tag": "", "accent": TOKEN_ACCENT, "portrait": {"type": "image", "path": TOKEN_PORTRAIT}, "token": String(id),
			"group": LampTokens.MAP_GROUP, "stats": [], "text": k["text"], "tip": "", "plain_stats": true})
	return out

const TOKEN_ACCENT := Color(0.98, 0.74, 0.34)
const TOKEN_PORTRAIT := "res://art/items/tag.png"

## Wpis marki lampowej taki, jak go widzi gracz: niezebrana — sylwetka, „???” i gdzie szukać; zebrana — czyja i zapis z lampowni.
static func token_view(e: Dictionary) -> Dictionary:
	var id := String(e.get("token", ""))
	var k := LampTokens.data(id)
	var v := e.duplicate()
	if not Profile.has_lamp_token(id):
		var p: Dictionary = (e["portrait"] as Dictionary).duplicate()
		p["unknown"] = true
		v["title"] = "???"
		v["tag"] = "Not found yet"
		v["accent"] = Color(0.45, 0.45, 0.42)
		v["portrait"] = p
		v["stats"] = [["Where", LampTokens.where(id)]]
		v["text"] = "A miner's lamp token. Break the helmet off a Shalebreaker's shell to find it."
		return v
	v["tag"] = _t(String(k["who"]))
	v["stats"] = [["Found", LampTokens.where(id)]]
	return v

## Wpis archiwum taki, jak go widzi gracz: niezebrana taśma — sylwetka, „???” i miejsce, gdzie szukać; zebrana — kto, kiedy i zapis.
static func tape_view(e: Dictionary) -> Dictionary:
	var id := String(e.get("tape", ""))
	var t := Tapes.data(id)
	var v := e.duplicate()
	if not Profile.has_tape(id):
		var p: Dictionary = (e["portrait"] as Dictionary).duplicate()
		p["unknown"] = true
		v["title"] = "???"
		v["tag"] = "Not found yet"
		v["accent"] = Color(0.45, 0.45, 0.42)
		v["portrait"] = p
		v["stats"] = [["Where", Tapes.where(id)]]
		v["text"] = "A lost tape. Find it on a mission to learn what it holds."
		return v
	v["tag"] = "%s  ·  %s" % [_t(String(t["who"])), _t(String(t["date"]))]
	v["stats"] = [["Found", Tapes.where(id)], ["Set", set_text(String(t["map"]))]]
	return v

## Statystyka „Set” zebranej taśmy (K4): „1 / 2” albo „Complete — see quarters” (przetłumaczone).
static func set_text(map_id: String) -> String:
	var n := Tapes.set_count(map_id, Profile.tapes)
	var all := Tapes.set_of(map_id).size()
	if n >= all:
		return _t("Complete — see quarters")
	return "%d / %d" % [n, all]

## Licznik zabójstw ma sens dla wrogów z enemy_defs.gd (Stalker jest nieśmiertelny, gniazd i bossów nie liczy server_award_kill).
static func _counts_kills(id: String) -> bool:
	return Enemy.KINDS.has(id)

# ---------------------------------------------------------------- bronie

## Krótki opis i wskazówka; klucz = WeaponDef.key
const WEAPON_TEXT := {
	"m83": ["Standard-issue assault rifle. Quiet while the barrel is cold and louder as it heats. {firemode} switches between full auto and a 3-round burst: slower, tighter and much quieter.",
		"Burst mode is the sneaking mode: about 20% less damage per second for half the noise, and the barrel heats up much slower. A long full-auto spray costs you the night."],
	"spread12": ["Drum-fed semi-auto shotgun on a Kalashnikov action: five pellets a shot, 25-shell drum, brutal point-blank, nearly useless past a few metres.",
		"One of the loudest cold shots you own. Use it on a Bullock's back, not across a room."],
	"p64": ["Sidearm with an endless supply — the magazine refills, the reserve never drops. Accurate and cheap on noise.",
		"Your answer when everything else is empty. Crouch to tighten the spread."],
	"srut8": ["Heavy pump shotgun: eight pellets, huge knock-back and a short stun, loaded shell by shell.",
		"Shells load one at a time and loading can be interrupted by firing."],
	"lr7": ["Energy beam: a continuous ray that pierces one extra enemy (two in a line), weaker at range. Quiet when cold, louder as the beam heats — and moths fly at it.",
		"Short bursts keep it quiet; a long burn is not. A small cell: six seconds of fire. Fire it near a hanging Moth and it will wake and come for you."],
	"hkm9": ["Flamethrower: short cone of fire that ignites enemies and leaves burning patches on the floor for 4 s. Burning pack hunters panic and run.",
		"Burning enemies take damage over time and run in panic. Keep it for tight corridors."],
	"gniew4": ["Grenade launcher: lobbed shell that explodes on contact or after a fuse, with a wide blast.",
		"Counts as a lure (+15 noise) and hurts the squad too. Do not fire at your own feet."],
	"sokol6": ["Seeker rifle: bullets bend toward a target inside a cone in front of you. Sloppy aim, steady hits.",
		"Good when you cannot line up the shot: it prefers Leapers and Eavesdroppers. The bullets are slow — lead moving targets."],
	"widmo1": ["Rail rifle: hold to charge, release for a hit that pierces everything in line. Enormous damage, enormous noise.",
		"Release before the charge completes and the shot is cancelled. The loudest weapon — plan the escape first."],
	"ciegno6": ["Silent bolt gun: one bolt per magazine, huge damage, almost no noise. The bolt sticks in the target and can be picked up.",
		"Aim for the head (×2) and hold higher on far targets — the bolt drops. The assassin's tool for an Eavesdropper. Tier 3 adds a tether line that yanks hit enemies toward you."],
	"maczeta": ["Machete: fast, quiet, short reach. Kills an enemy that hasn't noticed you — asleep or unaware — instantly and silently. An alert one takes ordinary cuts, harder from behind, and every cut into flesh is heard. Hacks through boarded-up passages.",
		"The first answer to any sleeper. No ammo — and silent until it bites into something awake."],
	"kilof": ["Pickaxe: everyone carries one next to the machete. Slow swing, heavy damage and a long stun on hit. A little noise. It breaks cracked brick walls, rusty vent grates, rubble and props (a grenade does too) — melee at one of them swings it by itself.",
		"Use it as the opener, then back off before the next swing. A bricked-up passage usually hides a stash — but breaking it is LOUD."],
}

## Opisy i wskazówki ekwipunku zużywalnego (karta GEAR w menu pauzy); liczby bierzemy z throwables.gd.
const GEAR_TEXT := {
	"frag": ["A fragmentation grenade on a short fuse. Everything within 4 m takes up to 90 damage — the squad included.",
		"Throw it at a pack from behind cover. It also breaks cracked brick walls. Loud."],
	"phos": ["Phosphorus: a field of fire on the floor for 15 s. It ignites whoever stands in it and enemies that are afraid of fire will not cross it.",
		"Use it to close a corridor behind you. Cutpurses, Blind Ones and Leapers stop at the flames; a Bullock walks through. It does not hurt the squad."],
	"smoke": ["A smoke cloud for 12 s. Enemies cannot see through it — but they still hear everything.",
		"Break line of sight to slip away or to reach a downed teammate. Stay quiet inside the cloud."],
	"mine": ["Placed at your feet, facing where you aim. Arms in 1 s, then the first awake enemy in its cone sets it off for 120 damage to everything in front of it. Sleepers and the squad do not trigger it.",
		"Put it in a corridor behind you and run. It does not fire at a sleeping enemy."],
	"charge": ["A demolition charge: 4 s fuse, 5 m blast, 150 damage. Breaks cracked brick walls and wounds a boss. The loudest item you carry, and it hurts the squad too.",
		"Place it, then get out of range. Plan the noise before you use it."],
	"medkit": ["Hold the item key for 5 s next to a wounded teammate (or yourself): +1 heart. You cannot move or shoot meanwhile, and taking damage cancels it.",
		"Use it in cover or behind smoke. The AI companion will use the squad's medkits on you too."],
	"cleankit": ["Hold the item key for 6 s: you strip and clean the gun in your hands, +40% condition, and a jam is cleared. You cannot move or shoot meanwhile, and taking damage cancels it.",
		"A dirty gun jams. One kit is issued every mission — use it in a quiet moment, not in the middle of a fight."],
	"defib": ["Hold the item key for 1.5 s: revives a downed teammate up to 10 m away in line of sight. One is issued every mission and it cannot be bought.",
		"Faster and safer than walking to a downed friend under fire. The AI companion uses it on you."],
	"scanner": ["The Owl motion scanner: for 10 s you see enemy silhouettes through walls within 15 m (red = awake) and metal buried in dig sites (blue diamonds). It emits 1 noise per second.",
		"Use it briefly before entering a dark room. A Stalker is not a threat on the scanner — it is just noise."],
}

## Karta PERKS w menu pauzy: wpis perku liczony świeżo (stan zależy od profilu: poziom, założone sloty).
static func perks() -> Array:
	var out: Array = []
	for id in Perks.ORDER:
		out.append(perk_entry(String(id)))
	return out

static func perk_entry(id: String) -> Dictionary:
	var d: Dictionary = Perks.PERKS[id]
	var at: int = Profile.equipped.find(id)
	var tl := func(s: String) -> String: return TranslationServer.translate(s)
	var status: String = tl.call("Equipped — slot %d") % (at + 1) if at >= 0 else (tl.call("Available") if Profile.is_unlocked(id) else tl.call("Locked — level %d") % int(d["level"]))
	return {"title": String(tl.call(String(d["name"]))).to_upper(), "tag": String(tl.call("Perk  ·  unlocks at level %d")) % int(d["level"]), "accent": d["color"],
		"portrait": {"type": "perk", "id": id}, "perk_id": id, "group": String(tl.call("LEVEL %d")) % int(d["level"]),
		"stats": [["Status", status], ["Your level", "%d" % Profile.level()], ["Slots open", TranslationServer.translate("%d of %d") % [Profile.slots(), Profile.SLOT_LEVELS.size()]]],
		"text": String(d["desc"]),
		"tip": _t("Equip perks at your locker in the safe room. The first slot opens at level %d, the second at level %d.") % [int(Profile.SLOT_LEVELS[0]), int(Profile.SLOT_LEVELS[1])]}

const GEAR_GROUPS := ["THROWN", "PLACED", "TOOLS"]

static func gear() -> Array:
	var out: Array = []
	for k in Throwables.ORDER:
		var d: Dictionary = Throwables.KINDS[k]
		var text: Array = GEAR_TEXT.get(k, ["", ""])
		var mode: String = {"throw": "Throwable", "place": "Placed", "use": "Tool"}[String(d["mode"])]
		var price := Throwables.price_of(k)
		var stats: Array = [["Type", mode], ["Carry", TranslationServer.translate("%d (issued %d)") % [int(d["max"]), int(d["issue"])]],
			["Price", TranslationServer.translate("%d scrap") % price if price > 0 else "issued only"]]
		match k:
			"frag":
				stats.append_array([["Fuse", "%.1f s" % float(d["fuse"])], ["Blast", TranslationServer.translate("%d m · %d dmg") % [int(float(d["radius"]) / PX_PER_M), int(d["damage"])]]])
			"phos":
				stats.append_array([["Fuse", "%.1f s" % float(d["fuse"])], ["Fire", TranslationServer.translate("%d s · 4.5 m wide") % int(d["field_life"])]])
			"smoke":
				stats.append_array([["Fuse", "%.1f s" % float(d["fuse"])], ["Cloud", "3.5 m · %d s" % int(d["cloud_life"])]])
			"mine":
				stats.append_array([["Arms in", "%.0f s" % float(d["arm"])], ["Cone", "±%d° · %d m" % [int(d["half_deg"]), int(float(d["range"]) / PX_PER_M)]], ["Damage", "%d" % int(d["damage"])]])
			"charge":
				stats.append_array([["Fuse", "%.0f s" % float(d["fuse"])], ["Blast", TranslationServer.translate("%d m · %d dmg") % [int(float(d["radius"]) / PX_PER_M), int(d["damage"])]]])
			"medkit":
				stats.append_array([["Use time", "%.0f s" % float(d["time"])], ["Heals", "+1 heart"]])
			"defib":
				stats.append_array([["Use time", "%.1f s" % float(d["time"])], ["Range", "%d m" % int(float(d["range"]) / PX_PER_M)]])
			"cleankit":
				stats.append_array([["Use time", "%.0f s" % float(d["time"])], ["Condition", "+%d%%" % int(d["restore"])]])
			"scanner":
				stats.append_array([["Duration", "%d s" % int(d["time"])], ["Range", "%d m" % int(float(d["range"]) / PX_PER_M)]])
		stats.append(["Noise", noise_text(k)])
		out.append({"title": String(d["name"]), "tag": TranslationServer.translate(String(d["full"])) + "  ·  " + TranslationServer.translate(mode), "accent": d["color"],
			"portrait": {"type": "item", "kind": k}, "stats": stats, "text": text[0], "tip": text[1],
			"group": {"throw": "THROWN", "place": "PLACED", "use": "TOOLS"}[String(d["mode"])]})
	out.append(flashlight_entry())
	out.append(charger_entry())
	var grouped: Array = []                                      # sort_custom nie jest stabilny — grupy składamy po kolei, kolejność w grupie z Throwables.ORDER
	for g in GEAR_GROUPS:
		grouped.append_array(out.filter(func(x: Dictionary) -> bool: return x["group"] == g))
	return grouped

## Latarka i bateria 4,5 V (BATTERY_PLAN.md B2): karta w grupie TOOLS, portret — bateria. Liczby jak w player.gd (BATTERY_MAX,
## BATTERY_RECHARGE, BATTERY_PICKUP, BATTERY_TAKE_BELOW, LIGHT_NOISE_EVERY) — przy zmianie strojenia poprawić też tu.
static func flashlight_entry() -> Dictionary:
	return {"title": "FLASHLIGHT", "tag": TranslationServer.translate("Always carried") + "  ·  " + TranslationServer.translate("Tool"),
		"accent": Color(1.0, 0.92, 0.66), "portrait": {"type": "item", "kind": "battery"}, "group": "TOOLS",
		"stats": [["Battery", "180 s"], ["Recharge", "0.25 s per second, light off"], ["4.5 V battery", "+60 s below 90%"], ["Noise", "+1 per 10 s"]],
		"text": "{flashlight} toggles an 8 m cone of light. A full battery lasts 180 s; switched off, it slowly recharges. Light wakes the enemies it touches, draws the Stalker and moths, and adds noise. Below 20% the beam starts to stutter.",
		"tip": "Flat 4.5 V batteries give +60 s: they lie around the maps, drop from enemies (Blind Ones most often) and always from a smashed moth nest or a patrol strongbox. Whoever is lowest picks it up — the AI companion leaves it for you. A charger refills the light fast, but it hums."}

## Ładowarka (BATTERY_PLAN.md B3): karta w grupie TOOLS za LATARKĄ. Liczby jak w charger.gd (CHARGE_PER_S, HUM_NOISE, HUM_INTERVAL).
static func charger_entry() -> Dictionary:
	return {"title": "CHARGER", "tag": TranslationServer.translate("Found on maps") + "  ·  " + TranslationServer.translate("Tool"),
		"accent": Color(0.4, 1.0, 0.5), "portrait": {"type": "item", "kind": "charger"}, "group": "TOOLS",
		"stats": [["Charging", "+6 s per second"], ["Empty to full", "30 s"], ["Noise", "+0.9 every 4.5 s"], ["Where", "B1, the shore by the start"]],
		"text": "An old battery charger with its own mains. Stand next to it with the flashlight off and the battery fills up — empty to full in half a minute. The green lamp means it is charging; it hums the whole time.",
		"tip": "The hum wakes sleepers and draws listeners, just like a running generator. Charge before you need the light, not in the middle of a fight — and on B1 it stands far enough from the water that the leech cannot reach you there."}

## Hałas przedmiotu w punktach miernika Uwagi (0–100); skaner hałasuje co sekundę, wybuchy mają własną głośność.
static func noise_text(k: String) -> String:
	var d: Dictionary = Throwables.KINDS[k]
	if not d.has("noise"):
		return _t("explosion") if k in ["frag", "charge"] else "—"
	return (_t("+%d / s") if k == "scanner" else _t("+%d of 100")) % int(round(float(d["noise"])))

static func arsenal() -> Array:
	var out: Array = [guide_entry()]                     # E7: rozdział „Jak ulepszać broń” na początku arsenału
	for slot in [WeaponDef.Slot.PRIMARY, WeaponDef.Slot.SIDEARM, WeaponDef.Slot.MELEE, WeaponDef.Slot.TOOL]:
		for d: WeaponDef in Weapons.defs():
			if d.slot == slot:
				out.append(weapon_entry(d.id))
	return out

## Rozdział „Jak ulepszać broń” (UPGRADES_CLARITY_PLAN.md E7, P7, D10): ten sam schemat co karta pierwszej wizyty na ławie —
## dwie drogi części i słownik etapów. Liczony świeżo (język, przypisane klawisze).
static func guide_entry() -> Dictionary:
	var lines: Array[String] = []
	for p: Array in Upgrades.guide_paths():
		lines.append("%s — %s" % [p[0], p[1]])
	lines.append("")
	lines.append(_t("STAGES OF A PART"))
	for s: Array in Upgrades.guide_stages():
		lines.append("• %s — %s" % [s[0], s[2]])
	return {"title": "How to upgrade weapons", "tag": "Guide — bench, lab and lathe", "accent": Upgrades.UiTheme.ACCENT,
		"portrait": {"type": "item", "kind": "scrap"}, "stats": [], "text": "\n".join(lines),
		"tip": "Mark a part as your goal in DEVELOPMENT: its station is marked in the hideout and the after-action report tracks it.",
		"guide": true, "group": "GUIDE"}

## Paski porównawcze karty broni: [etykieta, ułamek 0..1 względem najlepszej broni arsenału, napis, ułamek broni przy sobie z tego slotu
## albo −1]. `carried` — id broni lokalnego gracza w tym samym slocie (−1: brak albo to ta sama broń). Normalizacja po broniach fabrycznych.
static func weapon_bars(d: WeaponDef, carried: WeaponDef = null) -> Array:
	var top := {"dps": 0.0, "range": 0.0, "noise": 0.0, "mass": 0.0}
	for b: WeaponDef in Weapons.defs():
		top["dps"] = maxf(top["dps"], b.dps())
		top["range"] = maxf(top["range"], b.range_m())
		top["noise"] = maxf(top["noise"], b.n_max)
		top["mass"] = maxf(top["mass"], b.mass)
	var frac := func(v: float, m: float) -> float: return clampf(v / maxf(m, 0.001), 0.0, 1.0)
	var mark := func(f: Callable, m: float) -> float: return -1.0 if carried == null else frac.call(f.call(carried), m)
	var rows: Array = [
		["Firepower", frac.call(d.dps(), top["dps"]), _t("%d dmg/s") % int(round(d.dps())), mark.call(func(w: WeaponDef) -> float: return w.dps(), top["dps"])],
		["Range" if d.kind != WeaponDef.Kind.MELEE else "Reach", frac.call(d.range_m(), top["range"]), "%d m" % int(round(d.range_m())), mark.call(func(w: WeaponDef) -> float: return w.range_m(), top["range"])],
		["Loudness", frac.call(d.n_max, top["noise"]), _t("silent") if d.n_max <= 0.0 else "+%.1f" % d.n_max, mark.call(func(w: WeaponDef) -> float: return w.n_max, top["noise"])],
	]
	if d.mass > 0.0:
		rows.append(["Mass", frac.call(d.mass, top["mass"]), "%.2f kg" % d.mass, mark.call(func(w: WeaponDef) -> float: return w.mass, top["mass"])])
	return rows

## Wpis katalogu dla broni `id` — liczony świeżo (statystyki z częściami zamontowanymi przez TEGO gracza, części, dostęp),
## bo zmieniają się w kryjówce.
static func weapon_entry(id: int) -> Dictionary:
	var base: WeaponDef = Weapons.base_def(id)
	var d: WeaponDef = Weapons.def_build(id, Weapons.build_of(0, Profile.fit_code(id)))
	var notes: Array = WEAPON_TEXT.get(d.key, ["", ""])
	var tag := TranslationServer.translate(_slot_name(d))
	var tiers: Array = []
	var access := ""
	if not Scrap.is_unlocked(id):
		access = TranslationServer.translate("Locked — ") + Scrap.lock_text(id)
	var key := String(d.key)
	if not Parts.of(key).is_empty():
		if Scrap.is_unlocked(id):
			tag += TranslationServer.translate("  ·  PARTS %d / %d") % [Scrap.parts_owned(id), Parts.of(key).size()]
		for s in Parts.slots_of(key):
			for p in Parts.in_slot(key, String(s)):
				var pid := String(p["id"])
				var state := 0 if Profile.fitted(key, String(s)) == pid else (1 if Scrap.has_part(pid) else 2)      # 0 zamontowana, 1 odblokowana, 2 do kupienia
				tiers.append({"head": "%s  %s" % [TranslationServer.translate(Parts.slot_name(key, String(s))).to_upper(), TranslationServer.translate(p["name"])],
					"desc": TranslationServer.translate(p["desc"]), "cost": Scrap.part_cost(pid), "state": state, "id": pid})
	return {"title": base.name, "tag": tag, "accent": base.tracer_color, "portrait": {"type": "gun", "row": base.gun_row, "color": base.tracer_color},
		"stats": _weapon_stats(d), "text": notes[0], "tip": notes[1], "weapon_id": id, "tiers": tiers, "access": access,
		"group": {WeaponDef.Slot.PRIMARY: "PRIMARY WEAPONS", WeaponDef.Slot.SIDEARM: "SIDEARMS"}.get(d.slot, "MELEE")}

## Szablon tłumaczony PRZED podstawieniem liczb — gotowy napis („120 blast”) nie trafiłby w klucz ui.csv.
static func _t(s: String) -> String:
	return TranslationServer.translate(s)

## Mnożnik obrażeń w procentach.
static func _pc(k: float) -> int:
	return roundi(k * 100.0)

static func _slot_name(d: WeaponDef) -> String:
	match d.slot:
		WeaponDef.Slot.PRIMARY:
			return "Primary weapon"
		WeaponDef.Slot.SIDEARM:
			return "Sidearm"
		WeaponDef.Slot.TOOL:
			return "Tool — everyone carries it"
	return "Melee"

static func _weapon_stats(d: WeaponDef) -> Array:
	var dmg := "%d" % int(d.damage)
	if d.kind == WeaponDef.Kind.LAUNCHER:
		dmg = _t("%d blast") % int(d.blast_damage)
	elif d.pellets > 1:
		dmg = _t("%d × %d pellets") % [int(d.damage), d.pellets]
	elif d.is_continuous():
		dmg = _t("%d / tick") % int(d.damage)
	var rate := "%d / min" % int(round(d.rpm()))
	if d.is_continuous():
		rate = "continuous"
	elif d.kind == WeaponDef.Kind.RAIL:
		rate = _t("%.1f s charge") % d.charge_time
	var noise := _t("+%.1f per shot") % d.n_min if is_equal_approx(d.n_min, d.n_max) else _t("+%.1f → +%.1f per shot") % [d.n_min, d.n_max]      # punkty miernika Uwagi (0–100)
	var melee := d.kind == WeaponDef.Kind.MELEE                       # broń biała: tempo ciosów i zasięg ręki, nie szybkostrzelność
	var out: Array = [["Damage", dmg], ["Swing rate" if melee else "Fire rate", rate], ["Reach" if melee else "Range", "%d m" % int(round(d.range_m()))]]
	if d.uses_ammo():
		out.append(["Magazine", _t("%d · reserve ∞") % d.mag if d.infinite else _t("%d · reserve %d") % [d.mag, d.reserve_start]])
		out.append(["Reload", "%.1f s" % d.full_reload_time() if not d.reload_per_round else _t("%.2f s / round") % d.reload_time])
	out.append(["Noise", noise if d.n_max > 0.0 else "silent"])
	if d.kind == WeaponDef.Kind.MELEE:
		out.append(["DPS", "%d" % int(round(d.dps()))])
	if d.mass > 0.0:
		out.append(["Mass", "%.2f kg" % d.mass])                       # masa z częściami (W5): suma ekwipunku zmienia bieg
	return out
