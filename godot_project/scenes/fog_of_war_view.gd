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
## Bałtyk nie jest tajemnicą: pola morza przy brzegu odsłaniają się razem z
## najbliższym odkrytym wybrzeżem, żeby było widać plażę, fale i statki.
##
## Kraje sąsiednie ("jak się dojdzie do krawędzi mapy to odkrywa się część chmur
## nad terenami krajów graniczących z tym polem (im więcej pól w tej okolicy tym
## więcej mapy z tamtego terenu się odkrywa)"): każde odkryte pole przy granicy
## rozsuwa chmury kołem, tym większym, im więcej pól w jego okolicy gracz odkrył
## (`_border_reach()`). Koła sąsiednich pól zlewają się w jeden łagodny łuk
## ("nie po hexach, tylko bardziej w kształcie jakiejś prostej krzywej") i rosną
## płynnie. Pod chmurami leży tam plansza z mapą sąsiadów
## (tools/art/make_backdrop.py). Zasięg wynika wprost ze stanu mgły, więc zapis
## gry i gra online nie muszą nic o nim wiedzieć.
##
## Gdy gracz odkryje wszystkie pola mapy, mgła rozwiewa się cała ("jak się
## odkrywa całą mapę to cały fog znika") i widać planszę aż po jej brzegi.
##
## To wyłącznie widok - reguły (zasięg wzroku, trzy poziomy mgły) zostają w
## game_map_controller.gd i HexData. HexMapView nie rysuje nieodkrytych
## kafelków, więc przez rzadszą mgłę na krawędzi nie da się ich podejrzeć.

const REVEAL_DURATION = 1.1
## Ile sekund rozwiewa się cała mgła po odkryciu ostatniego pola.
const LIFT_DURATION = 3.0
## Zasięg plamy odsłaniającej jedno pole, w promieniach heksa.
const STAMP_RADIUS = 1.5
const MASK_SCALE = 1.0 / 8.0
const MASK_MARGIN = 760.0
## Jak daleko poza planszą sięga mgła (więcej niż widać przy najmniejszym zoomie).
const WORLD_MARGIN = 3200.0

## Zasięg odsłaniania sąsiadów, w polach od granicy: tyle daje samo dojście do
## krawędzi mapy...
const NEIGHBOR_BASE_REACH = 1.2
## ...a tyle dochodzi, gdy odkryta jest cała okolica, czyli NEIGHBOR_FULL_AREA pól
## w promieniu NEIGHBOR_SUPPORT_RADIUS od granicznego. Po drodze rośnie trochę
## szybciej na początku: 5 pól - 3,1, 12 pól - 4,8, wszystkie - 6,8.
const NEIGHBOR_FULL_REACH = 5.6
const NEIGHBOR_FULL_AREA = 22.0
const NEIGHBOR_GROWTH = 0.75
const NEIGHBOR_SUPPORT_RADIUS = 3
## Szerokość jednego pola w pikselach mapy - tyle znaczy zasięg 1.
const FIELD_STEP = 65.0
## O ile pól na sekundę rozsuwają się chmury za granicą.
const NEIGHBOR_REVEAL_SPEED = 3.0
## Jaką część zasięgu stanowi przesunięcie środka koła za granicę.
const CIRCLE_OFFSET = 0.42

var map_view: HexMapView

var _mask_rect: Rect2
var _viewport: SubViewport
var _painter: Node2D
var _stamp: GradientTexture2D
## Koło odsłaniające kraj za granicą i plama chmur nad nieodkrytym polem mapy.
var _circle: GradientTexture2D
var _cover: GradientTexture2D

