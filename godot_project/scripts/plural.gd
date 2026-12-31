class_name Plural
extends RefCounted
## Polska odmiana po liczbie: 1 runda, 2 rundy, 5 rund, 12 rund, 22 rundy.


## Zwraca samo słowo. `one` = forma dla 1, `few` = dla 2-4, `many` = dla reszty.
static func of(n: int, one: String, few: String, many: String) -> String:
	if n == 1:
		return one
	if n % 10 in [2, 3, 4] and not (n % 100 in [12, 13, 14]):
		return few
	return many


## Liczba ze słowem w bierniku ("zajmie 1 rundę", "przez 3 rundy").
static func rounds(n: int) -> String:
	return "%d %s" % [n, of(n, "rundę", "rundy", "rund")]


## Liczba pól ("1 pole", "2 pola", "5 pól").
static func hexes(n: int) -> String:
	return "%d %s" % [n, of(n, "pole", "pola", "pól")]
