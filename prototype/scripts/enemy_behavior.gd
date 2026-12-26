extends RefCounted
## Zachowanie rodzaju wroga (ENEMY_PLAN.md F2c/F3.1c): wszystko, co jest specyficzne dla jednego rodzaju (Wołek: szarża i rzuty, Podsłuchacz: krzyk i pole ochronne,
## Ćma: lot do światła, Mimik: demaskacja…), mieszka w podklasie tej klasy, a `enemy.gd` tylko wywołuje haki w stałych miejscach swojego tiku. Nowy rodzaj z własną
## mechaniką = nowa podklasa + wpis `"behavior"` w `enemy_defs.gd`, bez dopisywania kolejnych `if kind ==` w rdzeniu.
##
## Zasady: stan, który widzą klienci (`_sp`, `winding`, `_ai`, `_facing`, `_windup`), zostaje w `enemy.gd` (replikuje go `_sync`); stan prywatny zachowania
## (liczniki, cooldowny) żyje tu. Funkcje RPC (`_scream_fx`, `_crash_fx`, `_mimic_call`…) zostają w `enemy.gd` — RPC wymaga węzła w scenie. Wszystkie haki
## mają bezpieczne domyślne działanie „nic się nie dzieje", więc rodzaj bez zachowania (pusty `behavior`) działa jak zwykły wróg.

const BEHAVIORS := {
	"mole": "res://scripts/enemy_mole.gd",
	"listener": "res://scripts/enemy_listener.gd",
	"bruiser": "res://scripts/enemy_bruiser.gd",
	"moth": "res://scripts/enemy_moth.gd",
	"mimic": "res://scripts/enemy_mimic.gd",
	"ambusher": "res://scripts/enemy_ambusher.gd",
	"pack": "res://scripts/enemy_pack.gd",
	"blind": "res://scripts/enemy_blind.gd",
	"priest": "res://scripts/enemy_priest.gd",
	"devourer": "res://scripts/enemy_devourer.gd",
}

## Węzeł wroga (`enemy.gd`) — bez typu, bo `enemy.gd` ładuje tę klasę (cykl preload).
var e

func _init(enemy = null) -> void:
	e = enemy

## Tworzy zachowanie wg nazwy z `enemy_defs.gd` (`"behavior"`); nieznana albo pusta nazwa = zachowanie bazowe (bez haków).
static func create(behavior_name: String, enemy):
	if BEHAVIORS.has(behavior_name):
		return (load(BEHAVIORS[behavior_name]) as GDScript).new(enemy)
	return (load("res://scripts/enemy_behavior.gd") as GDScript).new(enemy)

## Restart misji: zerowanie stanu prywatnego.
func reset() -> void:
	pass

## Czy czuwający (aktywny) wróg też obraca głowę za hałasem, którego nie dosłyszał (`_heed_fx`) — domyślnie robi to tylko śpiący.
func heeds_awake() -> bool:
	return false

## Czy żywy, aktywny wróg jest realnym zagrożeniem dla botów (np. Podsłuchacz dopiero po krzyku).
func threat_ok() -> bool:
	return true

## Stan AI, który przejmuje całą resztę (np. Podsłuchacz); -1 = liczy rdzeń.
func derive_pre() -> int:
	return -1

## Stan AI zwykłego pościgu zastąpiony zachowaniem (np. szarża Ślepca); -1 = liczy rdzeń.
func derive_mid() -> int:
	return -1

## Pełne przejęcie tiku po wspólnym wstępie (Podsłuchacz, Ćma); true = rdzeń kończy tik.
## Czy śpiącemu wrogowi daleko od graczy wystarczy rzadszy tik (enemy.gd: `_asleep_far_ok`). Rodzaje z własnym życiem we śnie mówią „nie”.
func asleep_lod() -> bool:
	return true

## Śpi w powietrzu (nie musi stać na podłodze, żeby liczyć się rzadziej).
func asleep_free() -> bool:
	return false

func tick_special(_delta: float) -> bool:
	return false

## Serwer: wędrowiec nie ma tu czego szukać i odchodzi — Dyrektor zdejmuje go z mapy bez śladu, dźwięku i łupu (Żerca, który długo nie czuje krwi).
func wants_out() -> bool:
	return false

## Mnożnik prędkości pościgu (zryw Mimika po przemianie); 1 = bez zmian.
func speed_mult() -> float:
	return 1.0

## Mnożnik obrażeń (pole ochronne Podsłuchacza < 1, przemiana Mimika > 1); 1 = bez zmian.
func damage_mult() -> float:
	return 1.0

