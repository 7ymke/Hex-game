class_name Unit
extends Node2D
## Visual representation of a player on the map - GDD section 3.
##
## Movement points (MP) belong to the unit, not the player (update after
## Phase 6) - each unit has its own pool, so a player with multiple units
## (a future upgrade - see the comment next to `selected` below) splits
## movement between them independently. Reset once per round by
## game_map_controller.gd in reaction to TurnManager.round_ended.
##
## The high-level logic itself (pathing, blocking, action costs) lives in
## game_map_controller.gd; this script is responsible for appearance, local
## state (MP, selection, current hex), and smooth movement animation.

const CIRCLE_RADIUS = 14.0
const SELECTION_RING_MARGIN = 6.0

## Domyślny wygląd: drewniany pionek z planszówki (tools/art/render_props.py).
## Biały render mnożony przez `color`, więc jedna grafika obsługuje wszystkich
## graczy, a zmiana koloru w player_setup.gd działa od razu.
const PAWN_TEXTURE = preload("res://assets/icons/meeple.png")
const PAWN_HEIGHT = 34.0
## Punkt siatki to środek heksa - pionek stoi stopami nieco poniżej niego.
const PAWN_FEET = Vector2(0, 17)
const HOP_HEIGHT = 15.0
## Odstęp między ludzikami jednego gracza stojącymi na tym samym polu.
const SHARED_HEX_SPACING = 20.0

@export var player_id: int = -1
@export var color: Color = Color(0.9, 0.2, 0.2)

## Optional token image - set in the editor (Inspector -> Sprite Texture) or
## from code (`unit.sprite_texture = load("res://...png")`, see also the
## "sprite" key in PLAYER_SETUP in game_map_controller.gd). Without an image
## set, the default circle is drawn in `color` (as before).
@export var sprite_texture: Texture2D = null

@export var move_speed_px_per_sec: float = GameBalance.UNIT_MOVE_SPEED_PX_PER_SEC
@export var movement_points_max: int = GameBalance.UNIT_MOVEMENT_POINTS_MAX

var current_hex_id: String = ""
var movement_points_current: int = movement_points_max

## Selection (Phase 6+ update - "select/deselect a unit"). Kept here, not
## only in game_map_controller.gd, so the unit itself knows to draw the
## selection ring - and so that adding more units per player (the "more
## units" upgrade) doesn't require a separate data structure to track which
## of several is selected - it's just a plain query over the player's
## children (`for u in player_units: if u.selected`).
var selected: bool = false

## Set by game_map_controller.gd while the movement animation is playing, to
## block issuing a new move order while one is already in progress.
var is_moving: bool = false

## Confirmed (possibly multi-round) route waiting to be executed - the next
## hexes TO VISIT, excluding the starting hex (that one is already
## `current_hex_id`). Set by game_map_controller.gd once the route preview
## is confirmed in the "Trasa ludzika" (unit route) panel; drained step by
## step as the unit moves (`_advance_queued_route`), also automatically at
## the start of each following round if there weren't enough movement points
## to finish the whole route this round - hence a route "may take several
## rounds". Empty = no planned/in-progress route.
var queued_route: Array[String] = []

## The true destination hex of the confirmed route - as opposed to
## `queued_route`, which may end EARLIER (at the nearest reachable hex) if
## the destination is currently occupied by an enemy unit. When
## `queued_route` drains empty while `route_destination` is still set and
## different from `current_hex_id`, the unit WAITS in place -
## game_map_controller.gd tries to recompute the route at the end of every
## round (`_recompute_route`), so as soon as the destination frees up (or
## another path appears), the unit moves on automatically. Empty = no route
## destination (or the route is fully complete).
var route_destination: String = ""

## The "Anektuj napotkane pola" (annex hexes along the way) toggle (in the
## unit route panel) - when true, game_map_controller._advance_queued_route()
## automatically annexes EVERY unclaimed hex this unit enters while
## executing a route, without needing to manually click "Zaanektuj" after
## each step. Per-unit (not per-player), because different units of the same
## player may have different roles (one explores/auto-annexes, another
## heads somewhere specific on purpose).
var auto_annex: bool = false

