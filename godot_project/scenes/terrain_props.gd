class_name TerrainProps
extends RefCounted
## Wszystko, co stoi na ciągłym podłożu z ui/terrain.gdshader: drzewa, szczyty,
## stogi, stawy, miasta, parki i budynki. Obiekty są rozsiewane po mapie, a nie
## po pojedynczych polach - las przechodzi przez granicę heksów bez przerwy,
## między sąsiednimi górami wyrasta szczyt na wspólnej krawędzi, a drzewa
## stoją wzdłuż miedz narysowanych przez shader.
##
## Układ zależy tylko od (stałej) mapy, więc liczony jest raz. Przy każdym
## odświeżeniu draw() wybiera to, co widać, i układa w jedną listę
## trójkątów - cała mapa to jedno polecenie rysowania. Drzewa kołysze potem
## ui/tree_sway.gdshader, a po pastwiskach (`pastures`) chodzą owce z
## scenes/sheep_view.gd.

## Jeden obiekt. `extra` to drugie pole, które też musi być odkryte (szczyt na
## wspólnej krawędzi); `rank` 0..1 - w lesie im wyższy, tym wcześniej drzewo
## znika przy wyrębie.
class Prop:
	var sprite: String
	var position: Vector2
	var hex: HexData
	var extra: HexData
	var rank: float = -1.0
	var seasons: int = ALL_YEAR
	var two_season: bool = false
	var building: bool = false
	var size: float = 1.0

const ALL_YEAR = 15
const SPRING = 1
const SUMMER = 2
const AUTUMN = 4
const WINTER = 8

const VILLAGE = 2.1            # jak w ui/terrain.gdshader
const TREE_STEP = Vector2(0.27, 0.205)
const SQRT3 = 1.7320508
const DIRECTIONS = [Vector2i(1, 0), Vector2i(0, 1), Vector2i(-1, 1), Vector2i(-1, 0), Vector2i(0, -1), Vector2i(1, -1)]

## Trawiaste zbocza i skały Bieszczad, Gorców itd.
const HILLS = [Vector2(-0.38, -0.28), Vector2(0.30, -0.36), Vector2(-0.02, 0.02), Vector2(0.55, 0.06), Vector2(-0.55, 0.20)]
const PEAKS = [Vector2(-0.30, -0.20), Vector2(0.34, -0.14), Vector2(0.02, 0.24), Vector2(-0.62, 0.20), Vector2(0.60, 0.30)]

## O jaką część swojej wysokości wiatr może odchylić czubek (reszta stoi).
const FLEXIBILITY = {"leaf": 0.13, "pine": 0.10, "blossom": 0.12, "bush": 0.07}
const SWAY_RANGE = 64.0        # jak w ui/tree_sway.gdshader
const SWAY_PHASES = 64

## Miejsca dla stad owiec: {"hex": HexData, "center": Vector2 (piksele mapy)}.
var pastures: Array[Dictionary] = []

var _map_view: HexMapView
var _props: Array[Prop] = []
var _props_by_hex: Dictionary = {}     # hex_id -> Array[Prop]
var _river: Dictionary = {}


func _init(map_view: HexMapView, river_lines: Array[PackedVector2Array]) -> void:
	_map_view = map_view
	for line in river_lines:
		for point in line:
			for x in range(-9, 10, 6):
				for y in range(-9, 16, 6):
					_river[_river_cell(point + Vector2(x, y))] = true
	# Jeziora omija się tak samo jak rzeki: nic nie rośnie na wodzie ani na
	# samym brzegu.
	for hex in map_view.hexes_in_draw_order():
		var center = map_view.center_of(hex.hex_id)
		for x in range(-48, 49, 6):
			for y in range(-42, 43, 6):
				var cell = _river_cell(center + Vector2(x, y))
				if TerrainView.is_lake(Vector2(cell) * 6.0 + Vector2(3, 3), 4.0):
					_river[cell] = true
	for hex in map_view.hexes_in_draw_order():
		_populate(hex)
	_props.sort_custom(func(a, b): return a.position.y < b.position.y)


static func _river_cell(point: Vector2) -> Vector2i:
	return Vector2i((point / 6.0).floor())


# --- To samo, co liczy shader -------------------------------------------------

