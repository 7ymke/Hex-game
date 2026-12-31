extends Control
## Ekran startowy - wybór, które miasta prowadzą ludzie, przed przejściem do
## scenes/main.tscn. Lista miast pochodzi ze wspólnego scripts/player_setup.gd
## (PlayerSetup.LIST), tego samego źródła, z którego korzysta
## game_map_controller.gd, więc oba miejsca zawsze się zgadzają.
##
## Każde miasto domyślnie stoi puste i nie bierze udziału w grze. Kliknięcie
## karty sadza przy nim człowieka, a pudełeczko "Gra komputer" - komputer
## (scenes/computer_player.gd). Pole miasta spoza gry zostaje na mapie jako
## niczyje i można je zaanektować jak każde inne.
##
## Wybór jest przekazywany dalej przez autoload GameSetup
## (playing_city_ids, computer_player_ids), bo zwykłe węzły sceny nie przeżywają
## change_scene_to_file().
##
## Poprzedzony ekranem głównym (scenes/main_menu.gd - "Nowa gra/Wczytaj grę/
## Zakończ grę") - "Wstecz" wraca tam bez wybierania żadnych miast.

@onready var city_grid: GridContainer = $CenterContainer/Panel/VBox/CityGrid
@onready var start_button: Button = $CenterContainer/Panel/VBox/Buttons/StartButton
@onready var hint_label: Label = $CenterContainer/Panel/VBox/HintLabel
@onready var back_button: Button = $CenterContainer/Panel/VBox/Buttons/BackButton

var city_cards: Dictionary = {}  # player_id(int) -> CityCard (wciśnięta = człowiek)
var _computers: Array[int] = []


func _ready() -> void:
	for setup in PlayerSetup.LIST:
		var card = _build_city_card(setup)
		city_grid.add_child(card)
		city_cards[setup["id"]] = card
		_set_role(card, false, false)

	start_button.pressed.connect(_on_start_pressed)
	PanelMotion.press_with_escape(back_button)
	back_button.pressed.connect(_on_back_pressed)
	_update_start_button_state()


## Złota karta = człowiek, zaznaczone pudełeczko = komputer, przygaszona = nikt.
func _build_city_card(setup: Dictionary) -> CityCard:
	var card = CityCard.new(setup)
	card.toggled.connect(func(is_human): _set_role(card, is_human, false))
	card.computer_toggled.connect(func(is_on): _set_role(card, false, is_on))
	return card


func _set_role(card: CityCard, is_human: bool, is_computer: bool) -> void:
	_computers.erase(card.player_id)
	if is_human:
		card.show_role(true, true, CityCard.HUMAN_ICON, "Człowiek")
		card.tooltip_text = "Kliknij, żeby zrezygnować z tego miasta."
	else:
		card.show_computer_box(is_computer)
		card.tooltip_text = "Kliknij, żeby tym miastem grał człowiek."
		if is_computer:
			_computers.append(card.player_id)
	_update_start_button_state()


func _human_ids() -> Array[int]:
	var ids: Array[int] = []
	for player_id in city_cards:
		if city_cards[player_id].button_pressed:
			ids.append(player_id)
	return ids


## Wymaga co najmniej jednego człowieka - bez niego nie byłoby komu patrzeć.
## Bez przeciwników zagrać można (np. żeby poznać mapę), ale lepiej wiedzieć,
## że tak to wygląda.
func _update_start_button_state() -> void:
	var humans = _human_ids().size()
	start_button.disabled = humans < 1
	if humans < 1:
		hint_label.text = "Kliknij miasto, którym chcesz grać."
	elif humans + _computers.size() == 1:
		hint_label.text = "Na razie grasz bez przeciwników. Zaznacz \"Gra komputer\" przy innych miastach."
	else:
		hint_label.text = "Ludzie: %d, komputery: %d" % [humans, _computers.size()]


func _on_start_pressed() -> void:
	GameSetup.computer_player_ids = _computers.duplicate()
	GameSetup.playing_city_ids = _human_ids() + _computers
	get_tree().change_scene_to_file("res://scenes/main.tscn")


func _on_back_pressed() -> void:
	get_tree().change_scene_to_file("res://scenes/main_menu.tscn")
