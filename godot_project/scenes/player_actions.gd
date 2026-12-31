class_name PlayerActions
extends RefCounted
## Wszystko, co człowiek może ZROBIĆ w grze, w jednym miejscu: `perform()`
## dostaje nazwę akcji i argumenty, sprawdza zasady i zwraca komunikat dla
## gracza z ewentualnym dźwiękiem.
##
## Przyciski nie wołają tego wprost, tylko przez
## game_map_controller._request(). Dzięki temu gra lokalna i online działają na
## tym samym kodzie: lokalnie akcja wykonuje się od razu, a w grze online
## klient wysyła ją hostowi i dopiero u niego trafia tutaj.
##
## Argumenty mogą pochodzić z cudzego komputera, więc nic nie jest w nich
## pewne - stąd `_text()` / `_number()` i sprawdzanie każdego identyfikatora.

## Powody odmowy po polsku - reguły gry zwracają je jako krótkie kody.
const REASONS = {
	"not_adjacent": "pole musi sąsiadować z Twoim terenem",
	"already_owned": "pole ma już właściciela",
	"impassable": "tego pola nie da się zająć",
	"no_owner": "pole nie ma właściciela, użyj aneksji",
	"already_owner": "to już Twoje pole",
	"capital_protected": "stolicy nie da się przejąć",
	"pact_active": "macie pakt o nieagresji",
	"not_owner": "to nie jest Twoje pole",
	"no_building": "nie ma tu budynku",
	"already_repaired": "budynek już działa",
	"not_a_forest_hex": "to nie jest las",
	"nothing_to_extinguish": "nic się tu Twojego nie pali",
	"cannot_afford": "masz za mało pieniędzy",
}

var _map  # GameMapController (scena główna nie ma class_name)


func _init(map_controller) -> void:
	_map = map_controller


## Zwraca {"success": bool, "text": String ("" = nic nie mów), "sound": String}.
func perform(player_id: int, action: String, args: Dictionary) -> Dictionary:
	match action:
		"route":
			return _route(player_id, _unit(player_id, args), _text(args, "target"))
		"cancel_route":
			return _cancel_route(_unit(player_id, args))
		"auto_annex":
			return _set_auto_annex(_unit(player_id, args), args.get("on") == true)
		"annex":
			return _annex(player_id, _text(args, "hex"))
		"takeover":
			return _take_over(player_id, _text(args, "hex"))
		"repair":
			return _repair(player_id, _text(args, "hex"))
		"harvest":
			return _harvest(player_id, _text(args, "hex"), clampf(_number(args, "percent"), 0.0, 100.0))
		"extinguish":
			return _extinguish(player_id, _text(args, "hex"))
		"building":
			return _buy_building(player_id, _text(args, "name"))
		"skill":
			return _buy_skill(player_id, _text(args, "id"))
		"trade":
			return _trade(player_id, int(_number(args, "resource")), _text(args, "direction"), floorf(_number(args, "amount")))
		"propose_pact":
			return _quiet(DiplomacyManager.send_proposal(player_id, int(_number(args, "player"))))
		"accept_pact":
			return _quiet(DiplomacyManager.accept_proposal(player_id, int(_number(args, "player"))))
		"cancel_pact":
			return _quiet(DiplomacyManager.cancel_proposal(player_id, int(_number(args, "player"))))
		"break_pact":
			return _quiet(DiplomacyManager.break_pact(player_id, int(_number(args, "player"))))
		"mark_read":
			RandomEventManager.mark_read_for_player(player_id)
			return _done()
	return _failed()


## --- Pomocnicze ---------------------------------------------------------------

func _done(text: String = "", sound: String = "") -> Dictionary:
	return {"success": true, "text": text, "sound": sound}


func _failed(text: String = "", sound: String = "") -> Dictionary:
	return {"success": false, "text": text, "sound": sound}


func _reason(result: Dictionary) -> String:
	return REASONS.get(result["reason"], "to niemożliwe")


func _quiet(result: Dictionary) -> Dictionary:
	return _done() if result["success"] else _failed()


func _text(args: Dictionary, key: String) -> String:
	var value = args.get(key)
	return value if value is String else ""


func _number(args: Dictionary, key: String) -> float:
	var value = args.get(key)
	if not (value is float or value is int):
		return 0.0
	return clampf(value, -1000000.0, 1000000.0) if is_finite(value) else 0.0


