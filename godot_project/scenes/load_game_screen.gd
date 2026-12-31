extends Control
## Ekran wczytywania gry - lista WSZYSTKICH zapisanych rozgrywek (na
## życzenie: "Chcę aby opcja wczytaj grę wyświetlała listę wszystkich gier
## jakie były grane"), zamiast cichego wczytania jednego domyślnego zapisu.
## Otwierany z scenes/main_menu.gd ("Wczytaj grę") - "Wstecz" wraca tam bez
## wczytywania niczego.
##
## Ten sam ekran służy do wznowienia zapisu online (GameSetup.hosting_from_save)
## - wybrana gra trafia wtedy najpierw do poczekalni.
##
## Każdy wiersz to zwykły Button (jak karty miast na
## scenes/start_screen.gd) - kliknięcie od razu wczytuje TĘ
## rozgrywkę i przechodzi do scenes/main.tscn, analogicznie do "Rozpocznij
## grę" tam. Wybór trafia do SaveManager.pending_load_data, bo zwykłe węzły
## sceny nie przeżywają change_scene_to_file().

@onready var save_list: VBoxContainer = $CenterContainer/Panel/VBox/SaveScroll/SaveList
@onready var hint_label: Label = $CenterContainer/Panel/VBox/HintLabel
@onready var back_button: Button = $CenterContainer/Panel/VBox/BackButton


func _ready() -> void:
	PanelMotion.press_with_escape(back_button)
	back_button.pressed.connect(_on_back_pressed)
	_populate_list()


func _populate_list() -> void:
	var saves = SaveManager.list_saves()
	hint_label.visible = saves.is_empty()

	for save in saves:
		save_list.add_child(_build_save_row(save))


## Wiersz zapisu: data, runda i pionki miast, które w nim grają. Zapis sprzed
## zmiany mapy zostaje na liście (i na dysku), ale jest zablokowany - jego
## pola mają inne położenie niż na obecnej planszy.
func _build_save_row(save: Dictionary) -> Button:
	var button = Button.new()
	button.custom_minimum_size = Vector2(0, 78)
	button.pressed.connect(_on_save_pressed.bind(save["id"]))
	button.disabled = not save["compatible"]

	var box = HBoxContainer.new()
	box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	box.add_theme_constant_override("separation", 4)
	button.add_child(box)
	box.set_anchors_preset(Control.PRESET_FULL_RECT)
	box.offset_left = 20
	box.offset_right = -20
	box.offset_bottom = -5

	var texts = VBoxContainer.new()
	texts.alignment = BoxContainer.ALIGNMENT_CENTER
	texts.mouse_filter = Control.MOUSE_FILTER_IGNORE
	texts.add_theme_constant_override("separation", -2)
	texts.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	box.add_child(texts)
	var title = Label.new()
	title.text = "Runda %d" % save["round_number"]
	title.theme_type_variation = &"SubHeading"
	texts.add_child(title)
	var subtitle = Label.new()
	subtitle.text = save["saved_at_display"]
	if not save["compatible"]:
		subtitle.text += "  -  zapis ze starej mapy, nie da się go wczytać"
	subtitle.theme_type_variation = &"Small"
	texts.add_child(subtitle)

	for setup in PlayerSetup.LIST:
		if save["human_ids"].has(setup["id"]):
			box.add_child(GameIcons.rect(GameIcons.PAWN, 40, setup["color"].lightened(0.12)))
	if button.disabled:
		box.modulate.a = 0.6
	return button


func _on_save_pressed(save_id: String) -> void:
	var data = SaveManager.load_game(save_id)
	if data.is_empty():
		return  # zapis zniknął/uszkodzony między odświeżeniem listy a kliknięciem
	SaveManager.pending_load_data = data
	if not GameSetup.hosting_from_save:
		get_tree().change_scene_to_file("res://scenes/main.tscn")
		return
	var problem = OnlineManager.host_game(UserSettings.read(OnlineManager.NICK_KEY, ""))
	if problem != "":
		SaveManager.pending_load_data = {}
		OnlineManager.last_message = problem
		get_tree().change_scene_to_file(OnlineManager.ONLINE_SCENE)
		return
	get_tree().change_scene_to_file(OnlineManager.LOBBY_SCENE)


func _on_back_pressed() -> void:
	get_tree().change_scene_to_file(
		OnlineManager.ONLINE_SCENE if GameSetup.hosting_from_save else "res://scenes/main_menu.tscn"
	)