## Punkt, w który wróg patrzy, gdy stoi; (INF, INF) = zostaje kierunek z ruchu.
func look_at_point() -> Vector2:
	return Vector2(INF, INF)

## Serwer: zwrot zamrożony w tym tiku — ani ruch, ani cel go nie zmieniają (Trzosek tuż przed kłapnięciem rzuca się tam, gdzie celował).
func holds_facing() -> bool:
	return false

## Czy mocne ogłuszenie może przerwać zapowiedź ciosu.
func can_interrupt_windup() -> bool:
	return true

## Trafienie (po obrażeniach, nie śmiertelne): zachowanie może zareagować (Podsłuchacz zaczyna krzyk). `silent` = ciche trafienie (maczeta w plecy).
func on_hit(_silent: bool) -> void:
	pass

## Pełna równowaga (enemy.gd `_add_poise`, pole `poise` rodzaju): zachwianie na `daze` s. Zwraca false, gdy rodzaj teraz go nie przyjmuje
## (Wołek w szarży) — kubełek zostaje wtedy pełny. Domyślnie: długie chwianie i przerwany zwykły cios.
func poise_break(daze: float) -> bool:
	e._interrupt_windup()
	e._stagger = maxf(e._stagger, daze)
	return true

## Zachowanie dopisuje klucze do `view_info` (stan pola, rozżarzone oczy…).
func view_extra(_d: Dictionary) -> void:
	pass

## Animacja prezentacji: zachowanie może ją zmienić (np. krzyk w polu ochronnym trzyma pozę zapowiedzi).
func anim(a: String, _moving: bool) -> String:
	return a

## Zdarzenie głosu przy początku zapowiedzi (`enemy_defs.gd` voice, `enemy.gd: _present_tick`); Wołek wybiera wg ataku.
func windup_voice() -> String:
	return "attack"

## Rodzaj zapowiedzi (0 = zwykła): zmiana w trakcie `winding` to nowa zapowiedź z własnym głosem (Kapłan: krzyk, wezwanie).
func windup_key() -> int:
	return 0

## Rodzaj zaraz odezwie się głosem `event` (`enemy.gd: _voice`, każdy peer); false = milczy. Rzeźnik urywa tu swój poprzedni głos.
func speak(_event: String) -> bool:
	return true

## Rodzaj sam urywa swoje głosy przy śmierci (`speak`, `present`); innym robi to `enemy.gd: _death_fx`.
func own_throat() -> bool:
	return false

## Rodzina plików dla głosu z danych rodzaju; Mimik bierze odmianę płci tego, kogo udawał.
func voice_fam(base: String) -> String:
	return base

## Tempo głosu zapowiedzi (mnożnik wysokości): 1 = jak w danych; Rzeźnik dopasowuje je do długości zamachu.
func windup_rate() -> float:
	return 1.0

## Od której sekundy próbki zacząć głos zapowiedzi: klient, który dowiedział się o zamachu w trakcie, nie gra go od początku.
func windup_from() -> float:
	return 0.0

## Głos kontaktu ciosu (zdarzenie z `visual_attack_seq`, na każdym peerze); pusty = cios bez własnego dźwięku.
func contact_voice() -> String:
	return ""

## Klip kontaktu zwykłego ciosu (`enemy_motion.gd`); pusty = klip rodzaju z `EnemyMotion.KIND`.
func attack_action() -> String:
	return ""

## Zwrot, od którego liczy się cios w plecy (`enemy.gd: _is_behind`).
func back_side() -> float:
	return e._facing

## Czy kierunek patrzenia modelu 3D pochodzi z serwera (stoi i patrzy na cel), a nie z przesunięcia pozycji.
func server_facing() -> bool:
	return false

## Zwrot modelu na każdym peerze (−1 / 1) zamiast liczonego z ruchu i `_sync`; 0 = zwykłe reguły. Ślepiec: bit zwrotu z bufora pozycji.
func view_facing() -> float:
	return 0.0

## Faza specjalna rodzaju w tiku aktywnego wroga (po percepcji, przed zwykłym łańcuchem decyzji — szarża i rzuty Wołka); true = przejęła ruch w tej klatce.
func tick_phase(_delta: float, _target: Node2D) -> bool:
	return false

## Po ruchu klatki, w której zadziałała `tick_phase` (szarża Wołka rozbija skrzynie i uderza gracza).
func after_phase_move() -> void:
	pass

## Wróg właśnie się obudził (po `active = true`): odczepienie od sufitu (Skoczek), demaskacja (Mimik).
func on_wake() -> void:
	pass

## Tik uśpionego wroga (po sprawdzeniu budzenia): fałszywe wołanie Mimika.
func tick_asleep(_delta: float) -> void:
	pass

