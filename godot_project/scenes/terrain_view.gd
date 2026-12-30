class_name TerrainView
extends ColorRect
## Ciągłe podłoże całej mapy ("Czy możesz zrobić aby tereny się łączyły (tak
## jak w civ 6)"): jeden prostokąt z ui/terrain.gdshader zamiast ~480 osobnych
## kafelków z własną krawędzią. Ten skrypt tylko mówi shaderowi, co gdzie jest:
## mała tekstura ma jeden piksel na pole (teren, widoczność, pożar), a barwy
## zmieniają się z porą roku.
##
## Pole nieodkryte ma w teksturze widoczność 0 i shader w ogóle nie czyta jego
## terenu - przejścia nie zdradzają, co leży pod mgłą.

## Numery terenów - te same co w ui/terrain.gdshader.
enum Ground { NONE, FIELDS, FOREST, ROCK, WATER, CITY, MEADOW, SAND, MARSH }

const CELL_MARGIN = 2
const EDGE_MARGIN = 60.0
const SEA_CELL = Color(0, 0, 0, 1)

## Prawdziwe jeziora (tools/generate_map.py): odległość od brzegu, 128 = brzeg.
## Zaimportowane jako Image, bo czyta je też TerrainProps.
const LAKES: Image = preload("res://assets/map/lakes.png")
## Światło na zboczach wyżyn i pogórzy, ten sam wycinek mapy co jeziora.
const RELIEF_TEXTURE = preload("res://assets/map/relief.png")
const LAKES_ORIGIN = Vector2(-60, -60)
const LAKES_STEP = 1.5
const LAKES_RANGE = 12.0
const RANDOM_SIZE = 64

## Krajobraz parków narodowych (HexData.kind); reszta parków to łąka.
const PARK_GROUND = {
	"park_peak": Ground.ROCK,
	"park_forest": Ground.FOREST,
	"park_bison": Ground.FOREST,
	"park_lake": Ground.FOREST,
	"park_wetland": Ground.MARSH,
	"park_dunes": Ground.SAND,
}

const SEASON_COLORS = {
	GameBalance.Season.SPRING: {
		"crops": ["94bd4b", "e6c63a", "8a6644", "77ad46", "86b64a", "7fb04a"],
		"grass": "7dab45", "meadow": "7fae49", "forest": "4c7434", "rock": "a39d92",
	},
	GameBalance.Season.SUMMER: {
		"crops": ["dcb552", "8fae48", "c99b48", "6c933f", "e2c164", "7ea246"],
		"grass": "769a43", "meadow": "7a9f46", "forest": "456a32", "rock": "a39d92",
	},
	GameBalance.Season.AUTUMN: {
		"crops": ["c49d60", "86593a", "b1803f", "9b943e", "a98a4c", "a09b45"],
		"grass": "969140", "meadow": "a19b48", "forest": "77692f", "rock": "a39b8e",
	},
	GameBalance.Season.WINTER: {
		"crops": ["d3dce6", "bccad8", "c6c0b6", "c9d5e0", "dbe3ea", "d0dbe6"],
		"grass": "b9c8d6", "meadow": "cbd7e2", "forest": "aebfcd", "rock": "b3b8c0",
	},
}
const SUMMER_FIXED = {"sand": "e0c888", "path": "cdb389", "cobble": "c0ae92", "water": "4fa6c0", "deep_water": "2c7497"}
const WINTER_FIXED = {"sand": "d5d8d4", "path": "c9c6c0", "cobble": "c4c6c8", "water": "bcdce9", "deep_water": "9cc6da"}

static var _random_bytes: PackedByteArray

var _map_view: HexMapView
var _cells: Image
var _cells_texture: ImageTexture


func _init(map_view: HexMapView) -> void:
	_map_view = map_view
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	z_index = -1


func _ready() -> void:
	var area = Rect2(_map_view.center_of(_map_view.hexes_in_draw_order()[0].hex_id), Vector2.ZERO)
	var last = Vector2i.ZERO
	for hex in _map_view.hexes_in_draw_order():
		area = area.expand(_map_view.center_of(hex.hex_id))
		last = Vector2i(maxi(last.x, hex.axial_q), maxi(last.y, hex.axial_r))
	area = area.grow(EDGE_MARGIN)
	position = area.position
	size = area.size

	_cells = Image.create(last.x + 1 + 2 * CELL_MARGIN, last.y + 1 + 2 * CELL_MARGIN, false, Image.FORMAT_RGBA8)
	for cell in MapData.sea_cells:
		var at = cell + Vector2i(CELL_MARGIN, CELL_MARGIN)
		if Rect2i(Vector2i.ZERO, _cells.get_size()).has_point(at):
			_cells.set_pixelv(at, SEA_CELL)
	_cells_texture = ImageTexture.create_from_image(_cells)

	var noise = FastNoiseLite.new()
	noise.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	noise.frequency = 0.012
	noise.fractal_octaves = 5
	var noise_texture = NoiseTexture2D.new()
	noise_texture.width = 512
	noise_texture.height = 512
	noise_texture.seamless = true
	noise_texture.generate_mipmaps = true
	noise_texture.noise = noise

	var shader_material = ShaderMaterial.new()
	shader_material.shader = preload("res://ui/terrain.gdshader")
	material = shader_material
	shader_material.set_shader_parameter("cells", _cells_texture)
	shader_material.set_shader_parameter("randoms", ImageTexture.create_from_image(
		Image.create_from_data(RANDOM_SIZE, RANDOM_SIZE, false, Image.FORMAT_RGBA8, random_bytes())
	))
	shader_material.set_shader_parameter("noise", noise_texture)
	shader_material.set_shader_parameter("lakes", ImageTexture.create_from_image(LAKES))
	shader_material.set_shader_parameter("relief", RELIEF_TEXTURE)
	shader_material.set_shader_parameter("lakes_origin", LAKES_ORIGIN)
	shader_material.set_shader_parameter("lakes_size", Vector2(LAKES.get_size()) * LAKES_STEP)
	shader_material.set_shader_parameter("lakes_range", LAKES_RANGE)
	shader_material.set_shader_parameter("world_position", position)
	shader_material.set_shader_parameter("world_size", size)
	shader_material.set_shader_parameter("hex_scale", HexMapView.HEX_SCALE)
	shader_material.set_shader_parameter("unexplored_color", HexMapView.UNEXPLORED_COLOR)
	shader_material.set_shader_parameter("seen_tint", _as_vector(HexMapView.SEEN_TINT))
	shader_material.set_shader_parameter("fire_tint", _as_vector(HexMapView.FIRE_TINT))


