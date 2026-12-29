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

const CARD_SIZE = Vector2(300, 224)
const HUMAN_ICON = preload("res://assets/icons/ui/user.svg")
const COMPUTER_ICON = preload("res://assets/icons/ui/robot.svg")

@onready var city_grid: GridContainer = $CenterContainer/Panel/VBox/CityGrid
@onready var start_button: Button = $CenterContainer/Panel/VBox/Buttons/StartButton
@onready var hint_label: Label = $CenterContainer/Panel/VBox/HintLabel
@onready var back_button: Button = $CenterContainer/Panel/VBox/Buttons/BackButton

var city_cards: Dictionary = {}  # player_id(int) -> Button (toggle, wciśnięty = człowiek)


func _ready() -> void:
	for setup in PlayerSetup.LIST:
		var card = _build_city_card(setup)
		city_grid.add_child(card)
		city_cards[setup["id"]] = card

	start_button.pressed.connect(_on_start_pressed)
	back_button.pressed.connect(_on_back_pressed)
	_update_start_button_state()


## Karta miasta: ten sam wyrenderowany kafelek, który gracz zobaczy na mapie,
## pionek w jego kolorze, nazwa i kto je prowadzi. Złota = człowiek,
## przygaszona = komputer.
func _build_city_card(setup: Dictionary) -> Button:
	var card = Button.new()
	card.toggle_mode = true
	card.custom_minimum_size = CARD_SIZE
	card.theme_type_variation = &"CardButton"
	card.tooltip_text = "Kliknij, żeby zmienić, kto prowadzi to miasto."

	var art = TextureRect.new()
	var atlas = AtlasTexture.new()
	atlas.atlas = HexMapView.TILES_TEXTURE
	# Bez pustego marginesu nad wieżami - komórka atlasu ma zapas na góry.
	atlas.region = TileAtlas.region("city_%s_summer" % HexMapView.CITY_TILE[setup["city"]]).grow_side(SIDE_TOP, -56)
	art.texture = atlas
	art.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	art.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	art.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	art.mouse_filter = Control.MOUSE_FILTER_IGNORE
	art.position = Vector2(20, 2)
	art.size = Vector2(CARD_SIZE.x - 40, 150)
	card.add_child(art)

	var caption = _build_caption_row(148, 40)
	caption.add_child(GameIcons.rect(GameIcons.PAWN, 38, setup["color"].lightened(0.12)))
	var name_label = Label.new()
	name_label.text = setup["city"]
	name_label.theme_type_variation = &"Heading"
	caption.add_child(name_label)
	card.add_child(caption)

	var role = _build_caption_row(184, 24)
	var role_icon = GameIcons.rect(COMPUTER_ICON, 20)
	role.add_child(role_icon)
	var role_label = Label.new()
	role_label.theme_type_variation = &"SubHeading"
	role.add_child(role_label)
	card.add_child(role)

	var refresh = func(is_human: bool):
		var ink = Palette.TAN_INK if is_human else Palette.CREAM
		art.modulate = Color.WHITE if is_human else Color(0.72, 0.68, 0.65)
		name_label.add_theme_color_override("font_color", ink)
		name_label.add_theme_color_override("font_shadow_color", Color.TRANSPARENT if is_human else Palette.BORDER)
		role_label.text = "Człowiek" if is_human else "Komputer"
		role_label.add_theme_color_override("font_color", ink)
		role_icon.texture = HUMAN_ICON if is_human else COMPUTER_ICON
		role_icon.modulate = ink
	card.button_pressed = setup["id"] == PlayerSetup.LIST[0]["id"]
	refresh.call(card.button_pressed)
	card.toggled.connect(refresh)
	card.toggled.connect(_on_city_toggled)
	return card


func _build_caption_row(top: float, height: float) -> HBoxContainer:
	var row = HBoxContainer.new()
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_theme_constant_override("separation", 8)
	row.position = Vector2(0, top)
	row.size = Vector2(CARD_SIZE.x, height)
	return row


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
