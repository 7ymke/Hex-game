class_name FogOfWarView
extends Node2D
## Mgła wojny jako miękka warstwa chmur nad całą planszą ("Możesz dodać
## chmurki jako mechanika fog of war", potem doprecyzowane zrzutem z
## Civilization V: "nie modele 3D tylko taki efekt"). Zakrywa też wszystko
## poza mapą, więc na początku gry widać tylko wyspę odkrytego terenu.
##
## Dwie części:
## 1. MASKA - mała tekstura (SubViewport) w układzie mapy: białe tło, a w nim
##    miękka ciemna plama w miejscu każdego odkrytego pola. Zachodzące na
##    siebie plamy same dają organiczny kształt bez kantów heksów.
##    Przerysowywana tylko wtedy, gdy coś się odsłania.
## 2. Jeden duży prostokąt z ui/fog_of_war.gdshader, który według maski
##    rysuje płynące, kłębiące się chmury.
##
## To wyłącznie widok - reguły (zasięg wzroku, trzy poziomy mgły) zostają w
## game_map_controller.gd i HexData. HexMapView nie rysuje nieodkrytych
## kafelków, więc przez rzadszą mgłę na krawędzi nie da się ich podejrzeć.

const REVEAL_DURATION = 1.1
## Zasięg plamy odsłaniającej jedno pole, w promieniach heksa.
const STAMP_RADIUS = 1.5
const MASK_SCALE = 1.0 / 8.0
const MASK_MARGIN = 260.0
## Jak daleko poza planszą sięga mgła (więcej niż widać przy najmniejszym zoomie).
const WORLD_MARGIN = 3200.0

var map_view: HexMapView

var _mask_rect: Rect2
var _viewport: SubViewport
var _painter: Node2D
var _stamp: GradientTexture2D

## Odsłonięcie każdego pola 0..1 (rośnie płynnie po odkryciu). Przy zmianie
## gracza ustawiane od razu, żeby przełączenie nie odtwarzało animacji.
var _reveal: Dictionary = {}         # hex_id -> float
var _shown_player: int = -1


func _ready() -> void:
	_mask_rect = Rect2(map_view.center_of(map_view.hexes_in_draw_order()[0].hex_id), Vector2.ZERO)
	for hex in map_view.hexes_in_draw_order():
		_mask_rect = _mask_rect.expand(map_view.center_of(hex.hex_id))
	_mask_rect = _mask_rect.grow(MASK_MARGIN)

	var gradient = Gradient.new()
	gradient.offsets = PackedFloat32Array([0.0, 0.32, 0.64, 1.0])
	gradient.colors = PackedColorArray([Color.BLACK, Color(0, 0, 0, 0.97), Color(0, 0, 0, 0.45), Color(0, 0, 0, 0)])
	_stamp = GradientTexture2D.new()
	_stamp.gradient = gradient
	_stamp.fill = GradientTexture2D.FILL_RADIAL
	_stamp.fill_from = Vector2(0.5, 0.5)
	_stamp.fill_to = Vector2(1.0, 0.5)

	_viewport = SubViewport.new()
	_viewport.size = Vector2i(_mask_rect.size * MASK_SCALE)
	_viewport.disable_3d = true
	_viewport.render_target_update_mode = SubViewport.UPDATE_ONCE
	add_child(_viewport)
	_painter = Node2D.new()
	_painter.draw.connect(_paint_mask)
	_viewport.add_child(_painter)

	var noise = FastNoiseLite.new()
	noise.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	noise.frequency = 0.008
	noise.fractal_octaves = 5
	var noise_texture = NoiseTexture2D.new()
	noise_texture.width = 512
	noise_texture.height = 512
	noise_texture.seamless = true
	noise_texture.seamless_blend_skirt = 0.3
	noise_texture.generate_mipmaps = true
	noise_texture.noise = noise

	var world = _mask_rect.grow(WORLD_MARGIN)
	var fog_material = ShaderMaterial.new()
	fog_material.shader = preload("res://ui/fog_of_war.gdshader")
	fog_material.set_shader_parameter("mask", _viewport.get_texture())
	fog_material.set_shader_parameter("noise", noise_texture)
	fog_material.set_shader_parameter("world_position", world.position)
	fog_material.set_shader_parameter("world_size", world.size)
	fog_material.set_shader_parameter("mask_position", _mask_rect.position)
	fog_material.set_shader_parameter("mask_size", _mask_rect.size)

	var fog = ColorRect.new()
	fog.position = world.position
	fog.size = world.size
	fog.mouse_filter = Control.MOUSE_FILTER_IGNORE
	fog.material = fog_material
	add_child(fog)


