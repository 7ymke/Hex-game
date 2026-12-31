extends Control
## Ekran "Gra online" (z menu głównego): imię, a potem albo założenie gry na
## tym komputerze, albo dołączenie do czyjejś po adresie. Oba prowadzą do
## poczekalni (scenes/online_lobby.gd). Tu też ląduje gracz, któremu zerwało
## się połączenie - adres jest wtedy już wpisany, więc wraca jednym kliknięciem.
##
## Na stronie, pod której adresem jest też serwer gry, nie ma czego wpisywać ani
## zakładać: zostaje imię i "Dołącz" (OnlineManager.site_address()).

@onready var nick_edit: LineEdit = $CenterContainer/Panel/VBox/NickRow/NickEdit
@onready var host_box: PanelContainer = $CenterContainer/Panel/VBox/Columns/HostBox
@onready var host_button: Button = $CenterContainer/Panel/VBox/Columns/HostBox/VBox/HostButton
@onready var host_saved_button: Button = $CenterContainer/Panel/VBox/Columns/HostBox/VBox/HostSavedButton
@onready var join_text: Label = $CenterContainer/Panel/VBox/Columns/JoinBox/VBox/TextLabel
@onready var address_edit: LineEdit = $CenterContainer/Panel/VBox/Columns/JoinBox/VBox/AddressEdit
@onready var join_button: Button = $CenterContainer/Panel/VBox/Columns/JoinBox/VBox/JoinButton
@onready var message_label: Label = $CenterContainer/Panel/VBox/MessageLabel
@onready var back_button: Button = $CenterContainer/Panel/VBox/BackButton


func _ready() -> void:
	nick_edit.max_length = OnlineManager.NICK_MAX_LENGTH
	nick_edit.text = UserSettings.read(OnlineManager.NICK_KEY, "")
	address_edit.text = UserSettings.read(OnlineManager.ADDRESS_KEY, "")
	message_label.text = OnlineManager.last_message
	OnlineManager.last_message = ""

	host_button.pressed.connect(_on_host_pressed)
	host_saved_button.pressed.connect(_on_host_saved_pressed)
	join_button.pressed.connect(_on_join_pressed)
	address_edit.text_submitted.connect(func(_text): _on_join_pressed())
	PanelMotion.press_with_escape(back_button)
	back_button.pressed.connect(_on_back_pressed)
	OnlineManager.join_failed.connect(_on_join_failed)

	host_saved_button.disabled = not SaveManager.has_save()
	if OnlineManager.site_address() != "":
		host_box.hide()
		address_edit.hide()
		message_label.custom_minimum_size.x = 0.0
		address_edit.text = OnlineManager.site_address()
		join_text.text = "Gra trwa na serwerze tej strony, także gdy nikogo na niej nie ma. Kto wejdzie pierwszy, zostaje hostem: zaczyna grę i zmienia rundy."
		nick_edit.text_submitted.connect(func(_text): _on_join_pressed())
	elif OS.has_feature("web"):
		# Przeglądarka nie pozwala stronie przyjmować połączeń.
		host_button.disabled = true
		host_saved_button.disabled = true
		message_label.text = "W przeglądarce można dołączyć do hosta albo do serwera, ale nie da się założyć gry u siebie."
	GameSetup.hosting_from_save = false


func _on_host_pressed() -> void:
	UserSettings.write(OnlineManager.NICK_KEY, nick_edit.text)
	SaveManager.pending_load_data = {}
	var problem = OnlineManager.host_game(nick_edit.text)
	if problem != "":
		message_label.text = problem
		return
	get_tree().change_scene_to_file(OnlineManager.LOBBY_SCENE)


func _on_host_saved_pressed() -> void:
	UserSettings.write(OnlineManager.NICK_KEY, nick_edit.text)
	GameSetup.hosting_from_save = true
	get_tree().change_scene_to_file("res://scenes/load_game_screen.tscn")


func _on_join_pressed() -> void:
	if join_button.disabled:
		return
	join_button.disabled = true
	join_button.text = "Łączenie..."
	message_label.text = ""
	OnlineManager.join_game(address_edit.text, nick_edit.text)


func _on_join_failed(reason: String) -> void:
	join_button.disabled = false
	join_button.text = "Dołącz"
	message_label.text = reason


func _on_back_pressed() -> void:
	OnlineManager.leave()
	get_tree().change_scene_to_file("res://scenes/main_menu.tscn")