## Każde pole na mapie: (kolumna, wiersz) -> pola, z których wystarczy odkryć
## jedno. Dla lądu to ono samo, dla morza sąsiednie wybrzeże.
var _sources: Dictionary = {}        # Vector2i -> Array[HexData]
var _centers: Dictionary = {}        # Vector2i -> Vector2
## Pola przy granicy: {"hex", "center", "outward" (kierunek za granicę), "area"
## (pola w okolicy), "target" (dokąd
## sięga, w polach) i "reach" (dokąd sięga teraz, w trakcie rozsuwania)}.
var _border: Array[Dictionary] = []
## Zapamiętane odpowiedzi `clearness_at()` za granicą, do następnego malowania.
var _clear_abroad: Dictionary = {}   # Vector2i -> float

## Ile każde pole ma być odsłonięte (0 albo 1) - liczone w `refresh()`.
var _target: Dictionary = {}         # Vector2i -> float

## Odsłonięcie każdego pola 0..1 (rośnie płynnie po odkryciu). Przy zmianie
## gracza ustawiane od razu, żeby przełączenie nie odtwarzało animacji.
var _reveal: Dictionary = {}         # Vector2i -> float
var _shown_player: int = -1

## Rozwianie całej mgły: 0 = jest, 1 = nie ma jej wcale.
var _lifted: float = 0.0
var _is_all_explored: bool = false
var _fog: ColorRect


func _ready() -> void:
	_mask_rect = Rect2(map_view.center_of(map_view.hexes_in_draw_order()[0].hex_id), Vector2.ZERO)
	for hex in map_view.hexes_in_draw_order():
		_mask_rect = _mask_rect.expand(map_view.center_of(hex.hex_id))
		_sources[Vector2i(hex.axial_q, hex.axial_r)] = [hex]
	for cell in MapData.sea_cells:
		var coast = HexGridUtils.offset_neighbors(cell.x, cell.y).map(func(coord): return MapData.get_hex_at(coord.x, coord.y))
		_sources[cell] = coast.filter(func(hex): return hex != null)
	for cell in _sources:
		_centers[cell] = HexGridUtils.offset_to_pixel(cell.x, cell.y, GameBalance.HEX_SIZE)
	_mask_rect = _mask_rect.grow(MASK_MARGIN)
	_find_border()

	_stamp = _radial([0.0, 0.32, 0.64, 1.0], [1.0, 0.97, 0.45, 0.0], Color.BLACK)
	_circle = _radial([0.0, 0.74, 0.87, 1.0], [1.0, 1.0, 0.5, 0.0], Color.BLACK)
	_cover = _radial([0.0, 0.55, 1.0], [1.0, 1.0, 0.0], Color.WHITE)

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

	_fog = ColorRect.new()
	_fog.position = world.position
	_fog.size = world.size
	_fog.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_fog.material = fog_material
	add_child(_fog)


## Miękkie koło: krycie `alphas` w odległościach `offsets` od środka.
static func _radial(offsets: Array, alphas: Array, color: Color) -> GradientTexture2D:
	var gradient = Gradient.new()
	gradient.offsets = PackedFloat32Array(offsets)
	gradient.colors = PackedColorArray(alphas.map(func(alpha): return Color(color, alpha)))
	var texture = GradientTexture2D.new()
	texture.gradient = gradient
	texture.fill = GradientTexture2D.FILL_RADIAL
	texture.fill_from = Vector2(0.5, 0.5)
	texture.fill_to = Vector2(1.0, 0.5)
	return texture


## Wołane, gdy zmieniło się coś na mapie (HexMapView._draw()).
func refresh() -> void:
	var player_id = map_view.viewing_player_id
	_target.clear()
	for cell in _sources:
		for hex in _sources[cell]:
			if hex.get_fog_state(player_id) != HexData.FogState.UNEXPLORED:
				_target[cell] = 1.0
				break
	for border in _border:
		border["target"] = _border_reach(border, player_id)
	_is_all_explored = map_view.hexes_in_draw_order().all(func(hex): return hex.get_fog_state(player_id) != HexData.FogState.UNEXPLORED)
	if player_id != _shown_player:
		_set_lifted(1.0 if _is_all_explored else 0.0)
		_shown_player = player_id
		_reveal = _target.duplicate()
		for border in _border:
			border["reach"] = border["target"]
		_repaint()
	set_process(true)


