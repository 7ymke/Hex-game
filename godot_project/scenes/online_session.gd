class_name OnlineSession
extends Node
## Synchronizacja trwającej gry online (połączenie i poczekalnia:
## autoloads/online_manager.gd). Dziecko sceny głównej, tylko w grze online.
##
## HOST kilka razy na sekundę składa dla każdego gracza jego widok gry
## (`_collect()`) i wysyła to, co się zmieniło od ostatniego razu. Porównywanie
## całości zamiast zgłaszania pojedynczych zmian oznacza, że żadna akcja ani
## wydarzenie nie musi pamiętać o sieci. Prośby graczy wykonuje przez
## PlayerActions, tak samo jak kliknięcia we własnym oknie.
##
## KLIENT nakłada zmiany na te same autoloady (MapData, GameManager...), z
## których rysuje się gra lokalna (`_apply()`), i odświeża ekran.
##
## Widok gracza zawiera tylko to, co wolno mu wiedzieć: pola i ludziki spoza
## jego mgły, prestiż, surowce i powiadomienia innych nie opuszczają hosta.

signal first_state_applied

const SYNC_INTERVAL_SEC = 0.12
## Dalszy przeskok ludzika niż tyle pól pokazujemy od razu, bez animacji.
const GLIDE_LIMIT_HEXES = 3.5

var _map  # GameMapController (scena główna nie ma class_name)
var _sent: Dictionary = {}  # host: peer -> ostatnio wysłany widok (klucz -> wartość)
var _sync_left = 0.0

var _units_by_key: Dictionary = {}  # klient: "gracz:numer" -> Unit
var _has_state = false


func _init(map_controller) -> void:
	_map = map_controller


func _ready() -> void:
	if OnlineManager.is_host():
		OnlineManager.action_received.connect(_on_action_received)
		OnlineManager.seat_changed.connect(_on_seat_changed)
	else:
		OnlineManager.state_received.connect(_on_state_received)
		OnlineManager.feedback_received.connect(_on_feedback_received)
		OnlineManager.report_loaded()
	OnlineManager.lobby_changed.connect(_refresh_status)
	_refresh_status()


## --- Host ---------------------------------------------------------------------

func _process(delta: float) -> void:
	if not OnlineManager.is_host():
		return
	_sync_left -= delta
	if _sync_left > 0.0:
		return
	_sync_left = SYNC_INTERVAL_SEC
	for peer in _sent.keys():
		if not OnlineManager.loaded_peers.has(peer):
			_sent.erase(peer)
	for peer in OnlineManager.loaded_peers:
		_sync(peer)


func _sync(peer: int) -> void:
	var view = _collect(OnlineManager.person_by_peer(peer)["player_id"])
	var known: Dictionary = _sent.get(peer, {})
	var changes = {}
	for key in view:
		if not known.has(key) or known[key] != view[key]:
			changes[key] = view[key]
	if not changes.is_empty():
		OnlineManager.send_state(peer, changes)
		_sent[peer] = view


func _collect(viewer_id: int) -> Dictionary:
	var view = {
		"round": TurnManager.round_number,
		"busy": _map.is_resolving_round(),
		"me": SaveManager.pack_player(GameManager.get_player(viewer_id)).duplicate(true),
		"trades": MarketManager.get_trade_log(viewer_id),
		"units": _collect_units(viewer_id),
		"seen_notes": RandomEventManager.get_seen_count_for_player(viewer_id),
		"effects": RandomEventManager.get_effects_of(viewer_id),
		"diplomacy": DiplomacyManager.get_state_for(viewer_id),
	}
	var prices = MarketManager.get_save_state()["price_history"]
	for resource in prices:
		view["prices:" + resource] = prices[resource].duplicate()
	for player: PlayerData in GameManager.players.values():
		view["player:%d" % player.player_id] = [player.player_name, player.is_computer]
	var notes = RandomEventManager.get_notifications_for_player(viewer_id)
	for i in range(notes.size()):
		view["note:%d" % i] = notes[i]
	for hex: HexData in MapData.hexes.values():
		var fog = hex.get_fog_state(viewer_id)
		if fog != HexData.FogState.UNEXPLORED:
			view["hex:" + hex.hex_id] = [
				fog, hex.owner_id, hex.resource_level, hex.generates_prestige,
				hex.building_damaged, hex.is_capital, hex.is_on_fire,
			]
	return view


func _collect_units(viewer_id: int) -> Array:
	var result = []
	for player_id in _map.player_units:
		var units: Array = _map.player_units[player_id]
		for i in range(units.size()):
			var unit: Unit = units[i]
			if player_id == viewer_id:
				result.append([
					player_id, i, unit.current_hex_id, unit.movement_points_current, unit.movement_points_max,
					unit.auto_annex, unit.is_moving, unit.queued_route.duplicate(), unit.route_destination,
				])
			elif MapData.get_hex(unit.current_hex_id).get_fog_state(viewer_id) != HexData.FogState.UNEXPLORED:
				result.append([player_id, i, unit.current_hex_id])
	return result


func _on_action_received(peer: int, action: String, args: Dictionary) -> void:
	var player_id: int = OnlineManager.person_by_peer(peer)["player_id"]
	if action == "ready":
		OnlineManager.set_ready(peer, args.get("on") == true)
		return
	var result = _map.perform_for(player_id, action, args)
	_sync(peer)  # od razu, żeby gracz nie czekał na skutek własnego kliknięcia
	if result["text"] != "" or result["sound"] != "":
		OnlineManager.send_feedback(player_id, result["text"], result["sound"])


