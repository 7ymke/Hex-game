class_name ComputerPlayer
extends RefCounted
## Gracz komputerowy - wykonuje całą turę jednego gracza z `is_computer`, tuż
## przed rozliczeniem rundy (game_map_controller._play_computer_turns()).
##
## Gra dokładnie według tych samych zasad co człowiek: woła te same funkcje
## GameManager / MarketManager / DiplomacyManager, płaci te same punkty ruchu i
## NIE zagląda pod mgłę - ocenia pola tylko po tym, co widać na mapie
## (`_hex_value()`). Nie ma żadnych premii ani własnych zasobów.
##
## Celowo bez pamięci między rundami: każda tura jest planowana od zera z
## aktualnego stanu gry, więc zapis i odczyt gry nie musi nic o nim wiedzieć.

const TERRAIN_VALUE = {
	HexData.TerrainType.PROTECTED_AREA: 5.0,
	HexData.TerrainType.FOREST: 4.0,
	HexData.TerrainType.AGRICULTURAL: 3.5,
	HexData.TerrainType.MOUNTAIN: 0.5,
	HexData.TerrainType.SEA: 0.5,
}

## Jak bardzo komputer chce danej umiejętności - w tych samych jednostkach co
## prestiż za zabytki miasta (10-35), z którymi umiejętności konkurują.
const SKILL_VALUE = {
	"extra_unit": 90.0,
	"movement_stamina": 55.0,
	"territorial_logistics": 45.0,
	"industrial_development": 40.0,
	"advanced_logging": 20.0,
	"fortifications": 20.0,
	"reconnaissance": 15.0,
	"road_infrastructure": 8.0,
	"crisis_management": 8.0,
}

## Ile mniej więcej oszczędza co rundę port (tańszy handel).
const PORT_VALUE = 60.0

var _map  # GameMapController (scena główna nie ma class_name)
var _player: PlayerData


func _init(map_controller, player: PlayerData) -> void:
	_map = map_controller
	_player = player


func take_turn() -> void:
	_answer_diplomacy()
	_manage_hexes()
	_spend_resources()
	for unit: Unit in _map.player_units[_player.player_id].duplicate():
		await _play_unit(unit)
	_manage_hexes()  # pola zajęte w tej turze można naprawić od razu


## --- Dyplomacja -------------------------------------------------------------

## Pakt przyjmuje, chyba że sam ma wyraźną przewagę i wolałby atakować. Sam
## proponuje go co kilka rund silniejszym sąsiadom.
func _answer_diplomacy() -> void:
	for other: PlayerData in GameManager.players.values():
		if other == _player or DiplomacyManager.has_pact(_player.player_id, other.player_id):
			continue
		var proposer = DiplomacyManager.pending_proposer(_player.player_id, other.player_id)
		if proposer == other.player_id:
			if _player.prestige > other.prestige * GameBalance.COMPUTER_PACT_REFUSAL_MARGIN:
				DiplomacyManager.cancel_proposal(_player.player_id, other.player_id)
			else:
				DiplomacyManager.accept_proposal(_player.player_id, other.player_id)
		elif (
			proposer == -1 and other.prestige > _player.prestige and _borders_with(other.player_id)
			and (TurnManager.round_number + _player.player_id) % GameBalance.COMPUTER_PACT_PROPOSAL_INTERVAL == 0
		):
			DiplomacyManager.send_proposal(_player.player_id, other.player_id)


func _borders_with(other_id: int) -> bool:
	for hex in _own_hexes():
		for neighbor in MapData.get_neighbors(hex.hex_id):
			if neighbor.owner_id == other_id:
				return true
	return false


## --- Własne pola ------------------------------------------------------------

func _own_hexes() -> Array[HexData]:
	var result: Array[HexData] = []
	for hex: HexData in MapData.hexes.values():
		if hex.owner_id == _player.player_id:
			result.append(hex)
	return result


## Gasi pożary, tnie las tylko do bezpiecznego progu i stawia budynki na nogi.
func _manage_hexes() -> void:
	# Zapas 1 p.p. nad progiem, żeby zaokrąglenia nie naliczyły kary.
	var keep = GameBalance.FOREST_SAFE_THRESHOLD_PERCENT + _player.forest_safe_threshold_bonus + 1.0
	for hex in _own_hexes():
		if hex.is_on_fire:
			RandomEventManager.extinguish_fire(hex.hex_id, _player.player_id)
		elif hex.is_forest() and hex.resource_level > keep + 5.0:
			GameManager.harvest_forest(hex.hex_id, _player.player_id, 100.0 * (1.0 - keep / hex.resource_level))
	_repair_buildings()