## Wywoływane przy każdym odświeżeniu mapy (HexMapView._draw).
func refresh() -> void:
	for hex in _map_view.hexes_in_draw_order():
		var fog = hex.get_fog_state(_map_view.viewing_player_id)
		var visibility = 0.0
		if fog == HexData.FogState.SEEN:
			visibility = 0.5
		elif fog == HexData.FogState.ANNEXED:
			visibility = 1.0
		_cells.set_pixel(
			hex.axial_q + CELL_MARGIN, hex.axial_r + CELL_MARGIN,
			Color(ground_of(hex) / 16.0, visibility, 1.0 if hex.is_on_fire else 0.0, hex.landscape / 16.0)
		)
	_cells_texture.update(_cells)

	var season = TurnManager.get_current_season()
	var is_winter = season == GameBalance.Season.WINTER
	var colors = SEASON_COLORS.get(season, SEASON_COLORS[GameBalance.Season.SUMMER])
	var crops = PackedColorArray()
	for code in colors["crops"]:
		crops.append(Color(code))
	material.set_shader_parameter("crops", crops)
	for key in ["grass", "meadow", "forest", "rock"]:
		material.set_shader_parameter(key + "_color", Color(colors[key]))
	var fixed = WINTER_FIXED if is_winter else SUMMER_FIXED
	for key in fixed:
		material.set_shader_parameter(key + "_color", Color(fixed[key]))
	material.set_shader_parameter("winter", 1.0 if is_winter else 0.0)


static func ground_of(hex: HexData) -> Ground:
	match hex.terrain_type:
		HexData.TerrainType.AGRICULTURAL:
			return Ground.FIELDS
		HexData.TerrainType.FOREST:
			return Ground.FOREST
		HexData.TerrainType.MOUNTAIN:
			return Ground.ROCK if is_alpine(hex) else Ground.FOREST
		HexData.TerrainType.WATER, HexData.TerrainType.SEA:
			return Ground.WATER
		HexData.TerrainType.CITY:
			return Ground.CITY
		HexData.TerrainType.PROTECTED_AREA:
			if hex.kind == "park_peak" and not is_alpine(hex):
				return Ground.FOREST
			return PARK_GROUND.get(hex.kind, Ground.MEADOW)
	return Ground.MEADOW


## Ostre, skaliste góry są w Polsce tylko w Tatrach; Sudety i Beskidy to
## zalesione kopuły.
static func is_alpine(hex: HexData) -> bool:
	return MapData.macroregion_of(hex) == "Tatry"


static func is_mountain(hex: HexData) -> bool:
	return hex.terrain_type == HexData.TerrainType.MOUNTAIN or hex.kind == "park_peak"


## Czy punkt mapy leży w jeziorze (z zapasem `margin` pikseli od brzegu).
static func is_lake(point: Vector2, margin: float = 0.0) -> bool:
	var at = Vector2i(((point - LAKES_ORIGIN) / LAKES_STEP).round())
	if not Rect2i(Vector2i.ZERO, LAKES.get_size()).has_point(at):
		return false
	return (LAKES.get_pixelv(at).r8 - 128) / 127.0 * LAKES_RANGE > -margin


## Te same liczby losowe dla shadera i dla TerrainProps: działki rysuje
## shader, a drzewa na miedzach ustawia skrypt, więc muszą się zgadzać.
static func random_bytes() -> PackedByteArray:
	if _random_bytes.is_empty():
		var rng = RandomNumberGenerator.new()
		rng.seed = 1918
		_random_bytes.resize(RANDOM_SIZE * RANDOM_SIZE * 4)
		for i in range(_random_bytes.size()):
			_random_bytes[i] = rng.randi() & 255
	return _random_bytes


static func _as_vector(color: Color) -> Vector3:
	return Vector3(color.r, color.g, color.b)
