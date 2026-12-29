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
##   `DiplomacyManager.break_pact()`, nie tutaj - patrz `pact_broken` niżej).
##
## Ten sam wzorzec co NotificationsPanel/SkillTreePanel/MarketPanel:
## samodzielny CanvasLayer pod korzeniem sceny, z wyśrodkowanym `Background`.

signal closed

## Emitowane WYŁĄCZNIE po zerwaniu aktywnego paktu - jedyna akcja w tym
## panelu, która faktycznie zmienia liczby widoczne w pasku górnym
## (prestiż). Ten sam wzorzec co `MarketPanel.traded`/
## `SkillTreePanel.skill_unlocked` - `game_map_controller.gd` nasłuchuje i
## odświeża `_update_stats_labels()`, żeby licznik prestiżu zaktualizował
## się OD RAZU, a nie dopiero przy następnej okazji.
signal pact_broken

@onready var background: PanelContainer = $Background
@onready var close_button: Button = $Background/VBox/HeaderRow/CloseButton
@onready var player_list: VBoxContainer = $Background/VBox/ScrollContainer/PlayerList

var _viewing_player_id: int = -1


func _ready() -> void:
	visible = false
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
				"Zerwij pakt", &"RedButton", _on_break_pressed.bind(other.player_id),
				"Zerwanie przed czasem: -%d prestiżu." % GameBalance.NON_AGGRESSION_PACT_BREAK_PENALTY
			))
		"sent":
			status_label.text = "Prośba wysłana, czeka na odpowiedź"
			box.add_child(_make_button("Anuluj prośbę", &"Button", _on_cancel_pressed.bind(other.player_id)))
		"received":
			status_label.text = "Proponuje Ci pakt o nieagresji"
			box.add_child(_make_button("Akceptuj", &"GreenButton", _on_accept_pressed.bind(other.player_id)))
			box.add_child(_make_button("Odrzuć", &"RedButton", _on_cancel_pressed.bind(other.player_id)))
		_:
			status_label.text = "Brak paktu"
			box.add_child(_make_button(
				"Zaproponuj pakt", &"Button", _on_propose_pressed.bind(other.player_id),
				"Trwa %d rund od akceptacji, bez kosztu wysłania." % GameBalance.NON_AGGRESSION_PACT_DURATION_ROUNDS
			))

	return row


func _make_button(text: String, variation: StringName, callback: Callable, tooltip: String = "") -> Button:
	var button = Button.new()
	button.text = text
	button.theme_type_variation = variation
	button.tooltip_text = tooltip
	button.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	button.pressed.connect(callback)
	return button


func _on_propose_pressed(other_player_id: int) -> void:
	DiplomacyManager.send_proposal(_viewing_player_id, other_player_id)
	_refresh()


func _on_accept_pressed(other_player_id: int) -> void:
	DiplomacyManager.accept_proposal(_viewing_player_id, other_player_id)
	_refresh()


func _on_cancel_pressed(other_player_id: int) -> void:
	DiplomacyManager.cancel_proposal(_viewing_player_id, other_player_id)
	_refresh()


func _on_break_pressed(other_player_id: int) -> void:
	DiplomacyManager.break_pact(_viewing_player_id, other_player_id)
	pact_broken.emit()
	_refresh()
