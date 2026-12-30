class_name ShipView
extends Node2D
## Statki ("więcej klimatu": "statki na Bałtyku"): kilka jednostek płynących
## powoli wzdłuż wybrzeża - kontenerowiec, kutry i żaglówki - oraz po jednej
## żaglówce na dużych jeziorach. Żaglówki pływają tylko, gdy jest ciepło.
##
## To tylko ozdoba, tak jak owce: nie wpływa na zasady, nie jest zapisywana ani
## przesyłana i ma własny generator losowy. Statki są pod warstwą mgły wojny,
## a morze odsłania się przy odkrytym wybrzeżu (scenes/fog_of_war_view.gd).

class Ship:
	var kind: String
	var along: float        # położenie na szlaku, w pikselach mapy
	var speed: float        # ujemna = płynie na zachód
	var lane: float         # odsunięcie od brzegu
	var phase: float

const HEADINGS = 16         # jak w tools/art/tiles.py
const FLEET = ["cargo", "cutter", "yacht", "cargo", "cutter", "yacht"]
const SPEED = {"cargo": 5.5, "cutter": 4.0, "yacht": 3.4}
const LANES = {"cargo": Vector2(12, 18), "cutter": Vector2(5, 11), "yacht": Vector2(0, 5)}
const HULL = {"cargo": 21.0, "cutter": 10.0, "yacht": 7.0}   # długość w pikselach mapy
const GROUND_TILT = 0.79
const CLEARANCE = 1.3       # najbliżej środka pola lądu, w promieniach heksa
const END_FADE = 45.0       # na końcach szlaku statek odpływa za horyzont
const WAKE_POINTS = 9
const LAKE_RADIUS = Vector2(15.0, 8.0)

var _map_view: HexMapView
var _route = Curve2D.new()  # wzdłuż całego wybrzeża, z zachodu na wschód
var _ships: Array[Ship] = []
var _lakes: Array[HexData] = []
var _time = 0.0
var _rng = RandomNumberGenerator.new()


func _init(map_view: HexMapView) -> void:
	_map_view = map_view


func _ready() -> void:
	_chart_route()
	_rng.randomize()
	for i in range(FLEET.size()):
		var ship = Ship.new()
		ship.kind = FLEET[i]
		ship.along = _route.get_baked_length() * (i + _rng.randf()) / FLEET.size()
		ship.phase = _rng.randf() * TAU
		_set_course(ship)
		_ships.append(ship)
	for hex in _map_view.hexes_in_draw_order():
		if hex.terrain_type == HexData.TerrainType.WATER:
			_lakes.append(hex)


## Szlak prowadzi przez pola morza przy brzegu (MapData.sea_cells), odsunięte
## od lądu i wygładzone.
func _chart_route() -> void:
	var points: Array[Vector2] = []
	for cell in MapData.sea_cells:
		var center = HexGridUtils.offset_to_pixel(cell.x, cell.y, GameBalance.HEX_SIZE)
		var away = Vector2.ZERO
		for coord in HexGridUtils.offset_neighbors(cell.x, cell.y):
			if MapData.get_hex_at(coord.x, coord.y) != null:
				away += center - HexGridUtils.offset_to_pixel(coord.x, coord.y, GameBalance.HEX_SIZE)
		points.append(center + away.normalized() * GameBalance.HEX_SIZE * 0.35)
	points.sort_custom(func(a, b): return a.x < b.x)
	for i in range(3):
		var smooth = points.duplicate()
		for k in range(1, points.size() - 1):
			smooth[k] = _off_land((points[k - 1] + points[k] * 2.0 + points[k + 1]) / 4.0)
		points = smooth
	for k in range(points.size()):
		var tangent = (points[mini(k + 1, points.size() - 1)] - points[maxi(k - 1, 0)]) / 6.0
		_route.add_point(points[k], -tangent, tangent)


## Odsuwa punkt szlaku od wszystkich pól lądu na bezpieczną odległość.
func _off_land(point: Vector2) -> Vector2:
	for hex in _map_view.hexes_in_draw_order():
		var away = (point - _map_view.center_of(hex.hex_id)) / HexMapView.HEX_SCALE
		if away.length() < CLEARANCE:
			point += (away.normalized() * CLEARANCE - away) * HexMapView.HEX_SCALE
	return point


func _set_course(ship: Ship) -> void:
	ship.speed = SPEED[ship.kind] * _rng.randf_range(0.85, 1.2) * (1 if _rng.randf() < 0.5 else -1)
	ship.lane = _rng.randf_range(LANES[ship.kind].x, LANES[ship.kind].y)


