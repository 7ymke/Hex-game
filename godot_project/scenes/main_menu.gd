extends Control
## Ekran główny (menu startowe) - "Chcę abyś dodał start screen gdzie będzie
## opcja - New game, Load game, Exit game." Pierwszy ekran po uruchomieniu
## gry (project.godot -> main_scene), przed scenes/start_screen.tscn
## (wybór miast).
##
## "Wczytaj grę" jest wyszarzony, jeśli nie ma żadnego zapisu
## (SaveManager.has_save()) - w przeciwnym razie prowadzi do
## scenes/load_game_screen.tscn, gdzie widać listę WSZYSTKICH zapisanych
## rozgrywek do wyboru (na życzenie: "Chcę aby opcja wczytaj grę
## wyświetlała listę wszystkich gier jakie były grane"), zamiast cicho
## wczytywać jeden domyślny zapis.
##
## "Nowa gra" to gra lokalna (jeden komputer, ludzie na zmianę i komputery),
## "Gra online" prowadzi do scenes/online_screen.tscn.

@onready var new_game_button: Button = $Menu/NewGameButton
@onready var online_button: Button = $Menu/OnlineButton
@onready var load_game_button: Button = $Menu/LoadGameButton
@onready var settings_button: Button = $Menu/SettingsButton
@onready var exit_button: Button = $Menu/ExitButton
@onready var settings_panel: SettingsPanel = $SettingsPanel


func _ready() -> void:
	new_game_button.pressed.connect(_on_new_game_pressed)
	online_button.pressed.connect(_on_online_pressed)
	load_game_button.pressed.connect(_on_load_game_pressed)
	settings_button.pressed.connect(settings_panel.open)
	exit_button.pressed.connect(_on_exit_pressed)
	GameSetup.hosting_from_save = false
	load_game_button.disabled = not SaveManager.has_save()
	# W przeglądarce grę zamyka się razem z kartą.
	exit_button.visible = not OS.has_feature("web")


func _on_new_game_pressed() -> void:
	get_tree().change_scene_to_file("res://scenes/start_screen.tscn")


func _on_online_pressed() -> void:
	get_tree().change_scene_to_file(OnlineManager.ONLINE_SCENE)


func _on_load_game_pressed() -> void:
	get_tree().change_scene_to_file("res://scenes/load_game_screen.tscn")


func _on_exit_pressed() -> void:
	get_tree().quit()
