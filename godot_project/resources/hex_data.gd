class_name HexData
extends Resource
## Dane pojedynczego heksa na mapie. Sekcja 2.1-2.3 GDD.

enum TerrainType {
	UNKNOWN,
	AGRICULTURAL,
	FOREST,
	MOUNTAIN,
	PROTECTED_AREA,
	CITY,
	WATER,
	SEA,
}

enum ResourceType {
	NONE,
	GAS,
	COPPER,
	COAL,
	WOOD,
	FOOD,
	NICKEL,
	OIL,
}

## Trójpoziomowa mgła wojny, per gracz (sekcja 2.2 GDD): UNEXPLORED = całkiem
## zakryty; SEEN = widoczny typ terenu, bez zasobów/budynków/właściciela;
## ANNEXED = w pełni odkryty. Patrz `get_fog_state()`/`set_fog_state()` niżej.
enum FogState {
	UNEXPLORED,
	SEEN,
	ANNEXED,
}

## Co daje właścicielowi obiekt stojący na polu (pole "bonus" w map_data.json).
## Liczby w scripts/game_balance.gd, działanie: `GameManager` (dochód prestiżu,
## obrona zamku) i `MarketManager` (port).
enum Bonus {
	NONE,
	PARK,
	PORT,
	CASTLE,
	HERITAGE,
}

## Krajobraz krainy, w której leży pole (pole "landscape" w map_data.json, z
## podziału na regiony z zpe.gov.pl). Decyduje wyłącznie o wyglądzie: jeziora i
## wzgórza na polach, plaże, ostańce, kształt gór. Numery zna też
## ui/terrain.gdshader.
enum Landscape {
	NONE,
	COAST,
	LAKELAND,
	LOWLAND,
	UPLAND,
	LIMESTONE,
	FOOTHILL,
	MOUNTAIN,
	SEA,
}

const LANDSCAPE_FROM_STRING = {
	"coast": Landscape.COAST,
	"lakeland": Landscape.LAKELAND,
	"lowland": Landscape.LOWLAND,
	"upland": Landscape.UPLAND,
	"limestone": Landscape.LIMESTONE,
	"foothill": Landscape.FOOTHILL,
	"mountain": Landscape.MOUNTAIN,
	"sea": Landscape.SEA,
}

const BONUS_FROM_STRING = {
	"park": Bonus.PARK,
	"port": Bonus.PORT,
	"castle": Bonus.CASTLE,
	"heritage": Bonus.HERITAGE,
}

const TERRAIN_FROM_STRING = {
	"unknown": TerrainType.UNKNOWN,
	"agricultural": TerrainType.AGRICULTURAL,
	"forest": TerrainType.FOREST,
	"mountain": TerrainType.MOUNTAIN,
	"protected_area": TerrainType.PROTECTED_AREA,
	"city": TerrainType.CITY,
	"water": TerrainType.WATER,
	"sea": TerrainType.SEA,
}

const RESOURCE_FROM_STRING = {
	"none": ResourceType.NONE,
	"gas": ResourceType.GAS,
	"copper": ResourceType.COPPER,
	"coal": ResourceType.COAL,
	"wood": ResourceType.WOOD,
	"food": ResourceType.FOOD,
	"nickel": ResourceType.NICKEL,
	"oil": ResourceType.OIL,
}

## Polskie nazwy zasobów do UI (panel surowców gracza, koszty budynków w
## Karcie Miasta...) - NONE celowo pominięte, nie ma sensu pokazywać go
## graczowi. Kolejność kluczy = kolejność wyświetlania.
const RESOURCE_DISPLAY_NAMES = {
	ResourceType.GAS: "Gaz",
	ResourceType.COPPER: "Miedź",
	ResourceType.COAL: "Węgiel",
	ResourceType.WOOD: "Drewno",
	ResourceType.FOOD: "Żywność",
	ResourceType.NICKEL: "Nikiel",
	ResourceType.OIL: "Ropa",
}


