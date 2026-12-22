extends Node

## Single source of truth for economy state: currency, truck level,
## ingredient stock, the recipe catalog, and cooked inventory. UI reads
## from and calls into this singleton; it never owns economy logic
## itself. See CLAUDE.md Architecture Principles.
##
## Customer ordering/queueing lives in the separate OrderQueue autoload
## — "who wants what, and when" is a distinct concern from "the economy
## that fulfills it". place_in_window_at() / _try_serve_from_window()
## below are the bridge between the two.

signal currency_changed(new_amount: float)
signal truck_level_changed(new_level: int)
signal ingredient_stock_changed(new_stock: Dictionary)
signal cooked_inventory_changed(new_inventory: Dictionary)
signal selected_recipe_changed(new_recipe_id: StringName)
signal window_changed(new_window: Array)
signal upgrade_levels_changed(new_levels: Dictionary)
signal level_up_failed
## Which location the truck is parked at changed.
signal location_changed(new_location_id: StringName)
## A location or recipe was newly unlocked (which locations/recipes are
## locked, and their costs, may need re-rendering).
signal unlocks_changed
## A dish was placed in the window but no waiting customer wanted it —
## it got thrown out and currency was docked (see _penalize_wrong_order).
signal wrong_order_penalized(recipe_id: StringName, penalty_amount: float)

const BASE_LEVEL_UP_COST := 25.0
const LEVEL_UP_COST_MULTIPLIER := 1.6

## Seed balance so the buy-ingredients-with-currency loop can bootstrap
## from a $0 start. Set generously high for testing/playtesting so
## early buys/level-ups aren't bottlenecked by cash; revisit for real
## balance once the loop is tuned.
const STARTING_CURRENCY := 100.0

## Fraction of a dish's sell price lost when it's placed in the window
## but matches no waiting customer. The ingredients are already spent
## (see cook()), so this isn't just a missed sale — it's the wasted
## food getting thrown out plus a bit of customer annoyance.
const WRONG_ORDER_PENALTY_RATE := 0.5

## How many finished dishes can sit in the service window at once.
const WINDOW_SIZE := 3

const INGREDIENT_PATHS := [
	"res://resources/ingredients/tortilla.tres",
	"res://resources/ingredients/meat.tres",
	"res://resources/ingredients/cheese.tres",
	"res://resources/ingredients/lettuce.tres",
	"res://resources/ingredients/salsa.tres",
	"res://resources/ingredients/dough.tres",
	"res://resources/ingredients/tomato_sauce.tres",
]

const RECIPE_PATHS := [
	"res://resources/items/taco.tres",
	"res://resources/items/burrito.tres",
	"res://resources/items/quesadilla.tres",
	"res://resources/items/nachos.tres",
	"res://resources/items/pizza_slice.tres",
	"res://resources/items/pasta.tres",
]

const LOCATION_PATHS := [
	"res://resources/locations/taco_truck_alley.tres",
	"res://resources/locations/little_italy_corner.tres",
]

const UPGRADE_PATHS := [
	"res://resources/upgrades/grill.tres",
	"res://resources/upgrades/marketing.tres",
	"res://resources/upgrades/prep_station.tres",
	"res://resources/upgrades/menu_pricing.tres",
	"res://resources/upgrades/bulk_buying.tres",
	"res://resources/upgrades/waiting_area.tres",
	"res://resources/upgrades/extra_window.tres",
]

## id (StringName) -> Ingredient resource
var ingredients: Dictionary = {}
## id (StringName) -> int units currently in stock
var ingredient_stock: Dictionary = {}

## id (StringName) -> Recipe resource
var recipes: Dictionary = {}
## id (StringName) -> int units cooked and waiting to be served
var cooked_inventory: Dictionary = {}
## Which recipe the Cook button currently produces.
var selected_recipe_id: StringName = &""

## Fixed-size service window. Each slot holds a recipe_id once
## something's been placed there, or &"" when empty.
var window_slots: Array = []