## Naprawia i buduje po kolei to, co najszybciej się zwróci, a brakujące pieniądze i
## drewno zdobywa na rynku. Budynki, które nic nie dają, zostawia.
func _repair_buildings() -> void:
	var waiting = _own_hexes().filter(func(hex):
		return hex.building != null and hex.building_damaged and not hex.is_protected() and _repair_profit(hex) > 0.0
	)
	waiting.sort_custom(func(a, b): return _repair_profit(a) > _repair_profit(b))
	for hex: HexData in waiting:
		var building = hex.building
		if not _player.can_afford(building.required_resources, building.required_money):
			_trade_toward(building.required_resources, building.required_money)
		GameManager.repair_building(hex.hex_id, _player.player_id)


## Jaka część kosztu naprawy albo budowy wraca co rundę.
func _repair_profit(hex: HexData) -> float:
	var income = PORT_VALUE if hex.bonus == HexData.Bonus.PORT else 0.0
	var resource = hex.building.produced_resource
	if resource != HexData.ResourceType.NONE:
		income += hex.building.produced_amount_per_turn * MarketManager.get_current_price(resource)
	return income / (hex.building.required_money + _market_value(hex.building.required_resources))


## --- Zakupy i handel --------------------------------------------------------

## Wybiera najbardziej opłacalny zakup, a brakujące surowce zdobywa na rynku:
## sprzedaje to, czego zakup nie wymaga, i dokupuje braki.
func _spend_resources() -> void:
	if (TurnManager.round_number + _player.player_id) % GameBalance.COMPUTER_PURCHASE_INTERVAL != 0:
		return
	var goal = _best_goal()
	if goal.is_empty():
		return
	if not _player.can_afford(goal["costs"]):
		_trade_toward(goal["costs"])
	if _player.can_afford(goal["costs"]):
		_buy_goal(goal)


func _best_goal() -> Dictionary:
	var best = {}
	var best_score = 0.0
	for building: Building in CityBuildingsData.get_buildings(_player.starting_city):
		if not _player.unlocked_city_buildings.has(building.building_name):
			var score = building.prestige_value / _market_value(building.required_resources)
			if score > best_score:
				best_score = score
				best = {"building": building, "costs": building.required_resources}
	for skill: SkillData in SkillTreeData.get_skills():
		if not _player.unlocked_skills.has(skill.skill_id):
			var score = SKILL_VALUE.get(skill.skill_id, 10.0) / _market_value(skill.required_resources)
			if score > best_score:
				best_score = score
				best = {"skill": skill, "costs": skill.required_resources}
	return best


func _market_value(costs: Dictionary) -> float:
	var total = 1.0
	for resource in costs:
		total += costs[resource] * MarketManager.get_current_price(resource)
	return total


func _buy_goal(goal: Dictionary) -> void:
	if goal.has("building"):
		GameManager.unlock_city_building(_player.player_id, goal["building"])
	elif GameManager.unlock_skill(_player.player_id, goal["skill"])["success"]:
		_map.apply_skill_to_units(_player, goal["skill"])


func _trade_toward(costs: Dictionary, money_cost: float = 0.0) -> void:
	var missing_money = money_cost - _player.money
	for resource in costs:
		var missing = maxf(0.0, costs[resource] - _player.get_resource_amount(resource))
		missing_money += missing * MarketManager.get_trade_prices(resource, _player.player_id)["buy_price"]

	for resource in MarketBalance.RESOURCE_PARAMS:
		if missing_money <= 0.0:
			break
		var price = MarketManager.get_trade_prices(resource, _player.player_id)["sell_price"]
		var surplus = _player.get_resource_amount(resource) - costs.get(resource, 0.0)
		missing_money -= price * _trade(resource, MarketManager.DIRECTION_SELL, minf(surplus, ceilf(missing_money / price)))

	for resource in costs:
		var price = MarketManager.get_trade_prices(resource, _player.player_id)["buy_price"]
		var missing = ceilf(costs[resource] - _player.get_resource_amount(resource))
		_trade(resource, MarketManager.DIRECTION_BUY, minf(missing, (_player.money - money_cost) / price))


## Zwraca, ile sztuk faktycznie kupiono/sprzedano (limit rundy ucina resztę).
func _trade(resource: HexData.ResourceType, direction: String, wanted: float) -> float:
	var player_id = _player.player_id
	var left = MarketManager.get_trade_limit(resource, player_id) - MarketManager.get_traded_this_round(player_id, resource, direction)
	var amount = floorf(minf(wanted, left))
	if amount < 1.0:
		return 0.0
	return amount if MarketManager.attempt_trade(player_id, resource, direction, amount)["success"] else 0.0


## --- Ludziki ----------------------------------------------------------------

## Chodzi i anektuje, dopóki starcza punktów ruchu na kolejny krok.
func _play_unit(unit: Unit) -> void:
	unit.auto_annex = true
	var may_raid = (
		TurnManager.round_number >= GameBalance.COMPUTER_RAID_FIRST_ROUND
		and randf() < GameBalance.COMPUTER_RAID_CHANCE
	)
	while true:
		var points_before = unit.movement_points_current
		var reach = _measure_reach(unit)
		var raid = _pick_raid(unit, reach) if may_raid else ""
		var target = raid if raid != "" else _pick_target(unit, reach)
		if target == "" and not _map.needs_auto_annex(unit):
			return
		await _map.move_unit(unit, _path_to(target, reach), target)
		if raid != "" and unit.current_hex_id == raid:
			_map.take_over(raid, _player.player_id, unit)
			may_raid = false
		if unit.movement_points_current == points_before:
			return


