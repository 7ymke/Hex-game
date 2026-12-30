extends Node
## Autoload: MapData
## Wczytuje siatkę heksów z data/map_data.json (wygenerowanego przez
## tools/generate_map.py) i udostępnia
## dostęp do niej po ID oraz po współrzędnych osiowych.

const MAP_DATA_PATH = "res://data/map_data.json"

var hexes: Dictionary = {}          # hex_id(String) -> HexData
var _by_axial: Dictionary = {}      # Vector2i(q, r) -> hex_id(String), indeks pomocniczy

## Rzeki: [{"name", "width", "points" (x, y, x, y... w pikselach mapy)}].
var rivers: Array = []
## Współrzędne (q, r) spoza mapy, w których zaczyna się Bałtyk - plaże.
var sea_cells: Array[Vector2i] = []
var _macroregions: Dictionary = {}  # mezoregion(String) -> makroregion(String)


func _ready() -> void:
	load_map()


func load_map() -> void:
	hexes.clear()
	_by_axial.clear()

	if not FileAccess.file_exists(MAP_DATA_PATH):
		push_warning("MapData: brak pliku %s - mapa nie została wczytana." % MAP_DATA_PATH)
		return

	var file = FileAccess.open(MAP_DATA_PATH, FileAccess.READ)
	var text = file.get_as_text()
	file.close()

	var parsed = JSON.parse_string(text)
	if parsed == null or not parsed.has("hexes"):
		push_error("MapData: nie udało się sparsować %s" % MAP_DATA_PATH)
		return

	for hex_dict in parsed["hexes"]:
		var hex = HexData.from_dict(hex_dict)
		if hex.hex_id == "":
			continue
		_attach_building(hex, hex_dict.get("building"))
		hexes[hex.hex_id] = hex
		_by_axial[Vector2i(hex.axial_q, hex.axial_r)] = hex.hex_id

	rivers = parsed.get("rivers", [])
	_macroregions = parsed.get("macroregions", {})
	sea_cells.clear()
	for cell in parsed.get("sea", []):
		sea_cells.append(Vector2i(int(cell[0]), int(cell[1])))

	print("MapData: wczytano %d heksów z %s" % [hexes.size(), MAP_DATA_PATH])


## Budynki znalezione na mapie - cel gry to "znajdowanie budynków na mapie,
## żeby je naprawić i dostawać materiały" (sekcja 2.3/3 GDD). `building_dict`
## pochodzi z pola "building" w map_data.json, wygenerowanego przez
## tools/generate_map.py (dawniej klasyfikacja etykiety KML - gazoport, huta,
## kopalnia, zakłady, ale też zwykłe "obszar rolniczy", bo sekcja 6 GDD każe
## KAŻDEMU posiadanemu heksowi z zasobem dawać dochód, nie tylko fabrykom).
## `null`, jeśli etykieta nie wskazywała na żaden realny obiekt gospodarczy
## (np. strefa chroniona, miasto, czysty las, atrakcja/UNESCO) - taki heks
## zostaje bez budynku, tak jak dotąd.
##
## Obiekty z mapy (kopalnie, zakłady, port) stoją zniszczone i trzeba je
## naprawić, a gospodarstwa jeszcze nie ma - gracz buduje je od zera
## (HexData.is_unbuilt()).
func _attach_building(hex: HexData, building_dict) -> void:
	if building_dict == null:
		return

	var building = Building.new()
	building.building_name = building_dict.get("name", hex.label_raw)
	building.produced_resource = HexData.RESOURCE_FROM_STRING.get(
		building_dict.get("produces_resource", "none"), HexData.ResourceType.NONE
	)
	# RESOURCE_NODE (gazoport/kopalnia/gospodarstwo) jeśli produkuje jakiś
	# zasób, INDUSTRIAL (huta/fabryka/zakłady) jeśli to obiekt przemysłowy
	# bez dopasowanego surowca - patrz classify_building() w konwerterze.
	building.building_type = (
		Building.BuildingType.RESOURCE_NODE
		if building.produced_resource != HexData.ResourceType.NONE
		else Building.BuildingType.INDUSTRIAL
	)
	building.produced_amount_per_turn = GameBalance.BUILDING_RESOURCE_INCOME_PER_TURN
	var cost: Array = GameBalance.REPAIR_COST[building.produced_resource]
	building.required_money = cost[0]
	building.required_resources = {HexData.ResourceType.WOOD: cost[1]}
	hex.building = building
	hex.building_damaged = true


## Makroregion pola ("Pobrzeże Gdańskie") albo "", gdy pole leży na morzu.
func macroregion_of(hex: HexData) -> String:
	return _macroregions.get(hex.region, "")


## Opis krainy do UI: "Żuławy Wiślane (Pobrzeże Gdańskie)".
func describe_region(hex: HexData) -> String:
	var macroregion = macroregion_of(hex)
	return hex.region if macroregion in ["", hex.region] else "%s (%s)" % [hex.region, macroregion]


func get_hex(hex_id: String) -> HexData:
	return hexes.get(hex_id, null)


func get_hex_at(q: int, r: int) -> HexData:
	var id: String = _by_axial.get(Vector2i(q, r), "")
	if id == "":
		return null
	return hexes[id]


## Sąsiedzi w siatce "flat-top", offset "even-q" (sekcja 2.1 GDD) - patrz
## matematyka w scripts/hex_grid_utils.gd (HexGridUtils).
func get_neighbors(hex_id: String) -> Array[HexData]:
	var hex = get_hex(hex_id)
	var result: Array[HexData] = []
	if hex == null:
		return result

	for coord in HexGridUtils.offset_neighbors(hex.axial_q, hex.axial_r):
		var neighbor = get_hex_at(coord.x, coord.y)
		if neighbor != null:
			result.append(neighbor)
	return result