const TERRAIN_DISPLAY_NAMES = {
	TerrainType.UNKNOWN: "nieznany",
	TerrainType.AGRICULTURAL: "pola uprawne",
	TerrainType.FOREST: "las",
	TerrainType.MOUNTAIN: "góry",
	TerrainType.PROTECTED_AREA: "obszar chroniony",
	TerrainType.CITY: "miasto",
	TerrainType.WATER: "jezioro",
	TerrainType.SEA: "morze",
}


## Formatuje słownik kosztów (ResourceType(int) -> ilość(float), ten sam
## kształt co Building.required_resources i SkillData.required_resources) do
## czytelnego tekstu UI, np. "Drewno: 10, Węgiel: 5" - współdzielone przez
## Kartę Miasta (city_card_panel.gd) i Drzewko Umiejętności
## (skill_tree_panel.gd), bo oba pokazują koszty w dokładnie tym samym
## formacie.
static func format_resource_costs(costs: Dictionary) -> String:
	if costs.is_empty():
		return "brak"
	var parts: Array[String] = []
	for res_type in costs:
		parts.append("%s: %.0f" % [RESOURCE_DISPLAY_NAMES.get(res_type, "?"), costs[res_type]])
	return ", ".join(parts)

## Koszt ruchu terenowego w punktach ruchu (sekcja 2.4 GDD)
const MOVEMENT_COST = {
	TerrainType.UNKNOWN: 1,
	TerrainType.AGRICULTURAL: 1,
	TerrainType.FOREST: 2,
	TerrainType.MOUNTAIN: 3,
	TerrainType.PROTECTED_AREA: 1,
	TerrainType.CITY: 1,
	TerrainType.WATER: -1,  # -1 = niedostępne dla ruchu lądowego
	TerrainType.SEA: 2,  # pole z platformą wiertniczą - dopływa się kutrem
}

@export var hex_id: String = ""
@export var axial_q: int = 0
@export var axial_r: int = 0
@export var latitude: float = 0.0
@export var longitude: float = 0.0

@export var terrain_type: TerrainType = TerrainType.UNKNOWN
@export var resource_type: ResourceType = ResourceType.NONE
@export var label_raw: String = ""  # nazwa pola/obiektu (tools/generate_map.py)

## Rodzaj obiektu stojącego na tym polu ("park_peak", "power_coal",
## "castle"...) albo "" - decyduje wyłącznie o wyglądzie kafelka (co daje, mówi `bonus`), patrz
## HexMapView._tile_name()/_building_tile_name().
@export var kind: String = ""

## Mezoregion, w którym leży pole ("Żuławy Wiślane") - patrz
## MapData.macroregion_of().
@export var region: String = ""
@export var landscape: Landscape = Landscape.NONE

## Bonus dla właściciela - patrz enum Bonus.
@export var bonus: Bonus = Bonus.NONE

## Poziom zasobu (%) - używany głównie dla lasów (sekcja 6.1 GDD).
## Dla pozostałych zasobów strategicznych na razie bez znaczenia (stały dochód, sekcja 6).
@export var resource_level: float = 100.0

## Czy pole leśne aktualnie generuje prestiż (fałsz po przekroczeniu progu 60%, sekcja 6.1)
@export var generates_prestige: bool = true

@export var building: Building = null
## Zniszczony (kopalnia, zakład, port) albo jeszcze niezbudowany (gospodarstwo) -
## tak czy inaczej nie działa, patrz is_unbuilt().
@export var building_damaged: bool = false

## -1 = niczyj
@export var owner_id: int = -1

## Czy to heks stolicy (miasta startowego) jakiegoś gracza - ustawiane raz w
## game_map_controller._setup_players() dla każdego `start_hex` z
## PlayerSetup.LIST. Stolice są chronione przed przejęciem siłą (PvP) -
## patrz GameManager.attempt_takeover().
@export var is_capital: bool = false

