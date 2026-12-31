class_name Tutorial
extends CanvasLayer
## Samouczek pierwszej rundy: kilka dymków, które kolejno pokazują palcem, co
## zrobić (ludzik -> trasa -> aneksja -> budowa -> naprawa -> ... -> koniec rundy).
##
## Niczego nie blokuje - pod dymkiem gra się normalnie. Krok z warunkiem
## (`done`) przechodzi dalej sam, gdy gracz wykona zadanie; każdy krok da się
## też pominąć przyciskiem "Dalej". Dymek chowa się, dopóki otwarte jest
## któreś okno, żeby go nie zasłaniać.
##
## Tworzony przez game_map_controller.gd w pierwszej rundzie nowej gry (raz -
## zapamiętane w UserSettings) albo na życzenie z okna "Ustawienia".

const SEEN_KEY = "tutorial_seen"
const BUBBLE_WIDTH = 330.0
const POINTER = 16.0
const GAP = 12.0
const SCREEN_MARGIN = 14.0

var _map  # GameMapController (scena główna nie ma class_name)
var _steps: Array[Dictionary] = []
var _index = -1
var _skipped = 0  # kroki pominięte, bo akurat nie ma czego pokazać (np. brak własnego lasu)
var _time = 0.0
var _target = Rect2()

var _canvas: Control  # rysuje obwódkę celu i dzióbek dymka
var _bubble: PanelContainer
var _title: Label
var _text: Label
var _counter: Label
var _next_button: Button


func _init(map_controller) -> void:
	_map = map_controller
	layer = 6


func _ready() -> void:
	_build_ui()
	_steps = _make_steps()
	_go_to(0)


## Kroki: tytuł, treść, `target` (prostokąt na ekranie), opcjonalnie `done`
## (warunek przejścia dalej) i `when` (warunek pokazania kroku w ogóle).
func _make_steps() -> Array[Dictionary]:
	var start_hex_id = _own_unit().current_hex_id
	var start_owned = _own_hex_count()
	return [
		{
			"title": "To Twój ludzik",
			"text": "Chodzi po mapie i zajmuje dla Ciebie pola. Kliknij go, żeby go wybrać.",
			"target": func(): return _node_rect(_own_unit(), 26.0),
			"done": func(): return _map.selected_unit != null,
		},
		{
			"title": "Dokąd idziemy?",
			"text": "Kliknij pole tuż obok miasta. Las da drewno, pole uprawne żywność, a park narodowy prestiż.",
			"target": func(): return _node_rect(_own_unit(), 95.0),
			"done": func(): return not _map.preview_route.is_empty() or _own_unit().current_hex_id != start_hex_id,
		},
		{
			"title": "Potwierdź trasę",
			"text": "Ludzik ma co rundę kilka punktów ruchu (żółte heksy na karcie). Daleka trasa zajmie po prostu kilka rund.",
			"target": func(): return _control_rect(_map.unit_card_confirm_button),
			"when": func(): return _own_unit().current_hex_id == start_hex_id,
			"done": func(): return _own_unit().current_hex_id != start_hex_id and not _own_unit().is_moving,
		},
		{
			"title": "Zajmij to pole",
			"text": "Kliknij \"Zaanektuj\". Pole musi stykać się z Twoim terenem. Z włączonym \"Anektuj napotkane pola\" ludzik zajmie po drodze wszystko sam.",
			"target": func(): return _control_rect(_map.route_annex_button),
			"done": func(): return _own_hex_count() > start_owned,
		},
		{
			"title": "Zbuduj gospodarstwo",
			"text": "Na polach uprawnych możesz postawić gospodarstwo. Kosztuje pieniądze i drewno, ale potem co rundę daje żywność. Wybierz swoje pole i kliknij \"Zbuduj gospodarstwo\".",
			"target": func(): return _field_action_rect(_map.repair_button, func(hex): return hex.is_unbuilt()),
			"when": func(): return _owns(func(hex): return hex.is_unbuilt()),
			"done": func(): return _owns(func(hex): return hex.building != null and hex.building.is_farm() and not hex.building_damaged),
		},
		{
			"title": "Napraw budynek",
			"text": "Kopalnie, porty i zakłady stoją na mapie zniszczone. Po naprawie kopalnia co rundę daje surowce. Wybierz swoje pole i kliknij \"Napraw budynek\".",
			"target": func(): return _field_action_rect(_map.repair_button, func(hex): return hex.is_ruined()),
			"when": func(): return _owns(func(hex): return hex.is_ruined()),
			"done": func(): return not _owns(func(hex): return hex.is_ruined()),
		},
		{
			"title": "Zetnij trochę drzew",
			"text": "Wybierz swój las i ustaw suwakiem, ile wyciąć. Zostaw co najmniej 60% drzew, bo za większą wycinkę tracisz prestiż.",
			"target": func(): return _field_action_rect(_map.harvest_block, func(hex): return hex.is_forest()),
			"when": func(): return _owns(func(hex): return hex.is_forest()),
		},
		{
			"title": "Surowce i rynek",
			"text": "Tu widzisz zapasy, a na zielono przychód na koniec rundy. Kliknij surowiec, żeby go kupić albo sprzedać.",
			"target": func(): return _control_rect(_map.resource_rows[HexData.ResourceType.WOOD]).merge(
				_control_rect(_map.resource_rows[HexData.ResourceType.OIL])
			),
		},
		{
			"title": "Na co to wydać?",
			"text": "Zabytki miasta dają prestiż. Złoty przycisk nad nimi otwiera drzewko umiejętności: drugi ludzik, dalsze trasy, tańsza aneksja.",
			"target": func(): return _control_rect(_map.skill_tree_button),
		},
		{
			"title": "Zakończ rundę" if not _is_guest() else "Koniec rundy",
			"text": "Gdy skończą się punkty ruchu, poczekaj na następną rundę - zmienia ją host. Budynki dadzą wtedy surowce, a ludzik odpocznie. Powodzenia!" if _is_guest() else "Gdy skończą się punkty ruchu, zakończ rundę. Pozostali zrobią swoje ruchy, budynki dadzą surowce, a ludzik odpocznie. Powodzenia!",
			"target": func(): return _control_rect(_map.online_status if _is_guest() else _map.end_round_button),
			"done": func(): return TurnManager.round_number > 1,
			"last": true,
		},
	]