## id (StringName) -> Upgrade resource
var upgrades: Dictionary = {}
## id (StringName) -> int current level (starts at 0, unpurchased)
var upgrade_levels: Dictionary = {}

## id (StringName) -> Location resource
var locations: Dictionary = {}
## Which location the (single) truck is currently parked at.
var current_location_id: StringName = &""
## id (StringName) -> bool, seeded true for anything with unlock_cost 0
var unlocked_location_ids: Dictionary = {}
var unlocked_recipe_ids: Dictionary = {}

var currency: float = STARTING_CURRENCY
var truck_level: int = 1

func _ready() -> void:
	for path in INGREDIENT_PATHS:
		var ingredient: Ingredient = load(path)
		ingredients[ingredient.id] = ingredient
		ingredient_stock[ingredient.id] = 0

	for path in RECIPE_PATHS:
		var recipe: Recipe = load(path)
		recipes[recipe.id] = recipe
		cooked_inventory[recipe.id] = 0
		unlocked_recipe_ids[recipe.id] = recipe.unlock_cost <= 0.0

	for path in LOCATION_PATHS:
		var location: Location = load(path)
		locations[location.id] = location
		unlocked_location_ids[location.id] = location.unlock_cost <= 0.0
		if current_location_id == &"" and location.unlock_cost <= 0.0:
			current_location_id = location.id

	var available_recipe_ids := get_available_recipe_ids()
	if not available_recipe_ids.is_empty():
		selected_recipe_id = available_recipe_ids[0]

	window_slots.resize(WINDOW_SIZE)
	for i in window_slots.size():
		window_slots[i] = &""

	for path in UPGRADE_PATHS:
		var upgrade: Upgrade = load(path)
		upgrades[upgrade.id] = upgrade
		upgrade_levels[upgrade.id] = 0

	OrderQueue.queue_changed.connect(_on_order_queue_changed)

func select_recipe(id: StringName) -> void:
	if not get_available_recipe_ids().has(id) or id == selected_recipe_id:
		return
	selected_recipe_id = id
	selected_recipe_changed.emit(id)

func get_selected_recipe() -> Recipe:
	return recipes.get(selected_recipe_id)

func get_current_location() -> Location:
	return locations.get(current_location_id)

## The current location's cuisine roster, filtered to recipes the
## player has actually unlocked — what OrderQueue can spawn orders for
## and what the recipe selector can pick from.
func get_available_recipe_ids() -> Array[StringName]:
	var location := get_current_location()
	if location == null:
		return []
	var available: Array[StringName] = []
	for id in location.recipe_ids:
		if unlocked_recipe_ids.get(id, false):
			available.append(id)
	return available

## Every ingredient any recipe in the current location's roster needs —
## regardless of unlock status, since a player may want to stock up on
## an ingredient before affording that recipe's unlock. Used to scope
## the ingredients panel to the current cuisine (e.g. Little Italy has
## no use for Lettuce or Salsa).
func get_current_location_ingredient_ids() -> Array[StringName]:
	var location := get_current_location()
	if location == null:
		return []
	var ids: Array[StringName] = []
	for recipe_id in location.recipe_ids:
		var recipe: Recipe = recipes.get(recipe_id)
		if recipe == null:
			continue
		for ingredient_id in recipe.required_ingredient_ids:
			if not ids.has(ingredient_id):
				ids.append(ingredient_id)
	return ids

func _set_current_location(id: StringName) -> void:
	current_location_id = id
	location_changed.emit(id)
	var available_recipe_ids := get_available_recipe_ids()
	if not available_recipe_ids.is_empty() and not available_recipe_ids.has(selected_recipe_id):
		select_recipe(available_recipe_ids[0])

func select_location(id: StringName) -> void:
	if not locations.has(id) or not unlocked_location_ids.get(id, false) or id == current_location_id:
		return
	_set_current_location(id)

