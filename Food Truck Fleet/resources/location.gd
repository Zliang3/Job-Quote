extends Resource
class_name Location

## Data-driven definition of a place the truck can be parked. Recipes
## stay global data assets (see Recipe/GameState.recipes); a Location
## just selects which of them are on its menu via recipe_ids, so the
## same dish can appear at multiple locations without duplication.
##
## difficulty is a single scalar rather than separate hand-authored
## spawn-rate/order-size fields — GameState derives both customer
## arrival rate and order quantity from it (see
## get_customer_spawn_interval_multiplier / get_order_quantity), the
## same way Upgrade.percent_per_level compounds instead of being
## hand-set per level.

@export var id: StringName = &""
@export var display_name: String = ""
@export var cuisine_name: String = ""
@export var unlock_cost: float = 0.0
@export var difficulty: float = 1.0
@export var recipe_ids: Array[StringName] = []
