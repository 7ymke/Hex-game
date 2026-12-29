class_name SkillNodeDot
extends Control
## A single skill tree node - a hexagon with the skill's icon
## (GameIcons.SKILLS), colored by state (locked / affordable / unlocked),
## with the skill's name underneath.
##
## Doesn't know any UI details itself (the popup, etc.) - it just draws
## itself and forwards hover/click to SkillTreePanel via signals, which
## decide what to do with them.

signal dot_hovered(skill: SkillData)
signal dot_unhovered(skill: SkillData)
signal dot_clicked(skill: SkillData)

const NODE_SIZE = Vector2(116, 102)
const ICON_SIZE = 50.0
const LABEL_FONT_SIZE = 17
const FONT = preload("res://theme/font_heading.tres")
const COLOR_LOCKED = Color(0.36, 0.25, 0.16)
const HOVER_SCALE = 1.08

var skill: SkillData = null
var unlocked: bool = false
var affordable: bool = false

var _tween: Tween
static var _label_plate: StyleBoxFlat = _make_label_plate()


static func _make_label_plate() -> StyleBoxFlat:
	var plate = StyleBoxFlat.new()
	plate.bg_color = Color(Palette.BORDER, 0.92)
	plate.set_corner_radius_all(10)
	return plate


func _ready() -> void:
	pivot_offset = size / 2.0
	mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	mouse_entered.connect(func():
		_scale_to(HOVER_SCALE)
		dot_hovered.emit(skill))
	mouse_exited.connect(func():
		_scale_to(1.0)
		dot_unhovered.emit(skill))


func _scale_to(target: float) -> void:
	if _tween != null:
		_tween.kill()
	_tween = create_tween()
	_tween.tween_property(self, "scale", Vector2.ONE * target, 0.12).set_ease(Tween.EASE_OUT)


func _draw() -> void:
	var color = Palette.GREEN if unlocked else (Palette.GOLD if affordable else COLOR_LOCKED)
	var icon_color = Palette.BORDER if affordable and not unlocked else Palette.CREAM
	if not unlocked and not affordable:
		icon_color.a = 0.55

	if affordable and not unlocked:
		_draw_hex(1.16, Vector2.ZERO, Color(Palette.GOLD_BRIGHT, 0.18))
	# Outline, thick lower edge and face - the same "block" look as buttons.
	_draw_hex(1.0, Vector2(0, 5), Palette.BORDER)
	_draw_hex(1.0, Vector2.ZERO, Palette.BORDER)
	_draw_hex(0.92, Vector2(0, 4), color.darkened(0.4))
	_draw_hex(0.92, Vector2.ZERO, color)
	_draw_hex(0.80, Vector2.ZERO, color.lightened(0.08))

	var icon_rect = Rect2(size / 2.0 - Vector2.ONE * ICON_SIZE / 2.0, Vector2.ONE * ICON_SIZE)
	draw_texture_rect(GameIcons.SKILLS[skill.skill_id], icon_rect, false, icon_color)

	if unlocked or not affordable:
		var badge_center = Vector2(size.x * 0.84, size.y * 0.14)
		draw_circle(badge_center, 15.0, Palette.BORDER)
		draw_circle(badge_center, 12.0, Palette.GREEN_DARK if unlocked else Palette.WOOD_PANEL)
		draw_texture_rect(
			GameIcons.CHECK if unlocked else GameIcons.LOCK,
			Rect2(badge_center - Vector2(8, 8), Vector2(16, 16)), false, Palette.CREAM
		)

	var text_width = FONT.get_string_size(skill.skill_name, HORIZONTAL_ALIGNMENT_LEFT, -1, LABEL_FONT_SIZE).x
	var text_pos = Vector2((size.x - text_width) / 2.0, size.y + 25.0)
	# Plate behind the name, so the connection line never crosses the letters.
	draw_style_box(_label_plate, Rect2(text_pos.x - 12.0, size.y + 6.0, text_width + 24.0, 28.0))
	draw_string(
		FONT, text_pos, skill.skill_name, HORIZONTAL_ALIGNMENT_LEFT, -1, LABEL_FONT_SIZE,
		Palette.CREAM if unlocked or affordable else Palette.CREAM_DIM
	)


func _draw_hex(factor: float, offset: Vector2, color: Color) -> void:
	var points = PackedVector2Array()
	for p in HexShape.hex_points(size * factor):
		points.append(p + size * (1.0 - factor) / 2.0 + offset)
	HexShape.draw_smooth(self, points, color)


func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		dot_clicked.emit(skill)
		accept_event()
