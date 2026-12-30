extends Node
## Autoload: GameManager
## Player registry and core gameplay actions: annexation, forest harvesting,
## territory takeover. All prestige changes go through here - implementation
## plan section 7 ("centralized prestige-change function").
##
## Balance constants (thresholds, penalties, costs) now live in
## scripts/game_balance.gd - tweak them there.

var players: Dictionary = {}  # player_id(int) -> PlayerData


func register_player(player_data: PlayerData) -> void:
	players[player_data.player_id] = player_data


func get_player(player_id: int) -> PlayerData:
	return players.get(player_id, null)


## Centralized prestige change - implementation plan section 7.
func change_prestige(player_id: int, delta: int) -> void:
	var player = get_player(player_id)
	if player == null:
		return
	player.modify_prestige(delta)


## Annexation - GDD section 2.2/3: entering a hex and annexing it are separate
## actions; this call represents the annexation action itself, performed
## while standing on the hex (unlike the rest of the field actions, which
## after the update work from any distance on already-annexed territory -
## see game_map_controller.gd, the "field actions" section).
##
## The movement-point cost (GDD section 2.2) is checked and deducted BEFORE
## calling this function, at the game_map_controller.gd level - because MP
## now belongs to a specific unit (a scene node), not to the player, and
## GameManager deliberately knows nothing about units/the scene.
##
## Annexing a protected area by itself no longer incurs a prestige penalty
## (update) - the penalty is only charged once someone actually builds/
## repairs a building on such terrain (see `repair_building`).
##
## Update: a hex can ONLY be annexed if it's adjacent to a hex already owned
## by the same player (territory must grow contiguously, not "jump" around
## the map) - `require_adjacency` defaults to true. The only exception is the
## INITIAL annexation of a player's capital (`game_map_controller._setup_players()`),
## where the player doesn't own anything yet, so the adjacency requirement
## would be impossible to satisfy - that call explicitly passes `false`.
func annex_hex(hex_id: String, player_id: int, require_adjacency: bool = true) -> Dictionary:
	var hex = MapData.get_hex(hex_id)
	if hex == null:
		return {"success": false, "reason": "hex_not_found"}
	if hex.owner_id != -1:
		return {"success": false, "reason": "already_owned"}
	if not hex.is_passable():
		return {"success": false, "reason": "impassable"}
	if require_adjacency and not has_adjacent_owned_hex(hex_id, player_id):
		return {"success": false, "reason": "not_adjacent"}

	hex.owner_id = player_id
	hex.set_fog_state(player_id, HexData.FogState.ANNEXED)

	return {"success": true, "terrain": hex.terrain_type, "resource": hex.resource_type}


## Whether `hex_id` has at least one neighbor owned by `player_id` - the
## condition for annexation (above) and the basis for the "Zaanektuj" (annex)
## button's state in game_map_controller.gd (`_can_annex_selected_hex()`), so
## the UI and the actual rule always agree.
func has_adjacent_owned_hex(hex_id: String, player_id: int) -> bool:
	for neighbor in MapData.get_neighbors(hex_id):
		if neighbor.owner_id == player_id:
			return true
	return false


