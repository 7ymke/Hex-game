extends Control
## Ekran startowy - wybór, które miasta prowadzą ludzie, przed przejściem do
## scenes/main.tscn. Lista miast pochodzi ze wspólnego scripts/player_setup.gd
## (PlayerSetup.LIST), tego samego źródła, z którego korzysta
## game_map_controller.gd, więc oba miejsca zawsze się zgadzają.
##
## W grze są zawsze wszystkie miasta: każde, którego nie wybierze człowiek,
## prowadzi komputer (scenes/computer_player.gd). Kliknięcie karty przełącza
## Człowiek <-> Komputer. Domyślnie jeden człowiek gra przeciwko komputerom,
## bo tak da się zacząć samemu jednym kliknięciem.
##
## Wybór jest przekazywany dalej przez autoload GameSetup
## (computer_player_ids), bo zwykłe węzły sceny nie przeżywają
## change_scene_to_file().
##
## Poprzedzony ekranem głównym (scenes/main_menu.gd - "Nowa gra/Wczytaj grę/
## Zakończ grę") - "Wstecz" wraca tam bez wybierania żadnych miast.

@onready var city_grid: GridContainer = $CenterContainer/Panel/VBox/CityGrid
@onready var start_button: Button = $CenterContainer/Panel/VBox/Buttons/StartButton
@onready var hint_label: Label = $CenterContainer/Panel/VBox/HintLabel
@onready var back_button: Button = $CenterContainer/Panel/VBox/Buttons/BackButton

var city_cards: Dictionary = {}  # player_id(int) -> CityCard (wciśnięta = człowiek)


func _ready() -> void:
	for setup in PlayerSetup.LIST:
		var card = _build_city_card(setup)
		city_grid.add_child(card)
		city_cards[setup["id"]] = card

	start_button.pressed.connect(_on_start_pressed)
	back_button.pressed.connect(_on_back_pressed)
	_update_start_button_state()


## Złota karta = człowiek, przygaszona = komputer.
func _build_city_card(setup: Dictionary) -> CityCard:
	var card = CityCard.new(setup)
	card.tooltip_text = "Kliknij, żeby zmienić, kto prowadzi to miasto."
	var refresh = func(is_human: bool):
		card.show_role(
			is_human, is_human, CityCard.HUMAN_ICON if is_human else CityCard.COMPUTER_ICON,
			"Człowiek" if is_human else "Komputer"
		)
	refresh.call(setup["id"] == PlayerSetup.LIST[0]["id"])
	card.toggled.connect(refresh)
	card.toggled.connect(_on_city_toggled)
	return card


func _on_city_toggled(_pressed: bool) -> void:
	_update_start_button_state()


func _computer_ids() -> Array[int]:
	var ids: Array[int] = []
	for player_id in city_cards:
		if not city_cards[player_id].button_pressed:
			ids.append(player_id)
	return ids


## Wymaga co najmniej jednego człowieka - bez niego nie byłoby komu patrzeć.
func _update_start_button_state() -> void:
	var computers = _computer_ids().size()
	var humans = city_cards.size() - computers
	start_button.disabled = humans < 1
	hint_label.text = (
		"Co najmniej jedno miasto musi prowadzić człowiek." if humans < 1
		else "Ludzie: %d, komputery: %d" % [humans, computers]
	)


func _on_start_pressed() -> void:
	GameSetup.computer_player_ids = _computer_ids()
	get_tree().change_scene_to_file("res://scenes/main.tscn")


func _on_back_pressed() -> void:
	get_tree().change_scene_to_file("res://scenes/main_menu.tscn")
