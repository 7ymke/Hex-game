class_name SheepView
extends Node2D
## Owce na pastwiskach ("owce mogą się powoli poruszać (robiąc małe skoki)").
## Każda skubie trawę, a co kilka sekund rusza w inne miejsce paroma małymi
## skokami, w których odrywa się od swojego cienia.
##
## To tylko ozdoba: nie wpływa na zasady, nie jest zapisywana ani przesyłana w
## grze online i ma własny generator losowy, żeby nie ruszać losowań gry. Owce
## nie wychodzą ze swojego pola, omijają rzekę, miejsce na budynek i środek
## pola (ludzik), i nie wchodzą pod drzewa, które powinny je zasłaniać.

class Sheep:
	var hex: HexData
	var home: Vector2          # wszystkie położenia w pikselach mapy
	var position: Vector2
	var from: Vector2
	var to: Vector2
	var hop: float = -1.0      # 0..1 w trakcie skoku, poniżej 0 = stoi
	var hops_left: int = 0
	var wait: float = 0.0
	var direction: Vector2
	var faces_right: bool = false
	var grazing: bool = true
	var is_black: bool = false

const HOP_TIME = 0.36
const HOP_HEIGHT = 3.0         # piksele mapy
const HOP_LENGTH = Vector2(2.4, 3.6)
const PAUSE = Vector2(0.10, 0.32)     # między skokami
const GRAZE = Vector2(3.0, 10.0)      # między spacerami
const ROAM_RADIUS = 17.0
const PERSONAL_SPACE = 5.5
const BLACK_TINT = Color(0.36, 0.33, 0.34)

var _map_view: HexMapView
var _props: TerrainProps
var _flocks: Array = []        # tablice owiec, po jednej na pastwisko
var _rng = RandomNumberGenerator.new()


func _init(map_view: HexMapView, props: TerrainProps) -> void:
	_map_view = map_view
	_props = props


func _ready() -> void:
	for place in _props.pastures:
		# Stałe ziarno: po wczytaniu gry stada są tam, gdzie zawsze.
		_rng.seed = hash(place["hex"].hex_id)
		var flock = []
		for i in range(_rng.randi_range(3, 6)):
			for attempt in range(12):
				var spot = place["center"] + Vector2.from_angle(_rng.randf() * TAU) * ROAM_RADIUS * sqrt(_rng.randf())
				if not _is_free(spot, place["hex"], flock, null):
					continue
				var sheep = Sheep.new()
				sheep.hex = place["hex"]
				sheep.home = place["center"]
				sheep.position = spot
				sheep.wait = _rng.randf_range(0.0, GRAZE.y)
				sheep.faces_right = _rng.randf() < 0.5
				sheep.is_black = _rng.randf() < 0.1
				flock.append(sheep)
				break
		if not flock.is_empty():
			_flocks.append(flock)
	_rng.randomize()


func _is_free(spot: Vector2, hex: HexData, flock: Array, except: Sheep) -> bool:
	for other in flock:
		if other != except and other.position.distance_to(spot) < PERSONAL_SPACE:
			return false
	return _props.is_pasture(spot, hex)


## Pastwiska, które gracz w tej chwili widzi na ekranie.
func _visible_flocks() -> Array:
	if TurnManager.get_current_season() == GameBalance.Season.WINTER:
		return []  # zimą stoją w oborze
	var screen = get_viewport_rect().grow(60.0)
	var to_screen = get_global_transform_with_canvas()
	return _flocks.filter(func(flock):
		return flock[0].hex.get_fog_state(_map_view.viewing_player_id) != HexData.FogState.UNEXPLORED \
			and screen.has_point(to_screen * flock[0].home)
	)


func _process(delta: float) -> void:
	for flock in _visible_flocks():
		for sheep in flock:
			_move(sheep, flock, delta)
	queue_redraw()


func _move(sheep: Sheep, flock: Array, delta: float) -> void:
	if sheep.hop >= 0.0:
		sheep.hop += delta / HOP_TIME
		sheep.position = sheep.from.lerp(sheep.to, clampf(sheep.hop, 0.0, 1.0))
		if sheep.hop < 1.0:
			return
		sheep.hop = -1.0
		sheep.hops_left -= 1
		if sheep.hops_left > 0:
			sheep.wait = _rng.randf_range(PAUSE.x, PAUSE.y)
		else:
			sheep.wait = _rng.randf_range(GRAZE.x, GRAZE.y)
			sheep.grazing = _rng.randf() < 0.75
		return

	sheep.wait -= delta
	if sheep.wait > 0.0:
		return
	if sheep.hops_left <= 0:
		# Im dalej od środka pastwiska, tym chętniej wraca.
		var back = (sheep.home - sheep.position) / ROAM_RADIUS
		sheep.direction = (Vector2.from_angle(_rng.randf() * TAU) + back * 1.2).normalized()
		sheep.direction.y *= 0.7
		sheep.hops_left = _rng.randi_range(2, 5)
	var next = sheep.position + sheep.direction * _rng.randf_range(HOP_LENGTH.x, HOP_LENGTH.y)
	if not _is_free(next, sheep.hex, flock, sheep):
		sheep.hops_left = 0
		sheep.wait = _rng.randf_range(0.3, 1.5)
		return
	sheep.from = sheep.position
	sheep.to = next
	sheep.hop = 0.0
	sheep.grazing = false
	if absf(sheep.direction.x) > 0.15:
		sheep.faces_right = sheep.direction.x > 0.0


func _draw() -> void:
	for flock in _visible_flocks():
		var hex: HexData = flock[0].hex
		var tint = _map_view.tint_for(hex, hex.get_fog_state(_map_view.viewing_player_id))
		var ordered = flock.duplicate()
		ordered.sort_custom(func(a, b): return a.position.y < b.position.y)
		for sheep in ordered:
			_draw_sheep(sheep, tint)
	draw_set_transform(Vector2.ZERO)


func _draw_sheep(sheep: Sheep, tint: Color) -> void:
	var height = 0.0
	var tilt = 0.0
	var stretch = 1.0
	if sheep.hop >= 0.0:
		var t = clampf(sheep.hop, 0.0, 1.0)
		height = 4.0 * t * (1.0 - t) * HOP_HEIGHT
		# Przy wybiciu przód w górę, przy lądowaniu w dół i lekki przysiad.
		tilt = (t - 0.5) * 0.45 * (1.0 if sheep.faces_right else -1.0)
		stretch = 1.0 + 0.12 * sin(t * PI) - 0.14 * smoothstep(0.75, 1.0, t)
	_draw_sprite("sheep_shadow", sheep.position, 0.0, Vector2.ONE * (1.0 - 0.06 * height), Color(1, 1, 1, 1.0 - 0.12 * height))
	var side = "right" if sheep.faces_right else "left"
	var pose = "graze" if sheep.grazing else "stand"
	_draw_sprite(
		"sheep_%s_%s" % [pose, side], sheep.position - Vector2(0, height), tilt,
		Vector2(2.0 - stretch, stretch), tint * (BLACK_TINT if sheep.is_black else Color.WHITE)
	)


func _draw_sprite(sprite: String, at: Vector2, angle: float, size: Vector2, tint: Color) -> void:
	draw_set_transform(at, angle, size * HexMapView.TILE_SCALE)
	var region = TileAtlas.region(sprite)
	draw_texture_rect_region(HexMapView.TILES_TEXTURE, Rect2(-TileAtlas.origin(sprite), region.size), region, tint)
