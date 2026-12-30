class_name HexMapOverlay
extends Node2D
## Animated layer above the map tiles: hover and selection outlines, unit
## routes, burning hexes, city name plates, hex IDs and small status badges.
## Split from HexMapView so the ~500 tiles are not re-submitted every frame
## just because an outline is pulsing.

const HOVER_COLOR = Color(1, 1, 1, 0.55)
const SELECTED_OUTLINE_COLOR = Palette.SELECTION
const PREVIEW_ROUTE_COLOR = Color(1.0, 0.95, 0.75)
const QUEUED_ROUTE_COLOR = Color(1.0, 0.62, 0.15)
const ROUTE_SHADOW = Color(0.10, 0.06, 0.03, 0.6)
const ROUTE_DASH = 13.0
const ROUTE_GAP = 9.0
const ROUTE_SPEED = 22.0

## Zoom from which small per-hex details are worth drawing.
const DETAIL_ZOOM = 0.95
const BADGE_ZOOM = 0.7
const NAME_ZOOM = 0.8
## Below this zoom object names are gone and the names of the geographic
## regions (macroregions) fade in instead, like on a school map.
const REGION_ZOOM = 0.78
const REGION_FULL_ZOOM = 0.62
const REGION_MIN_HEXES = 3
const REGION_FONT_SIZE = 12.5

const FLAMES_PER_HEX = 9

const UNAFFORDABLE_COLOR = Color(0.62, 0.58, 0.53)

const ICON_WRENCH = preload("res://assets/icons/ui/wrench.svg")
const ICON_HAMMER = preload("res://assets/icons/ui/hammer.svg")
const LABEL_FONT = preload("res://theme/font_bold.tres")
const CITY_FONT = preload("res://theme/font_heading.tres")
const REGION_FONT = LABEL_FONT

var map_view: HexMapView
var _time: float = 0.0
var _regions: Array[Dictionary] = []     # {"lines", "center", "size"}, largest first


func _ready() -> void:
	texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS


func _process(delta: float) -> void:
	_time += delta
	queue_redraw()


func _draw() -> void:
	var zoom = get_viewport().get_camera_2d().zoom.x if get_viewport().get_camera_2d() != null else 1.0

	for hex: HexData in MapData.hexes.values():
		var fog = hex.get_fog_state(map_view.viewing_player_id)
		if fog == HexData.FogState.UNEXPLORED:
			continue
		var center = map_view.center_of(hex.hex_id)
		if fog == HexData.FogState.ANNEXED:
			if zoom >= BADGE_ZOOM:
				_draw_badges(hex, center)
			if zoom >= DETAIL_ZOOM and hex.kind == "" and map_view.city_name_of(hex.hex_id) == "":
				_draw_hex_id(hex.hex_id, center)
		if zoom >= NAME_ZOOM and hex.kind != "" and map_view.city_name_of(hex.hex_id) == "":
			# The park itself is terrain, so it is recognizable from afar;
			# what stands on other hexes only shows once annexed.
			if fog == HexData.FogState.ANNEXED or hex.is_protected():
				_draw_object_name(hex, center)
		if hex.is_on_fire:
			_draw_flames(hex.hex_id, center)

	_draw_hover()
	_draw_selection()
	_draw_route(map_view.queued_route_hex_ids, QUEUED_ROUTE_COLOR)
	_draw_route(map_view.preview_route_hex_ids, PREVIEW_ROUTE_COLOR)
	_draw_region_names(zoom)
	_draw_city_names(zoom)


func _closed(points: PackedVector2Array) -> PackedVector2Array:
	points.append(points[0])
	points.append(points[1])  # overlap one segment - no notch at the joint
	return points


func _draw_hover() -> void:
	if map_view.hovered_hex_id == "" or map_view.hovered_hex_id == map_view.selected_hex_id:
		return
	var outline = map_view.hex_outline(map_view.center_of(map_view.hovered_hex_id), 0.94)
	draw_colored_polygon(outline, Color(1, 1, 1, 0.09))
	draw_polyline(_closed(outline), HOVER_COLOR, 2.0, true)