## Tik wiszącego (uśpionego) wroga: poruszenie i zasadzka Skoczka.
func tick_hanging(_delta: float) -> void:
	pass

## Po zwykłym ruchu (`move_and_slide`) w klatce aktywnego wroga: lądowanie Skoczka.
func after_slide() -> void:
	pass

## Czy bez śladu i celu wróg wraca do domu (Skoczek po zasadzce czatuje tam, gdzie wylądował).
func returns_home() -> bool:
	return true

## Krzyk gracza dotarł do wroga (`heard` px drogi dźwięku, w zasięgu). `true` — zachowanie obsłużyło go samo: bez budzenia i bez śladu
## (Mimik w przebraniu odpowiada echem, MIMIC_PLAN.md M8).
func hears_scream(_pos: Vector2, _heard: float) -> bool:
	return false

## Głuchy na krzyk gracza i alarm Podsłuchacza (Ćma): wróg nie liczy nawet drogi dźwięku.
func deaf() -> bool:
	return false

## Krzyk (`_scream_fx`) dotarł do tego gracza; false — już nie na czasie, bez dźwięku i fali. Idzie pewnym pakietem, a śmierć zwykłym, więc bywa
## spóźniony: zabity już nie krzyczy.
func on_scream() -> bool:
	return e.alive

## Rodziny głosów spoza `voice` w enemy_defs.gd, które śmierć też urywa (`enemy.gd` `_death_fx`): krzyk rodzaju bez własnego wpisu.
func cries() -> Array:
	return ["podsluchacz_scream"]

## Losowy rozrzut wysokości głosu zdarzenia (± ułamek).
func voice_jitter(_event: String) -> float:
	return 0.06

## Wysokość głosu krzyku `podsluchacz_scream` u rodzaju bez własnego `voice.scream`.
func scream_pitch() -> float:
	return 1.0

## Czy uśpiony wróg wygląda jak zwykły stojący (Mimik: bez przygaszenia „uśpionego").
func disguised() -> bool:
	return false

## Etykieta nad głową, gdy wróg udaje gracza (Mimik); pusta = brak. Rysuje ją warstwa ekranu (world_bars.gd) jak imię gracza.
## Tarcza nad wrogiem w tej chwili (widok 3D rysuje ją bez pytania wszystkich o `view_info`).
func shield_up() -> bool:
	return false

func disguise_label() -> String:
	return ""

## Czy alarm Podsłuchacza go budzi (Mimik w przebraniu nie — pułapka czeka na gracza, nie na hordę).
func alarm_wakes() -> bool:
	return true

## Plakietka powalonego kolegi, gdy wróg go udaje (Mimik, M9; world_bars.gd `_draw_down`); pusta = brak.
func down_state() -> Dictionary:
	return {}

## Wstęp tiku serwera (liczniki zachowania: cooldowny watahy, rzutu na dźwięk).
func tick_prelude(_delta: float) -> void:
	pass

## Tik aktywnego wroga po percepcji (np. strach watahy przed Stalkerem).
func tick_awake(_delta: float) -> void:
	pass

## Czy wróg stoi w miejscu w zapowiedzi zachowania (obok reakcji „zauważył"): zapowiedź rzutu Ślepca.
func holds_still() -> bool:
	return false

## Każdy peer: twarda bryła wroga dla graczy — [początek osi, koniec osi, promień] w px świata (`body_clash.gd`). Pusta: gracze przechodzą
## przez niego jak dotąd. Wróg z bryłą należy do grupy „solid_bodies”.
func solid_body() -> Array:
	return []

## Serwer, aktywny wróg, po decyzji o ruchu i tuż przed nim (przed grawitacją): ostatnia korekta `velocity` (odstęp od gracza).
func before_slide(_delta: float) -> void:
	pass

## Ruch narzucony przez zachowanie w łańcuchu decyzji (po zapowiedziach, przed pościgiem): rzut Ślepca, odskok Trzoska po ciosie; true = ustawił `velocity`.
func drive(_delta: float, _target: Node2D, _speed: float) -> bool:
	return false

## Stan AI w pościgu za widocznym celem (Trzosek po ciosie: RETREAT).
func chase_state() -> int:
	return e.Ai.CHASE

## Jak blisko środka celu zatrzymuje się pościg na wprost (px); Trzosek staje na długość pyska.
func stop_gap() -> float:
	return 3.0

## Ile px przed środkiem wroga musi być cel, żeby dosięgnął go cios tylko przed siebie (`frontal`, `front_only`).
func front_gap(_target: Node2D) -> float:
	return -1.0

