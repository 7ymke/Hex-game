class_name PlayerSetup
extends RefCounted
## List of the hotseat starting players - id, name, city, base hex, token
## color. Shared source of truth for scenes/start_screen.gd (city selection
## before the game starts) and scenes/game_map_controller.gd (player
## registration) - so both places always agree on which cities, ID order,
## and colors exist.
##
## All 6 cities from GDD section 7. The optional "sprite" key (a res://...
## path) swaps the default circle for a token image - see
## Unit.sprite_texture in unit.gd. Without this key, a circle in "color" is
## drawn instead.
const LIST = [
	{"id": 1, "name": "Gracz 1", "city": "Wrocław", "start_hex": "H18", "color": Color(0.87, 0.18, 0.16)},
	{"id": 2, "name": "Gracz 2", "city": "Szczecin", "start_hex": "B7", "color": Color(0.16, 0.42, 0.90)},
	{"id": 3, "name": "Gracz 3", "city": "Warszawa", "start_hex": "R13", "color": Color(0.10, 0.78, 0.45)},
	{"id": 4, "name": "Gracz 4", "city": "Kraków", "start_hex": "O22", "color": Color(1.0, 0.56, 0.08)},
	{"id": 5, "name": "Gracz 5", "city": "Gdańsk", "start_hex": "L3", "color": Color(0.62, 0.26, 0.86)},
	{"id": 6, "name": "Gracz 6", "city": "Poznań", "start_hex": "H12", "color": Color(0.08, 0.80, 0.86)},
]


## Name shown in the game: "Gracz 2" for a person, "Komputer 2" for a
## computer-controlled city.
static func display_name(setup: Dictionary, is_computer: bool) -> String:
	return "Komputer %d" % setup["id"] if is_computer else setup["name"]