## Called once from the pre-game setup overlay: the player's inaugural
## home base is a free pick among ALL known locations (unlike
## select_location(), it doesn't require id already be unlocked — this
## isn't a mid-game expansion purchase, it's choosing your starting
## city/cuisine). Other locations keep their normal unlock_cost gate
## for later expansion.
func start_at_location(id: StringName) -> void:
	if not locations.has(id):
		return
	unlocked_location_ids[id] = true
	if id != current_location_id:
		_set_current_location(id)
	else:
		unlocks_changed.emit()

func unlock_location(id: StringName) -> void:
	var location: Location = locations.get(id)
	if location == null or unlocked_location_ids.get(id, false) or currency < location.unlock_cost:
		return
	currency -= location.unlock_cost
	unlocked_location_ids[id] = true
	currency_changed.emit(currency)
	unlocks_changed.emit()

func unlock_recipe(id: StringName) -> void:
	var recipe: Recipe = recipes.get(id)
	if recipe == null or unlocked_recipe_ids.get(id, false) or currency < recipe.unlock_cost:
		return
	currency -= recipe.unlock_cost
	unlocked_recipe_ids[id] = true
	currency_changed.emit(currency)
	unlocks_changed.emit()

## Faster customer arrivals at harder locations — combines
## multiplicatively with the Marketing upgrade in OrderQueue.
func get_customer_spawn_interval_multiplier() -> float:
	var location := get_current_location()
	if location == null or location.difficulty <= 0.0:
		return 1.0
	return 1.0 / location.difficulty

## How many units a newly spawned order asks for. Scales with the
## current location's difficulty (1.0 difficulty = single-unit orders).
func get_order_quantity() -> int:
	var location := get_current_location()
	if location == null:
		return 1
	return max(1, int(round(location.difficulty)))

## Units produced by a single Cook tap: base yield, scaled by truck
## level and the Prep Station upgrade multiplier, rounded to a whole
## number (never below 1).
func get_units_per_cook(recipe_id: StringName) -> int:
	var recipe: Recipe = recipes.get(recipe_id)
	if recipe == null:
		return 0
	var raw: float = recipe.base_yield * truck_level * get_upgrade_multiplier(&"prep_station")
	return max(1, int(round(raw)))

func can_cook(recipe_id: StringName) -> bool:
	var recipe: Recipe = recipes.get(recipe_id)
	if recipe == null:
		return false
	var units_to_produce := get_units_per_cook(recipe_id)
	for i in recipe.required_ingredient_ids.size():
		var id: StringName = recipe.required_ingredient_ids[i]
		var needed: int = recipe.required_ingredient_quantities[i] * units_to_produce
		if ingredient_stock.get(id, 0) < needed:
			return false
	return true

func cook(recipe_id: StringName) -> void:
	if not can_cook(recipe_id):
		return
	var recipe: Recipe = recipes[recipe_id]
	var units_to_produce := get_units_per_cook(recipe_id)
	for i in recipe.required_ingredient_ids.size():
		var id: StringName = recipe.required_ingredient_ids[i]
		var used: int = recipe.required_ingredient_quantities[i] * units_to_produce
		ingredient_stock[id] -= used
	cooked_inventory[recipe_id] = cooked_inventory.get(recipe_id, 0) + units_to_produce
	ingredient_stock_changed.emit(ingredient_stock)
	cooked_inventory_changed.emit(cooked_inventory)

## Effective cook time after the Grill upgrade's reduction.
func get_effective_cook_time(recipe_id: StringName) -> float:
	var recipe: Recipe = recipes.get(recipe_id)
	if recipe == null:
		return 0.0
	return recipe.base_cook_time * get_upgrade_multiplier(&"grill")

func get_ingredient_buy_cost(id: StringName) -> float:
	var ingredient: Ingredient = ingredients.get(id)
	if ingredient == null:
		return 0.0
	return ingredient.buy_cost_per_unit * ingredient.buy_batch_size * get_upgrade_multiplier(&"bulk_buying")

func buy_ingredient(id: StringName) -> void:
	var ingredient: Ingredient = ingredients.get(id)
	if ingredient == null:
		return
	var cost := get_ingredient_buy_cost(id)
	if currency < cost:
		return
	currency -= cost
	ingredient_stock[id] += ingredient.buy_batch_size
	currency_changed.emit(currency)
	ingredient_stock_changed.emit(ingredient_stock)

