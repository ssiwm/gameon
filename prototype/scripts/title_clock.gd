extends RefCounted
## Zegar karty tytułowej misji (hud.gd `_drive_title_card`, kanał TITLE): karta z radiem stoi tak długo, jak trwa jej przeczytanie, licząc
## od zejścia planszy wczytywania. Do 1.7.1079 karta trwała sztywne 6 s od startu misji, a zegar misji rusza jeszcze pod planszą: z 6 s
## zostawało na ekranie ok. 2 s, choć samo radio 1.1 to ok. 13 s czytania.
##
## Każdy gracz liczy u siebie: komu mapa wczytuje się dłużej (pierwsze uruchomienie, dołączenie w trakcie), ten i tak przeczyta całość.
## Bez planszy (tryb bez okna, `--shot*`, nowa próba po SQUAD DOWN) obowiązuje dawna zasada `mission.banner_visible()`, tu `fresh`.
## Bez węzłów i autoloadów, sprawdza go tools/test_messages.gd.

const CPS := 17.0                     ## tempo czytania (znaki na sekundę): spokojne czytanie napisów na ekranie
const MIN_S := 6.0
const MIN_SHIFT_S := 9.0              ## Nocny Dyżur: zasady serii (jak w `mission.banner_visible`)
const MAX_S := 14.0                   ## dłużej karta zasłaniałaby grę; radio każdej mapy musi się w tym zmieścić (test)

var _map := ""                        ## mapa, przy której ostatnio stała plansza: jej karta już wisiała albo czeka na zejście planszy.
                                      ## Zapamiętana przed planszą zabierałaby kartę temu, kto dołącza w trakcie: mapę ma klatkę wcześniej
var _armed := false
var _left := 0.0

## Czas czytania tekstu karty w sekundach.
static func read_time(text: String, shift := false) -> float:
	return clampf(float(text.length()) / CPS, MIN_SHIFT_S if shift else MIN_S, MAX_S)

## Jedna klatka; zwraca, czy karta ma być widoczna. `curtain` — plansza zasłania obraz, `fresh` — misja dopiero ruszyła, `secs` — ile ma
## stać karta (wołane raz, przy zejściu planszy, bo dopiero wtedy wiadomo, co na niej jest). Plansza w środku misji na tej samej mapie
## (przebudowa świata) karty nie przywraca.
func tick(delta: float, map_id: String, curtain: bool, fresh: bool, secs: Callable) -> bool:
	if curtain:
		if map_id != _map or fresh:
			_map = map_id
			_armed = true
			_left = 0.0
		return false
	if _armed:
		_armed = false
		_left = float(secs.call())
	if _left > 0.0:
		_left -= maxf(delta, 0.0)
		return true
	return fresh

## Gra bez sesji (menu): następna misja zaczyna od nowa, także na tej samej mapie.
func reset() -> void:
	_map = ""
	_armed = false
	_left = 0.0
