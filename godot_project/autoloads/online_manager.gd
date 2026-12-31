extends Node
## Autoload: OnlineManager
## Gra przez internet ("Chcę abyś przygotował online grę gdzie będzie się grać
## oddzielnie i Tury będą decydowane przez osobę która hostuje gre"): warstwa
## połączenia i poczekalnia. Samą rozgrywkę synchronizuje
## scenes/online_session.gd.
##
## Zasada: cała gra toczy się WYŁĄCZNIE na komputerze hosta. Pozostali wysyłają
## prośby ("przejdź tam", "kup to" - send_action()), host sprawdza je tymi
## samymi regułami co w grze lokalnej i odsyła każdemu tylko to, co jego miasto
## widzi. Dzięki temu nikt nie ma innego stanu gry niż reszta, a zmodyfikowany
## klient nie może ani oszukać zasad, ani podejrzeć mapy pod mgłą.
##
## Połączenie to WebSocket (TCP), nie domyślny w Godocie ENet (UDP): turowa gra
## nie potrzebuje szybkości UDP, a WebSocket działa też w przeglądarce i
## przechodzi przez zwykłe tunele HTTP (np. cloudflared), gdy routera nie da
## się przestawić.
##
## Host może prowadzić grę na dwa sposoby:
## - na SWOIM KOMPUTERZE (host_game()) - gra trwa, dopóki ma ją włączoną,
## - na OSOBNYM SERWERZE (serve(), scripts/game_server.gd) - program bez okna i
##   bez gracza trzyma grę cały czas, a host jest jednym z klientów. Każdy gra,
##   kiedy chce, i ma swoje miasto także wtedy, gdy go nie ma. W obu przypadkach
##   rundę zmienia tylko host.
## "Host" w komentarzach poniżej to program, który liczy grę (tryb HOST);
## osoba, która nią rządzi, to `person["host"]` i is_in_charge().
##
## Miasta w poczekalni: kto pierwszy, ten lepszy. Rozstrzyga kolejność, w
## jakiej kliknięcia dotarły do hosta (`_seat()`). Jedna osoba = jedno miasto,
## a wolnymi gra komputer.

signal lobby_changed
signal join_failed(reason: String)
signal address_changed
signal state_received(changes: Dictionary)
signal feedback_received(text: String, sound: String)
## Host, w trakcie gry: miasto zmieniło prowadzącego (wejście, wyjście, powrót).
signal seat_changed(player_id: int)
## Host: gracz prosi o wykonanie akcji (obsługuje scenes/online_session.gd).
signal action_received(peer: int, action: String, args: Dictionary)
## Czat: przyszła nowa wiadomość (także własna, gdy już obiegła hosta).
signal message_received(message: Dictionary)
## Serwer: polecenia osoby, która rządzi grą.
signal round_end_requested
signal new_game_requested

enum Mode { OFF, HOST, CLIENT }

## Podbij przy każdej zmianie zasad, mapy albo protokołu - różne wersje gry nie
## mogą grać razem.
const GAME_VERSION = 4
const DEFAULT_PORT = 24680
const PORT_ATTEMPTS = 10
const JOIN_TIMEOUT_SEC = 12.0
const PING_INTERVAL_SEC = 3.0
const SILENCE_LIMIT_SEC = 15.0
const NICK_MAX_LENGTH = 14
const MAX_STATE_BYTES = 8 * 1024 * 1024
const MESSAGE_MAX_LENGTH = 160
const CHAT_LOG_SIZE = 60
## Czat: tyle wiadomości można wysłać jedna po drugiej, potem jedną na
## CHAT_REFILL_SEC sekund.
const CHAT_BURST = 5
const CHAT_REFILL_SEC = 1.5
const HOST_PEER = 1
const NOBODY = 0  # `peer` gracza, którego miasto na serwerze czeka na jego powrót

const NICK_KEY = "online_nick"
const ADDRESS_KEY = "online_address"
const TOKEN_KEY = "online_token"

const LOBBY_SCENE = "res://scenes/online_lobby.tscn"
const GAME_SCENE = "res://scenes/main.tscn"
const ONLINE_SCENE = "res://scenes/online_screen.tscn"

var mode: Mode = Mode.OFF
var in_game = false
var port = DEFAULT_PORT
## Gra toczy się na osobnym serwerze (wie o tym i serwer, i każdy klient).
var on_server = false

