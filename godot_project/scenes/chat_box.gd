class_name ChatBox
extends VBoxContainer
## Czat gry online: rozmowa, rząd szybkich emotek i pole do pisania. Ten sam w
## poczekalni (scenes/online_lobby.tscn) i na mapie (scenes/game_chat.gd).
## Wiadomości rozsyła i pamięta autoloads/online_manager.gd.

## Numer na tej liście jest wysyłany do innych graczy, więc zmiana kolejności
## wymaga podbicia OnlineManager.GAME_VERSION.
const EMOTES = [
	{"name": "Super!", "icon": preload("res://assets/icons/emotes/like.svg")},
	{"name": "Uśmiech", "icon": preload("res://assets/icons/emotes/happy.svg")},
	{"name": "Śmiech", "icon": preload("res://assets/icons/emotes/laugh.svg")},
	{"name": "Zdziwienie", "icon": preload("res://assets/icons/emotes/wow.svg")},
	{"name": "Smutek", "icon": preload("res://assets/icons/emotes/sad.svg")},
	{"name": "Złość", "icon": preload("res://assets/icons/emotes/angry.svg")},
	{"name": "Zgoda między nami", "icon": preload("res://assets/icons/emotes/pact.svg")},
	{"name": "To oznacza wojnę!", "icon": preload("res://assets/icons/emotes/war.svg")},
]
const SEND_ICON = preload("res://assets/icons/ui/send.svg")
const BODY_FONT = preload("res://theme/font_body.tres")
const NAME_FONT = preload("res://theme/font_bold.tres")
const FONT_SIZE = 15
const EMOTE_SIZE = 31.0
const EMOTE_SIZE_IN_TEXT = 24

var input: LineEdit
var _log: RichTextLabel


func _ready() -> void:
	add_theme_constant_override("separation", 8)

	var inset = PanelContainer.new()
	inset.theme_type_variation = &"Inset"
	inset.size_flags_vertical = Control.SIZE_EXPAND_FILL
	add_child(inset)
	_log = make_text()
	_log.scroll_active = true
	_log.scroll_following = true
	_log.mouse_filter = Control.MOUSE_FILTER_STOP
	inset.add_child(_log)

	var emotes = HBoxContainer.new()
	add_child(emotes)
	for i in range(EMOTES.size()):
		emotes.add_child(_make_emote_button(i))

	var row = HBoxContainer.new()
	add_child(row)
	input = LineEdit.new()
	input.max_length = OnlineManager.MESSAGE_MAX_LENGTH
	input.placeholder_text = "Napisz do wszystkich"
	input.add_theme_font_size_override("font_size", FONT_SIZE)
	input.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	input.text_submitted.connect(func(_text): _send_text())
	row.add_child(input)
	var send_button = Button.new()
	send_button.theme_type_variation = &"IconButton"
	send_button.icon = SEND_ICON
	send_button.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
	send_button.tooltip_text = "Wyślij"
	send_button.focus_mode = Control.FOCUS_NONE
	send_button.custom_minimum_size = Vector2(44, 0)
	send_button.pressed.connect(_send_text)
	row.add_child(send_button)

	for message in OnlineManager.chat_log:
		_show_message(message)
	OnlineManager.message_received.connect(_show_message)


func _make_emote_button(index: int) -> TextureButton:
	var button = TextureButton.new()
	button.texture_normal = EMOTES[index]["icon"]
	button.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	button.ignore_texture_size = true
	button.stretch_mode = TextureButton.STRETCH_KEEP_ASPECT_CENTERED
	button.custom_minimum_size = Vector2(EMOTE_SIZE, EMOTE_SIZE)
	button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	button.focus_mode = Control.FOCUS_NONE
	button.tooltip_text = EMOTES[index]["name"]
	button.mouse_entered.connect(func(): button.modulate = Color(1.18, 1.18, 1.18))
	button.mouse_exited.connect(func(): button.modulate = Color.WHITE)
	button.pressed.connect(_say.bind("", index))
	return button


func _send_text() -> void:
	# Za szybko? Tekst zostaje w polu, wystarczy nacisnąć jeszcze raz.
	if input.text.strip_edges() == "" or _say(input.text):
		input.clear()


func _say(text: String, emote: int = -1) -> bool:
	if OnlineManager.say(text, emote):
		return true
	AudioManager.play("error")
	return false


func _show_message(message: Dictionary) -> void:
	if _log.get_parsed_text() != "" or _log.get_line_count() > 1:
		_log.newline()
	write(_log, message)


## --- Wygląd wiadomości (także w dymkach na mapie) -------------------------------

static func make_text() -> RichTextLabel:
	var label = RichTextLabel.new()
	label.scroll_active = false
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	label.add_theme_font_override("normal_font", BODY_FONT)
	label.add_theme_font_size_override("normal_font_size", FONT_SIZE)
	label.add_theme_color_override("default_color", Palette.CREAM)
	return label


## Dopisuje "Nick: treść". Bez BBCode, bo cudzy tekst mógłby nim coś namieszać.
static func write(label: RichTextLabel, message: Dictionary) -> void:
	label.push_color(color_of(message["player_id"]))
	label.push_font(NAME_FONT)
	label.add_text(message["nick"] + ": ")
	label.pop()
	label.pop()
	if message["emote"] >= 0:
		label.add_image(EMOTES[message["emote"]]["icon"], EMOTE_SIZE_IN_TEXT, EMOTE_SIZE_IN_TEXT)
	else:
		label.add_text(message["text"])


## Kolor pionka gracza, rozjaśniony na tyle, żeby był czytelny na ciemnym tle.
static func color_of(player_id: int) -> Color:
	for setup in PlayerSetup.LIST:
		if setup["id"] == player_id:
			return setup["color"].lerp(Color.WHITE, 0.42)
	return Palette.CREAM_DIM
