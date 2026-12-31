class_name SettingsPanel
extends CanvasLayer
## Okno "Ustawienia": głośność muzyki i efektów oraz ponowne uruchomienie
## samouczka, a w trakcie gry także wyjście do menu. Wspólne dla menu głównego
## i gry.

signal tutorial_requested
signal leave_requested
## Tylko host gry na osobnym serwerze.
signal new_game_requested

## Szerokość panelu bocznego, o którą okno przesuwa się w lewo, żeby stać na
## środku mapy tak jak pozostałe okna gry (0 = środek ekranu).
@export var sidebar_width = 0.0
## Przyciski, które mają sens tylko w trakcie gry (samouczek, wyjście).
@export var show_tutorial_button = false

@onready var background: PanelContainer = $Background
@onready var close_button: Button = $Background/VBox/HeaderRow/CloseButton
@onready var tutorial_button: Button = $Background/VBox/TutorialButton
@onready var new_game_button: Button = $Background/VBox/NewGameButton
@onready var leave_button: Button = $Background/VBox/LeaveButton
@onready var sliders: Dictionary = {
	AudioManager.MUSIC_BUS: $Background/VBox/MusicRow/Box/Slider,
	AudioManager.EFFECTS_BUS: $Background/VBox/EffectsRow/Box/Slider,
}
@onready var value_labels: Dictionary = {
	AudioManager.MUSIC_BUS: $Background/VBox/MusicRow/Box/ValueLabel,
	AudioManager.EFFECTS_BUS: $Background/VBox/EffectsRow/Box/ValueLabel,
}


var _leave_confirmed = false
var _new_game_confirmed = false


func _ready() -> void:
	visible = false
	background.offset_left -= sidebar_width / 2.0
	background.offset_right -= sidebar_width / 2.0
	tutorial_button.visible = show_tutorial_button
	PanelMotion.press_with_escape(close_button)
	close_button.pressed.connect(func(): visible = false)
	tutorial_button.pressed.connect(_on_tutorial_pressed)
	leave_button.visible = show_tutorial_button
	leave_button.pressed.connect(_on_leave_pressed)
	new_game_button.pressed.connect(_on_new_game_pressed)

	var grabber = HexShape.make_texture(Vector2i(26, 23), Palette.CREAM, Palette.BORDER, 2.5)
	for bus in sliders:
		var slider: HSlider = sliders[bus]
		for icon_name in ["grabber", "grabber_highlight", "grabber_disabled"]:
			slider.add_theme_icon_override(icon_name, grabber)
		slider.value = AudioManager.get_volume(bus) * 100.0
		_show_value(slider.value, bus)
		slider.value_changed.connect(_on_volume_changed.bind(bus))
		slider.drag_ended.connect(_on_drag_ended.bind(bus))


func open() -> void:
	visible = true
	_leave_confirmed = false
	leave_button.text = "Wyjdź do menu"
	_new_game_confirmed = false
	new_game_button.text = "Zacznij nową grę na serwerze"
	new_game_button.visible = show_tutorial_button and OnlineManager.on_server and OnlineManager.is_in_charge()
	PanelMotion.pop_in(background)


func _on_volume_changed(value: float, bus: String) -> void:
	AudioManager.set_volume(bus, value / 100.0, not Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT))
	_show_value(value, bus)


## Zapis po puszczeniu suwaka; przy efektach od razu słychać próbkę.
func _on_drag_ended(_changed: bool, bus: String) -> void:
	AudioManager.set_volume(bus, sliders[bus].value / 100.0)
	if bus == AudioManager.EFFECTS_BUS:
		AudioManager.play("coins")


func _show_value(value: float, bus: String) -> void:
	value_labels[bus].text = "%d%%" % int(value) if value > 0.0 else "wył."


func _on_tutorial_pressed() -> void:
	visible = false
	tutorial_requested.emit()


## Obecna gra przepada dla wszystkich, więc też trzeba kliknąć drugi raz.
func _on_new_game_pressed() -> void:
	if not _new_game_confirmed:
		_new_game_confirmed = true
		new_game_button.text = "Na pewno? Obecna gra się skończy"
		return
	visible = false
	new_game_requested.emit()


## Host zamyka grę wszystkim, więc musi kliknąć drugi raz.
func _on_leave_pressed() -> void:
	if OnlineManager.is_host() and not _leave_confirmed:
		_leave_confirmed = true
		leave_button.text = "Na pewno? Gra skończy się u wszystkich"
		return
	leave_requested.emit()
