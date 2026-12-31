class_name GameServer
extends Node
## Osobny serwer gry online ("Chcę aby można było grać nawet jak host w tej
## chwili nie hostuje, wtedy na osobnym serwerze"): ten sam program, ale bez
## okna i bez gracza, uruchomiony na komputerze, który działa cały czas:
##
##     godot --headless --path godot_project -- --server
##
## Zasady gry i sieć są te same co u hosta na własnym komputerze
## (autoloads/online_manager.gd, scenes/online_session.gd). Tu jest tylko to,
## czego potrzebuje program, przy którym nikt nie siedzi: start bez menu,
## wznowienie po restarcie i zapis po każdym ruchu, a nie tylko co rundę.
##
## Opcje po `--`: `--port=N` (albo zmienna PORT, którą ustawiają hostingi),
## `--new-host` - hostem zostanie następna osoba, która wejdzie (gdy dotychczasowy
## host zmienił komputer i serwer go nie poznaje).

const STATE_PATH = "user://server.json"
const SAVE_DELAY_SEC = 2.0
## Nikt tego nie ogląda - częstsze klatki tylko grzałyby procesor.
const FRAMES_PER_SEC = 20

var _save_left = 0.0  # > 0: są zmiany do zapisania
var _known_players = ""


static func is_requested() -> bool:
	return OS.get_cmdline_user_args().has("--server")


func _ready() -> void:
	_start.call_deferred()


func _start() -> void:
	Engine.max_fps = FRAMES_PER_SEC
	get_tree().unload_current_scene()
	var port = _wanted_port()
	if not OnlineManager.serve(port):
		printerr("Serwer: port %d jest zajęty. Podaj inny: --port=N" % port)
		get_tree().quit(1)
		return

	OnlineManager.address_changed.connect(_print_address)
	OnlineManager.new_game_requested.connect(_on_new_game_requested)
	OnlineManager.action_received.connect(func(_peer, _action, _args): _save_soon())
	OnlineManager.message_received.connect(func(_message): _save_soon())
	TurnManager.round_ended.connect(func(number): print("Serwer: runda %d" % number))
	_resume()
	OnlineManager.lobby_changed.connect(_on_people_changed)
	if OS.get_cmdline_user_args().has("--new-host"):
		_save_state.call_deferred()  # żeby kolejny start, już bez tej opcji, też o tym wiedział
	print("Serwer: działa na porcie TCP %d. Adresy w tej sieci: %s" % [port, ", ".join(OnlineManager.local_addresses())])


func _wanted_port() -> int:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--port="):
			return int(arg.trim_prefix("--port="))
	var from_hosting = int(OS.get_environment("PORT"))
	return from_hosting if from_hosting > 0 else OnlineManager.DEFAULT_PORT


func _print_address() -> void:
	if OnlineManager.public_address != "":
		print("Serwer: router otworzył port, adres w internecie: %s" % OnlineManager.public_address)


## --- Trwałość -------------------------------------------------------------------

func _resume() -> void:
	if not FileAccess.file_exists(STATE_PATH):
		print("Serwer: nowa gra. Hostem zostanie pierwsza osoba, która dołączy.")
		return
	var state = JSON.parse_string(FileAccess.get_file_as_string(STATE_PATH))
	if not state is Dictionary:
		printerr("Serwer: plik %s jest uszkodzony, zaczynam od poczekalni." % STATE_PATH)
		return
	var keep_host = not OS.get_cmdline_user_args().has("--new-host")
	for saved: Dictionary in state.get("people", []):
		OnlineManager.people.append({
			"peer": OnlineManager.NOBODY,
			"nick": saved["nick"],
			"token": saved["token"],
			"player_id": int(saved["player_id"]),
			"host": saved["host"] and keep_host,
		})
	for player_id in state.get("computers", []):
		OnlineManager.computer_cities.append(int(player_id))
	for saved: Dictionary in state.get("chat", []):
		OnlineManager.chat_log.append({
			"nick": saved["nick"], "player_id": int(saved["player_id"]), "text": saved["text"], "emote": int(saved["emote"]),
		})

	var save_id: String = state.get("save_id", "")
	var data = SaveManager.load_game(save_id) if save_id != "" else {}
	if data.is_empty():
		print("Serwer: czekam na graczy w poczekalni.")
		return
	SaveManager.pending_load_data = data
	OnlineManager.computer_cities = OnlineManager.saved_cities().filter(func(id): return OnlineManager.person_in_city(id).is_empty())
	OnlineManager.in_game = true
	get_tree().change_scene_to_file(OnlineManager.GAME_SCENE)
	print("Serwer: wznawiam grę od rundy %d." % int(data.get("round_number", 1)))


func _save_soon() -> void:
	if _save_left <= 0.0:
		_save_left = SAVE_DELAY_SEC


func _process(delta: float) -> void:
	if _save_left <= 0.0:
		return
	_save_left -= delta
	if _save_left > 0.0:
		return
	if not OnlineManager.in_game:
		_save_state()
	elif _is_game_settled():
		SaveManager.save_game()
		_save_state()
	else:
		_save_left = 0.2  # w połowie rozliczania rundy zapis byłby niespójny


func _is_game_settled() -> bool:
	var map = get_tree().current_scene
	return map != null and map.scene_file_path == OnlineManager.GAME_SCENE and map.active_player != null and not map.is_resolving_round()


func _save_state() -> void:
	var saved_people = []
	for person in OnlineManager.people:
		if person["player_id"] != -1 or person["host"]:
			saved_people.append({
				"nick": person["nick"], "token": person["token"], "player_id": person["player_id"], "host": person["host"],
			})
	var state = {
		"people": saved_people, "computers": OnlineManager.computer_cities, "chat": OnlineManager.chat_log,
		"save_id": SaveManager.current_save_id if OnlineManager.in_game else "",
	}
	if not SaveManager.write_safely(STATE_PATH, JSON.stringify(state, "\t")):
		printerr("Serwer: nie udało się zapisać %s." % STATE_PATH)


func _on_people_changed() -> void:
	_save_soon()
	var names: Array[String] = []
	for person in OnlineManager.people:
		if person["peer"] != OnlineManager.NOBODY:
			names.append(person["nick"] + (" (host)" if person["host"] else ""))
	var text = ", ".join(names) if not names.is_empty() else "nikt"
	if text != _known_players:
		_known_players = text
		print("Serwer: połączeni: %s" % text)


## Dotychczasowa gra zostaje w user://saves, ale serwer już do niej nie wraca.
func _on_new_game_requested() -> void:
	if not _is_game_settled():
		return
	SaveManager.save_game()
	SaveManager.current_save_id = ""
	get_tree().unload_current_scene()
	OnlineManager.back_to_lobby()
	print("Serwer: nowa gra, czekam na graczy w poczekalni.")
