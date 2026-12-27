extends Node
## Poziom trudności (autoload). NORMAL = dotychczasowa gra (wszystkie mnożniki 1,0); nowy gracz zaczyna na EASY (`FIRST_RUN`), testy headless na NORMAL.
## Wybór gracza z menu albo lobby jest zapamiętywany (`player.cfg` aktywnej postaci, sekcja „game”); poziom narzucony przez hosta
## albo flagę nie jest.
## Wybiera host (lobby albo --difficulty=easy|normal|hard); main.gd rozsyła wybór
## do klientów. Mnożniki czytają systemy symulowane na serwerze (wrogowie, Stalker,
## Żyła, hałas) oraz gracz (czas wykrwawiania i podnoszenia).

signal changed(level: int)

const SaveFile := preload("res://scripts/save_file.gd")

enum Level { EASY, NORMAL, HARD }

const NAMES := ["EASY", "NORMAL", "HARD"]
const SAVE_FILE := "player.cfg"                ## rzecz gracza: plik aktywnej postaci (Characters.file, PROFILES_PLAN.md D5; do 1.7.425 settings.cfg)

## Wiersze w kolejności enum Level. Opis kluczy:
##   enemy_hp / enemy_speed   Trzosek i Wołek
##   enemy_windup / enemy_cd  zapowiedź i przerwa między atakami (mniej = groźniej)
##   enemy_hear               zasięg słyszenia i budzenia wrogów
##   enemy_damage             obrażenia wrogów (zaokrąglane, min. 1)
##   stalker_speed / stalker_windup / stalker_cd   jak wyżej, dla Stalkera
##   stalker_dmg              serca, które zabiera trafienie Stalkera (GATE0_PLAN.md E1 S3)
##   stalker_lunge            mnożnik wypadu w ciosie Stalkera (stalker.gd LUNGE, E1 S1); na HARD do 1.7.901 było 1,3 — przy krótszej zapowiedzi
##                            na reakcję zostawało 0,13 s, mniej niż potrafi człowiek; 0,8 daje 0,2 s (STALKER_PLAN.md ST3.2)
##   stalker_menace           mnożnik odpoczynku Stalkera po odejściu z pełną groźbą (stalker.gd REST_TIME, STALKER_PLAN.md ST3.1; mniej = wraca szybciej)
##   boss_hp / boss_cd        HP bossów (Żyła, Pijawka) oraz mnożnik ich przerw i zapowiedzi
##   boss_regen               Pijawka: mnożnik regeneracji w ciemności (leech.gd); EASY 0 — bez leczenia pod wodą (od 1.7.815, GATE0_PLAN.md E4 K2)
##   boss_adds                Pijawka: mnożnik liczby i tempa Trzosków z brzegów
##   boss_tide                Pijawka: mnożnik odstępów i zapowiedzi fali przypływu (mniej = częściej i krócej ostrzega)
##   noise                    mnożnik dodatniego hałasu (łatwiej / trudniej się zdradzić)
##   drops                    mnożnik szansy na apteczkę i amunicję z wrogów
##   bleed / revive           czas wykrwawiania i podnoszenia kolegi
##   dread                    częstość straszaków (dread.gd): fałszywe odgłosy, migotanie, oczy w mroku
const TABLE := [
	{
		"enemy_hp": 0.7, "enemy_speed": 0.85, "enemy_windup": 1.3, "enemy_cd": 1.3, "enemy_hear": 0.8,
		"enemy_damage": 0.5, "stalker_speed": 0.85, "stalker_windup": 1.3, "stalker_cd": 1.3, "stalker_dmg": 1.0, "stalker_lunge": 0.5, "stalker_menace": 1.35,
		"boss_hp": 0.7, "boss_cd": 1.3, "boss_regen": 0.0, "boss_adds": 0.6, "boss_tide": 1.35, "noise": 0.75, "drops": 1.5, "bleed": 1.5, "revive": 0.75, "dread": 0.6,
	},
	{
		"enemy_hp": 1.0, "enemy_speed": 1.0, "enemy_windup": 1.0, "enemy_cd": 1.0, "enemy_hear": 1.0,
		"enemy_damage": 1.0, "stalker_speed": 1.0, "stalker_windup": 1.0, "stalker_cd": 1.0, "stalker_dmg": 2.0, "stalker_lunge": 1.0, "stalker_menace": 1.0,
		"boss_hp": 1.0, "boss_cd": 1.0, "boss_regen": 1.0, "boss_adds": 1.0, "boss_tide": 1.0, "noise": 1.0, "drops": 1.0, "bleed": 1.0, "revive": 1.0, "dread": 1.0,
	},
	{
		# Stalker 1,05 × 88 = 92 px/s — nadal wolniejszy od gracza (95), jak każe GDD §8.5
		"enemy_hp": 1.35, "enemy_speed": 1.15, "enemy_windup": 0.8, "enemy_cd": 0.8, "enemy_hear": 1.25,
		"enemy_damage": 1.0, "stalker_speed": 1.05, "stalker_windup": 0.85, "stalker_cd": 0.8, "stalker_dmg": 3.0, "stalker_lunge": 0.8, "stalker_menace": 0.67,
		"boss_hp": 1.4, "boss_cd": 0.8, "boss_regen": 1.5, "boss_adds": 1.3, "boss_tide": 0.75, "noise": 1.25, "drops": 0.7, "bleed": 0.7, "revive": 1.25, "dread": 1.5,
	},
]