## Czy w pościgu wróg czeka na wolne miejsce przy celu (wataha); true = ustawił `velocity`.
func chase_hold(_target: Node2D, _d: Vector2, _speed: float) -> bool:
	return false

## Wróg właśnie zauważył gracza (wataha daje znać kolegom).
func on_sighting(_pos: Vector2) -> void:
	pass

## Cios (zapowiedź skończona, po ustawieniu cooldownu): Trzosek odskakuje.
func after_attack() -> void:
	pass

## Rozstrzygnięcie ciosu po zapowiedzi (po `after_attack`, przed zwykłym trafieniem): `pp` = cel zapowiedzi albo null (przemiana Mimika).
## true = zachowanie samo rozstrzygnęło cios (chwyt Mimika, MIMIC_PLAN.md M6) i rdzeń nie zadaje zwykłych obrażeń.
func strike(_pp: Node2D) -> bool:
	return false

## Serwer, przed pancerzem z `enemy_defs`: obrażenia trafienia `info`, które dochodzą do ciała (skorupa Łupacza). Zachowanie może
## ustawić `info["shell"]` (trafienie zjadł pancerz: iskry i szary hitmarker) i `info["crit"]` (słaby punkt). Domyślnie bez zmian.
func absorb(_info: Dictionary, dmg: float) -> float:
	return dmg

## Stan zachowania w migawce `enemy.gd: _sync` dla klientów i dołączających (skorupa Łupacza: maska całych płyt); -1 = brak.
func net_bits() -> int:
	return -1

## Klient: stan z migawki (`net_bits` serwera).
func apply_net_bits(_bits: int) -> void:
	pass

## Klient: te same bity w chwili, którą pokazuje obraz (ok. 0,1 s po `apply_net_bits`) — dla stanów związanych z miejscem, np. przysiad przed skokiem.
func apply_pose_bits(_bits: int) -> void:
	pass

## Wróg dostał obrażenia (`dmg` po pancerzu i polu, przed sprawdzeniem śmierci), z pełnym `info` trafienia: uwolnienie z chwytu Mimika.
func took_hit(_info: Dictionary, _dmg: float) -> void:
	pass

## Wróg się zapalił.
func on_ignite() -> void:
	pass

## Wróg zginął (po śmierci): morale watahy.
func on_death() -> void:
	pass

## Każdy peer: wróg właśnie padł (`enemy.gd: _death_fx`).
func on_fall() -> void:
	pass

## Wróg dostał obrażenia (też nieśmiertelne trafienie): przerywa zapowiedź rzutu Ślepca.
func on_damaged() -> void:
	pass

## Wróg usłyszał hałas (po ustaleniu śladu `lead`, `dist` = słyszalna odległość po trasie, `amount` = głośność): szarża Ślepca.
func on_heard_noise(_lead: Vector2, _dist: float, _amount: float) -> void:
	pass

## Czy cios ma szansę dosięgnąć celu `_target`, zanim zacznie się zamach. `near` — zwykła reguła odległości z `reach`. Łupacz liczy sam:
## jego łapa sięga w jedną stronę i na kilka px (enemy_mole.gd).
func reaches(_target: Node2D, near: bool) -> bool:
	return near

## Serwer: zamach na `_target` właśnie się zaczął (Łupacz ustala i zamraża kierunek ciosu).
func begin_attack(_target: Node2D) -> void:
	pass

## Czy wróg w ogóle bije w zwarciu (Kapłan jest tylko wsparciem: krzyk i leczenie).
func may_attack() -> bool:
	return true

## Koniec `_ready` węzła wroga (zachowanie może ustawić stan początkowy, np. Żerca zaczyna ukryty).
func on_ready() -> void:
	pass

## Czy wróg jest zamaskowany: niewidoczny i nietrafialny na każdym peerze (stan musi wynikać ze stanu replikowanego, np. `_sp`). Żerca do chwili porwania.
func is_hidden() -> bool:
	return false

## Serwer: czy w chwili `at` (zegar LagComp) wroga nie było widać, więc strzał klienta liczony w przeszłość go nie trafia. Żerca przed ujawnieniem.
func lag_gone(_at: float) -> bool:
	return false

## Serwer: rozmiar strefy trafień w chwili `at` (zegar LagComp) dla rodzaju, u którego zmienia się skokiem; ZERO — wysokość z historii pozycji.
func lag_size(_at: float) -> Vector2:
	return Vector2.ZERO

## Czy trafienie na wysokości głowy (`head_y`) jest też po stronie głowy. Leżący Mimik ma ją na końcu ciała.
func head_at(_at: Vector2) -> bool:
	return true