func _process(delta: float) -> void:
	_time += delta
	var step = _steps[_index]
	if step.has("done") and step["done"].call():
		_go_to(_index + 1)
		return

	_target = step["target"].call()
	_bubble.visible = not _is_window_open()
	_canvas.visible = _bubble.visible
	_place_bubble()
	_canvas.queue_redraw()


func _go_to(index: int) -> void:
	while index < _steps.size() and _steps[index].has("when") and not _steps[index]["when"].call():
		index += 1
		_skipped += 1
	if index >= _steps.size():
		_finish()
		return
	_index = index
	var step = _steps[index]
	_title.text = step["title"]
	_text.text = step["text"]
	_counter.text = "%d / %d" % [index + 1 - _skipped, _steps.size() - _skipped]
	_next_button.text = "Gotowe" if step.get("last", false) else "Dalej"
	PanelMotion.pop_in(_bubble)


func _finish() -> void:
	UserSettings.write(SEEN_KEY, true)
	set_process(false)
	queue_free()


## Gra online, w której rundę zmienia ktoś inny.
func _is_guest() -> bool:
	return OnlineManager.is_online() and not OnlineManager.is_in_charge()


## --- Co wskazujemy ----------------------------------------------------------

func _own_unit() -> Unit:
	return _map.player_units[_map.active_player.player_id][0]


func _own_hex_count() -> int:
	return MapData.hexes.values().filter(func(hex): return hex.owner_id == _map.active_player.player_id).size()


func _owns(condition: Callable) -> bool:
	return MapData.hexes.values().any(
		func(hex): return hex.owner_id == _map.active_player.player_id and condition.call(hex)
	)


## Kwadrat ekranu wokół węzła mapy; `radius` w jednostkach mapy.
## Przycisk działa na wybranym polu, więc dopóki go nie widać, dymek pokazuje
## pole gracza, które trzeba kliknąć.
func _field_action_rect(control: Control, condition: Callable) -> Rect2:
	var selected = MapData.get_hex(_map.selected_hex_id)
	if selected != null and selected.owner_id == _map.active_player.player_id and condition.call(selected):
		return _control_rect(control)
	for hex: HexData in MapData.hexes.values():
		if hex.owner_id == _map.active_player.player_id and condition.call(hex):
			var place = _map.hex_map_view.get_global_transform_with_canvas().translated_local(_map.hex_map_view.center_of(hex.hex_id))
			return _rect_around(place, 40.0)
	return Rect2()


func _node_rect(node: Node2D, radius: float) -> Rect2:
	return _rect_around(node.get_global_transform_with_canvas(), radius)


func _rect_around(transform_to_screen: Transform2D, radius: float) -> Rect2:
	var half = Vector2.ONE * radius * transform_to_screen.get_scale().x
	return Rect2(transform_to_screen.origin - half, half * 2.0)


## Pusty prostokąt, gdy kontrolka jest akurat ukryta (np. zamknięta karta).
func _control_rect(control: Control) -> Rect2:
	return control.get_global_rect().grow(5.0) if control.is_visible_in_tree() else Rect2()


func _is_window_open() -> bool:
	for window in [
		_map.notifications_panel, _map.skill_tree_panel, _map.market_panel, _map.diplomacy_panel, _map.settings_panel,
	]:
		if window.visible:
			return true
	return false


## --- Wygląd -----------------------------------------------------------------