func get_sell_price(recipe_id: StringName) -> float:
	var recipe: Recipe = recipes.get(recipe_id)
	if recipe == null:
		return 0.0
	var truck_level_bonus := 1.0 + 0.1 * (truck_level - 1)
	return recipe.base_sell_price * truck_level_bonus * get_upgrade_multiplier(&"menu_pricing")

## The actual hand-off: moves one cooked unit of recipe_id from
## inventory into a specific empty service window slot (the player
## drags the food there — see main.gd's drag-and-drop handling).
## Placing food in the window — not a direct "Serve" action — is what
## fulfills orders; _try_serve_from_window() below runs automatically
## afterward (and whenever the customer queue changes) to match window
## contents against whoever's waiting. If nobody currently in the queue
## wants this recipe, that's a mis-cook: a one-time penalty applies
## immediately (see _penalize_wrong_order) — but the dish still sits in
## the window afterward like normal, so it can still be picked up
## (penalty-free) if a matching customer arrives later.
func place_in_window_at(recipe_id: StringName, slot_index: int) -> bool:
	if cooked_inventory.get(recipe_id, 0) <= 0:
		return false
	if slot_index < 0 or slot_index >= window_slots.size() or window_slots[slot_index] != &"":
		return false
	cooked_inventory[recipe_id] -= 1
	window_slots[slot_index] = recipe_id
	cooked_inventory_changed.emit(cooked_inventory)
	window_changed.emit(window_slots)
	if _find_waiting_customer(recipe_id) == null:
		_penalize_wrong_order(recipe_id)
	_try_serve_from_window()
	return true

## Fraction of a dish's sell price lost when placed in the window while
## nobody's currently waiting for it. The ingredients are already spent
## (see cook()), so this represents wasted food plus a bit of customer
## annoyance, not just a missed sale — a one-time cost for guessing
## wrong, not a recurring one (see place_in_window_at).
func _penalize_wrong_order(recipe_id: StringName) -> void:
	var penalty := get_sell_price(recipe_id) * WRONG_ORDER_PENALTY_RATE
	currency = max(0.0, currency - penalty)
	currency_changed.emit(currency)
	wrong_order_penalized.emit(recipe_id, penalty)

func _on_order_queue_changed(_new_queue: Array) -> void:
	_try_serve_from_window()

## Matches whatever's sitting in the window against any waiting
## customer — not strictly the front of the line. A dish placed in the
## window gets picked up by whoever ordered it, Overcooked-style,
## rather than requiring strict first-in-first-out service. Orders
## larger than one unit (see Customer.quantity_needed, driven by
## location difficulty) get paid out per dish and only leave the queue
## once fully fulfilled.
func _try_serve_from_window() -> void:
	var changed := false
	var any_customer_progressed := false
	for i in window_slots.size():
		var recipe_id: StringName = window_slots[i]
		if recipe_id == &"":
			continue
		var customer := _find_waiting_customer(recipe_id)
		if customer == null:
			continue
		currency += get_sell_price(recipe_id)
		customer.quantity_fulfilled += 1
		window_slots[i] = &""
		changed = true
		if customer.quantity_fulfilled >= customer.quantity_needed:
			OrderQueue.remove_customer(customer)
		else:
			any_customer_progressed = true
	if changed:
		currency_changed.emit(currency)
		window_changed.emit(window_slots)
	if any_customer_progressed:
		OrderQueue.notify_changed()

func _find_waiting_customer(recipe_id: StringName) -> Customer:
	for customer in OrderQueue.queue:
		if customer.recipe_id == recipe_id:
			return customer
	return null

func get_level_up_cost() -> float:
	return BASE_LEVEL_UP_COST * pow(LEVEL_UP_COST_MULTIPLIER, truck_level - 1)

func level_up() -> void:
	var cost := get_level_up_cost()
	if currency < cost:
		level_up_failed.emit()
		return
	currency -= cost
	truck_level += 1
	currency_changed.emit(currency)
	truck_level_changed.emit(truck_level)

