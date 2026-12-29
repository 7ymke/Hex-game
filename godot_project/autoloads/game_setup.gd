extends Node
## Autoload: GameSetup
## Przekazuje wybór, kto prowadzi które miasto, dokonany na ekranie startowym
## (scenes/start_screen.gd) do scenes/game_map_controller.gd, który go
## odczytuje w _setup_players(). Jedyny stan, jaki tu trzymamy - żyje między
## zmianą sceny (start_screen.tscn -> main.tscn), więc autoload, nie zwykły
## węzeł sceny.

## ID graczy (z scripts/player_setup.gd -> PlayerSetup.LIST), których miasta
## prowadzi komputer (scenes/computer_player.gd). W grze są zawsze wszystkie
## miasta. Pusta lista = sami ludzie (np. przy uruchomieniu main.tscn wprost w
## edytorze, z pominięciem ekranu startowego).
var computer_player_ids: Array[int] = []