func _build_ui() -> void:
	_canvas = Control.new()
	_canvas.set_anchors_preset(Control.PRESET_FULL_RECT)
	_canvas.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_canvas.draw.connect(_draw_pointer)
	add_child(_canvas)

	_bubble = PanelContainer.new()
	_bubble.theme = preload("res://theme/ui_theme.tres")
	_bubble.theme_type_variation = &"PaperPanel"
	add_child(_bubble)
	var box = VBoxContainer.new()
	box.custom_minimum_size.x = BUBBLE_WIDTH - 44.0
	box.add_theme_constant_override("separation", 8)
	_bubble.add_child(box)

	var head = HBoxContainer.new()
	box.add_child(head)
	_title = _make_label(&"PaperHeading")
	_title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.add_child(_title)
	_counter = _make_label(&"PaperText")
	head.add_child(_counter)

	_text = _make_label(&"PaperText")
	_text.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_text.add_theme_font_size_override("font_size", 16)
	box.add_child(_text)

	var buttons = HBoxContainer.new()
	buttons.add_theme_constant_override("separation", 8)
	box.add_child(buttons)
	var skip_button = Button.new()
	skip_button.text = "Pomiń samouczek"
	skip_button.theme_type_variation = &"PaperButton"
	skip_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	skip_button.pressed.connect(_finish)
	buttons.add_child(skip_button)
	_next_button = Button.new()
	_next_button.theme_type_variation = &"GreenButton"
	_next_button.custom_minimum_size.x = 96.0
	_next_button.pressed.connect(func(): _go_to(_index + 1))
	buttons.add_child(_next_button)


func _make_label(variation: StringName) -> Label:
	var label = Label.new()
	label.theme_type_variation = variation
	return label


## Dymek staje po tej stronie celu, po której jest najwięcej miejsca. Bez
## widocznego celu ląduje na środku u góry mapy.
func _place_bubble() -> void:
	# Co klatkę, bo wysokość zawiniętego tekstu jest znana dopiero po ułożeniu.
	_bubble.size = _bubble.get_combined_minimum_size()
	var screen = _canvas.size
	var size = _bubble.size
	if not _target.has_area():
		_bubble.position = Vector2((screen.x - 296.0 - size.x) / 2.0, 130.0)
		return

	var gap = POINTER + GAP
	var center = _target.get_center()
	var spots = [
		[screen.x - _target.end.x - size.x, Vector2(_target.end.x + gap, center.y - size.y / 2.0)],
		[_target.position.x - size.x, Vector2(_target.position.x - gap - size.x, center.y - size.y / 2.0)],
		[screen.y - _target.end.y - size.y, Vector2(center.x - size.x / 2.0, _target.end.y + gap)],
		[_target.position.y - size.y, Vector2(center.x - size.x / 2.0, _target.position.y - gap - size.y)],
	]
	var best = spots[0]
	for spot in spots:
		if spot[0] > best[0]:
			best = spot
	_bubble.position = Vector2(
		clampf(best[1].x, SCREEN_MARGIN, maxf(SCREEN_MARGIN, screen.x - size.x - SCREEN_MARGIN)),
		clampf(best[1].y, SCREEN_MARGIN, maxf(SCREEN_MARGIN, screen.y - size.y - SCREEN_MARGIN))
	)


func _draw_pointer() -> void:
	if not _target.has_area():
		return
	var pulse = 0.5 + 0.5 * sin(_time * 4.0)
	var ring = StyleBoxFlat.new()
	ring.draw_center = false
	ring.set_border_width_all(4)
	ring.set_corner_radius_all(int(minf(_target.size.x, _target.size.y) / 2.0) if absf(_target.size.x - _target.size.y) < 1.0 else 12)
	ring.border_color = Color(Palette.GOLD_BRIGHT, 0.55 + 0.45 * pulse)
	_canvas.draw_style_box(ring, _target.grow(3.0 * pulse))

	# Dzióbek od krawędzi dymka w stronę celu.
	var bubble = Rect2(_bubble.position, _bubble.size)
	var center = _target.get_center()
	var base = center.clamp(bubble.position + Vector2.ONE * 26.0, bubble.end - Vector2.ONE * 26.0)
	var direction = Vector2.ZERO
	if _target.position.x >= bubble.end.x:
		base.x = bubble.end.x
		direction = Vector2.RIGHT
	elif _target.end.x <= bubble.position.x:
		base.x = bubble.position.x
		direction = Vector2.LEFT
	elif _target.position.y >= bubble.end.y:
		base.y = bubble.end.y
		direction = Vector2.DOWN
	elif _target.end.y <= bubble.position.y:
		base.y = bubble.position.y
		direction = Vector2.UP
	else:
		return
	var side = direction.orthogonal() * 13.0
	var inside = base - direction * 6.0
	var points = PackedVector2Array([inside + side, base + direction * POINTER, inside - side])
	_canvas.draw_colored_polygon(points, Palette.GOLD_BRIGHT)
	_canvas.draw_polyline(PackedVector2Array([points[0], points[1], points[2]]), Palette.BORDER, 2.5, true)