static func _random(cell: Vector2i) -> Color:
	var i = ((cell.y & 63) * 64 + (cell.x & 63)) * 4
	var bytes = TerrainView.random_bytes()
	return Color(bytes[i] / 255.0, bytes[i + 1] / 255.0, bytes[i + 2] / 255.0, bytes[i + 3] / 255.0)


static func _warp(u: Vector2) -> Vector2:
	return u + 0.13 * Vector2(sin(u.y * 2.9 + 1.3 * sin(u.x * 1.7)), sin(u.x * 3.3 + 1.1 * sin(u.y * 2.1 + 0.6))) \
		+ 0.045 * Vector2(sin(u.y * 8.3 + u.x * 2.0), sin(u.x * 9.1 - u.y * 3.0))


static func _hex_at(u: Vector2) -> HexData:
	var coord = HexGridUtils.pixel_to_offset(u * HexMapView.HEX_SCALE, GameBalance.HEX_SIZE)
	return MapData.get_hex_at(coord.x, coord.y)


## Punkt na granicy dwóch "wsi" najbliższy podanemu, albo Vector2.INF.
static func _on_village_edge(u: Vector2) -> Vector2:
	var base = Vector2i((u / VILLAGE).floor())
	var sites: Array[Vector2] = []
	for y in range(-1, 2):
		for x in range(-1, 2):
			var cell = base + Vector2i(x, y)
			var r = _random(cell)
			sites.append((Vector2(cell) + Vector2(0.1, 0.1) + 0.8 * Vector2(r.r, r.g)) * VILLAGE)
	sites.sort_custom(func(a, b): return u.distance_squared_to(a) < u.distance_squared_to(b))
	var normal = (sites[1] - sites[0]).normalized()
	var on_edge = u + normal * normal.dot(0.5 * (sites[0] + sites[1]) - u)
	var d = on_edge.distance_to(sites[0])
	for i in range(2, 9):
		if on_edge.distance_to(sites[i]) < d:
			return Vector2.INF
	return on_edge


# --- Rozmieszczanie -----------------------------------------------------------

func _populate(hex: HexData) -> void:
	var rng = RandomNumberGenerator.new()
	rng.seed = hash(hex.hex_id)
	var center = _map_view.center_of(hex.hex_id) / HexMapView.HEX_SCALE

	match hex.terrain_type:
		HexData.TerrainType.AGRICULTURAL:
			_add_farmland(hex, center, rng)
		HexData.TerrainType.FOREST:
			_add_forest(hex, center)
		HexData.TerrainType.MOUNTAIN:
			_add_ridges(hex, center, rng, false)
		HexData.TerrainType.WATER:
			_add("boat0", center + Vector2(rng.randf_range(-0.3, 0.3), rng.randf_range(-0.2, 0.2)), hex).seasons = SPRING | SUMMER | AUTUMN
		HexData.TerrainType.SEA:
			_add("boat0", center + Vector2(0.45, 0.35), hex).seasons = SPRING | SUMMER | AUTUMN
		HexData.TerrainType.CITY:
			_add_model("city_" + HexMapView.CITY_TILE.get(_map_view.city_name_of(hex.hex_id), "wroclaw"), center, hex)
		HexData.TerrainType.PROTECTED_AREA:
			if hex.kind == "park_peak" and not TerrainView.is_alpine(hex):
				_add_ridges(hex, center, rng, true)
			elif hex.kind == "park_peak":
				_add_mountains(hex, center, rng)
			elif hex.kind == "park_hills":
				_add_hills(hex, center, rng)
			elif TileAtlas.has("%s_summer" % hex.kind):
				_add_model(hex.kind, center, hex)
			else:
				_add_model("protected%d" % HexMapView.PROTECTED_TILE.get(hex.kind, 0), center, hex)

	var building = _add("", center - Vector2(0, 0.12), hex)
	building.building = true


func _add(sprite: String, u: Vector2, hex: HexData, size: float = 1.0) -> Prop:
	var prop = Prop.new()
	prop.sprite = sprite
	prop.position = u * HexMapView.HEX_SCALE
	prop.hex = hex
	prop.size = size
	_props.append(prop)
	if not _props_by_hex.has(hex.hex_id):
		_props_by_hex[hex.hex_id] = []
	_props_by_hex[hex.hex_id].append(prop)
	return prop