## Osoby w grze, w kolejności dołączania:
## [{"peer": int (NOBODY = teraz nieobecny), "nick": String,
## "player_id": int (-1 = nie wybrał miasta), "host": bool}]. Host trzyma
## oryginał, w którym jest też "token", pozostali dostają kopię bez niego.
var people: Array[Dictionary] = []

## Miasta, którymi gra komputer: w poczekalni zaznacza je host, a w trakcie gry
## dochodzą te po graczach, którzy wyszli. Miasta bez osoby i bez komputera nie
## ma w grze.
var computer_cities: Array[int] = []
## Miasta spoza gry, których pole ktoś już zajął - nie da się od nich zacząć.
var lost_cities: Array[int] = []

## Powód powrotu na ekran online (np. "Host zakończył grę"), do pokazania tam.
var last_message = ""

## Adres w internecie z routera (UPnP); pusty, dopóki nieznany.
var public_address = ""
var upnp_status = ""

## Ostatnie wiadomości, od najstarszej: [{"nick": String, "player_id": int
## (-1 = bez miasta), "text": String, "emote": int (-1 = zwykły tekst)}].
var chat_log: Array[Dictionary] = []

## Tylko host: numery klientów, które wczytały już mapę i czekają na stan gry.
var loaded_peers: Array[int] = []

## Klient: jest już w poczekalni.
var _in_lobby = false
var _city_of_token: Dictionary = {}  # token -> player_id, żeby po zerwaniu połączenia wrócić do swojego miasta
var _last_heard: Dictionary = {}  # peer -> czas (s) ostatniej wiadomości
var _chat_credit: Dictionary = {}  # peer -> [ile wiadomości może wysłać od razu, kiedy policzono]
var _ping_left = 0.0
var _join_left = 0.0
var _upnp_thread: Thread = null
var _upnp: UPNP = null


func _ready() -> void:
	multiplayer.peer_disconnected.connect(_on_peer_disconnected)
	multiplayer.connected_to_server.connect(_on_connected_to_server)
	multiplayer.connection_failed.connect(_on_connection_failed)
	multiplayer.server_disconnected.connect(_on_server_disconnected)
	if GameServer.is_requested():
		add_child(GameServer.new())


func _exit_tree() -> void:
	if _upnp_thread != null:
		_upnp_thread.wait_to_finish()
	_close_router_port()


func is_online() -> bool:
	return mode != Mode.OFF


func is_host() -> bool:
	return mode == Mode.HOST


func is_client() -> bool:
	return mode == Mode.CLIENT


## Program bez okna i bez gracza (scripts/game_server.gd).
func is_server() -> bool:
	return mode == Mode.HOST and on_server


## Czy osoba przy tym komputerze zaczyna grę i zmienia rundy.
func is_in_charge() -> bool:
	return me().get("host", false)


## --- Zakładanie i dołączanie --------------------------------------------------

## Zwraca "" albo powód, dla którego nie udało się założyć gry.
func host_game(nick: String) -> String:
	leave()
	if not _listen(DEFAULT_PORT, PORT_ATTEMPTS):
		return "Nie udało się otworzyć portu %d na tym komputerze." % DEFAULT_PORT
	people = [_new_person(HOST_PEER, _clean_nick(nick), "", true)]
	computer_cities = saved_cities()
	_find_lost_cities()
	_open_router_port()
	return ""


## Osobny serwer: to samo, ale bez osoby przy tym komputerze. Hostem zostaje
## pierwszy, kto dołączy.
func serve(server_port: int) -> bool:
	leave()
	if not _listen(server_port, 1):
		return false
	on_server = true
	_open_router_port()
	return true


func _listen(first_port: int, attempts: int) -> bool:
	var peer = _new_peer()
	for i in range(attempts):
		port = first_port + i
		if peer.create_server(port) == OK:
			_use_peer(peer, Mode.HOST)
			return true
	return false


## Sukces lub porażka przychodzi później: zmianą sceny na poczekalnię albo
## sygnałem join_failed.
func join_game(address: String, nick: String) -> void:
	leave()
	var url = address_to_url(address)
	if url == "":
		join_failed.emit("Wpisz adres, który podał Ci host.")
		return
	UserSettings.write(ADDRESS_KEY, address.strip_edges())
	UserSettings.write(NICK_KEY, _clean_nick(nick))

	var peer = _new_peer()
	if peer.create_client(url) != OK:
		join_failed.emit("Adres \"%s\" jest nieprawidłowy." % address.strip_edges())
		return
	_use_peer(peer, Mode.CLIENT)
	_join_left = JOIN_TIMEOUT_SEC


