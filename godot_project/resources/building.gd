class_name Building
extends Resource
## Definicja budynku - zarówno tych na mapie (gazoport, kopalnia, huta),
## jak i budynków charakterystycznych w Karcie Miasta (sekcja 7 GDD).

enum BuildingType {
	RESOURCE_NODE,   # gazoport, kopalnia, złoże - stoi na heksie mapy
	INDUSTRIAL,      # huta, fabryka - przetwarza surowce (sekcja 6 GDD, otwarte)
	CITY_LANDMARK,   # budynek charakterystyczny w Karcie Miasta - nie ma go na mapie
}

@export var building_name: String = ""
@export var building_type: BuildingType = BuildingType.RESOURCE_NODE

## Co i ile produkuje na rundę, jeśli sprawny (sekcja 6 GDD - stały dochód, poza lasem)
@export var produced_resource: HexData.ResourceType = HexData.ResourceType.NONE
@export var produced_amount_per_turn: float = 0.0

## Koszt naprawy/budowy: Dictionary HexData.ResourceType(int) -> ilość(float)
## Każdy typ budynku ma własną listę - sekcja 3 GDD.
@export var required_resources: Dictionary = {}
## Druga część kosztu naprawy. Budynki w Karcie Miasta kosztują same surowce.
@export var required_money: float = 0.0

## Ile prestiżu daje w Karcie Miasta po odblokowaniu (dotyczy CITY_LANDMARK)
@export var prestige_value: int = 0


## Gospodarstwo gracz stawia od zera, a wszystko inne stoi na mapie zniszczone
## i czeka na naprawę - patrz HexData.is_unbuilt().
func is_farm() -> bool:
	return produced_resource == HexData.ResourceType.FOOD


## "30 pieniędzy i 5 drewna" - naprawa i budowa zawsze kosztują te dwie rzeczy
## (GameBalance.REPAIR_COST).
func describe_repair_cost() -> String:
	return "%d pieniędzy i %d drewna" % [required_money, required_resources.get(HexData.ResourceType.WOOD, 0.0)]
