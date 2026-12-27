extends RefCounted
## Materiały stref wydobycia (DESTRUCTION_PLAN.md D5): jedna tabela danych — z niej czyta `dig_zone.gd`, a później kopalnia FPP
## (`MINING_PLAN.md`, te same nazwy, kolory i dźwięki; siatki są różne, wspólne są dane).
##
## Siła ciosu (`power`) to gęstość zabrana z narożnika jednym uderzeniem danego narzędzia (0 = narzędzie tego nie bierze). Skała jest pełna
## przy 255, próg bryły 128, więc: 128–255 = 1 cios na kęs wyrwy, 64–127 = 2, 43–63 = 3, 32–42 = 4. Od 1.7.560 cios bierze kęs
## (dig_zone.gd `bite_rect`: 1/3 przejścia w bok, 1/2 szybu), więc skała 2 na kęs (6 na krok tunelu, do 1.7.559 3 na całą wyrwę), żyła 3 (9).
## Pazur Łupacza (`CLAW`, enemy_mole.gd) bierze ziemię i żwir jednym pociągnięciem, skałę i żyłę dwoma — wyrwę wielkości swojego ciała.
## Pazur bierze żyłę jak skałę (96, do 1.7.827 64): po dwóch pociągnięciach 64 narożnik zostawał na 127 — ledwie powietrze, kontur wyrwy
## przylegał do dawnej ściany i ciało klinowało się w rogach (przy 80 jeszcze u wylotu szybu). Dopóki żyły prawie nie było
## (DIG_FUN_PLAN.md B1), nikt tego nie widział; przy udziale 35% Łupacz utykał (K3c). Żyłę od skały odróżniają mu płyty z pirytu.

const ORDER := ["dirt", "gravel", "rock", "vein"]     ## indeks = kod materiału w siatce strefy (PackedByteArray)

enum Tool { PICK, BLADE, BLAST, CLAW }

## klucz → {power: [kilof, broń biała, wybuch, pazur Łupacza], noise: mnożnik hałasu ciosu, tint: kolor wierzchołków siatki 3D (mnoży teksturę gruntu),
## hit: rodzaj trafienia dla efektu (Arsenal.Mat), inclusion: materiał wtrąceń (głazy w ziemi, żyła w skale), mix: domyślny udział wtrąceń,
## loose: luźny — bez podparcia spada i osypuje się do kąta 45° (dig_zone.gd `_settle`)}
## Efekt ciosu (dig_zone.gd `_hit_rpc`): snd: dźwięk uderzenia [klucz, głośność dB, wysokość], chip: kolor okruchów (cieniowane — nocą widać
## je tylko w świetle), dust: kolor obłoczka pyłu (alfa = gęstość; niska, bo pył powstaje tuż przy postaci i jej aurze), clods: grudki i okruchy na cios kilofem, sparks: szansa iskry stali o kamień.
## Akustyka i kapanie (kopanie P2c): echo: twardość ścian dla pogłosu w wykopie (audio_director.gd `_probe_environment`; 0 — ziemia
## pochłania, krótko i głucho, 1 — skała odbija, jasno i dłużej), drip: ze stropu w tym materiale kapie woda (view3d_dig.gd `_tick_dig_drips`).
## Zawał (kopanie P2d, dig_zone.gd `unstable_spans`): span — px, najszerszy strop z tego materiału bez podparcia (ściana albo stempel);
## szerszy siada po `warn` s trzeszczenia i sypania okruchów. Żwir (span 0) się nie liczy — luźny i tak osypuje się sam. Do 1.7.827 ziemia 96,
## skała i żyła 192 px — szerzej niż każda strefa kampanii, więc zawał z kopania był niemożliwy (DIG_FUN_PLAN.md B2, G1b): teraz galeria przez
## głęboką strefę 1.1 i przekop krótkiej strefy z ziemi potrzebują stempla, a wąski szyb i wnęki zostają bezpieczne.
const MATS := {
	"dirt": {"power": [255, 96, 255, 255], "noise": 1.0, "tint": Color(1.0, 1.0, 1.0), "hit": "dust", "inclusion": "rock", "mix": 0.2, "loose": false,
		"snd": ["dig_dirt", -6.0, 1.0], "chip": Color(0.30, 0.23, 0.16), "dust": Color(0.46, 0.38, 0.28, 0.2), "clods": 9, "sparks": 0.0,
		"echo": 0.1, "drip": false, "span": 56.0, "warn": 6.0},
	"gravel": {"power": [255, 96, 255, 255], "noise": 1.1, "tint": Color(1.12, 1.08, 1.02), "hit": "dust", "inclusion": "dirt", "mix": 0.25, "loose": true,
		"snd": ["dig_gravel", -6.0, 1.0], "chip": Color(0.44, 0.42, 0.38), "dust": Color(0.52, 0.49, 0.44, 0.14), "clods": 12, "sparks": 0.1,
		"echo": 0.35, "drip": false, "span": 0.0, "warn": 4.0},
	"rock": {"power": [72, 0, 255, 96], "noise": 1.25, "tint": Color(0.74, 0.76, 0.82), "hit": "world", "inclusion": "vein", "mix": 0.15, "loose": false,
		"snd": ["dig_rock", -5.0, 1.0], "chip": Color(0.42, 0.43, 0.46), "dust": Color(0.58, 0.58, 0.58, 0.16), "clods": 8, "sparks": 0.35,
		"echo": 0.9, "drip": true, "span": 112.0, "warn": 8.0},
	"vein": {"power": [56, 0, 255, 96], "noise": 1.25, "tint": Color(1.08, 0.74, 0.55), "hit": "world", "inclusion": "", "mix": 0.0, "loose": false,
		"snd": ["dig_rock", -5.0, 0.9], "chip": Color(0.55, 0.36, 0.24), "dust": Color(0.56, 0.42, 0.32, 0.16), "clods": 8, "sparks": 0.6,
		"echo": 0.85, "drip": true, "span": 112.0, "warn": 8.0},
}

static func code(key: String) -> int:
	return maxi(ORDER.find(key), 0)

static func key_of(c: int) -> String:
	return ORDER[clampi(c, 0, ORDER.size() - 1)]

static func power(c: int, tool: int) -> int:
	return int((MATS[key_of(c)]["power"] as Array)[tool])

static func tint(c: int) -> Color:
	return MATS[key_of(c)]["tint"]

static func loose(c: int) -> bool:
	return bool(MATS[key_of(c)]["loose"])