## Przyjmuje to, co ludzie naprawdę wklejają: samo IP, IP z portem, nazwę albo
## link https:// z tunelu.
static func address_to_url(address: String) -> String:
	var text = address.strip_edges()
	if text == "" or text.contains(" "):
		return ""
	if text.begins_with("ws://") or text.begins_with("wss://"):
		return text
	if text.begins_with("https://"):
		return "wss://" + text.trim_prefix("https://")
	if text.begins_with("http://"):
		return "ws://" + text.trim_prefix("http://")
	text = text.trim_suffix("/")
	return "ws://" + (text if text.contains(":") else "%s:%d" % [text, DEFAULT_PORT])


## Adres strony, na której działa ta gra, gdy pod tym samym adresem jest też jej
## serwer ("Chcę aby gra online działała na osobnym serwerze na którym postawię
## stronę internetową z grą"); w każdej innej wersji gry "". Taką stronę buduje
## ../Dockerfile z ustawienia eksportu "Strona serwera" (cecha "strona_serwera").
static func site_address() -> String:
	return str(JavaScriptBridge.eval("window.location.origin", true)) if OS.has_feature("strona_serwera") else ""


## Kończy połączenie (u hosta: całą grę dla wszystkich).
func leave() -> void:
	if mode == Mode.HOST:
		_close_router_port()
	if mode != Mode.OFF:
		multiplayer.multiplayer_peer.close()
		multiplayer.multiplayer_peer = OfflineMultiplayerPeer.new()
	mode = Mode.OFF
	in_game = false
	on_server = false
	_in_lobby = false
	people = []
	computer_cities.clear()
	lost_cities.clear()
	public_address = ""
	upnp_status = ""
	loaded_peers.clear()
	chat_log.clear()
	_chat_credit.clear()
	_city_of_token.clear()
	_last_heard.clear()
	_join_left = 0.0


func _new_peer() -> WebSocketMultiplayerPeer:
	var peer = WebSocketMultiplayerPeer.new()
	peer.inbound_buffer_size = 1 << 20
	peer.outbound_buffer_size = 1 << 20
	peer.handshake_timeout = JOIN_TIMEOUT_SEC
	return peer


func _use_peer(peer: MultiplayerPeer, new_mode: Mode) -> void:
	multiplayer.server_relay = false  # gracze rozmawiają tylko z hostem, nie ze sobą
	multiplayer.multiplayer_peer = peer
	mode = new_mode


## --- Osoby i miasta -----------------------------------------------------------

func _new_person(peer: int, nick: String, token: String, is_in_charge: bool) -> Dictionary:
	return {"peer": peer, "nick": nick, "token": token, "player_id": -1, "host": is_in_charge}


func _clean_nick(nick: String) -> String:
	var text = nick.strip_edges().strip_escapes().left(NICK_MAX_LENGTH).strip_edges()
	return text if text != "" else "Gracz"


## Dwie osoby o tym samym imieniu dostają numery, żeby dało się je odróżnić.
func _unique_nick(nick: String) -> String:
	var result = nick
	var number = 2
	while people.any(func(person): return person["nick"] == result):
		result = "%s %d" % [nick, number]
		number += 1
	return result


func person_by_peer(peer: int) -> Dictionary:
	for person in people:
		if person["peer"] == peer:
			return person
	return {}


func person_in_city(player_id: int) -> Dictionary:
	for person in people:
		if person["player_id"] == player_id:
			return person
	return {}


func me() -> Dictionary:
	return person_by_peer(multiplayer.get_unique_id())


func host_nick() -> String:
	for person in people:
		if person["host"]:
			return person["nick"]
	return "Host"


## Tylko host: czy ktoś przy swoim komputerze patrzy teraz na mapę tego miasta.
func is_watched(player_id: int) -> bool:
	var peer: int = person_in_city(player_id).get("peer", NOBODY)
	return loaded_peers.has(peer) or (peer == HOST_PEER and not on_server)


## Prośba o miasto (klik w poczekalni); ponowny klik własnego miasta je zwalnia.
func claim_city(player_id: int) -> void:
	if mode == Mode.HOST:
		_seat(HOST_PEER, player_id)
	else:
		_claim.rpc_id(HOST_PEER, player_id)


