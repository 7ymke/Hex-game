class_name RainView
extends Node2D
## Przelotne wiosenne deszcze. Kilka niewielkich ulew wędruje z wiatrem po
## mapie i pada tylko pod nimi.
##
## Deszcz należy do terenu, a nie do ekranu ("wygląda jakby była na ekranie a
## nie na terenie"): leży pod napisami, granicami i mgłą, krople są mniejsze od
## drzew, a najlepiej widać to, co robią na ziemi - rozchodzące się kółka
## (`ground`, osobna warstwa pod drzewami i budynkami, więc te je zasłaniają) i
## cień chmury pod całą ulewą.
##
## To tylko ozdoba, tak jak owce i ptaki: nie wpływa na zasady i nie jest
## zapisywana ani przesyłana. Włącza ją ui/ambient_weather_view.gd.

const SHOWERS = 7
const DROPS_PER_SHOWER = 230
const RADIUS = Vector2(150.0, 105.0)       # wszystko w pikselach mapy
const VELOCITY = Vector2(13.0, 5.0)
const FALL = Vector2(6.0, 30.0)            # droga kropli do ziemi
const FALL_TIME = 0.24
const RING_TIME = 0.75
const DROP_SIZE = Vector2(1.5, 8.0)
const RING_RADIUS = 6.5
const GROUND_TILT = 0.79                   # mapa jest widziana pod kątem
const DROP_COLOR = Color(0.90, 0.96, 1.0, 0.62)
const RING_COLOR = Color(0.88, 0.96, 1.0, 0.60)
const SHADOW_COLOR = Color(0.04, 0.10, 0.20, 0.26)
const MAP_MARGIN = 80.0
## Na mocno oddalonej mapie kółek i tak nie widać.
const RINGS_FROM_ZOOM = 0.7

## Warstwa kółek na ziemi - HexMapView wkłada ją pod drzewa i budynki.
var ground = Node2D.new()

var _is_raining = false
var _area: Rect2
var _showers: PackedVector2Array = []
## Krople: x, y = miejsce na ziemi względem środka ulewy, z = czas od początku
## spadania. Kolejne DROPS_PER_SHOWER należą do kolejnych ulew.
var _drops: PackedVector3Array = []
## Miejsca na mapie, w których krople upadły (kółko nie wędruje z ulewą).
var _landed: PackedVector2Array = []
var _soft = _make_texture([0.0, 0.4, 1.0], [1.0, 0.7, 0.0])
var _ring = _make_texture([0.0, 0.62, 0.80, 0.97, 1.0], [0.0, 0.10, 1.0, 0.0, 0.0])
var _map_view: HexMapView


func _init(map_view: HexMapView) -> void:
	_map_view = map_view


func _ready() -> void:
	ground.draw.connect(_draw_rings)
	for hex in _map_view.hexes_in_draw_order():
		var center = _map_view.center_of(hex.hex_id)
		_area = _area.expand(center) if _area.has_area() else Rect2(center, Vector2.ONE)
	_area = _area.grow(MAP_MARGIN)
	set_raining(false)


func set_raining(is_raining: bool) -> void:
	if is_raining and not _is_raining:
		_showers.clear()
		for i in range(SHOWERS):
			_showers.append(_area.position + Vector2(randf(), randf()) * _area.size)
		_drops.resize(SHOWERS * DROPS_PER_SHOWER)
		_landed.resize(_drops.size())
		for i in range(_drops.size()):
			_start_drop(i, randf() * (FALL_TIME + RING_TIME))
	_is_raining = is_raining
	visible = is_raining
	ground.visible = is_raining
	set_process(is_raining)


func _start_drop(i: int, time: float) -> void:
	var spot = Vector2.from_angle(randf() * TAU) * sqrt(randf()) * RADIUS
	_drops[i] = Vector3(spot.x, spot.y, time)
	_landed[i] = _showers[i / DROPS_PER_SHOWER] + spot


func _process(delta: float) -> void:
	for shower in range(SHOWERS):
		var moved = _showers[shower] + VELOCITY * delta
		_showers[shower] = Vector2(
			wrapf(moved.x, _area.position.x, _area.end.x), wrapf(moved.y, _area.position.y, _area.end.y)
		)
	for shower in _visible_showers():
		for i in range(shower * DROPS_PER_SHOWER, (shower + 1) * DROPS_PER_SHOWER):
			_drops[i].z += delta
			if _drops[i].z > FALL_TIME + RING_TIME:
				_start_drop(i, randf() * 0.1)
	queue_redraw()
	ground.queue_redraw()


func _visible_showers() -> Array:
	var view = get_global_transform_with_canvas().affine_inverse() * get_viewport_rect()
	return range(_showers.size()).filter(func(i): return view.intersects(Rect2(_showers[i] - RADIUS * 1.2, RADIUS * 2.4)))


## Im dalej od środka ulewy, tym rzadszy deszcz.
static func _strength(drop: Vector3) -> float:
	return 1.0 - smoothstep(0.45, 1.0, (Vector2(drop.x, drop.y) / RADIUS).length())


func _draw() -> void:
	var showers = _visible_showers()
	for shower in showers:
		var reach = RADIUS * 1.15
		draw_texture_rect(_soft, Rect2(_showers[shower] - reach, reach * 2.0), false, SHADOW_COLOR)
	var tilt = -atan2(FALL.x, FALL.y)
	for shower in showers:
		for i in range(shower * DROPS_PER_SHOWER, (shower + 1) * DROPS_PER_SHOWER):
			var drop = _drops[i]
			if drop.z >= FALL_TIME:
				continue
			var progress = drop.z / FALL_TIME
			draw_set_transform(_landed[i] - FALL * (1.0 - progress), tilt)
			var color = Color(DROP_COLOR, DROP_COLOR.a * _strength(drop) * minf(1.0, progress * 3.0))
			draw_texture_rect(_soft, Rect2(Vector2(-DROP_SIZE.x / 2.0, -DROP_SIZE.y), DROP_SIZE), false, color)
	draw_set_transform(Vector2.ZERO)


func _draw_rings() -> void:
	if get_global_transform_with_canvas().get_scale().x < RINGS_FROM_ZOOM:
		return
	for shower in _visible_showers():
		for i in range(shower * DROPS_PER_SHOWER, (shower + 1) * DROPS_PER_SHOWER):
			var drop = _drops[i]
			if drop.z < FALL_TIME:
				continue
			var spread = (drop.z - FALL_TIME) / RING_TIME
			var reach = Vector2(1.0, GROUND_TILT) * lerpf(1.2, RING_RADIUS, sqrt(spread))
			ground.draw_texture_rect(
				_ring, Rect2(_landed[i] - reach, reach * 2.0), false,
				Color(RING_COLOR, RING_COLOR.a * _strength(drop) * (1.0 - spread))
			)


## Okrągły obrazek o przezroczystości `alphas` w odległościach `offsets` od środka.
static func _make_texture(offsets: Array, alphas: Array) -> GradientTexture2D:
	var gradient = Gradient.new()
	gradient.offsets = PackedFloat32Array(offsets)
	gradient.colors = PackedColorArray(alphas.map(func(alpha): return Color(1, 1, 1, alpha)))
	var texture = GradientTexture2D.new()
	texture.width = 64
	texture.height = 64
	texture.gradient = gradient
	texture.fill = GradientTexture2D.FILL_RADIAL
	texture.fill_from = Vector2(0.5, 0.5)
	texture.fill_to = Vector2(1.0, 0.5)
	return texture