func _process(delta: float) -> void:
	var player_id = map_view.viewing_player_id
	var instant = player_id != _shown_player
	var changed = instant
	_shown_player = player_id

	for hex in map_view.hexes_in_draw_order():
		var target = 0.0 if hex.get_fog_state(player_id) == HexData.FogState.UNEXPLORED else 1.0
		var current = _reveal.get(hex.hex_id, 0.0)
		if current == target:
			continue
		_reveal[hex.hex_id] = target if instant else move_toward(current, target, delta / REVEAL_DURATION)
		changed = true

	if changed:
		_painter.queue_redraw()
		_viewport.render_target_update_mode = SubViewport.UPDATE_ONCE


## Maska mgły (1 = zakryte) i obszar mapy, który obejmuje - dla światła
## słonecznego, które nad mgłą wygląda inaczej (ui/sunlight.gdshader).
func mask_texture() -> Texture2D:
	return _viewport.get_texture()


func mask_area() -> Rect2:
	return _mask_rect


## Jak bardzo punkt mapy jest wolny od mgły: 1 = czysto, 0 = pod chmurami.
## Liczy to samo co maska (te same plamy odkrytych pól), tylko dla jednego
## punktu i bez strzępienia szumem - do efektów, które mają się nie pokazywać
## nad mgłą (ui/ambient_weather_view.gd).
func clearness_at(point: Vector2) -> float:
	var coord = HexGridUtils.pixel_to_offset(point, GameBalance.HEX_SIZE)
	var hex = MapData.get_hex_at(coord.x, coord.y)
	if hex == null or _reveal.get(hex.hex_id, 0.0) <= 0.0:
		return 0.0
	var covered = 1.0 - _stamp_alpha(hex.hex_id, point)
	for neighbor in MapData.get_neighbors(hex.hex_id):
		covered *= 1.0 - _stamp_alpha(neighbor.hex_id, point)
	return 1.0 - smoothstep(0.12, 0.40, covered)


## Rozmiar plamy pola odkrytego w stopniu `amount` (0..1), w pikselach mapy.
static func _stamp_radius(amount: float) -> Vector2:
	var full = Vector2(HexGridUtils.GEO_SCALE_X, HexGridUtils.GEO_SCALE_Y) * GameBalance.HEX_SIZE * STAMP_RADIUS
	return full * lerpf(0.5, 1.0, smoothstep(0.0, 1.0, amount))


func _stamp_alpha(hex_id: String, point: Vector2) -> float:
	var amount = _reveal.get(hex_id, 0.0)
	if amount <= 0.0:
		return 0.0
	var distance = ((point - map_view.center_of(hex_id)) / _stamp_radius(amount)).length()
	return _stamp.gradient.sample(minf(distance, 1.0)).a * smoothstep(0.0, 1.0, amount)


func _paint_mask() -> void:
	_painter.draw_rect(Rect2(Vector2.ZERO, Vector2(_viewport.size)), Color.WHITE)
	for hex in map_view.hexes_in_draw_order():
		var amount = _reveal.get(hex.hex_id, 0.0)
		if amount <= 0.0:
			continue
		var size = _stamp_radius(amount) * MASK_SCALE
		var center = (map_view.center_of(hex.hex_id) - _mask_rect.position) * MASK_SCALE
		_painter.draw_texture_rect(_stamp, Rect2(center - size, size * 2.0), false, Color(1, 1, 1, smoothstep(0.0, 1.0, amount)))