## Miasto albo park razem z drzewami, które w nim rosną.
func _add_model(sprite: String, center: Vector2, hex: HexData) -> void:
	_add(sprite, center, hex)
	for tree in TileAtlas.TREES.get(sprite, []):
		_add(tree[0], center + Vector2(tree[1], tree[2]), hex, tree[3])


func _is_river(u: Vector2) -> bool:
	return _river.has(_river_cell(u * HexMapView.HEX_SCALE))


## Drzewo w danym miejscu zawsze jest takie samo, bo losuje tylko ze swojego
## położenia. Wspólny generator zdradzałby (przesunięciem kolejki losowań), co
## leży na sąsiednim, jeszcze nieodkrytym polu.
func _add_tree(u: Vector2, hex: HexData, min_size: float, max_size: float) -> Prop:
	var r = _random(Vector2i((u * 97.0).floor()))
	# Gatunki rosną kępami, a nie wymieszane co do jednego.
	var leafy = 0.22 + 0.30 * sin(u.x * 1.1 + 2.0 * sin(u.y * 0.7)) * sin(u.y * 1.3)
	var kind = "leaf%d" % int(r.g * 2.99) if r.r < leafy else "pine%d" % int(r.g * 3.99)
	return _add(kind, u, hex, lerpf(min_size, max_size, r.b))


## Las zajmuje dokładnie to, co shader rysuje jako poszycie, plus trochę
## pojedynczych drzew wychodzących na sąsiednie pola.
func _add_forest(hex: HexData, center: Vector2) -> void:
	var first = ((center - Vector2(1.35, 1.2)) / TREE_STEP).floor()
	var last = ((center + Vector2(1.35, 1.2)) / TREE_STEP).ceil()
	for row in range(int(first.y), int(last.y) + 1):
		for column in range(int(first.x), int(last.x) + 1):
			var r = _random(Vector2i(column, row * 3 + 7))
			var u = Vector2(column + 0.5 * (row & 1) + 0.55 * (r.r - 0.5), row + 0.55 * (r.g - 0.5)) * TREE_STEP
			if _is_river(u):
				continue
			var ground = hex
			if _hex_at(_warp(u)) != hex:
				if r.b > 0.34 or _hex_at(_warp(u + (center - u).normalized() * 0.26)) != hex:
					continue
				ground = _hex_at(_warp(u))
				if ground == null or TerrainView.ground_of(ground) not in [TerrainView.Ground.FIELDS, TerrainView.Ground.MEADOW, TerrainView.Ground.ROCK]:
					continue
			var tree = _add_tree(u, hex, 0.9, 1.15)
			tree.extra = ground
			tree.rank = r.a


## Tatry: ostre, ośnieżone szczyty i staw między nimi.
func _add_mountains(hex: HexData, center: Vector2, rng: RandomNumberGenerator) -> void:
	for i in range(PEAKS.size()):
		var at = center + PEAKS[i] + Vector2(rng.randf_range(-0.08, 0.08), rng.randf_range(-0.06, 0.06))
		if i == 2:
			_add("pond0", at + Vector2(0, 0.10), hex)
			continue
		_add("peak%d" % [2, 0, 3, 4, 3][i], at, hex, rng.randf_range(0.92, 1.1)).two_season = true
	_add_mountain_edges(hex, center, 5)


## Sudety i Beskidy: zalesione kopuły, w parkach z łysym szczytem pośrodku.
func _add_ridges(hex: HexData, center: Vector2, rng: RandomNumberGenerator, is_park: bool) -> void:
	for i in range(PEAKS.size()):
		var at = center + PEAKS[i] + Vector2(rng.randf_range(-0.08, 0.08), rng.randf_range(-0.06, 0.06))
		var variant = [2, 0, 3, 4, 3][i] if is_park else [2, 1 + rng.randi() % 2, 3, 4, 3 + rng.randi() % 2][i]
		_add("ridge%d" % variant, at, hex, rng.randf_range(0.92, 1.08))
	_add_mountain_edges(hex, center, 3)


