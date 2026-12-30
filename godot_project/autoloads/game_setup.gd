extends Node
## Autoload: GameSetup
## Przekazuje wybór, kto prowadzi które miasto, dokonany na ekranie startowym
## (scenes/start_screen.gd) do scenes/game_map_controller.gd, który go
## odczytuje w _setup_players(). Jedyny stan, jaki tu trzymamy - żyje między
## zmianą sceny (start_screen.tscn -> main.tscn), więc autoload, nie zwykły
## węzeł sceny.

## ID graczy (z scripts/player_setup.gd -> PlayerSetup.LIST), których miasta
## prowadzi komputer (scenes/computer_player.gd).
var computer_player_ids: Array[int] = []

## Miasta biorące udział w grze, z człowiekiem albo komputerem. Pusta lista =
## wszystkie (np. przy uruchomieniu main.tscn wprost w edytorze, z pominięciem
## ekranu startowego). W grze online decyduje poczekalnia.
var playing_city_ids: Array[int] = []

## Gra online (autoloads/online_manager.gd): miasto osoby przy TYM komputerze.
var own_player_id = -1

## Ekran wczytywania otwarty z ekranu online: wybrany zapis ma trafić do
## poczekalni, a nie od razu do gry na jednym komputerze.
var hosting_from_save = false


## Przywraca wszystkim autoloadom stan sprzed gry. Potrzebne, odkąd z gry można
## wyjść do menu i zacząć następną bez zamykania programu.
func reset_world() -> void:
	MapData.load_map()
	GameManager.players.clear()
	TurnManager.reset()
	MarketManager.reset()
	RandomEventManager.load_save_state({})
	DiplomacyManager.load_save_state({})