## Czy ukrycie (`is_hidden`) zdejmuje ciało ruchu z warstwy celów, żeby kule przelatywały. Kret ma od tego `immune` (pod ziemią i tak go nie dosięgną).
func hides_body() -> bool:
	return false

## Serwer: czy widzi gracza `pp` z odległości `d` (po zasięgu wzroku i linii). Łupacz nie widzi kucającego bez ruchu poza 20 px.
func sees(_pp: Node2D, _d: float) -> bool:
	return true

## Serwer: czy trafienie `info` (też wybuch, beczka, obrażenia otoczenia) w ogóle nie dochodzi do wroga — Łupacz w skale (LUPACZ_PLAN.md L0).
## Zamaskowany Żerca zostaje trafialny wybuchem (ujawnia się), więc to nie to samo co `is_hidden`.
func immune(_info: Dictionary) -> bool:
	return false

## Czy obudzenie tego wroga budzi sąsiada `other` (i odwrotnie — rdzeń pyta obie strony); domyślnie cała okolica budzi się razem. Ćma budzi tylko ćmy.
func sibling_wake_ok(_other) -> bool:
	return true

## Serwer: s, po których ten śpiący wstaje, gdy sąsiad `dist` px od niego właśnie się obudził; 0 — w tej samej klatce. Trzosek: fala po watasze.
func sibling_wake_delay(_dist: float) -> float:
	return 0.0

## Serwer: s, po których wstaje śpiący, który sam usłyszał hałas z `_src`; 0 — od razu. Trzosek: najbliższy źródłu pierwszy, reszta za nim.
func noise_wake_delay(_src: Vector2) -> float:
	return 0.0

## Serwer: ucieczka w panice (`_panic` > 0); true = zachowanie ustawiło `velocity` (Trzosek: trasa do kryjówki), false = rdzeń biegnie wprost od źródła.
func flee(_delta: float, _speed: float) -> bool:
	return false

## Serwer: kierunek patrzenia z ruchu (−1 / 1; 0 — zostaje dotychczasowy); `dx` — przesunięcie w ostatnim kroku.
func heading(dx: float) -> float:
	return signf(dx) if absf(dx) > 0.05 else 0.0

## Serwer: biegnąc `way` px/s po podłodze, wróg ma tuż przed sobą stopień o jeden kafel i właśnie się przed nim wybija.
func step_ahead(_way: float) -> bool:
	return false

## Serwer: wróg biegnie do miejsca wybicia (krawędź JUMP `_path[i]`) i ma do niego `left` px. true = skacze już stąd, nie ze środka węzła (o ile
## pozwoli `take_off`).
func gathers(_i: int, _left: float) -> bool:
	return false

## Serwer: wróg stoi w miejscu wybicia. false — jeszcze nie skacze: zachowanie samo ustawiło `velocity.x` (Trzosek przysiada przed skokiem).
func take_off() -> bool:
	return true

## Serwer: prędkość w poziomie (px/s) w locie do węzła grafu oddalonego o `way`.
func air_speed(way: Vector2, speed: float) -> float:
	return signf(way.x) * speed if absf(way.x) > 3.0 else 0.0

## Sąsiedzi go mijają, zamiast ustawiać się za nim (Trzosek, którego trzyma seria).
func yields_way() -> bool:
	return false

## Rozsuwanie sąsiadów w pogoni (`enemy.gd: _separation`): x — odstęp (px), poniżej którego się rozpychają, y — najwyżej tyle razy szybciej niż
## zwykle biegnie ten, którego rozpychanie popycha do przodu.
func spacing() -> Vector2:
	return Vector2(9.0, 1.5)

## Czy snop latarki na śpiącym go budzi (serwer, co ok. 0,12 s, także z `lit` = false). Mimik w przebraniu wytrzymuje dłuższe światło.
func light_wakes(lit: bool) -> bool:
	return lit

## Mnożnik `wake_near` rodzaju (podejście budzi z bliska).
func near_mult() -> float:
	return 1.0

## Kolor etykiety przebrania (`disguise_label`) — jak imię udawanego gracza.
func disguise_color() -> Color:
	return Color.WHITE

## Efekt zachowania na każdym peerze (`enemy.gd: behavior_fx` → RPC), np. pył zabitej ćmy.
func fx(_event: String) -> void:
	pass

## Prezentacja na każdym peerze, co klatkę (`enemy.gd: _process`): pętle dźwięku zależne od stanu replikowanego.
func present(_delta: float) -> void:
	pass

## Węzeł wroga opuszcza drzewo (koniec misji, sprzątanie): zwolnienie zasobów prezentacji.
func on_exit() -> void:
	pass
