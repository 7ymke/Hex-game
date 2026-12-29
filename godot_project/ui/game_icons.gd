class_name GameIcons
extends RefCounted
## Jedno miejsce z ikonami gry - renderowane ikony surowców (assets/icons/*.png,
## z tools/art/render_props.py) i białe ikony interfejsu (assets/icons/ui/*.svg,
## Tabler Icons, MIT), barwione kolorem w miejscu użycia.

const RESOURCES = {
	HexData.ResourceType.GAS: preload("res://assets/icons/gas.png"),
	HexData.ResourceType.COPPER: preload("res://assets/icons/copper.png"),
	HexData.ResourceType.COAL: preload("res://assets/icons/coal.png"),
	HexData.ResourceType.WOOD: preload("res://assets/icons/wood.png"),
	HexData.ResourceType.FOOD: preload("res://assets/icons/food.png"),
	HexData.ResourceType.NICKEL: preload("res://assets/icons/nickel.png"),
	HexData.ResourceType.OIL: preload("res://assets/icons/oil.png"),
}
const MONEY = preload("res://assets/icons/money.png")
const PRESTIGE = preload("res://assets/icons/prestige.png")

const CHECK = preload("res://assets/icons/ui/check.svg")
const LOCK = preload("res://assets/icons/ui/lock.svg")
const PAWN = preload("res://assets/icons/meeple.png")

const SEASONS = {
	GameBalance.Season.SPRING: preload("res://assets/icons/ui/spring.svg"),
	GameBalance.Season.SUMMER: preload("res://assets/icons/ui/summer.svg"),
	GameBalance.Season.AUTUMN: preload("res://assets/icons/ui/autumn.svg"),
	GameBalance.Season.WINTER: preload("res://assets/icons/ui/winter.svg"),
}

const SKILLS = {
	"extra_unit": preload("res://assets/icons/ui/recruit.svg"),
	"movement_stamina": preload("res://assets/icons/ui/walk.svg"),
	"advanced_logging": preload("res://assets/icons/ui/forest.svg"),
	"reconnaissance": preload("res://assets/icons/ui/eye.svg"),
	"territorial_logistics": preload("res://assets/icons/ui/flag.svg"),
	"road_infrastructure": preload("res://assets/icons/ui/road.svg"),
	"fortifications": preload("res://assets/icons/ui/shield.svg"),
	"industrial_development": preload("res://assets/icons/ui/factory.svg"),
	"crisis_management": preload("res://assets/icons/ui/crisis.svg"),
}


static func resource(type: HexData.ResourceType) -> Texture2D:
	return RESOURCES.get(type)


## Pionek zabarwiony kolorem gracza jako osobna tekstura - tam, gdzie nie da
## się użyć `modulate` (pozycje listy rozwijanej).
static func pawn(color: Color) -> Texture2D:
	var image = PAWN.get_image()
	if image.is_compressed():
		image.decompress()
	image.clear_mipmaps()
	image.convert(Image.FORMAT_RGBA8)
	image.resize(40, 41, Image.INTERPOLATE_LANCZOS)
	var tint = color.lightened(0.12)
	for y in range(image.get_height()):
		for x in range(image.get_width()):
			image.set_pixel(x, y, image.get_pixel(x, y) * tint)
	return ImageTexture.create_from_image(image)


## Ikona o stałym rozmiarze, gotowa do wstawienia w dowolny kontener.
static func rect(texture: Texture2D, icon_size: float, tint: Color = Color.WHITE) -> TextureRect:
	var node = TextureRect.new()
	node.texture = texture
	node.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	node.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	node.custom_minimum_size = Vector2(icon_size, icon_size)
	node.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	node.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	node.mouse_filter = Control.MOUSE_FILTER_IGNORE
	node.modulate = tint
	return node


## Koszt jako rząd "ikona + liczba" zamiast samego tekstu. Gdy podano
## gracza, liczby, na które go nie stać, są czerwone.
static func cost_row(costs: Dictionary, player: PlayerData = null, font_size: int = 12, ink: Color = Palette.CREAM) -> HBoxContainer:
	var row = HBoxContainer.new()
	row.add_theme_constant_override("separation", 3)
	for type in costs:
		var icon = rect(resource(type), font_size + 7)
		icon.mouse_filter = Control.MOUSE_FILTER_PASS
		icon.tooltip_text = HexData.RESOURCE_DISPLAY_NAMES.get(type, "?")
		row.add_child(icon)
		var label = Label.new()
		label.text = "%d" % int(costs[type])
		label.add_theme_font_size_override("font_size", font_size)
		var missing = player != null and player.get_resource_amount(type) < costs[type]
		label.add_theme_color_override("font_color", (Palette.RED_BRIGHT if ink.get_luminance() > 0.5 else Palette.RED_DARK) if missing else ink)
		row.add_child(label)
		var gap = Control.new()
		gap.custom_minimum_size = Vector2(3, 0)
		row.add_child(gap)
	return row
