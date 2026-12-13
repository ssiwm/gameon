extends RefCounted
## Kto posuwa czynność na przytrzymanie: ja, kolega czy nikt (INTERACT_KEY_PLAN.md „Praca w co-op”). Z tego bierze kolor okrąg wokół [E]
## (interact_mark.gd, klucz oferty `prog_state`) i tekst paska akcji (`hint`).
##
## Przez sieć idzie sam postęp, bez listy pracujących. Każdy peer liczy stan z kierunku zmian postępu w ostatnich WINDOW_S
## (serwer wysyła go co 0,1 s) i z tego, czy sam trzyma [E]. Obiekt woła `tick()` co klatkę fizyki.
##
## - HOLD — trzymam [E] (także chwilę po puszczeniu: w drodze są paczki z moją pracą);
## - ALLY — postęp rośnie, choć nie trzymam: pracuje kolega;
## - DECAY — postęp się cofa (generator, sejf);
## - IDLE — postęp stoi albo go nie ma. Zgubiona ostatnia paczka zostawia klientowi niezerowy postęp — to też spoczynek, nie praca.

const UiTheme := preload("res://scripts/ui_theme.gd")
const Actions := preload("res://scripts/actions.gd")

const IDLE := "idle"
const HOLD := "hold"
const ALLY := "ally"
const DECAY := "decay"
const STEADY := "steady"             ## praca bez końca (pompowanie drezyny): pełny okrąg; podaje ją sam obiekt, nie `state()`

const WINDOW_S := 0.25               ## s bez zmiany postępu, po których uznajemy, że stoi (dwie zgubione paczki z rzędu to jeszcze nie postój)
const GRACE_S := 0.4                 ## s po moim puszczeniu, w których rosnący postęp to jeszcze moja praca
const EPS := 0.0005

var _prog := 0.0
var _dir := 0
var _still_t := 0.0                  ## s od ostatniej zmiany postępu
var _free_t := GRACE_S               ## s od mojego puszczenia [E]

## Co klatkę fizyki: bieżący postęp obiektu i czy lokalny gracz trzyma przy nim [E].
func tick(delta: float, progress: float, mine: bool) -> void:
	_free_t = 0.0 if mine else _free_t + delta
	if absf(progress - _prog) > EPS:
		_dir = 1 if progress > _prog else -1
		_prog = progress
		_still_t = 0.0
		return
	_still_t += delta
	if _still_t > WINDOW_S:
		_dir = 0

func state() -> String:
	if _free_t <= 0.0:
		return HOLD
	if _prog <= 0.0 or _dir == 0:
		return IDLE
	if _dir < 0:
		return DECAY
	return ALLY if _free_t >= GRACE_S else HOLD

## Ktoś teraz pracuje (lampka generatora, drżenie sejfu) — u klienta tak samo jak u hosta.
func rising() -> bool:
	return _dir > 0 and _prog > 0.0

## Podpowiedź paska akcji dla trwającej czynności: `busy` — zdanie, gdy pracuję sam, `helps` — czy druga osoba przyspiesza (wtedy
## zachęta „przytrzymaj, aby pomóc”). Pusty słownik — nic się nie dzieje, obiekt podaje zwykłą zachętę.
func hint(progress: float, busy: String, helps: bool) -> Dictionary:
	if progress <= 0.0:
		return {}
	match state():
		HOLD:
			return {"text": busy, "prog": progress, "col": UiTheme.OK}
		ALLY:
			return {"text": Actions.fmt(tr("A teammate is working  ·  hold [{interact}] to help")) if helps else tr("A teammate is working…"),
				"prog": progress, "col": UiTheme.ACCENT}
		DECAY:
			return {"text": Actions.fmt(tr("Hold [{interact}] to resume")), "prog": progress, "col": UiTheme.MUTED}
	return {}