func _draw_selection() -> void:
	if map_view.selected_hex_id == "":
		return
	var center = map_view.center_of(map_view.selected_hex_id)
	var pulse = 0.5 + 0.5 * sin(_time * 3.6)
	draw_polyline(_closed(map_view.hex_outline(center, 0.95)), Color(0.12, 0.07, 0.03, 0.75), 6.5, true)
	draw_polyline(_closed(map_view.hex_outline(center, 0.95)), SELECTED_OUTLINE_COLOR, 3.4, true)
	draw_polyline(
		_closed(map_view.hex_outline(center, 1.0 + 0.07 * pulse)),
		Color(SELECTED_OUTLINE_COLOR, 0.55 * (1.0 - pulse)), 2.5, true
	)


func _draw_hex_id(hex_id: String, center: Vector2) -> void:
	_draw_text(LABEL_FONT, hex_id, center + Vector2(0, 26), 8, Color(1, 1, 1, 0.85), 3)


## Name of the real place on this hex, broken into short lines.
func _draw_object_name(hex: HexData, center: Vector2) -> void:
	var lines = _broken_into_lines(hex.label_raw.get_slice(" (", 0), 15)
	for i in range(lines.size()):
		var y = 29.0 - 8.5 * (lines.size() - 1 - i)
		_draw_text(LABEL_FONT, lines[i], center + Vector2(0, y), 8, Palette.CREAM, 3)


## Breaks after spaces and after hyphens ("Lubiatów-Międzychód-Grotów").
static func _broken_into_lines(text: String, max_length: int) -> Array[String]:
	var lines: Array[String] = [""]
	for word in text.replace("-", "- ").split(" "):
		var gap = "" if lines[-1] == "" or lines[-1].ends_with("-") else " "
		if lines[-1] != "" and (lines[-1] + gap + word).length() > max_length:
			lines.append(word)
		else:
			lines[-1] += gap + word
	return lines


## Where to write the names of the regions: in the middle of the part the
## viewing player has explored, so a label never tells how far a region reaches
## under the clouds. Called by HexMapView whenever the map changes.
func update_regions() -> void:
	var explored = {}
	for hex: HexData in MapData.hexes.values():
		var name = MapData.macroregion_of(hex)
		if name != "" and hex.get_fog_state(map_view.viewing_player_id) != HexData.FogState.UNEXPLORED:
			if not explored.has(name):
				explored[name] = []
			explored[name].append(map_view.center_of(hex.hex_id))
	_regions.clear()
	for name in explored:
		var centers: Array = explored[name]
		if centers.size() < REGION_MIN_HEXES:
			continue
		var middle = Vector2.ZERO
		for center in centers:
			middle += center / centers.size()
		var nearest: Vector2 = centers[0]
		for center in centers:
			if center.distance_squared_to(middle) < nearest.distance_squared_to(middle):
				nearest = center
		_regions.append({
			"lines": _broken_into_lines(name, 15), "center": nearest.lerp(middle, 0.5), "size": centers.size()
		})
	_regions.sort_custom(func(a, b): return a["size"] > b["size"])


## The same size on the screen at every zoom. Where two names would overlap,
## only the larger region keeps its label; zooming in makes room for the rest.
func _draw_region_names(zoom: float) -> void:
	var alpha = 1.0 - smoothstep(REGION_FULL_ZOOM, REGION_ZOOM, zoom)
	if alpha <= 0.0:
		return
	var font_size = int(round(REGION_FONT_SIZE / zoom))
	var line_height = font_size * 1.05
	var taken: Array[Rect2] = []
	for hex_id in map_view.city_hex_ids():
		var plate = map_view.center_of(hex_id)
		taken.append(Rect2(plate - Vector2(50, 34), Vector2(100, 96)))
	for region in _regions:
		var lines: Array[String] = region["lines"]
		var extent = Vector2(0, line_height * lines.size())
		for line in lines:
			extent.x = maxf(extent.x, REGION_FONT.get_string_size(line, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x)
		var rect = Rect2(region["center"] - extent / 2.0, extent)
		if taken.any(func(other): return other.intersects(rect)):
			continue
		taken.append(rect.grow(font_size * 0.25))
		for i in range(lines.size()):
			var baseline = Vector2(region["center"].x, rect.position.y + line_height * (i + 0.8))
			_draw_text(REGION_FONT, lines[i], baseline, font_size, Color(1.0, 0.95, 0.80, alpha), 3)


## Centered text rendered at 4x size and scaled back down, so it stays sharp
## when the camera zooms in (map units are smaller than screen pixels then).
func _draw_text(font: Font, text: String, baseline: Vector2, font_size: int, color: Color, outline: int) -> void:
	var k = 4
	var width = font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size * k).x / k
	draw_set_transform(baseline - Vector2(width / 2.0, 0), 0.0, Vector2.ONE / k)
	if outline > 0:
		draw_string_outline(
			font, Vector2.ZERO, text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size * k, outline * k,
			Color(0.10, 0.06, 0.03, 0.8 * color.a)
		)
	draw_string(font, Vector2.ZERO, text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size * k, color)
	draw_set_transform(Vector2.ZERO)