## Tylko host. Jedyne miejsce, w którym ktoś dostaje miasto - zajętego nie da
## się odebrać, więc wygrywa ten, czyj klik dotarł pierwszy.
func _seat(peer: int, player_id: int) -> void:
	var person = person_by_peer(peer)
	if person.is_empty() or not PlayerSetup.LIST.any(func(setup): return setup["id"] == player_id):
		return
	if in_game and person["player_id"] != -1:
		return  # w trakcie gry miasta się nie zmienia
	_find_lost_cities()
	var owner = person_in_city(player_id)
	if owner.is_empty() and not lost_cities.has(player_id):
		_vacate(person["player_id"])
		person["player_id"] = player_id
		computer_cities.erase(player_id)
	elif owner == person:
		person["player_id"] = -1
		_vacate(player_id)
	if in_game and person["player_id"] == player_id:
		_enter_running_game(person)
	_broadcast_lobby()


## Miasto, które opuścił człowiek: w trwającej (albo wczytanej z zapisu) grze ma
## już swoje tereny, więc musi je prowadzić komputer.
func _vacate(player_id: int) -> void:
	if player_id != -1 and (in_game or saved_cities().has(player_id)) and not computer_cities.has(player_id):
		computer_cities.append(player_id)


## Pudełeczko "Gra komputer" w poczekalni. Zmienia je tylko ten, kto rządzi grą.
func set_computer(player_id: int, is_on: bool) -> void:
	if mode == Mode.CLIENT:
		_command.rpc_id(HOST_PEER, "computer_on" if is_on else "computer_off", player_id)
		return
	var is_free = PlayerSetup.LIST.any(func(setup): return setup["id"] == player_id) and person_in_city(player_id).is_empty()
	if not in_game and is_free and not saved_cities().has(player_id) and not lost_cities.has(player_id):
		computer_cities.erase(player_id)
		if is_on:
			computer_cities.append(player_id)
	_broadcast_lobby()


## Miasta, które grają już w zapisie czekającym na wznowienie.
func saved_cities() -> Array[int]:
	var ids: Array[int] = []
	for player_id in SaveManager.pending_load_data.get("players", {}):
		ids.append(int(player_id))
	return ids


## Tylko host. Pola miast liczą się same z mapy albo z zapisu, więc nikt nie
## musi zgłaszać, że jakieś zajął.
func _find_lost_cities() -> void:
	lost_cities.clear()
	var saved_hexes: Dictionary = SaveManager.pending_load_data.get("hexes", {})
	if not in_game and saved_hexes.is_empty():
		return
	for setup in PlayerSetup.LIST:
		var is_played = computer_cities.has(setup["id"]) or not person_in_city(setup["id"]).is_empty()
		var owner_id = (
			int(saved_hexes[setup["start_hex"]].get("owner_id", -1)) if saved_hexes.has(setup["start_hex"])
			else MapData.get_hex(setup["start_hex"]).owner_id
		)
		if not is_played and owner_id != -1:
			lost_cities.append(setup["id"])


func _enter_running_game(person: Dictionary) -> void:
	_city_of_token[person["token"]] = person["player_id"]
	seat_changed.emit(person["player_id"])
	_start.rpc_id(person["peer"], person["player_id"])


func _broadcast_lobby() -> void:
	_find_lost_cities()
	var public_people = people.duplicate(true)
	for person in public_people:
		person.erase("token")
	for person in people:
		if _is_remote(person):
			_lobby.rpc_id(person["peer"], public_people, in_game, on_server, computer_cities, lost_cities)
	lobby_changed.emit()


func _is_remote(person: Dictionary) -> bool:
	return person["peer"] != HOST_PEER and person["peer"] != NOBODY


## Kto nie zdążył wybrać, dostaje pierwsze wolne miasto (najchętniej takie,
## którym nie miał grać komputer).
func start_game() -> void:
	if mode == Mode.CLIENT:
		_command.rpc_id(HOST_PEER, "start", 0)
		return
	for person in people:
		if person["player_id"] == -1:
			person["player_id"] = _first_free_city()
			computer_cities.erase(person["player_id"])
	in_game = true
	GameSetup.own_player_id = me().get("player_id", -1)
	for person in people:
		if _is_remote(person) and person["player_id"] != -1:
			_city_of_token[person["token"]] = person["player_id"]
			_start.rpc_id(person["peer"], person["player_id"])
	_broadcast_lobby()
	get_tree().change_scene_to_file(GAME_SCENE)


