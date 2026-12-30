class_name EmoteBubble
extends Node2D
## Dymek z emotką nad miastem gracza, który ją wysłał (scenes/game_chat.gd).
## Wyskakuje, chwilę się kołysze, unosi i znika. Na oddalonej mapie rośnie, żeby
## dało się go dostrzec.

const LIFE_SEC = 3.6
const RADIUS = 17.0
const HEIGHT = 58.0  # nad środkiem pola, w pikselach mapy

var _icon: Texture2D
var _time = 0.0


func _init(icon: Texture2D, city_center: Vector2) -> void:
	_icon = icon
	position = city_center
	z_index = 20
	texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS


func _process(delta: float) -> void:
	_time += delta
	if _time >= LIFE_SEC:
		queue_free()
	queue_redraw()


func _draw() -> void:
	var camera = get_viewport().get_camera_2d()
	var zoom = camera.zoom.x if camera != null else 1.0
	var pop = minf(_time / 0.22, 1.0)
	var size = clampf(1.0 / zoom, 0.8, 1.9) * (pop * (1.0 + 0.9 * (1.0 - pop)))
	var leaving = smoothstep(LIFE_SEC - 0.7, LIFE_SEC, _time)
	modulate.a = 1.0 - leaving
	draw_set_transform(Vector2(0, -HEIGHT - 14.0 * leaving), sin(_time * 5.0) * 0.06, Vector2.ONE * size)

	var tail = PackedVector2Array([Vector2(-7, RADIUS - 3.0), Vector2(0, RADIUS + 10.0), Vector2(7, RADIUS - 3.0)])
	draw_circle(Vector2.ZERO, RADIUS + 5.5, Palette.BORDER)
	draw_colored_polygon(PackedVector2Array([tail[0] + Vector2(-3, 0), tail[1] + Vector2(0, 5), tail[2] + Vector2(3, 0)]), Palette.BORDER)
	draw_circle(Vector2.ZERO, RADIUS + 3.0, Palette.CREAM)
	draw_colored_polygon(tail, Palette.CREAM)
	draw_texture_rect(_icon, Rect2(-Vector2.ONE * RADIUS, Vector2.ONE * RADIUS * 2.0), false)