## Jak głęboko (w polach) widać sąsiedni kraj sprzed tego pola granicznego.
## Liczy się każde odkryte pole, nie tylko zajęte - inaczej tam, gdzie gracz
## wszystko obejrzał, ale ziemię mają rywale, zostawał wąski pasek.
func _border_reach(border: Dictionary, player_id: int) -> float:
	if border["hex"].get_fog_state(player_id) == HexData.FogState.UNEXPLORED:
		return 0.0
	var explored = 0
	for hex in border["area"]:
		if hex.get_fog_state(player_id) != HexData.FogState.UNEXPLORED:
			explored += 1
	return NEIGHBOR_BASE_REACH + NEIGHBOR_FULL_REACH * pow(explored / NEIGHBOR_FULL_AREA, NEIGHBOR_GROWTH)


## Pola stykające się z zagranicą, czyli z czymś, co nie jest ani mapą, ani morzem.
func _find_border() -> void:
	for hex in map_view.hexes_in_draw_order():
		var start = Vector2i(hex.axial_q, hex.axial_r)
		if HexGridUtils.offset_neighbors(start.x, start.y).all(func(coord): return _sources.has(coord)):
			continue
		var cells = _cells_within(start, NEIGHBOR_SUPPORT_RADIUS)
		var outward = Vector2.ZERO
		for cell in cells:
			if not _sources.has(cell):
				outward += HexGridUtils.offset_to_pixel(cell.x, cell.y, GameBalance.HEX_SIZE) - _centers[start]
		var area = cells.map(func(coord): return MapData.get_hex_at(coord.x, coord.y))
		_border.append({
			"hex": hex, "center": _centers[start], "outward": outward.normalized(), "area": area.filter(func(other): return other != null),
			"target": 0.0, "reach": 0.0,
		})


## Pola siatki w promieniu `radius` od `start` (także poza mapą).
static func _cells_within(start: Vector2i, radius: int) -> Array:
	var found = {start: true}
	for step in range(radius):
		for cell in found.keys():
			for coord in HexGridUtils.offset_neighbors(cell.x, cell.y):
				found[coord] = true
	return found.keys()


func _process(delta: float) -> void:
	var changed = false
	for cell in _target:
		var current = _reveal.get(cell, 0.0)
		if current != _target[cell]:
			_reveal[cell] = move_toward(current, _target[cell], delta / REVEAL_DURATION)
			changed = true
	for border in _border:
		if border["reach"] != border["target"]:
			border["reach"] = move_toward(border["reach"], border["target"], delta * NEIGHBOR_REVEAL_SPEED)
			changed = true
	# Najpierw odsłania się ostatnie pole, a dopiero potem znika reszta mgły.
	var is_lifting = _is_all_explored and _lifted < 1.0
	if is_lifting and not changed:
		_set_lifted(move_toward(_lifted, 1.0, delta / LIFT_DURATION))
	if changed:
		_repaint()
	elif not is_lifting:
		set_process(false)


func _set_lifted(amount: float) -> void:
	_lifted = amount
	_fog.visible = amount < 1.0
	_fog.material.set_shader_parameter("lifted", smoothstep(0.0, 1.0, amount))


func _repaint() -> void:
	_clear_abroad.clear()
	_painter.queue_redraw()
	_viewport.render_target_update_mode = SubViewport.UPDATE_ONCE