func _first_free_city() -> int:
	var fallback = -1
	for setup in PlayerSetup.LIST:
		if not person_in_city(setup["id"]).is_empty() or lost_cities.has(setup["id"]):
			continue
		if not computer_cities.has(setup["id"]):
			return setup["id"]
		if fallback == -1:
			fallback = setup["id"]
	return fallback


## --- Polecenia hosta gry na serwerze --------------------------------------------

## "end_round" z numerem kończonej rundy (żeby podwójny klik nie skończył
## dwóch), "release" i "computer_on" / "computer_off" z numerem miasta, "new_game".
func send_command(command: String, value: int = 0) -> void:
	_command.rpc_id(HOST_PEER, command, value)


@rpc("any_peer", "call_remote", "reliable")
func _command(command: String, value: int) -> void:
	if not is_server() or not person_by_peer(multiplayer.get_remote_sender_id()).get("host", false):
		return
	if command == "start" and not in_game:
		start_game()
	elif command in ["computer_on", "computer_off"]:
		set_computer(value, command == "computer_on")
	elif command == "end_round" and in_game and value == TurnManager.round_number:
		round_end_requested.emit()
	elif command == "release" and in_game:
		_release_city(value)
	elif command == "new_game" and in_game:
		new_game_requested.emit()


## Oddaje miasto nieobecnego gracza komputerowi. Potem może je przejąć ktoś inny
## albo ten sam gracz z innego komputera, na którym serwer go nie rozpoznaje.
func _release_city(player_id: int) -> void:
	var person = person_in_city(player_id)
	if person.is_empty() or person["host"]:
		return
	person["player_id"] = -1
	_vacate(player_id)
	loaded_peers.erase(person["peer"])
	if person["peer"] == NOBODY:
		people.erase(person)
	seat_changed.emit(player_id)
	_broadcast_lobby()


## Serwer: koniec obecnej gry, wszyscy wracają do poczekalni ze swoimi miastami.
func back_to_lobby() -> void:
	in_game = false
	loaded_peers.clear()
	_broadcast_lobby()


## --- Rozgrywka ----------------------------------------------------------------

func send_action(action: String, args: Dictionary) -> void:
	_action.rpc_id(HOST_PEER, action, args)


func send_feedback(player_id: int, text: String, sound: String = "") -> void:
	var person = person_in_city(player_id)
	if not person.is_empty() and _is_remote(person):
		_feedback.rpc_id(person["peer"], text, sound)


func send_state(peer: int, changes: Dictionary) -> void:
	var bytes = var_to_bytes(changes)
	_state.rpc_id(peer, bytes.size(), bytes.compress(FileAccess.COMPRESSION_ZSTD))


## Klient: mapa wczytana, można przysłać stan gry.
func report_loaded() -> void:
	_loaded.rpc_id(HOST_PEER)


## --- Czat ---------------------------------------------------------------------

## Wysyła wiadomość albo emotkę (numer z ChatBox.EMOTES). Zwraca false, gdy
## trzeba chwilę odczekać.
func say(text: String, emote: int = -1) -> bool:
	if not _may_speak(multiplayer.get_unique_id(), CHAT_BURST):
		return false
	if mode == Mode.HOST:
		_pass_on(HOST_PEER, text, emote)
	else:
		_talk.rpc_id(HOST_PEER, text, emote)
	return true


## Liczy to nadawca (żeby od razu wiedzieć, że ma zwolnić) i jeszcze raz host
## (bo nadawca może oszukiwać) - ten z zapasem na wiadomości, które sieć
## dostarczyła jedna za drugą.
func _may_speak(peer: int, burst: int) -> bool:
	var credit: Array = _chat_credit.get(peer, [float(burst), 0.0])
	var left = minf(burst, credit[0] + (_now() - credit[1]) / CHAT_REFILL_SEC)
	_chat_credit[peer] = [maxf(left - 1.0, 0.0) if left >= 1.0 else left, _now()]
	return left >= 1.0


## Tylko host: podpisuje wiadomość (nadawca nie może podać się za kogo innego)
## i rozsyła ją do wszystkich.
func _pass_on(peer: int, text: String, emote: int) -> void:
	var person = person_by_peer(peer)
	var is_emote = emote >= 0 and emote < ChatBox.EMOTES.size()
	text = "" if is_emote else _clean_message(text)
	if person.is_empty() or (text == "" and not is_emote):
		return
	var message = {
		"nick": person["nick"], "player_id": person["player_id"], "text": text, "emote": emote if is_emote else -1,
	}
	for other in people:
		if _is_remote(other):
			_talked.rpc_id(other["peer"], [message], true)
	_add_message(message)