## Przesunięcie samego rysunku w bok, gdy na polu stoi więcej ludzików gracza
## (ustawia je game_map_controller.gd).
var stand_offset_x: float = 0.0
var _drawn_offset_x: float = 0.0

var _time: float = 0.0
var _hop: float = 0.0
var _glide: Tween = null


func _ready() -> void:
	movement_points_current = movement_points_max
	# Pozwala autoloads/save_manager.gd zebrać wszystkie żywe jednostki bez
	# odwoływania się do wewnętrznej listy game_map_controller.gd
	# (player_units) - patrz SaveManager._gather_units().
	add_to_group("units")


func _process(delta: float) -> void:
	_time += delta
	if selected or is_moving or _drawn_offset_x != stand_offset_x:
		_drawn_offset_x = move_toward(_drawn_offset_x, stand_offset_x, delta * 90.0)
		queue_redraw()


func _draw() -> void:
	draw_set_transform(Vector2(_drawn_offset_x, 0.0))
	# Cień na ziemi - zostaje na dole, gdy pionek podskakuje.
	var shadow = 1.0 - _hop * 0.35
	_draw_ellipse(PAWN_FEET + Vector2(3, 1), Vector2(15, 6) * shadow, Color(0.05, 0.04, 0.05, 0.4 * shadow))

	if selected:
		_draw_selection_ring()

	if sprite_texture != null:
		_draw_sprite()
	else:
		_draw_pawn()


func _draw_pawn() -> void:
	var tex_size = PAWN_TEXTURE.get_size()
	var draw_size = tex_size * (PAWN_HEIGHT / tex_size.y)
	# Wybrany pionek lekko "oddycha" w miejscu, w ruchu podskakuje po łuku.
	var bob = 0.0 if is_moving or not selected else 1.6 * absf(sin(_time * 3.2))
	var rect = Rect2(PAWN_FEET - Vector2(draw_size.x / 2.0, draw_size.y + bob + _hop * HOP_HEIGHT), draw_size)
	for offset in [Vector2(-1.6, 0), Vector2(1.6, 0), Vector2(0, -1.6), Vector2(0, 1.6), Vector2(-1.1, -1.1), Vector2(1.1, -1.1), Vector2(-1.1, 1.1), Vector2(1.1, 1.1)]:
		draw_texture_rect(PAWN_TEXTURE, Rect2(rect.position + offset, rect.size), false, Color(color.darkened(0.78), 1.0))
	draw_texture_rect(PAWN_TEXTURE, rect, false, color.lightened(0.12))


## Pierścień na ziemi pod pionkiem: obracające się kreski w perspektywie mapy.
func _draw_selection_ring() -> void:
	var radius = Vector2(21, 21 * HexGridUtils.GEO_SCALE_Y / HexGridUtils.GEO_SCALE_X)
	var segments = 8
	for pass_index in range(2):
		for i in range(segments):
			var points = PackedVector2Array()
			for k in range(6):
				var angle = _time * 0.9 + TAU * (i + 0.62 * k / 5.0) / segments
				points.append(PAWN_FEET + Vector2(cos(angle), sin(angle)) * radius)
			if pass_index == 0:
				draw_polyline(points, Color(0.1, 0.06, 0.03, 0.7), GameBalance.UNIT_SELECTED_HIGHLIGHT_WIDTH + 2.5, true)
			else:
				draw_polyline(points, GameBalance.UNIT_SELECTED_HIGHLIGHT_COLOR, GameBalance.UNIT_SELECTED_HIGHLIGHT_WIDTH, true)


func _draw_ellipse(center: Vector2, radius: Vector2, fill: Color) -> void:
	var points = PackedVector2Array()
	for i in range(24):
		var angle = TAU * i / 24.0
		points.append(center + Vector2(cos(angle), sin(angle)) * radius)
	draw_colored_polygon(points, fill)