## Forest harvesting - GDD section 6.1.
## harvest_percent: what % of the hex's CURRENT resource level (not of 100%!)
## the player harvests.
func harvest_forest(hex_id: String, player_id: int, harvest_percent: float) -> Dictionary:
	var hex = MapData.get_hex(hex_id)
	var player = get_player(player_id)

	if hex == null or player == null:
		return {"success": false, "reason": "invalid_hex_or_player"}
	if not hex.is_forest():
		return {"success": false, "reason": "not_a_forest_hex"}
	if hex.owner_id != player_id:
		return {"success": false, "reason": "not_owner"}

	harvest_percent = clampf(harvest_percent, 0.0, 100.0)

	# Resource: always granted per the player's choice, regardless of penalty.
	# IMPORTANT: the harvested amount comes off the hex's resource_level (GDD
	# section 6.1 - "how much wood is currently AVAILABLE to harvest") -
	# without this deduction the forest would never deplete and would give
	# the same amount of wood forever, independent of the regrowth in
	# turn_manager.gd.
	var wood_gained: float = hex.resource_level * (harvest_percent / 100.0)
	hex.resource_level -= wood_gained
	player.add_resource(HexData.ResourceType.WOOD, wood_gained)

	# Prestige: penalty (and disabling generation) whenever an ACTUAL harvest
	# (wood_gained > 0) leaves the hex's resource_level BELOW the safe
	# threshold - update: previously this looked at how big a bite the
	# harvest_percent itself was (e.g. 50% was always safe, even if it
	# dropped an already-depleted hex from 55% to 27%); now it looks at the
	# resulting STOCK LEVEL after harvesting, which is what "sustainable" is
	# actually about - cutting is only safe if the forest still has a
	# healthy amount of resource left afterwards, however much of it was
	# taken to get there. The threshold is raised by any skill-tree bonus
	# (skill "advanced_logging" - see scripts/skill_tree_data.gd), 0.0 by
	# default.
	var safe_threshold = GameBalance.FOREST_SAFE_THRESHOLD_PERCENT + player.forest_safe_threshold_bonus
	var shortfall: float = safe_threshold - hex.resource_level
	var prestige_penalty = 0
	if wood_gained > 0.0 and shortfall > 0.0:
		prestige_penalty = roundi(shortfall * GameBalance.FOREST_OVERHARVEST_PENALTY_PER_PERCENT)
		change_prestige(player_id, -prestige_penalty)
		hex.generates_prestige = false

	# Logging on protected terrain (GDD section 4) - in the current terrain
	# model (one type per hex) a hex can't be both "forest" and
	# "protected_area" at once, so this branch is currently dead, but it
	# stays in case future terrain data starts marking such overlap with a
	# separate flag instead of an exclusive terrain type.
	if hex.is_protected():
		var protection_result = damage_protected_area(hex_id, player_id, 1.0)
		prestige_penalty += protection_result.get("prestige_penalty", 0)

	return {
		"success": true,
		"wood_gained": wood_gained,
		"prestige_penalty": prestige_penalty,
		"safe_threshold": safe_threshold,
	}


## Destruction/development of a protected area - GDD section 4 (penalty
## proportional to the extent of the damage; the damage_scale parameter in
## the 0-1 range is a placeholder for "how much was destroyed" - the exact
## definition of "extent of damage" is an open GDD question). Called from
## `repair_building` (building/repairing on protected terrain) and
## defensively from `harvest_forest` - see there.
func damage_protected_area(hex_id: String, player_id: int, damage_scale: float) -> Dictionary:
	var hex = MapData.get_hex(hex_id)
	if hex == null or not hex.is_protected():
		return {"success": false, "reason": "not_protected"}

	damage_scale = clampf(damage_scale, 0.0, 1.0)
	var penalty = roundi(GameBalance.PROTECTED_AREA_BASE_PENALTY * damage_scale)
	change_prestige(player_id, -penalty)

	return {"success": true, "prestige_penalty": penalty}