func get_upgrade_level(id: StringName) -> int:
	return upgrade_levels.get(id, 0)

func get_upgrade_cost(id: StringName) -> float:
	var upgrade: Upgrade = upgrades.get(id)
	if upgrade == null:
		return 0.0
	return upgrade.base_cost * pow(upgrade.cost_multiplier, get_upgrade_level(id))

## Compounding multiplier for a percentage upgrade track (1.0 if the
## track doesn't exist or isn't percentage-based). Each level multiplies
## again rather than adding a flat amount, so gains shrink as the level
## climbs — e.g. Grill at level 3 is base_cook_time * 0.95^3, not
## base_cook_time * 0.85.
func get_upgrade_multiplier(id: StringName) -> float:
	var upgrade: Upgrade = upgrades.get(id)
	if upgrade == null or not upgrade.is_percentage:
		return 1.0
	var factor: float = (1.0 + upgrade.percent_per_level) if upgrade.increases_stat else (1.0 - upgrade.percent_per_level)
	return pow(factor, get_upgrade_level(id))

## Total flat bonus for a non-percentage upgrade track (0 if the track
## doesn't exist or is percentage-based) — e.g. Waiting Area's queue
## capacity bonus, or Extra Window Slot's slot count bonus.
func get_upgrade_flat_bonus(id: StringName) -> int:
	var upgrade: Upgrade = upgrades.get(id)
	if upgrade == null or upgrade.is_percentage:
		return 0
	return upgrade.flat_per_level * get_upgrade_level(id)

func buy_upgrade(id: StringName) -> void:
	if not upgrades.has(id):
		return
	var cost := get_upgrade_cost(id)
	if currency < cost:
		return
	currency -= cost
	upgrade_levels[id] = get_upgrade_level(id) + 1
	currency_changed.emit(currency)
	upgrade_levels_changed.emit(upgrade_levels)
	if id == &"extra_window":
		window_slots.append(&"")
		window_changed.emit(window_slots)

## TODO / Future Notes:
## - Phase 4 (multi-truck) will need this state keyed per-truck instead
##   of living as single global values.
## - Phase 5 session model may gate cook() behind energy/stamina.
## - Auto-sell was considered for v1 but manual "Serve" was chosen for
##   simplicity; superseded first by order-queue serving, then by the
##   window hand-off above — the underlying tension (active-tap vs.
##   passive) still applies to future systems.
## - Window auto-matches ANY waiting customer, not just the front of
##   the line. Intentional (mirrors a real service window), but worth
##   revisiting if playtesting shows players expect strict FIFO.
## - No feedback/animation on a window match yet (slot just clears) —
##   candidate for Phase 6 polish.
## - Bulk Buying's percentage discount compounds toward (but never
##   reaches) $0 ingredient cost at very high levels. Not floored —
##   cost_multiplier's exponential cost growth should make this a
##   non-issue in practice, but revisit if playtesting says otherwise.
## - truck_level (generic Level Up) and the percentage upgrades stack
##   multiplicatively (e.g. sell price = base * truck_level_bonus *
##   menu_pricing_multiplier). Intentional per user request to keep both
##   systems, but worth watching for runaway compounding at high levels.
## - Locations/cuisines are single-truck-switchable, not true concurrent
##   multi-truck (still Phase 4) — currency, truck_level, ingredient
##   stock, and upgrade levels all stay global across locations by
##   design; only the recipe roster and customer spawn rate change.
##   cooked_inventory is keyed by recipe id globally too, so leftover
##   stock of a recipe persists even after switching away from its
##   location — an accepted simplification, not a bug.
## - Location.difficulty is a single scalar driving both customer spawn
##   rate (get_customer_spawn_interval_multiplier) and order quantity
##   (get_order_quantity). No location-based sell-price scaling yet
##   (only truck_level/menu_pricing affect get_sell_price) — a natural
##   next lever if harder locations should also pay more per dish.
