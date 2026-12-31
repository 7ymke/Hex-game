class_name DiplomacyPanel
extends CanvasLayer
## Panel Dyplomacji - "Pakt o nieagresji", DWUETAPOWY (update na życzenie:
## "pakt o nieagresji powinien polegać na tym że - 1 gracz wysyła prośbę a
## drugi akceptuje, dopiero wtedy można stracić [prestiż]"). Otwierany
## przyciskiem w pasku bocznym (`DiplomacyButton`, obok Informacji/Drzewka
## Umiejętności).
##
## Lista POZOSTAŁYCH graczy (bez aktualnie aktywnego, `_viewing_player_id`) -
## każdy wiersz pokazuje relację z `DiplomacyManager.get_relationship()` i
## odpowiednie przyciski:
## - **brak paktu** → "Zaproponuj pakt" (wysyła prośbę, NIE zawiera paktu).
## - **wysłałeś prośbę, czekasz** → "Anuluj prośbę".
## - **dostałeś prośbę** → "Akceptuj" (DOPIERO TERAZ pakt zaczyna
##   obowiązywać) / "Odrzuć".
## - **aktywny pakt** → "Zerwij pakt" (kara prestiżowa naliczana przez
##   `DiplomacyManager.break_pact()`, nie tutaj).
##
## Ten sam wzorzec co NotificationsPanel/SkillTreePanel/MarketPanel:
## samodzielny CanvasLayer pod korzeniem sceny, z wyśrodkowanym `Background`.

signal closed

## Kliknięty przycisk: "propose_pact" / "accept_pact" / "cancel_pact" /
## "break_pact" i gracz, którego dotyczy. Wykonuje to
## game_map_controller._request(), który potem odświeża też pasek górny
## (zerwanie paktu kosztuje prestiż).
signal pact_action_requested(action: String, other_player_id: int)

## Tylko host gry na serwerze: oddaj miasto nieobecnego gracza komputerowi.
signal release_requested(player_id: int)

@onready var background: PanelContainer = $Background
@onready var close_button: Button = $Background/VBox/HeaderRow/CloseButton
@onready var player_list: VBoxContainer = $Background/VBox/ScrollContainer/PlayerList

var _viewing_player_id: int = -1


func _ready() -> void:
	visible = false
	PanelMotion.press_with_escape(close_button)
	close_button.pressed.connect(_on_close_pressed)


func open_for_player(player_id: int) -> void:
	_viewing_player_id = player_id
	visible = true
	PanelMotion.pop_in(background)
	_refresh()


func _on_close_pressed() -> void:
	visible = false
	closed.emit()


func _refresh() -> void:
	for child in player_list.get_children():
		child.queue_free()

	var others: Array[PlayerData] = []
	for player: PlayerData in GameManager.players.values():
		if player.player_id != _viewing_player_id:
			others.append(player)

	if others.is_empty():
		var empty_label = Label.new()
		empty_label.text = "Brak innych graczy w rozgrywce."
		empty_label.add_theme_color_override("font_color", Palette.CREAM_DIM)
		player_list.add_child(empty_label)
		return

	for other in others:
		player_list.add_child(_build_row(other))


func _build_row(other: PlayerData) -> Control:
	var row = PanelContainer.new()
	row.theme_type_variation = &"Inset"
	var box = HBoxContainer.new()
	box.add_theme_constant_override("separation", 10)
	row.add_child(box)
	box.add_child(GameIcons.rect(GameIcons.PAWN, 40, other.color.lightened(0.12)))

	var texts = VBoxContainer.new()
	texts.add_theme_constant_override("separation", -2)
	texts.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	box.add_child(texts)
	var name_label = Label.new()
	name_label.text = "%s (%s)" % [other.starting_city, other.player_name]
	name_label.theme_type_variation = &"SubHeading"
	texts.add_child(name_label)
	var status_label = Label.new()
	status_label.theme_type_variation = &"Small"
	texts.add_child(status_label)

	var relationship = DiplomacyManager.get_relationship(_viewing_player_id, other.player_id)
	match relationship["state"]:
		"active":
			row.theme_type_variation = &"InsetDone"
			status_label.text = "Pakt obowiązuje do rundy %d" % relationship["expires_round"]
			box.add_child(_make_button(
				"Zerwij pakt", &"RedButton", _request.bind("break_pact", other.player_id),
				"Zerwanie przed czasem: -%d prestiżu." % GameBalance.NON_AGGRESSION_PACT_BREAK_PENALTY
			))
		"sent":
			status_label.text = "Prośba wysłana, czeka na odpowiedź"
			box.add_child(_make_button("Anuluj prośbę", &"Button", _request.bind("cancel_pact", other.player_id)))
		"received":
			status_label.text = "Proponuje Ci pakt o nieagresji"
			box.add_child(_make_button("Akceptuj", &"GreenButton", _request.bind("accept_pact", other.player_id)))
			box.add_child(_make_button("Odrzuć", &"RedButton", _request.bind("cancel_pact", other.player_id)))
		_:
			status_label.text = "Brak paktu"
			box.add_child(_make_button(
				"Zaproponuj pakt", &"Button", _request.bind("propose_pact", other.player_id),
				"Trwa %d rund od akceptacji, bez kosztu wysłania." % GameBalance.NON_AGGRESSION_PACT_DURATION_ROUNDS
			))

	if OnlineManager.on_server and OnlineManager.is_in_charge() and not other.is_computer:
		box.add_child(_make_release_button(other))
	return row


## Gdy ktoś przestał grać albo zmienił komputer i serwer go nie poznaje. Dwa
## kliknięcia, bo to odbiera miasto człowiekowi.
func _make_release_button(other: PlayerData) -> Button:
	var button = _make_button(
		"Zwolnij miasto", &"RedButton", Callable(),
		"Miastem zagra komputer, a każdy, kto dołączy, będzie mógł je przejąć. Przydaje się, gdy ktoś przestał grać albo zmienił komputer."
	)
	button.pressed.connect(func():
		if button.text == "Na pewno?":
			release_requested.emit(other.player_id)
		button.text = "Na pewno?"
	)
	return button


func _make_button(text: String, variation: StringName, callback: Callable, tooltip: String = "") -> Button:
	var button = Button.new()
	button.text = text
	button.theme_type_variation = variation
	button.tooltip_text = tooltip
	button.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	if callback.is_valid():
		button.pressed.connect(callback)
	return button


func _request(action: String, other_player_id: int) -> void:
	pact_action_requested.emit(action, other_player_id)


func refresh() -> void:
	if visible:
		_refresh()