## Two small round markers: which strategic resource a hex yields, and (only
## on your own land) that something can be repaired (wrench) or built (hammer) there - gold when
## the player can pay for it right now, grey otherwise.
func _draw_badges(hex: HexData, center: Vector2) -> void:
	if hex.building == null:
		return
	var resource = hex.building.produced_resource
	if resource != HexData.ResourceType.FOOD and resource != HexData.ResourceType.NONE:
		var pos = center + Vector2(26, -12)
		draw_circle(pos, 10.5, Color(0.10, 0.06, 0.03, 0.75))
		draw_circle(pos, 9.0, Palette.TAN_2)
		draw_texture_rect(GameIcons.resource(resource), Rect2(pos - Vector2(7, 7), Vector2(14, 14)), false)
	if hex.building_damaged and hex.owner_id == map_view.viewing_player_id:
		var pos = center + Vector2(-26, 6)
		draw_circle(pos, 6.8, Color(0.10, 0.06, 0.03, 0.8))
		var player = GameManager.get_player(map_view.viewing_player_id)
		var affordable = player != null and player.can_afford(hex.building.required_resources, hex.building.required_money)
		draw_circle(pos, 5.8, Palette.GOLD if affordable else UNAFFORDABLE_COLOR)
		draw_texture_rect(ICON_HAMMER if hex.is_unbuilt() else ICON_WRENCH, Rect2(pos - Vector2(4, 4), Vector2(8, 8)), false, Palette.TAN_INK)


func _draw_flames(hex_id: String, center: Vector2) -> void:
	var rng = RandomNumberGenerator.new()
	rng.seed = hash(hex_id)
	draw_circle(center, 26.0 + 2.0 * sin(_time * 7.0), Color(1.0, 0.45, 0.1, 0.16))
	for i in range(FLAMES_PER_HEX):
		var base = center + Vector2(rng.randf_range(-26, 26), rng.randf_range(-14, 16))
		var speed = rng.randf_range(0.7, 1.2)
		var phase = rng.randf()
		var life = fposmod(_time * speed + phase, 1.0)
		var sway = sin(_time * 5.0 + phase * TAU) * 2.0 * life
		# Smoke first (further up, fading), then the flame itself.
		var smoke = fposmod(life + 0.45, 1.0)
		draw_circle(
			base + Vector2(smoke * 14.0 + sway, -14.0 - smoke * 34.0), 3.0 + smoke * 7.0,
			Color(0.16, 0.13, 0.12, 0.34 * (1.0 - smoke))
		)
		_draw_flame(base + Vector2(sway, -life * 9.0), (1.0 - life * 0.75) * 7.5, Color(0.95, 0.33, 0.08, 0.95 - life * 0.6))
		_draw_flame(base + Vector2(sway, -life * 7.0), (1.0 - life * 0.75) * 4.2, Color(1.0, 0.82, 0.25, 0.95 - life * 0.6))


func _draw_flame(pos: Vector2, radius: float, color: Color) -> void:
	draw_circle(pos, radius, color)
	draw_colored_polygon(PackedVector2Array([
		pos + Vector2(-radius * 0.92, -radius * 0.4), pos + Vector2(0, -radius * 2.5), pos + Vector2(radius * 0.92, -radius * 0.4)
	]), color)


