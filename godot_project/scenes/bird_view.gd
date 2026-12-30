class_name BirdView
extends Node2D
## Ptaki nad mapą (z propozycji "więcej klimatu": "statki na Bałtyku, ptaki").
## Ma ich być mało: mewy krążące nad morzem, bociany szybujące latem nad
## polami, a co kilkanaście sekund jedno przelatujące stado - wiosną i jesienią
## klucz dzikich gęsi, zimą gawrony.
##
## To tylko ozdoba, tak jak owce: nie wpływa na zasady, nie jest zapisywana ani
## przesyłana i ma własny generator losowy. Ptaki latają pod warstwą mgły
## wojny, więc znikają w chmurach nad nieodkrytym terenem. Obrazki (tułów i
## skrzydło każdego gatunku) robi tools/art/draw_birds.py.

enum Species { STORK, GOOSE, GULL, ROOK }

## Rozpiętość skrzydeł w pikselach mapy, machnięcia na sekundę.
const SPAN = {Species.STORK: 17.0, Species.GOOSE: 15.5, Species.GULL: 11.0, Species.ROOK: 9.5}
const FLAPS = {Species.STORK: 1.5, Species.GOOSE: 2.6, Species.GULL: 2.0, Species.ROOK: 2.8}

const TEXTURE = preload("res://assets/map/birds.png")
const CELL = Vector2(96, 48)       # tułów i skrzydło w tools/art/draw_birds.py
const GROUND_TILT = 0.79           # mapa jest widziana pod kątem
const HEIGHT_TILT = 0.61
const SHADOW_OFFSET = Vector2(0.55, 0.42)   # na jednostkę wysokości, słońce od północnego zachodu
const SHADOW = Color(0.05, 0.08, 0.12, 0.17)

const FLOCK_PAUSE = Vector2(12.0, 26.0)
const FLOCK_SPEED = 34.0           # piksele mapy na sekundę
const GULL_SPOTS = 6
const STORK_SPOTS = 5

## Ptaki krążące nad jednym miejscem: {"center", "species", "season_bits",
## "radius", "speed", "phase", "height"}.
var _circling: Array[Dictionary] = []
## Jedno przelatujące stado: {"species", "position", "direction", "left"
## (droga do przelecenia), "members": Array[Vector3] (za przewodnikiem, w bok, faza)}.
var _flock: Dictionary = {}
var _pause = 6.0
var _time = 0.0
var _map_view: HexMapView
var _rng = RandomNumberGenerator.new()


func _init(map_view: HexMapView) -> void:
	_map_view = map_view


func _ready() -> void:
	texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	_rng.seed = 7
	var all_year = 15
	var warm = (1 << GameBalance.Season.SPRING) | (1 << GameBalance.Season.SUMMER)
	var step = maxi(1, MapData.sea_cells.size() / GULL_SPOTS)
	for i in range(0, MapData.sea_cells.size(), step):
		var cell = MapData.sea_cells[i]
		var center = HexGridUtils.offset_to_pixel(cell.x, cell.y, GameBalance.HEX_SIZE)
		for k in range(_rng.randi_range(1, 3)):
			_add_circling(center + Vector2(_rng.randf_range(-22, 22), _rng.randf_range(-14, 14)), Species.GULL, all_year, 24.0, 21.0)
	var fields = _map_view.hexes_in_draw_order().filter(func(hex): return hex.terrain_type == HexData.TerrainType.AGRICULTURAL)
	for i in range(STORK_SPOTS):
		var hex: HexData = fields[int((i + _rng.randf()) * fields.size() / STORK_SPOTS)]
		for k in range(_rng.randi_range(1, 2)):
			_add_circling(_map_view.center_of(hex.hex_id), Species.STORK, warm, 34.0, 15.0)
	_rng.randomize()


func _add_circling(center: Vector2, species: Species, season_bits: int, radius: float, speed: float) -> void:
	_circling.append({
		"center": center, "species": species, "season_bits": season_bits,
		"radius": radius * _rng.randf_range(0.75, 1.3), "speed": speed * _rng.randf_range(0.85, 1.15) * (1 if _rng.randf() < 0.5 else -1),
		"phase": _rng.randf() * TAU, "height": _rng.randf_range(22.0, 34.0),
	})


func _process(delta: float) -> void:
	_time += delta
	if _flock.is_empty():
		_pause -= delta
		if _pause <= 0.0:
			_pause = _rng.randf_range(FLOCK_PAUSE.x, FLOCK_PAUSE.y)
			_send_flock()
	else:
		_flock["position"] += _flock["direction"] * FLOCK_SPEED * delta
		_flock["left"] -= FLOCK_SPEED * delta
		if _flock["left"] <= 0.0:
			_flock = {}
	queue_redraw()