## Szczyt na wspólnej krawędzi z sąsiednią górą - z heksów robi się pasmo - i
## świerki u podnóża od strony dolin.
func _add_mountain_edges(hex: HexData, center: Vector2, pines: int) -> void:
	var rng = RandomNumberGenerator.new()
	var axial = HexGridUtils.offset_to_axial(hex.axial_q, hex.axial_r)
	for i in range(6):
		var coord = HexGridUtils.axial_to_offset(axial.x + DIRECTIONS[i].x, axial.y + DIRECTIONS[i].y)
		var other = MapData.get_hex_at(coord.x, coord.y)
		if other == null:
			continue
		rng.seed = hash(hex.hex_id) + i + 1  # niezależnie od poprzednich sąsiadów
		var toward = Vector2(1.5 * DIRECTIONS[i].x, SQRT3 * (DIRECTIONS[i].y + 0.5 * DIRECTIONS[i].x)) * 0.5
		if TerrainView.is_mountain(other):
			if i < 3:
				var at = center + toward + Vector2(rng.randf_range(-0.1, 0.1), rng.randf_range(-0.12, 0.02))
				var ridge = _add("ridge%d" % (2 + rng.randi() % 3), at, hex, rng.randf_range(0.9, 1.08))
				ridge.extra = other
			continue
		for k in range(pines):
			var u = center + toward * rng.randf_range(0.78, 1.02) + toward.orthogonal() * rng.randf_range(-0.6, 0.6)
			if not _is_river(u) and _hex_at(_warp(u)) == hex:
				_add("pine%d" % (rng.randi() % 4), u, hex, rng.randf_range(0.7, 0.95))


func _add_hills(hex: HexData, center: Vector2, rng: RandomNumberGenerator) -> void:
	for i in range(HILLS.size()):
		_add("hill%d" % (i % 2), center + HILLS[i], hex, rng.randf_range(1.0, 1.25))
	for i in range(26):
		var u = center + Vector2(rng.randf_range(-0.85, 0.85), rng.randf_range(-0.2, 0.8))
		if u.distance_to(center) > 0.25 and _hex_at(_warp(u)) == hex and not _is_river(u):
			_add_tree(u, hex, 0.8, 1.0)


## Wzgórza na polach krain pagórkowatych i ostańce Jury. Stoją z tyłu pola, za
## budynkiem i ludzikiem, i nigdy na rzece ani w jeziorze.
func _add_landscape(hex: HexData, center: Vector2) -> void:
	var rng = RandomNumberGenerator.new()
	rng.seed = hash(hex.hex_id) + 77
	match hex.landscape:
		HexData.Landscape.LIMESTONE:
			for i in range(3):
				_add_if_dry("crag%d" % i, center + Vector2([-0.05, 0.52, 0.30][i], [-0.62, -0.30, 0.55][i]) + Vector2(rng.randf_range(-0.08, 0.08), rng.randf_range(-0.05, 0.05)), hex, rng.randf_range(1.5, 1.9))
		HexData.Landscape.FOOTHILL, HexData.Landscape.MOUNTAIN:
			_add_hill(center + Vector2(rng.randf_range(0.25, 0.45), rng.randf_range(-0.55, -0.42)), hex, rng, 1.0)
			_add_hill(center + Vector2(rng.randf_range(-0.2, 0.0), rng.randf_range(-0.72, -0.62)), hex, rng, 0.85)
			if hex.landscape == HexData.Landscape.MOUNTAIN:
				_add_if_dry("ridge%d" % (3 + rng.randi() % 2), center + Vector2(rng.randf_range(0.40, 0.55), rng.randf_range(0.02, 0.15)), hex, 0.85)
		HexData.Landscape.UPLAND:
			if rng.randf() < 0.55:
				_add_hill(center + Vector2(rng.randf_range(0.10, 0.45), rng.randf_range(-0.62, -0.42)), hex, rng, 0.85)


func _add_if_dry(sprite: String, u: Vector2, hex: HexData, size: float) -> bool:
	for offset in [Vector2.ZERO, Vector2(0.22, 0), Vector2(-0.22, 0), Vector2(0, 0.14), Vector2(0, -0.14)]:
		if _is_river(u + offset):
			return false
	_add(sprite, u, hex, size)
	return true