func _clean_message(text: String) -> String:
	var result = ""
	for letter in text.left(MESSAGE_MAX_LENGTH):
		var code = letter.unicode_at(0)
		# Znaki sterujące i odwracające kierunek pisma psułyby cudze okno.
		if code >= 32 and not (code >= 127 and code < 160) and not (code >= 0x202A and code <= 0x202E) and not (code >= 0x2066 and code <= 0x2069):
			result += letter
	return result.strip_edges()


func _add_message(message: Dictionary, is_new: bool = true) -> void:
	chat_log.append(message)
	if chat_log.size() > CHAT_LOG_SIZE:
		chat_log.pop_front()
	if is_new:
		message_received.emit(message)


## --- Wiadomości: klient -> host -----------------------------------------------
## Każda pochodzi z cudzego komputera, więc host niczego w niej nie zakłada.

@rpc("any_peer", "call_remote", "reliable")
func _hello(version: int, nick: String, token: String) -> void:
	var peer = multiplayer.get_remote_sender_id()
	if mode != Mode.HOST or not person_by_peer(peer).is_empty():
		return
	if version != GAME_VERSION:
		_reject(peer, "Host ma inną wersję gry. Pobierz tę samą, a w przeglądarce odśwież stronę.")
		return
	token = token.left(64)
	_last_heard[peer] = _now()
	if on_server and _resume(peer, token):
		return
	if people.size() >= PlayerSetup.LIST.size():
		_reject(peer, "Wszystkie miasta są już zajęte.")
		return
	var is_first_on_server = on_server and not people.any(func(person): return person["host"])
	people.append(_new_person(peer, _unique_nick(_clean_nick(nick)), token, is_first_on_server))
	_talked.rpc_id(peer, chat_log, false)
	# Powrót po zerwaniu połączenia: od razu do swojego miasta.
	if not _return_to_own_city(peer):
		_broadcast_lobby()


## Serwer: miejsce nieobecnego gracza cały czas na niego czeka. Nowe połączenie
## zastępuje poprzednie, gdyby tamto jeszcze wisiało (np. druga karta).
func _resume(peer: int, token: String) -> bool:
	for person in people:
		if token == "" or person["token"] != token:
			continue
		var old_peer: int = person["peer"]
		person["peer"] = peer
		if old_peer != NOBODY:
			loaded_peers.erase(old_peer)
			_reject(old_peer, "Ta gra została otwarta w innym oknie.")
		_talked.rpc_id(peer, chat_log, false)
		if in_game and person["player_id"] != -1:
			_start.rpc_id(peer, person["player_id"])
		_broadcast_lobby()
		return true
	return false


func _return_to_own_city(peer: int) -> bool:
	var old_city: int = _city_of_token.get(person_by_peer(peer).get("token", ""), -1)
	if on_server or not in_game or old_city == -1 or not person_in_city(old_city).is_empty():
		return false
	_seat(peer, old_city)
	return true


func _reject(peer: int, reason: String) -> void:
	_rejected.rpc_id(peer, reason)
	await get_tree().create_timer(1.0).timeout  # niech wiadomość zdąży dojść
	if mode == Mode.HOST and multiplayer.get_peers().has(peer):
		multiplayer.multiplayer_peer.disconnect_peer(peer)


@rpc("any_peer", "call_remote", "reliable")
func _claim(player_id: int) -> void:
	if mode == Mode.HOST:
		_seat(multiplayer.get_remote_sender_id(), player_id)


@rpc("any_peer", "call_remote", "reliable")
func _loaded() -> void:
	var peer = multiplayer.get_remote_sender_id()
	if mode == Mode.HOST and in_game and person_by_peer(peer).get("player_id", -1) != -1 and not loaded_peers.has(peer):
		loaded_peers.append(peer)


@rpc("any_peer", "call_remote", "reliable")
func _action(action: String, args: Dictionary) -> void:
	var peer = multiplayer.get_remote_sender_id()
	if mode == Mode.HOST and loaded_peers.has(peer):
		action_received.emit(peer, action, args)


## Nazwy obu wiadomości czatu są alfabetycznie ostatnie celowo: Godot numeruje
## je według alfabetu, a przestawienie `_hello` i `_rejected` sprawiłoby, że gra
## w innej wersji nie pokaże, że wersje się różnią, tylko nie odpowie wcale.
@rpc("any_peer", "call_remote", "reliable")
func _talk(text: String, emote: int) -> void:
	var peer = multiplayer.get_remote_sender_id()
	if mode == Mode.HOST and not person_by_peer(peer).is_empty() and _may_speak(peer, CHAT_BURST + 3):
		_pass_on(peer, text, emote)