## Jak bardzo punkt mapy jest wolny od mgły: 1 = czysto, 0 = pod chmurami.
## Liczy to samo co maska (te same plamy odkrytych pól), tylko dla jednego
## punktu i bez strzępienia szumem - do efektów, które mają się nie pokazywać
## nad mgłą (ui/ambient_weather_view.gd).
func clearness_at(point: Vector2) -> float:
	if _lifted >= 1.0:
		return 1.0
	var coord = HexGridUtils.pixel_to_offset(point, GameBalance.HEX_SIZE)
	if not _sources.has(coord):
		return _clearness_abroad(coord)
	if _reveal.get(coord, 0.0) <= 0.0:
		return 0.0
	var covered = 1.0 - _stamp_alpha(coord, point)
	for neighbor in HexGridUtils.offset_neighbors(coord.x, coord.y):
		covered *= 1.0 - _stamp_alpha(neighbor, point)
	return 1.0 - smoothstep(0.12, 0.40, covered)


func _clearness_abroad(cell: Vector2i) -> float:
	if not _clear_abroad.has(cell):
		var point = HexGridUtils.offset_to_pixel(cell.x, cell.y, GameBalance.HEX_SIZE)
		var best = 0.0
		for border in _border:
			if border["reach"] > 0.0:
				best = maxf(best, 1.0 - smoothstep(0.65, 0.85, point.distance_to(_circle_center(border)) / _circle_radius(border)))
		_clear_abroad[cell] = best
	return _clear_abroad[cell]


## Koło jest wysunięte za granicę, a nie wyśrodkowane na polu - inaczej duże
## zawijałoby się rogami wokół nieodkrytej jeszcze części Polski.
static func _circle_center(border: Dictionary) -> Vector2:
	return border["center"] + border["outward"] * border["reach"] * FIELD_STEP * CIRCLE_OFFSET


static func _circle_radius(border: Dictionary) -> float:
	return (border["reach"] * (1.0 - CIRCLE_OFFSET) + 0.6) * FIELD_STEP / 0.87        # 0,87 promienia = połowa krycia


## Rozmiar plamy pola odkrytego w stopniu `amount` (0..1), w pikselach mapy.
static func _stamp_radius(amount: float) -> Vector2:
	var full = Vector2(HexGridUtils.GEO_SCALE_X, HexGridUtils.GEO_SCALE_Y) * GameBalance.HEX_SIZE * STAMP_RADIUS
	return full * lerpf(0.5, 1.0, smoothstep(0.0, 1.0, amount))


func _stamp_alpha(cell: Vector2i, point: Vector2) -> float:
	var amount = _reveal.get(cell, 0.0)
	if amount <= 0.0:
		return 0.0
	var distance = ((point - _centers[cell]) / _stamp_radius(amount)).length()
	return _stamp.gradient.sample(minf(distance, 1.0)).a * smoothstep(0.0, 1.0, amount)


func _paint_mask() -> void:
	_painter.draw_rect(Rect2(Vector2.ZERO, Vector2(_viewport.size)), Color.WHITE)
	for border in _border:
		if border["reach"] > 0.0:
			_paint(_circle, _circle_center(border), Vector2.ONE * _circle_radius(border), 1.0)
	# Koła sięgają też w głąb Polski, a tam odsłaniać mogą tylko odkryte pola.
	for cell in _sources:
		var amount = _reveal.get(cell, 0.0)
		if amount < 1.0 and MapData.get_hex_at(cell.x, cell.y) != null:
			_paint(_cover, _centers[cell], _stamp_radius(1.0) * 1.15, 1.0 - smoothstep(0.0, 1.0, amount))
	for cell in _reveal:
		var amount = _reveal[cell]
		if amount <= 0.0:
			continue
		_paint(_stamp, _centers[cell], _stamp_radius(amount), smoothstep(0.0, 1.0, amount))


## Maluje na masce plamę o środku i promieniu podanych w pikselach mapy.
func _paint(texture: Texture2D, center: Vector2, radius: Vector2, alpha: float) -> void:
	var size = radius * MASK_SCALE
	_painter.draw_texture_rect(texture, Rect2((center - _mask_rect.position) * MASK_SCALE - size, size * 2.0), false, Color(1, 1, 1, alpha))