## Draws a route as marching dashes with a flag on the destination (the
## first list element is always the unit's current hex). The preview and the
## in-progress route are drawn separately (see _draw()), so both can be
## visible at once when the player is previewing a different route than the
## one currently executing.
func _draw_route(route_hex_ids: Array[String], color: Color) -> void:
	if route_hex_ids.size() < 2:
		return

	var points = PackedVector2Array()
	for hex_id in route_hex_ids:
		points.append(map_view.center_of(hex_id))

	draw_polyline(points, ROUTE_SHADOW, 7.0, true)
	var offset = fposmod(_time * ROUTE_SPEED, ROUTE_DASH + ROUTE_GAP)
	var travelled = offset - (ROUTE_DASH + ROUTE_GAP)
	for i in range(points.size() - 1):
		var from = points[i]
		var to = points[i + 1]
		var length = from.distance_to(to)
		var d = travelled
		while d < length:
			var a = clampf(d, 0.0, length)
			var b = clampf(d + ROUTE_DASH, 0.0, length)
			if b > a:
				draw_line(from.lerp(to, a / length), from.lerp(to, b / length), color, 4.0, true)
			d += ROUTE_DASH + ROUTE_GAP
		travelled = d - length - (ROUTE_DASH + ROUTE_GAP) if d - length < ROUTE_GAP + ROUTE_DASH else d - length

	for i in range(1, points.size() - 1):
		draw_circle(points[i], 5.0, ROUTE_SHADOW)
		draw_circle(points[i], 3.6, color)
	_draw_flag(points[-1], color)


func _draw_flag(pos: Vector2, color: Color) -> void:
	var top = pos + Vector2(0, -30.0)
	draw_circle(pos, 6.5, ROUTE_SHADOW)
	draw_circle(pos, 4.5, color)
	draw_line(pos, top, Color(0.16, 0.09, 0.05), 4.0, true)
	draw_line(pos, top, Palette.CREAM, 2.0, true)
	var wave = sin(_time * 5.0) * 1.8
	var cloth = PackedVector2Array([
		top, top + Vector2(10, 1.5 + wave), top + Vector2(20, 1.0 - wave),
		top + Vector2(16, 6.5 - wave * 0.5), top + Vector2(20, 12.0 - wave), top + Vector2(10, 12.5 + wave), top + Vector2(0, 11.5)
	])
	draw_colored_polygon(cloth, color)
	cloth.append(cloth[0])
	draw_polyline(cloth, Color(0.16, 0.09, 0.05, 0.9), 1.4, true)


## City name plates scale against the zoom (within limits), so they stay
## readable on the zoomed-out map where they matter most.
func _draw_city_names(zoom: float) -> void:
	var k = clampf(1.0 / zoom, 0.75, 1.7)
	for hex: HexData in MapData.hexes.values():
		var city = map_view.city_name_of(hex.hex_id)
		if city == "" or hex.get_fog_state(map_view.viewing_player_id) == HexData.FogState.UNEXPLORED:
			continue
		var owner = GameManager.get_player(hex.owner_id)
		var color = owner.color if owner != null else Palette.WOOD_MID
		var font_size = int(round(14.0 * k))
		var width = CITY_FONT.get_string_size(city, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x + 18.0 * k
		var height = 20.0 * k
		var rect = Rect2(map_view.center_of(hex.hex_id) + Vector2(-width / 2.0, 33.0), Vector2(width, height))
		_draw_plate(rect.grow(1.8 * k), Color(0.12, 0.07, 0.04, 0.92))
		_draw_plate(rect, color.darkened(0.18))
		_draw_text(CITY_FONT, city, Vector2(rect.get_center().x, rect.position.y + height * 0.74), font_size, Palette.CREAM, 0)


## Name plate with pointed ends - a flattened hexagon.
func _draw_plate(rect: Rect2, color: Color) -> void:
	var tip = rect.size.y * 0.42
	var mid = rect.position.y + rect.size.y / 2.0
	draw_colored_polygon(PackedVector2Array([
		Vector2(rect.position.x - tip, mid), rect.position, Vector2(rect.end.x, rect.position.y),
		Vector2(rect.end.x + tip, mid), rect.end, Vector2(rect.position.x, rect.end.y)
	]), color)
