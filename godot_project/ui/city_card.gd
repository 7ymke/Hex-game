class_name CityCard
extends Button
## Karta miasta na ekranach wyboru (scenes/start_screen.gd i poczekalnia gry
## online, scenes/online_lobby.gd): ten sam wyrenderowany kafelek, który gracz
## zobaczy na mapie, pionek w jego kolorze, nazwa i podpis, kto je prowadzi.
## Złota (wciśnięta) = wybrana. Miasto, którego nikt nie wziął, ma zamiast
## podpisu pudełeczko "Gra komputer"; niezaznaczone = nie ma go w grze.

signal computer_toggled(is_on: bool)

const CARD_SIZE = Vector2(300, 224)
## Największa wysokość miasta nad środkiem heksa w atlasie (Poznań).
const ART_HEIGHT_ABOVE_CENTER = 143.0
const HUMAN_ICON = preload("res://assets/icons/ui/user.svg")
const COMPUTER_ICON = preload("res://assets/icons/ui/robot.svg")
const BOX_ICON = preload("res://assets/icons/ui/box.svg")
const BOX_CHECKED_ICON = preload("res://assets/icons/ui/box_checked.svg")
const DIMMED = Color(0.50, 0.47, 0.45)

var player_id = -1

var _art: TextureRect
var _name_label: Label
var _role_icon: TextureRect
var _role_label: Label
var _computer_box: Button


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

	var caption = _build_caption_row(143, 40)
	caption.add_child(GameIcons.rect(GameIcons.PAWN, 38, setup["color"].lightened(0.12)))
	_name_label = Label.new()
	_name_label.text = setup["city"]
	_name_label.theme_type_variation = &"Heading"
	caption.add_child(_name_label)

	var role = _build_caption_row(186, 24)
	_role_icon = GameIcons.rect(COMPUTER_ICON, 20)
	role.add_child(_role_icon)
	_role_label = Label.new()
	_role_label.theme_type_variation = &"SubHeading"
	role.add_child(_role_label)

	_computer_box = Button.new()
	_computer_box.text = "Gra komputer"
	_computer_box.toggle_mode = true
	_computer_box.focus_mode = Control.FOCUS_NONE
	_computer_box.add_theme_constant_override("icon_max_width", 22)
	_computer_box.add_theme_constant_override("h_separation", 9)
	for style in ["normal", "hover", "pressed", "disabled", "focus"]:
		_computer_box.add_theme_stylebox_override(style, StyleBoxEmpty.new())
	for state in ["hover", "hover_pressed"]:
		for part in ["font", "icon"]:
			_computer_box.add_theme_color_override("%s_%s_color" % [part, state], Palette.GOLD_BRIGHT)
	_computer_box.toggled.connect(func(is_on): computer_toggled.emit(is_on))
	_computer_box.visible = false
	role.add_child(_computer_box)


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
	_show_box(false)
	var ink = Palette.TAN_INK if selected else Palette.CREAM
	_art.modulate = Color.WHITE if lit else DIMMED
	_name_label.add_theme_color_override("font_color", ink)
	_name_label.add_theme_color_override("font_shadow_color", Color.TRANSPARENT if selected else Palette.BORDER)
	_role_label.text = text
	_role_label.add_theme_color_override("font_color", ink)
	_role_icon.texture = icon
	_role_icon.modulate = ink


## Miasto bez człowieka: pudełeczko, którym włącza się komputer. `locked` -
## zaznaczenia nie da się zmienić (`why` tłumaczy w dymku, dlaczego).
func show_computer_box(ticked: bool, locked: bool = false, why: String = "") -> void:
	show_role(false, ticked, COMPUTER_ICON, "")
	_show_box(true)
	_computer_box.set_pressed_no_signal(ticked)
	_computer_box.icon = BOX_CHECKED_ICON if ticked else BOX_ICON
	_computer_box.disabled = locked
	_computer_box.tooltip_text = why if locked else "Zaznacz, żeby tym miastem grał komputer. Bez tego miasta nie będzie w grze."


func _show_box(on: bool) -> void:
	_computer_box.visible = on
	_role_icon.visible = not on
	_role_label.visible = not on