## Draws `sprite_texture` centered on the unit, scaled to
## GameBalance.UNIT_SPRITE_DIAMETER (regardless of the original image file's
## size). Returns the effective radius - used to fit the selection ring so
## it nicely surrounds the image, not just the default circle.
func _draw_sprite() -> float:
	var tex_size = sprite_texture.get_size()
	if tex_size.x <= 0.0 or tex_size.y <= 0.0:
		return CIRCLE_RADIUS

	var diameter = GameBalance.UNIT_SPRITE_DIAMETER
	var scale_factor = diameter / maxf(tex_size.x, tex_size.y)
	var draw_size = tex_size * scale_factor
	draw_texture_rect(sprite_texture, Rect2(-draw_size / 2.0 - Vector2(0, _hop * HOP_HEIGHT), draw_size), false)
	return draw_size.length() / 2.0


## Selection: a slight scale-up + a highlight ring, both tweakable in
## scripts/game_balance.gd (UNIT_SELECTED_SCALE / _HIGHLIGHT_COLOR / _WIDTH).
func set_selected(value: bool) -> void:
	if selected == value:
		return
	selected = value
	var target_scale = Vector2.ONE * GameBalance.UNIT_SELECTED_SCALE if selected else Vector2.ONE
	var tween = create_tween()
	tween.tween_property(self, "scale", target_scale, 0.22).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	queue_redraw()


## Sets the unit's position to the center of the given hex (a teleport,
## without animation - used only for the initial placement of players).
## In-game movement goes through `animate_to_hex()` instead.
func place_on_hex(hex_id: String) -> void:
	var hex = MapData.get_hex(hex_id)
	if hex == null:
		push_warning("Unit: hex %s not found" % hex_id)
		return
	current_hex_id = hex_id
	position = HexGridUtils.offset_to_pixel(hex.axial_q, hex.axial_r, GameBalance.HEX_SIZE)


## Smoothly animates a transition to a NEIGHBORING hex (one route step) at
## `move_speed_px_per_sec`. `current_hex_id` updates right away (game logic -
## blocking, fog - treats the hex as "reached" immediately), only the visual
## position catches up smoothly in the background.
func animate_to_hex(hex_id: String) -> void:
	var hex = MapData.get_hex(hex_id)
	if hex == null:
		push_warning("Unit: hex %s not found" % hex_id)
		return

	var target = HexGridUtils.offset_to_pixel(hex.axial_q, hex.axial_r, GameBalance.HEX_SIZE)
	current_hex_id = hex_id

	if move_speed_px_per_sec <= 0.0:
		position = target
		return

	var distance = position.distance_to(target)
	var duration = distance / move_speed_px_per_sec
	if duration <= 0.0:
		position = target
		return

	var tween = create_tween()
	tween.tween_property(self, "position", target, duration)
	tween.parallel().tween_method(_set_hop, 0.0, 1.0, duration)
	await tween.finished
	_hop = 0.0
	queue_redraw()


## Klient gry online: host już wykonał krok, tu tylko dogania go obrazek. W
## przeciwieństwie do animate_to_hex() kolejny krok może nadejść w trakcie
## poprzedniego - ludzik skręca wtedy od razu do nowego pola.
func glide_to_hex(hex_id: String) -> void:
	var hex = MapData.get_hex(hex_id)
	if hex == null:
		return
	current_hex_id = hex_id
	if _glide != null:
		_glide.kill()
	var target = HexGridUtils.offset_to_pixel(hex.axial_q, hex.axial_r, GameBalance.HEX_SIZE)
	var duration = position.distance_to(target) / GameBalance.UNIT_MOVE_SPEED_PX_PER_SEC
	_glide = create_tween()
	_glide.tween_property(self, "position", target, duration)
	_glide.parallel().tween_method(_set_hop, 0.0, 1.0, duration)


## `progress` 0..1 wzdłuż kroku -> wysokość podskoku po łuku (0 na końcach).
func _set_hop(progress: float) -> void:
	_hop = sin(progress * PI)
	queue_redraw()


func reset_movement_points() -> void:
	movement_points_current = movement_points_max


func spend_movement_points(amount: int) -> bool:
	if movement_points_current < amount:
		return false
	movement_points_current -= amount
	return true


## Refunds movement points (e.g. after an action that failed AFTER its cost
## was already deducted) - never lets the pool exceed its maximum.
func refund_movement_points(amount: int) -> void:
	movement_points_current = mini(movement_points_max, movement_points_current + amount)