func _add_hill(u: Vector2, hex: HexData, rng: RandomNumberGenerator, size: float) -> void:
	if not _add_if_dry("hill%d" % (rng.randi() % 2), u, hex, size * rng.randf_range(0.9, 1.1)):
		return
	for i in range(5):
		var at = u + Vector2(rng.randf_range(-0.38, 0.38), rng.randf_range(0.10, 0.22))
		if _hex_at(_warp(at)) == hex and not _is_river(at):
			_add_tree(at, hex, 0.7, 0.9)


func _add_farmland(hex: HexData, center: Vector2, rng: RandomNumberGenerator) -> void:
	if hex.kind == "" or hex.landscape == HexData.Landscape.LIMESTONE:
		_add_landscape(hex, center)

	# Drzewa i krzewy wzdłuż polnych dróg między wsiami.
	for i in range(7):
		var u = _on_village_edge(center + Vector2(rng.randf_range(-0.8, 0.8), rng.randf_range(-0.8, 0.8)))
		if u == Vector2.INF or _hex_at(_warp(u)) != hex or _is_river(u) or _near_building(u - center):
			continue
		u += Vector2(rng.randf_range(-0.03, 0.03), -0.07)
		_add(["leaf0", "leaf1", "bush0", "bush1", "leaf2"][rng.randi() % 5], u, hex, rng.randf_range(0.75, 1.0))

	# Jeden drobiazg na pole, w prawej dolnej części - w lewej górnej staje
	# budynek, a środek jest dla ludzika.
	var spot = center + Vector2(rng.randf_range(0.28, 0.45), rng.randf_range(0.18, 0.38))
	if _is_river(spot) or _is_river(spot + Vector2(0.2, 0)) or _is_river(spot - Vector2(0.2, 0)):
		return
	var roll = rng.randf()
	if roll < 0.10:
		_add("pond%d" % (rng.randi() % 3), spot, hex)
		_add("leaf%d" % (rng.randi() % 3), spot + Vector2(0.24, -0.14), hex, 0.85)
		_add("bush0", spot + Vector2(-0.24, 0.10), hex)
	elif roll < 0.24:
		for i in range(4):
			var bale = _add("hay0", spot + Vector2(rng.randf_range(-0.3, 0.3), rng.randf_range(-0.22, 0.22)), hex)
			bale.seasons = SUMMER | AUTUMN
	elif roll < 0.36:
		pastures.append({"hex": hex, "center": spot * HexMapView.HEX_SCALE})
	elif roll < 0.41:
		var tilt = rng.randf_range(-0.5, 0.5)
		for row in range(3):
			for column in range(4):
				var tree_at = Vector2(column * 0.17 - 0.25, row * 0.17 - 0.17).rotated(tilt)
				_add("blossom%d" % (rng.randi() % 2), spot + tree_at, hex, rng.randf_range(0.85, 1.05))
	elif roll < 0.68:
		for i in range(rng.randi_range(3, 7)):
			var u = spot + Vector2(rng.randfn(0.0, 0.17), rng.randfn(0.0, 0.12))
			if _hex_at(u) == hex and not _is_river(u):
				_add_tree(u, hex, 0.75, 1.0)


static func _near_building(offset: Vector2) -> bool:
	return offset.distance_to(Vector2(-0.32, -0.2)) < 0.45


## Czy owca może stanąć w tym punkcie mapy. Owce rysują się nad wszystkimi
## obiektami, więc nie mogą wejść w miejsce, które coś stojącego bliżej
## (niżej na ekranie) powinno zasłaniać.
func is_pasture(point: Vector2, hex: HexData) -> bool:
	var u = point / HexMapView.HEX_SCALE
	var offset = u - _map_view.center_of(hex.hex_id) / HexMapView.HEX_SCALE
	if _hex_at(u) != hex or offset.length() < 0.30 or _near_building(offset) or _is_river(u):
		return false
	var ground = _hex_at(_warp(u))
	if ground == null or TerrainView.ground_of(ground) != TerrainView.Ground.FIELDS:
		return false
	for near in [hex] + MapData.get_neighbors(hex.hex_id):
		for prop in _props_by_hex.get(near.hex_id, []):
			if prop.position.distance_to(point) < 5.0:
				return false
			if prop.position.y > point.y and _covers(prop, point):
				return false
	return true


