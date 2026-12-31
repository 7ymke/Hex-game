class_name NotificationsPanel
extends CanvasLayer
## Panel powiadomień - "kropka z literką i" w pasku bocznym
## (game_map_controller.gd, `info_button`), zastępująca dawną Kartę Miasta
## (budynki kupuje się teraz wprost w pasku bocznym, patrz
## `_build_building_preview_row()` tamże). Na razie jedynym źródłem
## powiadomień są losowe wydarzenia (autoloads/random_event_manager.gd) -
## stąd jeden prosty, przewijany dziennik tekstowy (najnowsze na górze), bez
## żadnej dodatkowej logiki typów/filtrowania - będzie na co to rozbudować,
## gdy pojawi się drugie źródło informacji.
##
## Pokazuje TYLKO wpisy dotyczące gracza podanego w `open_panel()`
## (`RandomEventManager.get_notifications_for_player()`) - "Informacje
## powinny pokazywać się tylko graczowi którego dotyczą - lub wszystkim
## jeśli dotyczą wszystkich". `_viewing_player_id` jest zapamiętywane, żeby
## `_refresh()` (wołane też przy nowym powiadomieniu, gdy panel jest akurat
## otwarty) wiedziało, kogo filtrować bez ponownego przekazywania id.
##
## Ten sam wzorzec co SkillTreePanel/MarketPanel/DiplomacyPanel: samodzielny
## CanvasLayer pod korzeniem sceny, z wyśrodkowanym `Background`.

signal closed

## Treść wydarzenia zaczyna się od znacznika-emoji (patrz autoloads/
## random_event_manager.gd i diplomacy_manager.gd). Czcionka gry nie ma
## emoji, więc znacznik zamienia się tu na ikonę z tej samej rodziny co
## reszta interfejsu, a w tekście jest pomijany.
const MARKER_ICONS = {
	"🔥": preload("res://assets/icons/ui/fire.svg"),
	"⛏️": preload("res://assets/icons/ui/mine.svg"),
	"⚒️": preload("res://assets/icons/ui/mine.svg"),
	"🐛": preload("res://assets/icons/ui/bug.svg"),
	"💶": preload("res://assets/icons/ui/grant.svg"),
	"🌾": preload("res://assets/icons/ui/wheat.svg"),
	"🔍": preload("res://assets/icons/ui/search.svg"),
	"🏰": preload("res://assets/icons/ui/trophy.svg"),
	"📉": preload("res://assets/icons/ui/grant.svg"),
	"🤝": preload("res://assets/icons/ui/handshake.svg"),
	"💔": preload("res://assets/icons/ui/swords.svg"),
	"⚔️": preload("res://assets/icons/ui/swords.svg"),
}
const DEFAULT_ICON = preload("res://assets/icons/ui/info.svg")

@onready var background: PanelContainer = $Background
@onready var close_button: Button = $Background/VBox/HeaderRow/CloseButton
@onready var notification_list: VBoxContainer = $Background/VBox/ScrollContainer/NotificationList

var _viewing_player_id: int = -1


func _ready() -> void:
	visible = false
	PanelMotion.press_with_escape(close_button)
	close_button.pressed.connect(_on_close_pressed)
	RandomEventManager.notification_added.connect(func():
		if visible:
			_refresh()
	)


## Otwarcie od razu oznacza wszystko jako przeczytane DLA TEGO GRACZA
## (prosta, standardowa konwencja powiadomień - nie zalicza jako przeczytane
## nic, co dotyczy innych graczy) - licznik na "i" w pasku bocznym odświeża
## sam game_map_controller.gd zaraz po tym wywołaniu.
func open_panel(player_id: int) -> void:
	_viewing_player_id = player_id
	if not visible:
		visible = true
		PanelMotion.pop_in(background)
	RandomEventManager.mark_read_for_player(player_id)
	_refresh()


func _on_close_pressed() -> void:
	visible = false
	closed.emit()


func _refresh() -> void:
	for child in notification_list.get_children():
		child.queue_free()

	var relevant = RandomEventManager.get_notifications_for_player(_viewing_player_id)
	if relevant.is_empty():
		var empty_label = Label.new()
		empty_label.text = "Brak powiadomień."
		empty_label.add_theme_color_override("font_color", Palette.CREAM_DIM)
		notification_list.add_child(empty_label)
		return

	for i in range(relevant.size() - 1, -1, -1):
		notification_list.add_child(_build_row(relevant[i]))


func _build_row(entry: Dictionary) -> Control:
	var message: String = entry["message"]
	var icon = DEFAULT_ICON
	var marker = message.get_slice(" ", 0)
	if MARKER_ICONS.has(marker):
		icon = MARKER_ICONS[marker]
		message = message.substr(marker.length() + 1)

	var row = PanelContainer.new()
	row.theme_type_variation = &"Inset"
	var box = HBoxContainer.new()
	box.add_theme_constant_override("separation", 12)
	row.add_child(box)
	box.add_child(GameIcons.rect(icon, 28, Palette.GOLD_BRIGHT))

	var texts = VBoxContainer.new()
	texts.add_theme_constant_override("separation", 0)
	texts.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	box.add_child(texts)

	var round_label = Label.new()
	round_label.text = "Runda %d" % entry["round"]
	round_label.theme_type_variation = &"Caption"
	texts.add_child(round_label)

	var message_label = Label.new()
	message_label.text = message
	message_label.autowrap_mode = TextServer.AUTOWRAP_WORD
	texts.add_child(message_label)
	return row
