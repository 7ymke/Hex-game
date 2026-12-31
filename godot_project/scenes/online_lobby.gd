extends Control
## Poczekalnia gry online: karty miast, które bierze ten, kto pierwszy kliknie
## (o kolejności rozstrzyga host - OnlineManager._seat()), lista osób, a u
## hosta także adres do wysłania znajomym i przycisk startu, a obok czat
## (scenes/chat_box.gd). Host jest przy
## tym komputerze albo łączy się z osobnym serwerem jak wszyscy.
##
## Miasto, którego nikt nie weźmie, nie bierze udziału w grze, chyba że host
## zaznaczy przy nim "Gra komputer".
##
## Służy też do dołączania do TRWAJĄCEJ gry: można wtedy przejąć miasto
## komputera albo zacząć od nowa w takim, którego dotąd nie było w grze. Wybór
## od razu przenosi na mapę.

@onready var title_label: Label = $CenterContainer/Columns/Panel/VBox/TitleLabel
@onready var subtitle_label: Label = $CenterContainer/Columns/Panel/VBox/SubtitleLabel
@onready var city_grid: GridContainer = $CenterContainer/Columns/Panel/VBox/CityGrid
@onready var people_label: Label = $CenterContainer/Columns/Panel/VBox/PeopleLabel
@onready var address_box: PanelContainer = $CenterContainer/Columns/Panel/VBox/AddressBox
@onready var address_label: Label = $CenterContainer/Columns/Panel/VBox/AddressBox/HBox/Texts/AddressLabel
@onready var address_note: Label = $CenterContainer/Columns/Panel/VBox/AddressBox/HBox/Texts/NoteLabel
@onready var copy_button: Button = $CenterContainer/Columns/Panel/VBox/AddressBox/HBox/CopyButton
@onready var back_button: Button = $CenterContainer/Columns/Panel/VBox/Buttons/BackButton
@onready var start_button: Button = $CenterContainer/Columns/Panel/VBox/Buttons/StartButton

var city_cards: Dictionary = {}  # player_id(int) -> CityCard


func _ready() -> void:
	for setup in PlayerSetup.LIST:
		var card = CityCard.new(setup)
		card.toggled.connect(_on_card_clicked.bind(setup["id"]))
		card.computer_toggled.connect(func(is_on): OnlineManager.set_computer(setup["id"], is_on))
		city_grid.add_child(card)
		city_cards[setup["id"]] = card

	back_button.pressed.connect(_on_back_pressed)
	start_button.pressed.connect(OnlineManager.start_game)
	copy_button.pressed.connect(_on_copy_pressed)
	OnlineManager.lobby_changed.connect(_refresh)
	OnlineManager.address_changed.connect(_refresh_address)
	_refresh()
	_refresh_address()


func _on_card_clicked(_pressed: bool, player_id: int) -> void:
	OnlineManager.claim_city(player_id)
	# Klik niczego jeszcze nie przesądza - karta czeka na odpowiedź hosta.
	_refresh()


func _refresh() -> void:
	var me = OnlineManager.me()
	if me.is_empty():
		return  # właśnie wychodzimy z poczekalni
	for player_id in city_cards:
		var card: CityCard = city_cards[player_id]
		var owner = OnlineManager.person_in_city(player_id)
		var is_mine = owner == me and not owner.is_empty()
		var is_lost = OnlineManager.lost_cities.has(player_id)
		card.disabled = is_lost or (not owner.is_empty() and not is_mine)
		if owner.is_empty():
			_show_free(card, is_lost)
		else:
			card.show_role(is_mine, is_mine, CityCard.HUMAN_ICON, owner["nick"])
			card.tooltip_text = "Twoje miasto. Kliknij, żeby je zwolnić." if is_mine else "Zajęte."

	var names: Array[String] = []
	for person in OnlineManager.people:
		var note = ""
		if person["peer"] == OnlineManager.NOBODY:
			note = " (wróci później)"
		elif person["player_id"] == -1:
			note = " (wybiera)"
		names.append(person["nick"] + note)
	people_label.text = "W grze: " + ", ".join(names)

	var is_starting = _is_starting()
	start_button.disabled = not is_starting
	address_box.visible = is_starting
	if is_starting:
		title_label.text = "Twoja gra online"
		subtitle_label.text = "Kliknij miasto, żeby je zająć. Zaznacz, którymi z wolnych miast ma grać komputer, reszty nie będzie w grze."
		var undecided = OnlineManager.people.filter(func(person): return person["player_id"] == -1).size()
		start_button.text = "Rozpocznij grę"
		start_button.tooltip_text = "Kto jeszcze nie wybrał, dostanie wolne miasto." if undecided > 0 else ""
	elif OnlineManager.in_game:
		title_label.text = "Gra już trwa"
		subtitle_label.text = "Kliknij wolne miasto albo miasto komputera, żeby wejść do gry."
		start_button.text = "Wybierz miasto"
	else:
		title_label.text = "Gra online"
		subtitle_label.text = "Kliknij wolne miasto, żeby je zająć. Kto pierwszy, ten lepszy."
		start_button.text = "Grę rozpocznie %s" % OnlineManager.host_nick()
	if OnlineManager.on_server and not OnlineManager.in_game:
		subtitle_label.text += " Serwer pamięta Twój wybór."


## Czy osoba przy tym komputerze ustawia grę, która się jeszcze nie zaczęła.
func _is_starting() -> bool:
	return OnlineManager.is_in_charge() and not OnlineManager.in_game


func _show_free(card: CityCard, is_lost: bool) -> void:
	var has_computer = OnlineManager.computer_cities.has(card.player_id)
	card.tooltip_text = "Kliknij, żeby zająć to miasto."
	if is_lost:
		card.show_role(false, false, GameIcons.LOCK, "Zdobyte")
		card.tooltip_text = "Pole tego miasta zajął już inny gracz."
	elif _is_starting():
		card.show_computer_box(
			has_computer, OnlineManager.saved_cities().has(card.player_id),
			"To miasto grało już w tym zapisie. Jeśli nikt go nie weźmie, poprowadzi je komputer."
		)
	elif has_computer:
		card.show_role(false, true, CityCard.COMPUTER_ICON, "Komputer")
	else:
		card.show_role(false, false, CityCard.HUMAN_ICON, "Wolne")


func _refresh_address() -> void:
	if OnlineManager.on_server:
		address_label.text = UserSettings.read(OnlineManager.ADDRESS_KEY, "")
		address_note.text = "To adres Waszego serwera. Wyślij go znajomym."
		if OnlineManager.site_address() != "":
			address_note.text = "Wyślij ten adres znajomym. Wystarczy otworzyć go w przeglądarce."
		return
	if not OnlineManager.is_host():
		return
	var local = OnlineManager.local_addresses()
	var public = OnlineManager.public_address
	if public != "":
		address_label.text = public
		address_note.text = "Wyślij ten adres znajomym. W tej samej sieci: %s" % ", ".join(local)
	else:
		address_label.text = local[0] if not local.is_empty() else "Brak połączenia z siecią"
		address_note.text = "Ten adres działa w tej samej sieci Wi-Fi. "
		if local.size() > 1:
			address_note.text += "Inne: %s. " % ", ".join(local.slice(1))
		address_note.text += OnlineManager.upnp_status


func _on_copy_pressed() -> void:
	DisplayServer.clipboard_set(address_label.text)
	copy_button.text = "Skopiowano"


func _on_back_pressed() -> void:
	SaveManager.pending_load_data = {}
	OnlineManager.leave()
	get_tree().change_scene_to_file(OnlineManager.ONLINE_SCENE)
