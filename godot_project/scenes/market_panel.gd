class_name MarketPanel
extends CanvasLayer
## The market page for a single resource (autoloads/market_manager.gd) -
## sparkline chart over recent rounds, plus buy/sell. Opened by clicking
## that resource's pill in the top bar (game_map_controller.gd) - one
## panel instance reused for whichever resource is currently open
## (`open_for_resource`), same pattern as CityCardPanel/SkillTreePanel
## (both also `extends CanvasLayer`, parented directly at the scene root
## so they draw above the map and the main UI regardless of tree order).
##
## Deliberately shows NOTHING about how prices are computed (no mention of
## mean-reversion, background demand/supply, or the model at all) - see
## the restyle spec, section 5.1 point 5: "to wiedza projektowa, nie coś,
## co gracz ma czytać w UI". The panel only ever shows numbers. There is
## also no separate error-message area (the old UI had one) - the
## quantity HSlider structurally CANNOT exceed the per-round trade limit
## (unlike the previous SpinBox, which could be typed past the remaining
## allowance), and Kup/Sprzedaj simply DISABLE themselves when the
## current quantity isn't actually affordable/available - prevention
## instead of an error to read, matching the panel's own minimalism.

signal closed
## Kup/Sprzedaj - transakcję wykonuje game_map_controller._request().
signal trade_requested(resource: HexData.ResourceType, direction: String, amount: float)

## How many of the most recent rounds the chart can show - picked by the
## player via `range_5_button`/`range_15_button`/`range_all_button`
## ("Chcę aby dało się zmieniać wykres - między ostatnimi 5 rundami, 15 a
## wszystkimi"). ALL is represented the same way MarketManager.
## get_price_history() itself represents "no limit" (<= 0), so it can be
## passed straight through without a special case at the call site.
const CHART_WINDOW_5 = 5
const CHART_WINDOW_15 = 15
const CHART_WINDOW_ALL = -1

@onready var background: PanelContainer = $Background
@onready var close_button: Button = $Background/VBox/HeaderRow/CloseButton
@onready var head_icon: TextureRect = $Background/VBox/HeaderRow/HeadIcon
@onready var name_label: Label = $Background/VBox/HeaderRow/NameLabel
@onready var range_5_button: Button = $Background/VBox/ChartRangeRow/Range5Button
@onready var range_15_button: Button = $Background/VBox/ChartRangeRow/Range15Button
@onready var range_all_button: Button = $Background/VBox/ChartRangeRow/RangeAllButton
@onready var chart_view: PriceChartView = $Background/VBox/ChartInset/ChartArea
@onready var qty_value_label: Label = $Background/VBox/QtyRow/QtyValueLabel
@onready var qty_slider: HSlider = $Background/VBox/QtySlider
@onready var buy_total_label: Label = $Background/VBox/BuyRow/BuyRowHBox/BuyTotalLabel
@onready var buy_button: Button = $Background/VBox/BuyRow/BuyRowHBox/BuyButton
@onready var sell_total_label: Label = $Background/VBox/SellRow/SellRowHBox/SellTotalLabel
@onready var sell_button: Button = $Background/VBox/SellRow/SellRowHBox/SellButton

var _current_player: PlayerData
var _current_resource: HexData.ResourceType = HexData.ResourceType.NONE

## Starts on ALL rather than 5 - unlike the other two, ALL is always a
## meaningful choice no matter how young the game is (see
## `_update_chart_range_buttons()`), so it's the one default that never
## needs a fallback.
var _chart_window: int = CHART_WINDOW_ALL


func _ready() -> void:
	visible = false
	PanelMotion.press_with_escape(close_button)
	close_button.pressed.connect(_on_close_pressed)
	buy_button.pressed.connect(_on_buy_pressed)
	sell_button.pressed.connect(_on_sell_pressed)
	qty_slider.min_value = 1.0
	qty_slider.step = 1.0
	qty_slider.value_changed.connect(_on_qty_changed)

	range_5_button.pressed.connect(_on_chart_range_pressed.bind(CHART_WINDOW_5))
	range_15_button.pressed.connect(_on_chart_range_pressed.bind(CHART_WINDOW_15))
	range_all_button.pressed.connect(_on_chart_range_pressed.bind(CHART_WINDOW_ALL))
	range_all_button.button_pressed = true