func _process(delta: float) -> void:
	_time += delta
	var length = _route.get_baked_length()
	for ship in _ships:
		ship.along += ship.speed * delta
		if ship.along < 0.0 or ship.along > length:
			_set_course(ship)
			ship.along = 0.0 if ship.speed > 0.0 else length
	queue_redraw()


func _place(ship: Ship, along: float) -> Vector2:
	var at = _route.sample_baked(clampf(along, 0.0, _route.get_baked_length()), true)
	var tangent = _tangent(along)
	return at + Vector2(tangent.y, -tangent.x) * ship.lane    # na północ od szlaku


func _tangent(along: float) -> Vector2:
	var length = _route.get_baked_length()
	var a = _route.sample_baked(clampf(along - 6.0, 0.0, length), true)
	var b = _route.sample_baked(clampf(along + 6.0, 0.0, length), true)
	return (b - a).normalized()


func _draw() -> void:
	var is_winter = TurnManager.get_current_season() == GameBalance.Season.WINTER
	var view = (get_global_transform_with_canvas().affine_inverse() * get_viewport_rect()).grow(40.0)
	var length = _route.get_baked_length()
	var ordered = _ships.duplicate()
	ordered.sort_custom(func(a, b): return _place(a, a.along).y < _place(b, b.along).y)
	for ship in ordered:
		var at = _place(ship, ship.along)
		if (is_winter and ship.kind == "yacht") or not view.has_point(at):
			continue
		var fade = smoothstep(0.0, END_FADE, minf(ship.along, length - ship.along))
		var wake = PackedVector2Array()
		for i in range(WAKE_POINTS):
			wake.append(_place(ship, ship.along - signf(ship.speed) * HULL[ship.kind] * (0.30 + 0.17 * i)))
		_draw_wake(wake, HULL[ship.kind], fade)
		_draw_ship(ship.kind, at, _tangent(ship.along) * signf(ship.speed), ship.phase, Color(1, 1, 1, fade))
	if is_winter:
		return  # jeziora są zamarznięte
	for i in range(_lakes.size()):
		var fog = _lakes[i].get_fog_state(_map_view.viewing_player_id)
		var center = _map_view.center_of(_lakes[i].hex_id)
		if fog == HexData.FogState.UNEXPLORED or not view.has_point(center):
			continue
		var wake = PackedVector2Array()
		for k in range(WAKE_POINTS):
			wake.append(center + _on_lake(i, _time - 0.9 - 0.55 * k))
		_draw_wake(wake, HULL["yacht"], 0.7)
		_draw_ship("yacht", center + _on_lake(i, _time), _on_lake(i, _time + 0.5) - _on_lake(i, _time - 0.5), i, _map_view.tint_for(_lakes[i], fog))


## Spokojna, nieco nieregularna pętla po jeziorze.
func _on_lake(lake: int, time: float) -> Vector2:
	var angle = time * 0.16 * (1 if lake % 2 == 0 else -1) + lake * 2.1
	return Vector2(cos(angle), sin(angle)) * LAKE_RADIUS + Vector2(3.0 * sin(angle * 2.0 + lake), 2.5 + 1.5 * cos(angle * 3.0))


## Dwie rozchodzące się smugi piany za rufą.
func _draw_wake(line: PackedVector2Array, hull: float, strength: float) -> void:
	for side in [-1.0, 1.0]:
		var points = PackedVector2Array()
		var colors = PackedColorArray()
		for i in range(line.size()):
			var direction = (line[maxi(i - 1, 0)] - line[mini(i + 1, line.size() - 1)]).normalized()
			var spread = hull * (0.07 + 0.035 * i)
			points.append(line[i] + Vector2(-direction.y, direction.x) * side * spread)
			colors.append(Color(0.93, 0.98, 1.0, 0.42 * strength * (1.0 - float(i) / (line.size() - 1))))
		draw_polyline_colors(points, colors, 0.9, true)


func _draw_ship(kind: String, at: Vector2, direction: Vector2, phase: float, tint: Color) -> void:
	var turn = Vector2(direction.x, -direction.y / GROUND_TILT).angle()
	var sprite = "ship_%s_%d" % [kind, posmod(roundi(turn / TAU * HEADINGS), HEADINGS)]
	var region = TileAtlas.region(sprite)
	draw_set_transform(at + Vector2(0, 0.35 * sin(_time * 1.6 + phase)), 0.025 * sin(_time * 1.1 + phase), Vector2.ONE * HexMapView.TILE_SCALE)
	draw_texture_rect_region(HexMapView.TILES_TEXTURE, Rect2(-TileAtlas.origin(sprite), region.size), region, tint)
	draw_set_transform(Vector2.ZERO)
