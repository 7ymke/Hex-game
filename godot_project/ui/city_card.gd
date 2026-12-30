class_name CityCard
extends Button
## Karta miasta na ekranach wyboru (scenes/start_screen.gd i poczekalnia gry
## online, scenes/online_lobby.gd): ten sam wyrenderowany kafelek, który gracz
## zobaczy na mapie, pionek w jego kolorze, nazwa i podpis, kto je prowadzi.
## Złota (wciśnięta) = wybrana, przygaszona = nie.

const CARD_SIZE = Vector2(300, 224)
## Największa wysokość miasta nad środkiem heksa w atlasie (Poznań).
const ART_HEIGHT_ABOVE_CENTER = 143.0
const HUMAN_ICON = preload("res://assets/icons/ui/user.svg")
const COMPUTER_ICON = preload("res://assets/icons/ui/robot.svg")

var player_id = -1

var _art: TextureRect
var _name_label: Label
var _role_icon: TextureRect
var _role_label: Label


func _init(setup: Dictionary) -> void:
	player_id = setup["id"]
	toggle_mode = true
	custom_minimum_size = CARD_SIZE
	theme_type_variation = &"CardButton"

	_art = TextureRect.new()
	var atlas = AtlasTexture.new()
	atlas.atlas = HexMapView.TILES_TEXTURE
	var art_name = "card_%s" % HexMapView.CITY_TILE[setup["city"]]
	atlas.region = TileAtlas.region(art_name)
	# Wieże mają różną wysokość - pusty margines u góry wyrównuje obrazki, żeby
	# wszystkie miasta były tej samej wielkości i stały na tej samej linii.
	var above = ART_HEIGHT_ABOVE_CENTER - TileAtlas.origin(art_name).y
	atlas.margin = Rect2(0, above, 0, above)
	_art.texture = atlas
	_art.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_art.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_art.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	_art.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_art.position = Vector2(20, 2)
	_art.size = Vector2(CARD_SIZE.x - 40, 150)
	add_child(_art)

	var caption = _build_caption_row(148, 40)
	caption.add_child(GameIcons.rect(GameIcons.PAWN, 38, setup["color"].lightened(0.12)))
	_name_label = Label.new()
	_name_label.text = setup["city"]
	_name_label.theme_type_variation = &"Heading"
	caption.add_child(_name_label)

	var role = _build_caption_row(184, 24)
	_role_icon = GameIcons.rect(COMPUTER_ICON, 20)
	role.add_child(_role_icon)
	_role_label = Label.new()
	_role_label.theme_type_variation = &"SubHeading"
	role.add_child(_role_label)


func _build_caption_row(top: float, height: float) -> HBoxContainer:
	var row = HBoxContainer.new()
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_theme_constant_override("separation", 8)
	row.position = Vector2(0, top)
	row.size = Vector2(CARD_SIZE.x, height)
	add_child(row)
	return row


## `selected` - złota karta; `lit` - obrazek w pełnych barwach.
func show_role(selected: bool, lit: bool, icon: Texture2D, text: String) -> void:
	set_pressed_no_signal(selected)
	var ink = Palette.TAN_INK if selected else Palette.CREAM
	_art.modulate = Color.WHITE if lit else Color(0.72, 0.68, 0.65)
	_name_label.add_theme_color_override("font_color", ink)
	_name_label.add_theme_color_override("font_shadow_color", Color.TRANSPARENT if selected else Palette.BORDER)
	_role_label.text = text
	_role_label.add_theme_color_override("font_color", ink)
	_role_icon.texture = icon
	_role_icon.modulate = ink
