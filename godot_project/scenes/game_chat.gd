class_name GameChat
extends Control
## Czat na mapie (tylko w grze online): przycisk w lewym górnym rogu, który
## otwiera okienko z rozmową, a gdy jest zamknięte - dymki z nowymi
## wiadomościami, które same znikają. Enter otwiera czat i od razu pozwala
## pisać, Esc zamyka. Emotka pokazuje się też nad miastem tego, kto ją wysłał.

const CHAT_ICON = preload("res://assets/icons/ui/chat.svg")
const CLOSE_ICON = preload("res://assets/icons/ui/close.svg")
const CORNER = Vector2(14, 78)
const PANEL_SIZE = Vector2(322, 372)
const TOAST_WIDTH = 300.0
const TOAST_SEC = 7.0
const MAX_TOASTS = 4

var chat_box: ChatBox
var _map  # GameMapController (scena główna nie ma class_name)
var _open_button: Button
var _badge: PanelContainer
var _badge_label: Label
var _panel: PanelContainer
var _toasts: VBoxContainer
var _unread = 0


func _init(map_controller) -> void:
	_map = map_controller


func _ready() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_build_button()
	_build_panel()
	_toasts = VBoxContainer.new()
	_toasts.position = CORNER + Vector2(0, 54)
	_toasts.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_toasts)
	OnlineManager.message_received.connect(_on_message_received)


func _build_button() -> void:
	_open_button = Button.new()
	_open_button.position = CORNER
	_open_button.custom_minimum_size = Vector2(54, 46)
	_open_button.theme_type_variation = &"IconButton"
	_open_button.icon = CHAT_ICON
	_open_button.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_open_button.focus_mode = Control.FOCUS_NONE
	_open_button.tooltip_text = "Czat (Enter)"
	_open_button.pressed.connect(open)
	add_child(_open_button)

	_badge = PanelContainer.new()
	_badge.theme_type_variation = &"Badge"
	_badge.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_badge.position = Vector2(38, -7)
	_badge.visible = false
	_open_button.add_child(_badge)
	_badge_label = Label.new()
	_badge_label.theme_type_variation = &"Value"
	_badge_label.add_theme_font_size_override("font_size", 12)
	_badge.add_child(_badge_label)


func _build_panel() -> void:
	_panel = PanelContainer.new()
	_panel.theme_type_variation = &"DarkPanel"
	_panel.position = CORNER
	_panel.size = PANEL_SIZE
	_panel.visible = false
	add_child(_panel)
	var box = VBoxContainer.new()
	box.add_theme_constant_override("separation", 6)
	_panel.add_child(box)

	var head = HBoxContainer.new()
	box.add_child(head)
	head.add_child(GameIcons.rect(CHAT_ICON, 22, Palette.GOLD_BRIGHT))
	var title = Label.new()
	title.text = "Czat"
	title.theme_type_variation = &"SubHeading"
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.add_child(title)
	var close_button = Button.new()
	close_button.theme_type_variation = &"RoundRed"
	close_button.icon = CLOSE_ICON
	close_button.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
	close_button.custom_minimum_size = Vector2(38, 40)
	close_button.focus_mode = Control.FOCUS_NONE
	close_button.tooltip_text = "Zamknij czat (Esc)"
	close_button.pressed.connect(close)
	head.add_child(close_button)

	chat_box = ChatBox.new()
	chat_box.size_flags_vertical = Control.SIZE_EXPAND_FILL
	box.add_child(chat_box)


func open() -> void:
	if not _panel.visible:
		_panel.visible = true
		PanelMotion.pop_in(_panel)
	_open_button.visible = false
	_unread = 0
	_badge.visible = false
	for toast in _toasts.get_children():
		toast.queue_free()
	chat_box.input.grab_focus()


func close() -> void:
	chat_box.input.release_focus()
	_panel.visible = false
	_open_button.visible = true


## Przed przyciskami, bo ostatnio kliknięty (np. "Zakończ rundę") ma jeszcze
## fokus i to jego nacisnąłby Enter.
func _input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo:
		if event.keycode in [KEY_ENTER, KEY_KP_ENTER] and not _is_busy():
			open()
			get_viewport().set_input_as_handled()
		elif event.keycode == KEY_ESCAPE and _panel.visible:
			close()
			get_viewport().set_input_as_handled()


## Ktoś już pisze albo na mapie leży duże okno (rynek, drzewko...), które
## zasłoniłoby czat.
func _is_busy() -> bool:
	var windows = [_map.notifications_panel, _map.skill_tree_panel, _map.market_panel, _map.diplomacy_panel, _map.settings_panel]
	return get_viewport().gui_get_focus_owner() is LineEdit or windows.any(func(window): return window.visible)


func _on_message_received(message: Dictionary) -> void:
	var is_own = message["player_id"] == GameSetup.own_player_id
	if not is_own:
		AudioManager.play("message")
	if message["emote"] >= 0:
		_show_over_city(message)
	if _panel.visible:
		return
	if not is_own:
		_unread += 1
		_badge.visible = true
		_badge_label.text = str(_unread) if _unread <= 9 else "9+"
	_show_toast(message)


func _show_toast(message: Dictionary) -> void:
	var toast = PanelContainer.new()
	toast.theme_type_variation = &"Tag"
	toast.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var label = ChatBox.make_text()
	label.fit_content = true
	label.custom_minimum_size.x = TOAST_WIDTH - 28.0
	toast.add_child(label)
	ChatBox.write(label, message)
	_toasts.add_child(toast)
	if _toasts.get_child_count() > MAX_TOASTS:
		_toasts.get_child(0).free()
	var tween = toast.create_tween()
	tween.tween_interval(TOAST_SEC)
	tween.tween_property(toast, "modulate:a", 0.0, 0.6)
	tween.tween_callback(toast.queue_free)


## Tylko nad miastem, które ten gracz już odkrył - inaczej emotka zdradzałaby,
## gdzie pod mgłą kto mieszka.
func _show_over_city(message: Dictionary) -> void:
	var player = GameManager.get_player(message["player_id"])
	if player == null:
		return
	for hex_id in _map.hex_map_view.city_hex_ids():
		var hex = MapData.get_hex(hex_id)
		if (
			hex.is_capital and hex.owner_id == player.player_id
			and hex.get_fog_state(GameSetup.own_player_id) != HexData.FogState.UNEXPLORED
		):
			_map.add_child(EmoteBubble.new(ChatBox.EMOTES[message["emote"]]["icon"], _map.hex_map_view.center_of(hex_id)))