## --- Wiadomości: host -> klient -----------------------------------------------

@rpc("authority", "call_remote", "reliable")
func _rejected(reason: String) -> void:
	_fail_join(reason)


@rpc("authority", "call_remote", "reliable")
func _lobby(new_people: Array, game_running: bool, dedicated: bool, computers: Array, lost: Array) -> void:
	people.assign(new_people)
	computer_cities.assign(computers)
	lost_cities.assign(lost)
	in_game = game_running
	on_server = dedicated
	_join_left = 0.0
	if not _in_lobby and (not in_game or me()["player_id"] == -1):
		_in_lobby = true
		get_tree().change_scene_to_file(LOBBY_SCENE)
	lobby_changed.emit()


@rpc("authority", "call_remote", "reliable")
func _start(player_id: int) -> void:
	_join_left = 0.0
	in_game = true
	_in_lobby = false
	GameSetup.own_player_id = player_id
	get_tree().change_scene_to_file(GAME_SCENE)


@rpc("authority", "call_remote", "reliable")
func _state(size: int, bytes: PackedByteArray) -> void:
	if size <= 0 or size > MAX_STATE_BYTES:
		return
	var changes = bytes_to_var(bytes.decompress(size, FileAccess.COMPRESSION_ZSTD))
	if changes is Dictionary:
		state_received.emit(changes)


@rpc("authority", "call_remote", "reliable")
func _feedback(text: String, sound: String) -> void:
	feedback_received.emit(text, sound)


## `are_new` = false: rozmowa sprzed dołączenia, bez powiadamiania o każdej
## wiadomości z osobna.
@rpc("authority", "call_remote", "reliable")
func _talked(messages: Array, are_new: bool) -> void:
	for message: Dictionary in messages:
		_add_message(message, are_new)


## --- Utrzymanie połączenia ----------------------------------------------------

@rpc("any_peer", "call_remote", "reliable")
func _ping() -> void:
	_last_heard[multiplayer.get_remote_sender_id()] = _now()


func _now() -> float:
	return Time.get_ticks_msec() / 1000.0


## WebSocket sam nie zauważy, że komuś padło Wi-Fi, stąd własny "ping".
func _process(delta: float) -> void:
	if mode == Mode.OFF:
		return
	if _join_left > 0.0:
		_join_left -= delta
		if _join_left <= 0.0:
			_fail_join("Nikt nie odpowiada. Sprawdź adres i czy gra hosta albo serwer jest włączony.")
			return
	_ping_left -= delta
	if _ping_left > 0.0:
		return
	_ping_left = PING_INTERVAL_SEC
	for peer in multiplayer.get_peers():
		_ping.rpc_id(peer)
		if not _last_heard.has(peer):
			_last_heard[peer] = _now()
		elif _now() - _last_heard[peer] > SILENCE_LIMIT_SEC:
			if mode == Mode.CLIENT:
				_on_server_disconnected()
				return
			multiplayer.multiplayer_peer.disconnect_peer(peer)
			_on_peer_disconnected(peer)


func _on_connected_to_server() -> void:
	_hello.rpc_id(HOST_PEER, GAME_VERSION, UserSettings.read(NICK_KEY, ""), _own_token())


## Losowy identyfikator tej instalacji - po nim host poznaje powracającego gracza.
func _own_token() -> String:
	var token: String = UserSettings.read(TOKEN_KEY, "")
	if token == "":
		token = Crypto.new().generate_random_bytes(16).hex_encode()
		UserSettings.write(TOKEN_KEY, token)
	return token


func _on_connection_failed() -> void:
	_fail_join("Nie udało się połączyć. Sprawdź adres i czy gra hosta albo serwer jest włączony.")


func _on_server_disconnected() -> void:
	if people.is_empty():
		_on_connection_failed()
		return
	_fail_join(
		"Utracono połączenie z serwerem. Dołącz ponownie, a wrócisz do swojego miasta." if on_server
		else "Utracono połączenie z hostem. Jeśli gra trwa dalej, dołącz ponownie, a wrócisz do swojego miasta."
	)