func open_for_resource(resource: HexData.ResourceType, player: PlayerData) -> void:
	_current_resource = resource
	_current_player = player
	if not visible:
		visible = true
		PanelMotion.pop_in(background)
	_refresh()


## Po każdej akcji gracza - ceny, limity i zapasy mogły się zmienić.
func refresh() -> void:
	if visible:
		_refresh()


func _on_close_pressed() -> void:
	visible = false
	closed.emit()


func _refresh() -> void:
	if _current_player == null or not MarketBalance.RESOURCE_PARAMS.has(_current_resource):
		return

	name_label.text = "Rynek: %s" % HexData.RESOURCE_DISPLAY_NAMES.get(_current_resource, "?")
	head_icon.texture = GameIcons.resource(_current_resource)

	_update_chart_range_buttons()
	chart_view.values = MarketManager.get_price_history(_current_resource, _chart_window)
	# The last/rightmost point in `values` is always the CURRENT price
	# (TurnManager.round_number) - so the hover readout can label every
	# other point by counting backwards from here (see price_chart_view.gd).
	chart_view.end_round = TurnManager.round_number
	chart_view.queue_redraw()

	var limit = MarketManager.get_trade_limit(_current_resource, _current_player.player_id)
	qty_slider.max_value = maxf(1.0, limit)

	_update_totals()


## Only offers a shorter window once the game has actually run long enough
## for it to show something different from "Wszystkie" - a "15" tab that
## would display the exact same 4 rounds as "Wszystkie" is just confusing,
## not a real choice ("chyba że rundy są mniejsze od podanych przeze mnie
## liczb"). Every resource's full history is the same length (MarketManager
## advances all of them together every round), so this never needs to
## un-hide-then-hide a tab the player already has selected - once a tab
## appears, it stays available for the rest of the game.
func _update_chart_range_buttons() -> void:
	var full_size = MarketManager.get_price_history(_current_resource).size()
	range_5_button.visible = full_size > CHART_WINDOW_5
	range_15_button.visible = full_size > CHART_WINDOW_15


func _on_chart_range_pressed(window: int) -> void:
	_chart_window = window
	_refresh()


func _on_qty_changed(_value: float) -> void:
	_update_totals()


## Live-updates both trade line totals (restyle spec 5.1 point 4:
## "aktualizowane na żywo przy przesuwaniu suwaka") and whether Kup/Sprzedaj
## are actually usable right now.
func _update_totals() -> void:
	var qty = qty_slider.value

	var prices = MarketManager.get_trade_prices(_current_resource, _current_player.player_id)
	var buy_total = qty * prices["buy_price"]
	var sell_total = qty * prices["sell_price"]
	buy_total_label.text = "%.2f" % buy_total
	sell_total_label.text = "%.2f" % sell_total

	var limit = MarketManager.get_trade_limit(_current_resource, _current_player.player_id)
	var bought = MarketManager.get_traded_this_round(_current_player.player_id, _current_resource, MarketManager.DIRECTION_BUY)
	var sold = MarketManager.get_traded_this_round(_current_player.player_id, _current_resource, MarketManager.DIRECTION_SELL)

	qty_value_label.text = "%d z %d na rundę" % [int(qty), limit]
	_set_refusal(buy_button, _limit_refusal(bought, limit) if bought + qty > limit
		else "Masz za mało pieniędzy." if _current_player.money < buy_total else "")
	_set_refusal(sell_button, _limit_refusal(sold, limit) if sold + qty > limit
		else "Masz za mało tego surowca." if _current_player.get_resource_amount(_current_resource) < qty else "")


## Pusty powód = przycisk działa.
func _set_refusal(button: Button, reason: String) -> void:
	button.disabled = reason != ""
	button.tooltip_text = reason


func _limit_refusal(done: float, limit: int) -> String:
	return "Limit na tę rundę: zostało %d z %d." % [limit - int(done), limit]


func _on_buy_pressed() -> void:
	_trade(MarketManager.DIRECTION_BUY)


func _on_sell_pressed() -> void:
	_trade(MarketManager.DIRECTION_SELL)


func _trade(direction: String) -> void:
	trade_requested.emit(_current_resource, direction, qty_slider.value)