## Ludzik gracza po numerze (kolejność w `player_units`) albo null.
func _unit(player_id: int, args: Dictionary) -> Unit:
	var units: Array = _map.player_units.get(player_id, [])
	var index = int(_number(args, "unit"))
	return units[index] if index >= 0 and index < units.size() else null


## --- Ludziki ------------------------------------------------------------------

## Trasa liczona jest tutaj od nowa, a nie brana z podglądu: w grze online
## podgląd gracza nie wie o ludzikach schowanych we mgle.
func _route(player_id: int, unit: Unit, target: String) -> Dictionary:
	if unit == null or MapData.get_hex(target) == null or target == unit.current_hex_id:
		return _failed()
	var blocked = _map.blocked_hexes_for(player_id)
	var path = _map.find_path_toward(unit.current_hex_id, target, blocked)
	if path.size() < 2:
		return _failed(_map.describe_no_route(target, blocked), "error")
	unit.queued_route = path.slice(1)
	unit.route_destination = target
	# Przed ruszeniem, bo w drodze mogą przyjść już następne komunikaty.
	_map.tell(player_id, "Trasa zatwierdzona - ludzik rusza.")
	_map.advance_queued_route(unit)  # bez await: ludzik idzie w tle
	return _done()


func _cancel_route(unit: Unit) -> Dictionary:
	if unit == null:
		return _failed()
	unit.queued_route = []
	unit.route_destination = ""
	return _done("Trasa anulowana.")


func _set_auto_annex(unit: Unit, on: bool) -> Dictionary:
	if unit == null:
		return _failed()
	unit.auto_annex = on
	return _done()


## Annexation needs one of the player's own units standing exactly on the hex.
func _annex(player_id: int, hex_id: String) -> Dictionary:
	var unit = _map.find_unit_of(player_id, hex_id)
	if unit == null:
		return _failed("Żeby zająć pole %s, ludzik musi na nim stać." % hex_id)

	var annex_cost = _map.annex_cost_for(player_id)
	if not unit.spend_movement_points(annex_cost):
		return _failed("Brak punktów ruchu na aneksję (koszt: %d)." % annex_cost, "error")

	var result = GameManager.annex_hex(hex_id, player_id)
	if result["success"]:
		_map.reveal_around(hex_id, player_id)  # SEEN -> ANNEXED + reveals the building
		return _done("Zaanektowano %s. Koszt w punktach ruchu: %d." % [hex_id, annex_cost], "annex")

	unit.refund_movement_points(annex_cost)
	return _failed("Nie udało się zaanektować %s: %s." % [hex_id, _reason(result)], "error")


## Territory takeover (PvP) - GDD section 5 / Phase 9 (update): like
## annexation, now requires physical presence of a unit on the hex. Since two
## different players can never stand on the same hex at the same time
## (`blocked_hexes_for` blocks movement symmetrically both ways), merely
## standing on an enemy hex already PROVES that the unit defending it isn't
## currently patrolling it - a separate "defensive function" check (GDD
## section 3) is no longer needed, it has effectively moved into the
## movement block.
##
## The MP cost is identical to annexation and deducted immediately - unlike
## annexation, it is NOT refunded on failure due to insufficient prestige
## (`"insufficient_prestige"`), because that's still a real attempt with a
## real (if different) penalty - see GameManager.attempt_takeover(). It is
## only refunded on "hard" errors (the hex is unclaimed/already yours).
func _take_over(player_id: int, hex_id: String) -> Dictionary:
	var unit = _map.find_unit_of(player_id, hex_id)
	if unit == null:
		return _failed("Żeby przejąć pole %s, ludzik musi na nim stać." % hex_id)

	var cost = _map.annex_cost_for(player_id)
	var result = _map.take_over(hex_id, player_id, unit)
	if result["success"]:
		return _done("Przejęto %s. Koszt w punktach ruchu: %d, w prestiżu: %d." % [hex_id, cost, result["cost"]], "takeover")
	if result["reason"] == "insufficient_prestige":
		return _failed((
			"Nieudana próba przejęcia %s - za mało prestiżu względem obrońcy (-%d prestiżu za ryzykowną próbę)."
			% [hex_id, result.get("attacker_penalty", 0)]
		), "takeover")

	if result["reason"] == "no_movement_points":
		return _failed("Brak punktów ruchu na przejęcie %s (koszt: %d)." % [hex_id, cost], "error")
	return _failed("Nie udało się przejąć %s: %s." % [hex_id, _reason(result)], "error")