func _covers(prop: Prop, point: Vector2) -> bool:
	if prop.building:
		var center = _map_view.center_of(prop.hex.hex_id)
		return Rect2(center - Vector2(36, 34), Vector2(54, 38)).has_point(point)
	var sprite = prop.sprite if TileAtlas.has(prop.sprite) else prop.sprite + "_summer"
	var k = HexMapView.TILE_SCALE * prop.size
	return Rect2(prop.position - TileAtlas.origin(sprite) * k, TileAtlas.region(sprite).size * k).has_point(point)


# --- Rysowanie ----------------------------------------------------------------

## Dorysowuje do `canvas_item` wszystkie obiekty widoczne dla gracza.
func draw(canvas_item: RID) -> void:
	var player_id = _map_view.viewing_player_id
	var season = TurnManager.get_current_season()
	var suffix = "_" + HexMapView.SEASON_SUFFIX.get(season, "summer")
	var two_season = "_winter" if season == GameBalance.Season.WINTER else "_summer"
	var season_bit = 1 << HexMapView.SEASON_SUFFIX.keys().find(season)
	var atlas_size = Vector2(HexMapView.TILES_TEXTURE.get_size())

	var tints = {}
	for hex in _map_view.hexes_in_draw_order():
		var fog = hex.get_fog_state(player_id)
		if fog != HexData.FogState.UNEXPLORED:
			tints[hex] = _map_view.tint_for(hex, fog)

	var points = PackedVector2Array()
	var uvs = PackedVector2Array()
	var colors = PackedColorArray()
	var indices = PackedInt32Array()
	for prop in _props:
		if not tints.has(prop.hex) or not (prop.seasons & season_bit):
			continue
		if prop.extra != null and not tints.has(prop.extra):
			continue
		var sprite: String
		var size = prop.size
		if prop.building:
			if prop.hex.get_fog_state(player_id) != HexData.FogState.ANNEXED:
				continue
			sprite = _map_view.building_tile_name(prop.hex)
			if sprite == "":
				continue
		elif prop.rank >= 0.08 and prop.rank * 66.0 > prop.hex.resource_level:
			# Wycięte drzewo zostawia pniak, a gdzieniegdzie ściętą kłodę.
			if prop.rank < 0.4:
				continue
			sprite = ("log0" if prop.rank > 0.93 else "stump0") + suffix
		elif prop.sprite == "boat0":
			sprite = "boat0_summer"
		else:
			sprite = prop.sprite + (two_season if prop.two_season else suffix)

		var region = TileAtlas.region(sprite)
		var k = HexMapView.TILE_SCALE * size
		var origin = prop.position if not prop.building else _map_view.center_of(prop.hex.hex_id)
		var top_left = origin - TileAtlas.origin(sprite) * k
		var extent = region.size * k
		var first = points.size()
		points.append(top_left)
		points.append(top_left + Vector2(extent.x, 0))
		points.append(top_left + extent)
		points.append(top_left + Vector2(0, extent.y))
		var uv = region.position / atlas_size
		var uv_size = region.size / atlas_size
		uvs.append(uv)
		uvs.append(uv + Vector2(uv_size.x, 0))
		uvs.append(uv + uv_size)
		uvs.append(uv + Vector2(0, uv_size.y))
		var tint: Color = tints[prop.extra if prop.extra != null else prop.hex]
		# Alfa niesie ruch na wietrze: linia podstawy pnia stoi, czubek odchyla
		# się najdalej, a to, co pod nią (cień), minimalnie w drugą stronę.
		var bend = FLEXIBILITY.get(sprite.left(sprite.find("_") - 1), 0.0) / SWAY_RANGE
		var phase = int(prop.position.x * 7.0 + prop.position.y * 3.0) & (SWAY_PHASES - 1)
		var above = phase + 0.5 + bend * (origin.y - top_left.y)
		var below = phase + 0.5 + bend * (origin.y - top_left.y - extent.y)
		colors.append(Color(tint, above))
		colors.append(Color(tint, above))
		colors.append(Color(tint, below))
		colors.append(Color(tint, below))
		for i in [0, 1, 2, 0, 2, 3]:
			indices.append(first + i)
	if not points.is_empty():
		RenderingServer.canvas_item_add_triangle_array(
			canvas_item, indices, points, colors, uvs, PackedInt32Array(), PackedFloat32Array(),
			HexMapView.TILES_TEXTURE.get_rid()
		)
