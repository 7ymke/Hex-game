extends Camera2D
## Kamera mapy: przeciąganie prawym lub środkowym przyciskiem myszy, płynny
## zoom scrollem w stronę kursora (w górę = przybliż, tak samo jak w drzewku
## umiejętności), strzałki/WASD do przesuwania. Nie da się odjechać poza
## planszę, a zmiana gracza płynnie przenosi widok do jego ludzika
## (`focus_on()`, wołane z game_map_controller.gd).

const ZOOM_FACTOR = 1.14
const MIN_ZOOM = 0.42
const MAX_ZOOM = 2.6
const DEFAULT_ZOOM = 1.15
const KEY_PAN_SPEED = 900.0
## Im więcej, tym szybciej widok dogania cel (wygładzanie wykładnicze).
const SMOOTHING = 12.0

## O ile środek widocznej mapy jest przesunięty względem środka okna -
## z prawej zasłania ją panel boczny, z góry pasek surowców.
const VIEW_OFFSET = Vector2(145, -42)
## Ile pikseli za skrajne pola można przesunąć środek widoku. Tyle, żeby także
## przy największym zbliżeniu obejrzeć cały odsłonięty teren sąsiadów.
const PAN_MARGIN = 320.0

var _dragging = false
var _target_position = Vector2.ZERO
var _target_zoom = DEFAULT_ZOOM
var _bounds = Rect2()


func _ready() -> void:
	_target_position = position
	zoom = Vector2.ONE * _target_zoom
	for hex: HexData in MapData.hexes.values():
		var p = HexGridUtils.offset_to_pixel(hex.axial_q, hex.axial_r, GameBalance.HEX_SIZE)
		_bounds = _bounds.expand(p)


## Ustawia `world_position` na środku WIDOCZNEJ części mapy.
func focus_on(world_position: Vector2, instant: bool = false) -> void:
	_target_position = _clamped(world_position + VIEW_OFFSET / _target_zoom)
	if instant:
		position = _target_position


func _process(delta: float) -> void:
	# Pole tekstowe/suwak z fokusem używa liter i strzałek dla siebie.
	var focused = get_viewport().gui_get_focus_owner()
	if not (focused is LineEdit or focused is Range):
		var direction = Vector2(
			float(Input.is_key_pressed(KEY_RIGHT) or Input.is_key_pressed(KEY_D)) - float(Input.is_key_pressed(KEY_LEFT) or Input.is_key_pressed(KEY_A)),
			float(Input.is_key_pressed(KEY_DOWN) or Input.is_key_pressed(KEY_S)) - float(Input.is_key_pressed(KEY_UP) or Input.is_key_pressed(KEY_W))
		)
		_target_position = _clamped(_target_position + direction * KEY_PAN_SPEED * delta / zoom.x)

	var weight = 1.0 - exp(-SMOOTHING * delta)
	position = position.lerp(_target_position, weight)
	zoom = Vector2.ONE * lerpf(zoom.x, _target_zoom, weight)


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventMouseButton:
		if event.pressed and get_viewport().gui_get_focus_owner() != null:
			get_viewport().gui_release_focus()  # klik w mapę kończy pisanie na czacie
		if event.button_index == MOUSE_BUTTON_RIGHT or event.button_index == MOUSE_BUTTON_MIDDLE:
			_dragging = event.pressed
		elif event.button_index == MOUSE_BUTTON_WHEEL_UP and event.pressed:
			_zoom_at(event.position, ZOOM_FACTOR)
		elif event.button_index == MOUSE_BUTTON_WHEEL_DOWN and event.pressed:
			_zoom_at(event.position, 1.0 / ZOOM_FACTOR)
	elif event is InputEventMouseMotion and _dragging:
		_target_position = _clamped(_target_position - event.relative / zoom.x)
		position = _target_position


## Zoom trzyma punkt mapy pod kursorem w tym samym miejscu ekranu.
func _zoom_at(screen_position: Vector2, factor: float) -> void:
	var new_zoom = clampf(_target_zoom * factor, MIN_ZOOM, MAX_ZOOM)
	var from_center = screen_position - get_viewport_rect().size / 2.0
	_target_position = _clamped(_target_position + from_center * (1.0 / _target_zoom - 1.0 / new_zoom), new_zoom)
	_target_zoom = new_zoom


## Granice liczą się dla środka WIDOCZNEJ mapy, a nie okna - inaczej z prawej,
## za panelem, dałoby się obejrzeć mniej terenu za granicą niż z lewej.
func _clamped(p: Vector2, at_zoom: float = _target_zoom) -> Vector2:
	var area = _bounds.grow(PAN_MARGIN)
	var offset = VIEW_OFFSET / at_zoom
	return (p - offset).clamp(area.position, area.end) + offset