## Ktoś wszedł do gry, wrócił albo wypadł: miasto przejmuje człowiek albo
## (do czasu jego powrotu) komputer.
func _on_seat_changed(player_id: int) -> void:
	var player = GameManager.get_player(player_id)
	var person = OnlineManager.person_in_city(player_id)
	if player == null:
		return
	var old_name = player.player_name
	player.is_computer = person.is_empty()
	player.player_name = PlayerSetup.display_name(_map.setup_of(player_id), true) if person.is_empty() else person["nick"]
	RandomEventManager.log_notification(
		"%s traci połączenie. Miastem %s gra teraz komputer." % [old_name, player.starting_city] if person.is_empty()
		else "%s dołącza do gry i prowadzi %s." % [person["nick"], player.starting_city]
	)
	_map.refresh_after_action()


## --- Klient -------------------------------------------------------------------

func _on_feedback_received(text: String, sound: String) -> void:
	_map.show_feedback(text, sound)


func _on_state_received(changes: Dictionary) -> void:
	var is_first = not _has_state
	if is_first and not changes.has("me"):
		return
	var round_changed = changes.has("round") and changes["round"] != TurnManager.round_number
	var got_notes = _apply(changes)

	if is_first:
		_has_state = true
		first_state_applied.emit()
		return
	_map.refresh_after_action()
	if round_changed:
		_map.show_new_round()
	elif got_notes:
		RandomEventManager.notification_added.emit()
	if changes.has("busy"):
		_refresh_status()


## Zwraca, czy przyszły nowe powiadomienia.
func _apply(changes: Dictionary) -> bool:
	if changes.has("round"):
		TurnManager.round_number = changes["round"]

	var got_notes = false
	var prices = {}
	for key: String in changes:
		var value = changes[key]
		var id = key.get_slice(":", 1)
		match key.get_slice(":", 0):
			"player":
				var player = _player(int(id))
				player.player_name = value[0]
				player.is_computer = value[1]
			"hex":
				_apply_hex(MapData.get_hex(id), value)
			"prices":
				MarketManager.price_history[int(id)] = value
			"note":
				got_notes = true  # klucze przychodzą w kolejności wpisów
				RandomEventManager.notifications.append(value)

	var own_id = GameSetup.own_player_id
	if changes.has("me"):
		SaveManager.unpack_player(_player(own_id), changes["me"])
	if changes.has("trades"):
		MarketManager.set_trade_log(own_id, changes["trades"])
	if changes.has("effects"):
		RandomEventManager.set_effects_of(own_id, changes["effects"])
	if changes.has("diplomacy"):
		DiplomacyManager.load_save_state(changes["diplomacy"])
	if changes.has("seen_notes") and not _has_state:
		RandomEventManager.set_seen_count_for_player(own_id, changes["seen_notes"])
	if changes.has("units"):
		_apply_units(changes["units"])
	if changes.has("busy"):
		_map.set_resolving_round(changes["busy"])
	return got_notes


func _player(player_id: int) -> PlayerData:
	var player = GameManager.get_player(player_id)
	return player if player != null else _map.add_player(player_id)


func _apply_hex(hex: HexData, value: Array) -> void:
	hex.set_fog_state(GameSetup.own_player_id, value[0])
	hex.owner_id = value[1]
	hex.resource_level = value[2]
	hex.generates_prestige = value[3]
	hex.building_damaged = value[4]
	hex.is_capital = value[5]
	hex.is_on_fire = value[6]


## Ludziki obcych pojawiają się i znikają razem z mgłą, własne są zawsze.
func _apply_units(units: Array) -> void:
	var present = {}
	for player_id in _map.player_units:
		_map.player_units[player_id] = []
	for value: Array in units:
		var player_id: int = value[0]
		var key = "%d:%d" % [player_id, value[1]]
		var unit: Unit = _units_by_key.get(key)
		if unit == null:
			unit = _map.add_unit(_player(player_id))
			unit.place_on_hex(value[2])
			_units_by_key[key] = unit
		elif unit.current_hex_id != value[2]:
			_move(unit, value[2])
		if value.size() > 3:
			unit.movement_points_current = value[3]
			unit.movement_points_max = value[4]
			unit.auto_annex = value[5]
			unit.is_moving = value[6]
			unit.queued_route.assign(value[7])
			unit.route_destination = value[8]
		_map.player_units[player_id].append(unit)
		present[key] = true
	for key in _units_by_key.keys():
		if not present.has(key):
			_units_by_key[key].queue_free()
			_units_by_key.erase(key)


func _move(unit: Unit, hex_id: String) -> void:
	if unit.position.distance_to(_map.hex_map_view.center_of(hex_id)) > GLIDE_LIMIT_HEXES * GameBalance.HEX_SIZE * 1.75:
		unit.place_on_hex(hex_id)
		return
	unit.glide_to_hex(hex_id)
	AudioManager.play("step")


## --- Pasek boczny -------------------------------------------------------------

## Kto jest gotowy (host) albo na kogo czekamy (pozostali).
func _refresh_status() -> void:
	if OnlineManager.people.is_empty():
		return
	var waiting: Array[String] = []
	var guests = 0
	for person in OnlineManager.people:
		if person["peer"] != OnlineManager.HOST_PEER and person["player_id"] != -1:
			guests += 1
			if not person["ready"]:
				waiting.append(person["nick"])
	if OnlineManager.is_client():
		_map.show_online_status("Rundę kończy %s." % OnlineManager.host_nick(), OnlineManager.me().get("ready", false))
	elif guests == 0:
		_map.show_online_status("Nikt jeszcze nie dołączył.", false)
	elif waiting.is_empty():
		_map.show_online_status("Wszyscy są gotowi.", false)
	else:
		_map.show_online_status("Jeszcze grają: %s" % ", ".join(waiting), false)