## Territory takeover - GDD section 5 (update). Requires physical presence on
## the hex (checked by game_map_controller.gd, same as annexation -
## GameManager deliberately knows nothing about units) - this is the only
## reason two different players can never stand on the same hex at the same
## time, so a separate check for "is the defending unit currently standing
## here" is no longer needed (the attacker's mere physical presence already
## rules that out).
##
## Blocked outright (before anything else is checked) if the attacker and
## defender currently have an active Pakt o nieagresji
## (`DiplomacyManager.has_pact()`) - "blokującą przejęcie heksów między
## sobą".
##
## An attempt can always be MADE - unlike the previous version, where
## insufficient prestige was a hard block with no effect at all. Now:
## - Attacker's prestige STRICTLY greater than the defender's -> success: the
##   attacker pays `TAKEOVER_COST_RATIO` of the defender's prestige (times
##   `FORTIFICATIONS_TAKEOVER_COST_MULTIPLIER` if the defender has that
##   skill unlocked) - the DEFENDER loses nothing ("traci się prestiż wtedy
##   kiedy ty zabierasz teren komuś, a nie ktoś tobie" - being taken from is
##   not itself a reputational loss; taking FROM someone is).
## - Otherwise -> failed attempt: the defender LOSES NOTHING, but the
##   attacker pays a penalty proportional to the defender's advantage (the
##   more lopsided the fight, the more expensive the failure) - a "good
##   formula" to discourage desperate attempts without actually punishing the
##   stronger side for someone weaker having tried.
func attempt_takeover(hex_id: String, attacker_id: int) -> Dictionary:
	var hex = MapData.get_hex(hex_id)
	if hex == null or hex.owner_id == -1:
		return {"success": false, "reason": "no_owner"}
	if hex.owner_id == attacker_id:
		return {"success": false, "reason": "already_owner"}
	if hex.is_capital:
		return {"success": false, "reason": "capital_protected"}
	if DiplomacyManager.has_pact(attacker_id, hex.owner_id):
		return {"success": false, "reason": "pact_active"}

	var attacker = get_player(attacker_id)
	var defender = get_player(hex.owner_id)
	if attacker == null or defender == null:
		return {"success": false, "reason": "invalid_players"}

	var defense = get_takeover_defense(hex)
	if attacker.prestige <= defense:
		var penalty = maxi(1, roundi((defense - attacker.prestige) * GameBalance.FAILED_TAKEOVER_PENALTY_RATIO))
		change_prestige(attacker_id, -penalty)
		return {"success": false, "reason": "insufficient_prestige", "attacker_penalty": penalty}

	var cost = roundi(defense * GameBalance.TAKEOVER_COST_RATIO)
	if defender.fortifications:
		cost = roundi(cost * GameBalance.FORTIFICATIONS_TAKEOVER_COST_MULTIPLIER)
	change_prestige(attacker_id, -cost)

	var previous_owner = hex.owner_id
	hex.owner_id = attacker_id

	return {"success": true, "cost": cost, "previous_owner": previous_owner}


## How strongly `hex` is defended against a takeover: the owner's prestige,
## multiplied when the hex is a castle or borders one held by the same owner
## (HexData.Bonus.CASTLE).
func get_takeover_defense(hex: HexData) -> int:
	var defender = get_player(hex.owner_id)
	if defender == null:
		return 0
	return roundi(defender.prestige * GameBalance.CASTLE_DEFENSE_MULTIPLIER) if is_castle_protected(hex) else defender.prestige


func is_castle_protected(hex: HexData) -> bool:
	if hex.owner_id == -1:
		return false
	if hex.get_active_bonus() == HexData.Bonus.CASTLE:
		return true
	for neighbor in MapData.get_neighbors(hex.hex_id):
		if neighbor.owner_id == hex.owner_id and neighbor.get_active_bonus() == HexData.Bonus.CASTLE:
			return true
	return false


## Prestige `player_id` gains every round from national parks and heritage
## sites (HexData.Bonus) - applied by TurnManager.end_round(), and shown ahead
## of time next to the prestige counter.
func get_prestige_income(player_id: int) -> int:
	var total = 0
	for hex: HexData in MapData.hexes.values():
		if hex.owner_id != player_id:
			continue
		match hex.get_active_bonus():
			HexData.Bonus.PARK:
				total += GameBalance.PARK_PRESTIGE_PER_ROUND
			HexData.Bonus.HERITAGE:
				total += GameBalance.HERITAGE_PRESTIGE_PER_ROUND
	return total


func has_port(player_id: int) -> bool:
	for hex: HexData in MapData.hexes.values():
		if hex.owner_id == player_id and hex.get_active_bonus() == HexData.Bonus.PORT:
			return true
	return false


## Unlocking a City Card landmark building - GDD section 7. Centralized here
## (rather than in the City Card UI) so that - like other actions - paying
## with resources and granting prestige (section 7: "main foundation for a
## future win condition - prestige points for completed buildings") goes
## through one place.
func unlock_city_building(player_id: int, building: Building) -> Dictionary:
	var player = get_player(player_id)
	if player == null or building == null:
		return {"success": false, "reason": "invalid_player_or_building"}
	if player.unlocked_city_buildings.has(building.building_name):
		return {"success": false, "reason": "already_unlocked"}
	if not player.pay_costs(building.required_resources):
		return {"success": false, "reason": "cannot_afford"}

	player.unlocked_city_buildings.append(building.building_name)
	if building.prestige_value != 0:
		change_prestige(player_id, building.prestige_value)

	return {"success": true, "prestige_gained": building.prestige_value}


