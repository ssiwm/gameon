extends Node
## Rejestruje akcje wejściowe w kodzie, żeby project.godot był prosty. Lista akcji i ich klawisze są w `actions.gd`.
## Dodatkowo wykrywa, z jakiego urządzenia gracz korzysta (klawiatura / mysz albo pad), żeby podpowiedzi pokazywały
## właściwe przyciski; ekrany odświeżają się po sygnale `device_changed`.

signal device_changed(pad: bool)
signal pad_missing_changed(missing: bool)       ## `pad_missing` się zmieniło (menu pauzy, player.gd)

const Actions := preload("res://scripts/actions.gd")
const SessionLog := preload("res://scripts/session_log.gd")
const STICK_ON := 0.5                ## odchylenie drążka / spustu uznawane za „gracz używa pada"
const MOUSE_MOVE := 4.0              ## ruch myszy (piksele na zdarzenie) uznawany za „gracz używa myszy"

## Pad, którym gracz właśnie grał, rozłączył się. Gaśnie, gdy jakiś pad wróci albo gracz sięgnie po klawiaturę lub mysz.
var pad_missing := false

func _enter_tree() -> void:
	SessionLog.mark("autoload_s")                  # start procesu → autoloady (zdarzenie `boot`, START_FLOW_PLAN.md E3)
	Actions.register()
	Input.joy_connection_changed.connect(_joy_connection_changed)
	# Sygnał okna zamiast `_input`: panel, który przejął zdarzenie (stanowisko, menu pauzy), i zatrzymane drzewo nie zasłaniają
	# zmiany urządzenia — autoload dostaje `_input` ostatni, a na pauzie wcale.
	get_tree().root.window_input.connect(track)
	get_tree().node_added.connect(_on_node_added)         # dźwięk najechania na każdy przycisk (bez zmian w kodzie ekranów)

func _on_node_added(n: Node) -> void:
	if n is BaseButton and DisplayServer.get_name() != "headless":
		var hover := _hover.bind(n)
		if not (n as BaseButton).mouse_entered.is_connected(hover):
			(n as BaseButton).mouse_entered.connect(hover) # reparent przycisków warsztatu ponownie emituje node_added

func _hover(b: BaseButton) -> void:
	if is_instance_valid(b) and not b.disabled and b.is_visible_in_tree():
		Audio.play("ui_click", Audio.BUS_UI, -24.0, 1.6)

func _joy_connection_changed(device: int, connected: bool) -> void:
	if connected:
		_set_pad_missing(false)
		return
	if device != Actions.pad_device:
		return
	var used := Actions.pad_mode                          # gracz przeszedł już na klawiaturę: odłożony pad gaśnie bez komunikatu
	Actions.pad_device = -1
	Actions.pad_family = "xbox"
	Actions.pad_mode = false
	if used:
		_set_pad_missing(true)                             # przed zwolnieniem akcji: player.gd rozbraja rzut, więc puszczenie nie rzuca granatu
		_release_held()
	device_changed.emit(false)

## Nic trzymanego na padzie nie zostaje wciśnięte (bieg, ogień, celowanie) — postać w kooperacji gra dalej bez gracza.
func _release_held() -> void:
	for id: String in Actions.DEFS:
		if InputMap.has_action(id) and Input.is_action_pressed(id):
			Input.action_release(id)

func _set_pad_missing(on: bool) -> void:
	if on == pad_missing:
		return
	pad_missing = on
	pad_missing_changed.emit(on)

## Każde zdarzenie wejścia gry (sygnał okna `window_input`, przed panelami): z czego gracz teraz korzysta.
func track(event: InputEvent) -> void:
	if event is InputEventMouseMotion:
		SessionLog.mouse_events += 1
	var previous_device := Actions.pad_device
	var pad := Actions.pad_mode
	var used := true                                       # zdarzenie, które mówi, czym gracz gra (nie puszczenie klawisza ani drgnięcie osi)
	if event is InputEventJoypadButton and event.pressed:
		pad = true
	elif event is InputEventJoypadMotion and absf(event.axis_value) >= STICK_ON:
		pad = true
	elif event is InputEventKey and event.pressed:
		pad = false
	elif event is InputEventMouseButton and event.pressed:
		pad = false
	elif event is InputEventMouseMotion and (event as InputEventMouseMotion).relative.length() >= MOUSE_MOVE:
		pad = false
	else:
		used = false
	if used:
		_set_pad_missing(false)                            # gracz gra dalej: na innym padzie, klawiaturą albo myszą
	if pad and (event is InputEventJoypadButton or event is InputEventJoypadMotion):
		Actions.pad_device = event.device
		Actions.pad_family = Actions.family_of(Input.get_joy_name(event.device))
	if pad != Actions.pad_mode or (pad and previous_device != Actions.pad_device):
		Actions.pad_mode = pad
		device_changed.emit(pad)
