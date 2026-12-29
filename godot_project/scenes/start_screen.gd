extends Control
## Ekran startowy - wybór, ile i które miasta (gracze) wezmą udział w
## rozgrywce, przed przejściem do scenes/main.tscn. Lista miast pochodzi ze
## wspólnego scripts/player_setup.gd (PlayerSetup.LIST), tego samego źródła,
## z którego korzysta game_map_controller.gd, więc oba miejsca zawsze się
## zgadzają.
##
## Wybór jest przekazywany dalej przez autoload GameSetup
## (selected_player_ids), bo zwykłe węzły sceny nie przeżywają
## change_scene_to_file().
##
## Poprzedzony ekranem głównym (scenes/main_menu.gd - "Nowa gra/Wczytaj grę/
## Zakończ grę") - "Wstecz" wraca tam bez wybierania żadnych miast.

const CARD_SIZE = Vector2(300, 224)

@onready var city_grid: GridContainer = $CenterContainer/Panel/VBox/CityGrid
@onready var start_button: Button = $CenterContainer/Panel/VBox/Buttons/StartButton
@onready var hint_label: Label = $CenterContainer/Panel/VBox/HintLabel
@onready var back_button: Button = $CenterContainer/Panel/VBox/Buttons/BackButton

var city_cards: Dictionary = {}  # player_id(int) -> Button (toggle)


func _ready() -> void:
	for setup in PlayerSetup.LIST:
		var card = _build_city_card(setup)
		city_grid.add_child(card)
		city_cards[setup["id"]] = card

	start_button.pressed.connect(_on_start_pressed)
	back_button.pressed.connect(_on_back_pressed)
	_update_start_button_state()


## Karta miasta: ten sam wyrenderowany kafelek, który gracz zobaczy na mapie,
## pionek w jego kolorze i nazwa. Złota = gra, przygaszona = nie gra.
func _build_city_card(setup: Dictionary) -> Button:
	var card = Button.new()
	card.toggle_mode = true
	card.button_pressed = true
	card.custom_minimum_size = CARD_SIZE
	card.theme_type_variation = &"CardButton"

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
	art.size = Vector2(CARD_SIZE.x - 40, 168)
	card.add_child(art)

	var caption = HBoxContainer.new()
	caption.alignment = BoxContainer.ALIGNMENT_CENTER
	caption.mouse_filter = Control.MOUSE_FILTER_IGNORE
	caption.add_theme_constant_override("separation", 8)
	caption.position = Vector2(0, 164)
	caption.size = Vector2(CARD_SIZE.x, 44)
	caption.add_child(GameIcons.rect(GameIcons.PAWN, 42, setup["color"].lightened(0.12)))
	var name_label = Label.new()
	name_label.text = setup["city"]
	name_label.theme_type_variation = &"Heading"
	caption.add_child(name_label)
	card.add_child(caption)

	var refresh = func(pressed: bool):
		var fade = Color.WHITE if pressed else Color(0.62, 0.58, 0.55, 0.9)
		art.modulate = fade
		caption.modulate = fade
		name_label.add_theme_color_override("font_color", Palette.TAN_INK if pressed else Palette.CREAM)
		name_label.add_theme_color_override("font_shadow_color", Color.TRANSPARENT if pressed else Palette.BORDER)
	refresh.call(true)
	card.toggled.connect(refresh)
	card.toggled.connect(_on_city_toggled)
	return card


func _on_city_toggled(_pressed: bool) -> void:
	_update_start_button_state()


func _selected_ids() -> Array[int]:
	var ids: Array[int] = []
	for player_id in city_cards:
		if city_cards[player_id].button_pressed:
			ids.append(player_id)
	return ids


## Wymaga co najmniej 2 miast - rozgrywka jednoosobowa nie ma sensu (nie ma
## z kim rywalizować o terytorium/prestiż).
func _update_start_button_state() -> void:
	var count = _selected_ids().size()
	start_button.disabled = count < 2
	hint_label.text = (
		"Wybierz co najmniej 2 miasta." if count < 2
		else "Wybrane miasta: %d" % count
	)


func _on_start_pressed() -> void:
	GameSetup.selected_player_ids = _selected_ids()
	get_tree().change_scene_to_file("res://scenes/main.tscn")


func _on_back_pressed() -> void:
	get_tree().change_scene_to_file("res://scenes/main_menu.tscn")
