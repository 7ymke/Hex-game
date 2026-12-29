class_name MenuBackground
extends Control
## Wspólne tło ekranów przed grą (menu główne, wybór miast, wczytywanie):
## wyrenderowana diorama (assets/menu/title.webp, tools/art/render_menu.py)
## z bardzo powolnym najazdem kamery i przyciemnieniem pod okna.

## Przyciemnienie całego ekranu (0 = brak) - większe tam, gdzie liczy się okno.
@export var dim: float = 0.0
## Cień od lewej krawędzi, pod tytuł i przyciski menu głównego.
@export var left_shade: bool = false

const DRIFT_SECONDS = 40.0
const DRIFT_SCALE = 1.06


func _ready() -> void:
	clip_contents = true
	var picture = _full_rect(TextureRect.new())
	picture.texture = preload("res://assets/menu/title.webp")
	picture.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	picture.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	picture.resized.connect(func(): picture.pivot_offset = picture.size / 2.0)

	if dim > 0.0:
		_full_rect(ColorRect.new()).color = Color(0.08, 0.045, 0.02, dim)
	if left_shade:
		var gradient = Gradient.new()
		gradient.offsets = PackedFloat32Array([0.0, 0.55])
		gradient.colors = PackedColorArray([Color(0.06, 0.035, 0.015, 0.82), Color(0.06, 0.035, 0.015, 0.0)])
		var texture = GradientTexture2D.new()
		texture.gradient = gradient
		var shade = _full_rect(TextureRect.new())
		shade.texture = texture
		shade.expand_mode = TextureRect.EXPAND_IGNORE_SIZE

	var tween = create_tween().set_loops()
	tween.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	tween.tween_property(picture, "scale", Vector2.ONE * DRIFT_SCALE, DRIFT_SECONDS)
	tween.tween_property(picture, "scale", Vector2.ONE, DRIFT_SECONDS)


func _full_rect(node: Control) -> Control:
	node.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(node)
	node.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	return node