## --- Pola (działają na własnym polu z dowolnej odległości) --------------------

## Naprawia budynek z mapy albo stawia gospodarstwo - zasady są te same.
func _repair(player_id: int, hex_id: String) -> Dictionary:
	var hex = MapData.get_hex(hex_id)
	var is_new = hex != null and hex.is_unbuilt()
	var result = GameManager.repair_building(hex_id, player_id)
	if not result["success"]:
		if result["reason"] == "cannot_afford":
			return _failed("%s na %s kosztuje %s." % [
				"Budowa gospodarstwa" if is_new else "Naprawa", hex_id, hex.building.describe_repair_cost(),
			], "error")
		return _failed("Nie udało się %s na %s: %s." % [
			"zbudować gospodarstwa" if is_new else "naprawić budynku", hex_id, _reason(result),
		])
	var building = hex.building
	var text = "%s na %s za %s." % [
		"Zbudowano gospodarstwo" if is_new else "Naprawiono budynek", hex_id, building.describe_repair_cost(),
	]
	if building.produced_resource != HexData.ResourceType.NONE:
		text += " Zacznie dawać surowce od kolejnej rundy."
	if result.get("prestige_penalty", 0) > 0:
		text += " Strefa chroniona: kara prestiżowa -%d." % result["prestige_penalty"]
	return _done(text, "repair")


## Forest harvesting (Phase 5, GDD section 6.1) - any own annexed forest hex,
## from any distance.
func _harvest(player_id: int, hex_id: String, percent: float) -> Dictionary:
	var result = GameManager.harvest_forest(hex_id, player_id, percent)
	if not result["success"]:
		return _failed("Nie udało się pozyskać drewna z %s: %s." % [hex_id, _reason(result)])
	var text = "Wydobyto %.1f drewna z %s." % [result["wood_gained"], hex_id]
	if result["prestige_penalty"] > 0:
		text += " Kara prestiżowa: -%d (poziom zasobu spadł poniżej progu %.0f%%)." % [
			result["prestige_penalty"], result["safe_threshold"]
		]
	return _done(text, "harvest")


## Random event "Pożar lasu" (autoloads/random_event_manager.gd). The cost is
## charged for the ATTEMPT, not for success - see
## RandomEventManager.extinguish_fire().
func _extinguish(player_id: int, hex_id: String) -> Dictionary:
	var result = RandomEventManager.extinguish_fire(hex_id, player_id)
	if not result["success"]:
		return _failed("Nie udało się gasić pożaru na %s: %s." % [hex_id, _reason(result)])
	return _done(
		"Pożar na %s ugaszony!" % hex_id if result["extinguished"]
		else "Próba ugaszenia pożaru na %s nie powiodła się. Spróbuj ponownie." % hex_id,
		"extinguish"
	)


## --- Zakupy -------------------------------------------------------------------

func _buy_building(player_id: int, building_name: String) -> Dictionary:
	for building: Building in CityBuildingsData.get_buildings(GameManager.get_player(player_id).starting_city):
		if building.building_name == building_name:
			return _done("", "unlock") if GameManager.unlock_city_building(player_id, building)["success"] else _failed()
	return _failed()


## "Pure data" effects (vision radius, safe harvesting threshold, annexation
## cost, MP for FUTURE units) are applied to PlayerData by
## GameManager.unlock_skill() - apply_skill_to_units() handles the two effects
## that need access to scene nodes, which GameManager deliberately doesn't know
## about.
func _buy_skill(player_id: int, skill_id: String) -> Dictionary:
	for skill: SkillData in SkillTreeData.get_skills():
		if skill.skill_id == skill_id and GameManager.unlock_skill(player_id, skill)["success"]:
			_map.apply_skill_to_units(GameManager.get_player(player_id), skill)
			return _done("", "unlock")
	return _failed()


func _trade(player_id: int, resource: int, direction: String, amount: float) -> Dictionary:
	return _done("", "coins") if MarketManager.attempt_trade(player_id, resource, direction, amount)["success"] else _failed()
