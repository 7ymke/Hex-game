class_name UnitCard
extends Control
## Floating tan/parchment "Karta ludzika" (Unit Card) - shows the selected
## unit's route/MP/annexation controls, floating over the map.
##
## Root is a plain Control with a full-rect `background` panel - the card
## moves (dragging) and resizes to its content as one piece.
##
## This script only owns what's specific to being a FLOATING, DRAGGABLE
## card: positioning at a fixed bottom-left default spot and resetting
## there every time the card goes from hidden to shown again (a fresh unit
## selection - see `show_for_new_selection()`), dragging the whole card by
## its header, and the MP pips. Which labels/buttons show what text, and when, is
## still entirely decided by game_map_controller.gd
## (`_refresh_route_panel()`) - this script never reads game state.
##
## The close button (X) now CLOSES the card outright - it no longer
## cancels a confirmed route (a meaning change from the previous UI
## iteration, per the restyle spec: "X zamyka kartę, nie anuluje trasę").
## Closing the card deselects the unit (game_map_controller.gd), which
## already clears any unconfirmed route PREVIEW as an existing side effect
## of `_set_selected_unit(null)` - so the X naturally covers "cancel an
## unconfirmed preview" too, without a separate mechanism. Canceling a
## CONFIRMED, in-progress route is a different action, preserved as its
## own conditional link on the card (`cancel_route_link`) - the spec
## doesn't mention this case explicitly, but silently removing a working
## "get unstuck" affordance seemed like an oversight rather than an
## intentional cut, so it's kept (documented in the README).

signal closed

const MARGIN = 14.0
const TOGGLE_ICON_SIZE = Vector2i(20, 18)
const PIP_SIZE = Vector2(24, 21)

@onready var background: PanelContainer = $Background
@onready var close_button: Button = $Background/VBox/Head/CloseButton
@onready var _head: Control = $Background/VBox/Head
@onready var pips_row: HBoxContainer = $Background/VBox/PipsRow
@onready var pawn_icon: TextureRect = $Background/VBox/Head/PawnIcon
@onready var auto_annex_toggle: Button = $Background/VBox/Links/AutoAnnexToggle

var _dragging = false
var _drag_offset = Vector2.ZERO
var _shown_before = false


func _ready() -> void:
	visible = false
	_head.gui_input.connect(_on_head_gui_input)
	close_button.pressed.connect(func(): closed.emit())
	background.minimum_size_changed.connect(_fit_to_content)

	var icon_on = HexShape.make_texture(TOGGLE_ICON_SIZE, Palette.GOLD, Palette.BORDER, 2.0)
	var icon_off = HexShape.make_texture(TOGGLE_ICON_SIZE, Color(1.0, 0.95, 0.85), Palette.WOOD_PANEL, 2.0)
	auto_annex_toggle.icon = icon_off
	auto_annex_toggle.toggled.connect(func(pressed): auto_annex_toggle.icon = icon_on if pressed else icon_off)


func set_pawn_color(color: Color) -> void:
	pawn_icon.modulate = color.lightened(0.12)


## Keeps the card exactly as tall as its current content (buttons come and
## go with the route state). The bottom edge stays put, since the card
## normally sits at the bottom of the screen.
func _fit_to_content() -> void:
	var content_size = background.get_combined_minimum_size()
	position.y += size.y - content_size.y
	size = content_size


## Rebuilds the MP pips row (one hex per point of `max_points`, the first
## `current` of them filled) - a pure rendering helper, game_map_controller.gd
## just passes in the unit's current/max movement points on every refresh.
## No separate numeric "5/5" anywhere on the card anymore (restyle spec
## 4.3) - the pips are the only MP indicator.
func set_pips(current: int, max_points: int) -> void:
	for child in pips_row.get_children():
		pips_row.remove_child(child)
		child.queue_free()
	for i in range(max_points):
		var pip = HexShape.new()
		pip.custom_minimum_size = PIP_SIZE
		var on = i < current
		pip.fill_color = Palette.GOLD if on else Color(Palette.TAN_INK.r, Palette.TAN_INK.g, Palette.TAN_INK.b, 0.18)
		pip.border_color = Palette.BORDER if on else Color(Palette.TAN_INK, 0.35)
		pip.border_width = 2.0 if on else 1.2
		pips_row.add_child(pip)


## Shows the card, resetting it to the default bottom-left spot ONLY if it
## was hidden before this call - a drag while the card is already up (e.g.
## re-selecting the same unit after moving it) must never snap back.
func show_for_new_selection() -> void:
	if not _shown_before:
		_reset_position()
		visible = true
		PanelMotion.pop_in(self)
	_shown_before = true


func hide_card() -> void:
	_shown_before = false
	visible = false


func _reset_position() -> void:
	size = background.get_combined_minimum_size()
	position = Vector2(MARGIN, get_viewport_rect().size.y - size.y - MARGIN)


func _on_head_gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
		_dragging = event.pressed
		if _dragging:
			_drag_offset = get_global_mouse_position() - global_position
	elif event is InputEventMouseMotion and _dragging:
		global_position = get_global_mouse_position() - _drag_offset