## Stado wlatuje zza krawędzi ekranu i leci przez środkową część widoku.
func _send_flock() -> void:
	var view = _visible_map()
	var target = view.position + view.size * Vector2(_rng.randf_range(0.25, 0.7), _rng.randf_range(0.25, 0.75))
	if _map_view.fog_view.clearness_at(target) <= 0.0:
		return  # nad mgłą nikt by go nie zobaczył
	var species = Species.GOOSE
	var angle = _rng.randf() * TAU
	match TurnManager.get_current_season():
		GameBalance.Season.SPRING:
			angle = deg_to_rad(-50.0)          # wracają na północny wschód
		GameBalance.Season.AUTUMN:
			angle = deg_to_rad(140.0)          # odlatują na południowy zachód
		GameBalance.Season.SUMMER:
			species = Species.STORK
		GameBalance.Season.WINTER:
			species = Species.ROOK
	angle += _rng.randf_range(-0.3, 0.3)

	var members: Array[Vector3] = [Vector3(0, 0, 0)]
	if species == Species.GOOSE:
		for i in range(_rng.randi_range(6, 10)):
			var row = i / 2 + 1
			members.append(Vector3(row * 10.0 + _rng.randf_range(-1.5, 1.5), row * 8.0 * (1 if i % 2 == 0 else -1), _rng.randf() * TAU))
	else:
		for i in range(1 if species == Species.STORK else _rng.randi_range(4, 7)):
			members.append(Vector3(_rng.randf_range(8, 34), _rng.randf_range(-26, 26), _rng.randf() * TAU))
	var reach = view.size.length() / 2.0 + 120.0
	var direction = Vector2.from_angle(angle)
	_flock = {
		"species": species, "position": target - direction * reach, "direction": direction, "left": reach * 2.2, "members": members,
	}


func _visible_map() -> Rect2:
	return get_global_transform_with_canvas().affine_inverse() * get_viewport_rect()


func _draw() -> void:
	var view = _visible_map().grow(70.0)
	var season_bit = 1 << TurnManager.get_current_season()
	for bird in _circling:
		if not (bird["season_bits"] & season_bit) or not view.has_point(bird["center"]):
			continue
		var angle = bird["phase"] + _time * bird["speed"] / bird["radius"]
		var at = bird["center"] + Vector2(cos(angle), sin(angle) * GROUND_TILT) * bird["radius"]
		# Przeważnie szybuje, a co jakiś czas kilka razy machnie skrzydłami.
		var beat = smoothstep(0.55, 0.75, sin(_time * 0.9 + bird["phase"] * 5.0))
		_draw_bird(bird["species"], at, bird["height"], angle + PI / 2.0 * signf(bird["speed"]), beat, bird["phase"])
	if _flock.is_empty():
		return
	var forward: Vector2 = _flock["direction"]
	for member: Vector3 in _flock["members"]:
		var sway = sin(_time * 0.7 + member.z) * 2.0
		var at = _flock["position"] - forward * (member.x + sway) + forward.orthogonal() * member.y
		if view.has_point(at):
			_draw_bird(_flock["species"], at, 34.0, forward.angle(), 1.0, member.z)


## `at` to punkt na ziemi pod ptakiem, `beat` 0..1 - jak mocno macha.
func _draw_bird(species: Species, at: Vector2, height: float, angle: float, beat: float, phase: float) -> void:
	var lift = lerpf(0.16, 0.75 * sin(_time * FLAPS[species] * TAU + phase), beat)
	var span: float = SPAN[species]
	_draw_shape(species, at + SHADOW_OFFSET * height, angle, span, lift, SHADOW)
	_draw_shape(species, at - Vector2(0, height * HEIGHT_TILT), angle, span, lift, Color.WHITE)


func _draw_shape(species: Species, center: Vector2, angle: float, span: float, lift: float, color: Color) -> void:
	var forward = Vector2.from_angle(angle)
	var side = forward.orthogonal()
	var flat = func(v: Vector2) -> Vector2: return center + Vector2(v.x, v.y * GROUND_TILT)
	var length = span * 0.62
	var row = Rect2(Vector2(0, species * CELL.y), CELL)
	var half = side * length * 0.25
	for direction in [1.0, -1.0]:
		var reach = side * direction * span * 0.5 * cos(lift)
		var raised = Vector2(0, -sin(lift) * span * 0.5 * HEIGHT_TILT)
		var front = forward * length * 0.30
		var back = -forward * length * 0.18
		_draw_quad(Rect2(row.position + Vector2(CELL.x, 0), CELL), color, [
			flat.call(front), flat.call(front + reach) + raised, flat.call(back + reach) + raised, flat.call(back),
		])
	_draw_quad(row, color, [
		flat.call(-forward * length * 0.5 - half), flat.call(forward * length * 0.5 - half),
		flat.call(forward * length * 0.5 + half), flat.call(-forward * length * 0.5 + half),
	])


func _draw_quad(region: Rect2, color: Color, corners: Array) -> void:
	var size = TEXTURE.get_size()
	var from = (region.position + Vector2.ONE * 0.5) / size
	var to = (region.end - Vector2.ONE * 0.5) / size
	draw_polygon(
		PackedVector2Array(corners), PackedColorArray([color]),
		PackedVector2Array([from, Vector2(to.x, from.y), to, Vector2(from.x, to.y)]), TEXTURE
	)