## Dijkstra po polach, które ten gracz już widział: hex_id -> {cost, from}.
func _measure_reach(unit: Unit) -> Dictionary:
	var blocked = _map.blocked_hexes_for(_player.player_id)
	var reach = {unit.current_hex_id: {"cost": 0, "from": ""}}
	var by_cost: Array = [[unit.current_hex_id]]  # koszty to małe liczby całkowite
	var cost = 0
	while cost < by_cost.size():
		for hex_id in by_cost[cost]:
			if reach[hex_id]["cost"] < cost:
				continue  # znaleziona w międzyczasie krótsza droga
			for neighbor in MapData.get_neighbors(hex_id):
				if not neighbor.is_passable() or blocked.has(neighbor.hex_id):
					continue
				if neighbor.get_fog_state(_player.player_id) == HexData.FogState.UNEXPLORED:
					continue
				var total = cost + _map.movement_cost_for(neighbor, _player.player_id)
				if reach.has(neighbor.hex_id) and reach[neighbor.hex_id]["cost"] <= total:
					continue
				reach[neighbor.hex_id] = {"cost": total, "from": hex_id}
				while by_cost.size() <= total:
					by_cost.append([])
				by_cost[total].append(neighbor.hex_id)
		cost += 1
	return reach


func _path_to(target: String, reach: Dictionary) -> Array[String]:
	var path: Array[String] = []
	var hex_id = target
	while hex_id != "" and reach[hex_id]["from"] != "":
		path.push_front(hex_id)
		hex_id = reach[hex_id]["from"]
	return path


## Najlepsze wolne pole przy własnym terenie: wartość podzielona przez drogę z
## aneksją. Gdy nie ma czego zająć, idzie odkrywać mapę.
func _pick_target(unit: Unit, reach: Dictionary) -> String:
	var annex_cost = _map.annex_cost_for(_player.player_id)
	var best = ""
	var best_score = 0.0
	var frontier = ""
	for hex_id in reach:
		var hex = MapData.get_hex(hex_id)
		if hex_id != unit.current_hex_id and _touches_unexplored(hex_id):
			if frontier == "" or reach[hex_id]["cost"] < reach[frontier]["cost"]:
				frontier = hex_id
		if hex.owner_id != -1 or not GameManager.has_adjacent_owned_hex(hex_id, _player.player_id):
			continue
		if _is_targeted_by_other_unit(hex_id, unit):
			continue
		var score = _hex_value(hex) / (reach[hex_id]["cost"] + annex_cost)
		if score > best_score:
			best_score = score
			best = hex_id
	return best if best != "" else frontier


## Tylko to, co widać na mapie bez aneksji: rodzaj terenu i czy pole otwiera
## drogę w nieznane (tam mogą stać kopalnie i zabytki).
func _hex_value(hex: HexData) -> float:
	var value = TERRAIN_VALUE.get(hex.terrain_type, 0.5)
	return value + (0.6 if _touches_unexplored(hex.hex_id) else 0.0)


func _touches_unexplored(hex_id: String) -> bool:
	for neighbor in MapData.get_neighbors(hex_id):
		if neighbor.get_fog_state(_player.player_id) == HexData.FogState.UNEXPLORED:
			return true
	return false


func _is_targeted_by_other_unit(hex_id: String, unit: Unit) -> bool:
	for other: Unit in _map.player_units[_player.player_id]:
		if other != unit and other.current_hex_id == hex_id:
			return true
	return false


## Pole rywala do przejęcia w TEJ rundzie albo "" - najcenniejsze, na które
## wystarcza przewagi prestiżu. Celowo nie "najsłabiej bronione", bo wtedy
## wszystkie komputery naraz rzucałyby się na najsłabszego gracza.
func _pick_raid(unit: Unit, reach: Dictionary) -> String:
	var budget = unit.movement_points_current - _map.annex_cost_for(_player.player_id)
	var best = ""
	var best_value = 0.0
	for hex_id in reach:
		var hex = MapData.get_hex(hex_id)
		if reach[hex_id]["cost"] > budget or hex.owner_id == -1 or hex.owner_id == _player.player_id or hex.is_capital:
			continue
		if DiplomacyManager.has_pact(_player.player_id, hex.owner_id):
			continue
		if not GameManager.has_adjacent_owned_hex(hex_id, _player.player_id):
			continue
		if _player.prestige <= GameManager.get_takeover_defense(hex) * GameBalance.COMPUTER_RAID_PRESTIGE_MARGIN:
			continue
		var value = _hex_value(hex) + randf()
		if value > best_value:
			best_value = value
			best = hex_id
	return best