## Przerywa dołączanie albo trwającą grę i wraca na ekran online z wyjaśnieniem.
func _fail_join(reason: String) -> void:
	var was_inside = not people.is_empty()
	leave()
	if was_inside:
		last_message = reason
		get_tree().change_scene_to_file(ONLINE_SCENE)
	else:
		join_failed.emit(reason)


func _on_peer_disconnected(peer: int) -> void:
	_last_heard.erase(peer)
	_chat_credit.erase(peer)
	if mode != Mode.HOST:
		return
	loaded_peers.erase(peer)
	var person = person_by_peer(peer)
	if person.is_empty():
		return
	if on_server and (person["player_id"] != -1 or person["host"]):
		person["peer"] = NOBODY  # miasto zostaje jego
		_broadcast_lobby()
		return
	people.erase(person)
	_vacate(person["player_id"])
	if in_game and person["player_id"] != -1:
		seat_changed.emit(person["player_id"])
		# Ten sam gracz mógł wrócić, zanim wyszło na jaw zerwanie starego
		# połączenia - czeka wtedy w poczekalni na zwolnienie swojego miasta.
		for waiting in people.duplicate():
			if waiting["player_id"] == -1 and _return_to_own_city(waiting["peer"]):
				return
	_broadcast_lobby()


## --- Adres hosta ----------------------------------------------------------------

## Adresy tego komputera, pod którymi znajdą go gracze w tej samej sieci
## (Wi-Fi albo wspólny VPN).
func local_addresses() -> Array[String]:
	var result: Array[String] = []
	for address in IP.get_local_addresses():
		if address.count(".") == 3 and not address.begins_with("127.") and not address.begins_with("169.254."):
			result.append(_with_port(address))
	return result


func _with_port(address: String) -> String:
	return address if port == DEFAULT_PORT else "%s:%d" % [address, port]


## Prosi router (UPnP) o przepuszczanie graczy do tego komputera. W wątku, bo
## szukanie routera trwa kilka sekund.
func _open_router_port() -> void:
	if OS.has_feature("web"):
		return
	if _upnp_thread != null:
		_upnp_thread.wait_to_finish()  # poprzednia, świeżo porzucona gra
	upnp_status = "Szukam routera..."
	_upnp_thread = Thread.new()
	_upnp_thread.start(_map_router_port.bind(port))


func _map_router_port(mapped_port: int) -> void:
	var upnp = UPNP.new()
	var ok = upnp.discover(2500) == UPNP.UPNP_RESULT_SUCCESS and upnp.get_gateway() != null and upnp.get_gateway().is_valid_gateway()
	if ok:
		# Dzierżawa na dobę, żeby po awarii gry port sam się zamknął; część
		# routerów zna tylko bezterminową (0).
		ok = false
		for lease in [86400, 0]:
			if upnp.add_port_mapping(mapped_port, mapped_port, "Polska - gra online", "TCP", lease) == UPNP.UPNP_RESULT_SUCCESS:
				ok = true
				break
	_on_router_answered.call_deferred(upnp, mapped_port, ok, upnp.query_external_address() if ok else "")


func _on_router_answered(upnp: UPNP, mapped_port: int, ok: bool, address: String) -> void:
	if _upnp_thread != null:
		_upnp_thread.wait_to_finish()
		_upnp_thread = null
	if mode != Mode.HOST:
		if ok:
			upnp.delete_port_mapping(mapped_port, "TCP")
		return
	_upnp = upnp if ok else null
	if ok and is_public(address):
		public_address = _with_port(address)
		upnp_status = ""
	elif ok:
		upnp_status = "Twój dostawca internetu nie daje publicznego adresu. Potrzebny będzie tunel albo VPN (opis w README)."
	else:
		upnp_status = "Router nie otworzył portu sam. Przekieruj w nim port TCP %d na ten komputer albo użyj tunelu lub VPN (opis w README)." % port
	address_changed.emit()


## Czy adres jest osiągalny z internetu (nie domowy i nie współdzielony CGNAT).
static func is_public(address: String) -> bool:
	var parts = address.split(".")
	if parts.size() != 4:
		return false
	var a = int(parts[0])
	var b = int(parts[1])
	return not (
		a in [0, 10, 127] or (a == 172 and b >= 16 and b <= 31) or (a == 192 and b == 168)
		or (a == 100 and b >= 64 and b <= 127) or (a == 169 and b == 254)
	)


func _close_router_port() -> void:
	if _upnp != null:
		_upnp.delete_port_mapping(port, "TCP")
		_upnp = null