## Stan mgły wojny per gracz: player_id(int) -> FogState.
## Nie eksportowane celowo - stan rozgrywki, nie dane startowe heksa.
var fog_state: Dictionary = {}

## Czy ten heks aktualnie płonie (wydarzenie losowe "Pożar lasu",
## autoloads/random_event_manager.gd) - jak `fog_state`, stan rozgrywki, nie
## dane startowe, więc też nie eksportowane.
var is_on_fire: bool = false


func get_fog_state(player_id: int) -> FogState:
	return fog_state.get(player_id, FogState.UNEXPLORED)


func set_fog_state(player_id: int, state: FogState) -> void:
	fog_state[player_id] = state


## Puste pole, na którym można dopiero zbudować gospodarstwo. Zdarzenia losowe
## psują tylko kopalnie, więc niedziałające gospodarstwo zawsze znaczy
## "jeszcze nie zbudowane".
func is_unbuilt() -> bool:
	return building != null and building_damaged and building.is_farm()


## Zniszczony obiekt z mapy, który trzeba naprawić.
func is_ruined() -> bool:
	return building != null and building_damaged and not building.is_farm()


## Bonus działający w tej chwili: port trzeba najpierw naprawić, reszta
## obiektów działa od razu po zajęciu pola.
func get_active_bonus() -> Bonus:
	return Bonus.NONE if building != null and building_damaged else bonus


## Jednozdaniowy opis bonusu do UI, "" gdy pole żadnego nie daje.
func describe_bonus() -> String:
	match bonus:
		Bonus.PARK:
			return "+%d prestiżu co rundę" % GameBalance.PARK_PRESTIGE_PER_ROUND
		Bonus.HERITAGE:
			return "+%d prestiżu co rundę" % GameBalance.HERITAGE_PRESTIGE_PER_ROUND
		Bonus.PORT:
			return "port - lepsze ceny na rynku i większy limit handlu"
		Bonus.CASTLE:
			return "zamek - trudniej przejąć to pole i sąsiednie"
	return ""


func is_forest() -> bool:
	return terrain_type == TerrainType.FOREST


func is_protected() -> bool:
	return terrain_type == TerrainType.PROTECTED_AREA


## Czy to pole rolnicze - jego dochód (żywność) zależy od aktualnej pory roku,
## patrz GameBalance.SEASON_FOOD_MULTIPLIER i
## TurnManager._process_resource_income().
func is_agricultural() -> bool:
	return terrain_type == TerrainType.AGRICULTURAL


func get_movement_cost() -> int:
	return MOVEMENT_COST.get(terrain_type, 1)


func is_passable() -> bool:
	return get_movement_cost() > 0


## Tworzy HexData z jednego wpisu wczytanego z map_data.json (patrz tools/generate_map.py)
static func from_dict(d: Dictionary) -> HexData:
	var hex = HexData.new()
	hex.hex_id = d.get("id", "")
	hex.axial_q = d.get("q", 0)
	hex.axial_r = d.get("r", 0)
	hex.latitude = d.get("lat", 0.0)
	hex.longitude = d.get("lon", 0.0)
	hex.terrain_type = TERRAIN_FROM_STRING.get(d.get("terrain", "unknown"), TerrainType.UNKNOWN)
	hex.resource_type = RESOURCE_FROM_STRING.get(d.get("resource", "none"), ResourceType.NONE)
	hex.resource_level = d.get("resource_level", 100.0)
	hex.label_raw = d.get("label_raw", "")
	hex.kind = d.get("kind", "")
	hex.region = d.get("region", "")
	hex.landscape = LANDSCAPE_FROM_STRING.get(d.get("landscape", ""), Landscape.NONE)
	hex.bonus = BONUS_FROM_STRING.get(d.get("bonus", ""), Bonus.NONE)
	return hex