## Gracz, który jeszcze nie wybrał poziomu (od 1.7.423): EASY. Dzienniki autora: 1.3 na NORMAL 2/24, B1 nigdy nie pokonana — nowy gracz
## ma najpierw zobaczyć Stalkera i bossa, a nie ścianę; PLAYTEST.md kazał dotąd przełączać to ręcznie na każdym komputerze.
const FIRST_RUN := Level.EASY

var level: int = Level.NORMAL
var _own := -1                                ## własny poziom na czas cudzej gry (`follow_host`); -1 = gracz gra na swoim

func _ready() -> void:
	if DisplayServer.get_name() == "headless":
		return                          # testy zawsze startują na NORMAL
	var cf := ConfigFile.new()
	var path := Characters.file(SAVE_FILE)
	level = saved_level(cf if SaveFile.read(cf, path) != SaveFile.MISSING else null)

## Poziom przy starcie gry: zapamiętany wybór gracza, a bez niego (brak pliku albo klucza) FIRST_RUN.
static func saved_level(cf: ConfigFile) -> int:
	if cf == null or not cf.has_section_key("game", "difficulty"):
		return FIRST_RUN
	return clampi(int(cf.get_value("game", "difficulty")), 0, TABLE.size() - 1)

## Przełączenie postaci (Characters.activate): poziom z player.cfg nowej postaci, a bez wpisu FIRST_RUN.
func reload_saved() -> void:
	if DisplayServer.get_name() == "headless":
		return
	var cf := ConfigFile.new()
	var path := Characters.file(SAVE_FILE)
	set_level(saved_level(cf if SaveFile.read(cf, path) != SaveFile.MISSING else null))

## Wybór gracza (menu główne, lobby): ustawia poziom i zapamiętuje go na następne uruchomienie.
func choose(new_level: int) -> void:
	set_level(new_level)
	if DisplayServer.get_name() == "headless":
		return
	var path := Characters.file(SAVE_FILE)
	if path == "":
		return
	var cf := ConfigFile.new()
	SaveFile.read(cf, path)
	cf.set_value("game", "difficulty", level)
	SaveFile.write(cf, path)

## Poziom narzucony przez hosta (main.gd `_sync_difficulty`): własny wraca po wyjściu z jego gry (`reset_session`).
func follow_host(host_level: int) -> void:
	if _own < 0:
		_own = level
	set_level(host_level)

## Koniec sesji (main.gd `_reset_autoloads`).
func reset_session() -> void:
	if _own >= 0:
		set_level(_own)
	_own = -1

func set_level(new_level: int) -> void:
	new_level = clampi(new_level, 0, TABLE.size() - 1)
	if new_level == level:
		return
	level = new_level
	changed.emit(level)

## Mnożnik o danym kluczu dla aktualnego poziomu.
func m(key: String) -> float:
	return float(TABLE[level][key])

func level_name() -> String:
	return NAMES[level]

## "easy" / "Hard" / "2" → indeks poziomu; -1 gdy nie rozpoznano.
func parse(text: String) -> int:
	var t := text.strip_edges().to_upper()
	if NAMES.has(t):
		return NAMES.find(t)
	return -1