## Unlocking a skill tree node (scripts/skill_tree_data.gd) - the same
## payment mechanism as unlock_city_building() above. "Pure data" effects
## (no need for scene node access) are applied directly here, on PlayerData's
## accumulators - so they're active immediately and readable everywhere we
## already read GameBalance constants (harvest_forest above,
## reveal_around() in game_map_controller.gd). EXTRA_UNIT
## and the retroactive MP bonus on existing units DO need scene nodes, which
## GameManager deliberately doesn't know about (same as MP for annexation) -
## those are applied by game_map_controller.apply_skill_to_units(), which
## PlayerActions calls right after a successful unlock.
func unlock_skill(player_id: int, skill: SkillData) -> Dictionary:
	var player = get_player(player_id)
	if player == null or skill == null:
		return {"success": false, "reason": "invalid_player_or_skill"}
	if player.unlocked_skills.has(skill.skill_id):
		return {"success": false, "reason": "already_unlocked"}
	if not player.pay_costs(skill.required_resources):
		return {"success": false, "reason": "cannot_afford"}

	player.unlocked_skills.append(skill.skill_id)
	match skill.effect_type:
		SkillData.EffectType.VISION_RADIUS_BONUS:
			player.vision_radius_bonus += int(skill.effect_amount)
		SkillData.EffectType.FOREST_THRESHOLD_BONUS:
			player.forest_safe_threshold_bonus += skill.effect_amount
		SkillData.EffectType.ANNEX_COST_REDUCTION:
			player.annex_cost_reduction += int(skill.effect_amount)
		SkillData.EffectType.MOVEMENT_POINTS_BONUS:
			player.movement_points_bonus += int(skill.effect_amount)
		SkillData.EffectType.ROAD_INFRASTRUCTURE:
			player.road_infrastructure = true
		SkillData.EffectType.FORTIFICATIONS:
			player.fortifications = true
		SkillData.EffectType.INDUSTRIAL_DEVELOPMENT:
			player.industrial_income_bonus += skill.effect_amount
		SkillData.EffectType.CRISIS_MANAGEMENT:
			player.crisis_management = true
		SkillData.EffectType.EXTRA_UNIT:
			pass  # entirely handled by game_map_controller.gd

	return {"success": true, "effect_type": skill.effect_type}


## Repairing a building - GDD section 3 ("can repair it and make it generate
## resources starting next round") - or building a farm on an empty field
## (HexData.is_unbuilt()), which works exactly the same way. Costs money and wood - more for buildings
## that yield more valuable resources (GameBalance.REPAIR_COST), so a player
## has to choose where to start.
##
## If the building stands on protected terrain, the repair/build itself is
## what the GDD (section 4) calls "exploiting/damaging a protected hex" - and
## it is THAT, not the annexation, that incurs the prestige penalty (update).
func repair_building(hex_id: String, player_id: int) -> Dictionary:
	var hex = MapData.get_hex(hex_id)
	var player = get_player(player_id)

	if hex == null or player == null:
		return {"success": false, "reason": "invalid_hex_or_player"}
	if hex.owner_id != player_id:
		return {"success": false, "reason": "not_owner"}
	if hex.building == null:
		return {"success": false, "reason": "no_building"}
	if not hex.building_damaged:
		return {"success": false, "reason": "already_repaired"}
	if not player.pay_costs(hex.building.required_resources, hex.building.required_money):
		return {"success": false, "reason": "cannot_afford"}

	hex.building_damaged = false

	var result = {"success": true, "prestige_penalty": 0}
	if hex.is_protected():
		var protection_result = damage_protected_area(hex_id, player_id, 1.0)
		result["prestige_penalty"] = protection_result.get("prestige_penalty", 0)

	return result
