extends RefCounted
class_name Customer

## A single queued customer and the recipe they're waiting on. Plain
## RefCounted rather than a Resource — customers are transient runtime
## state, not a save-able data asset.

var id: int
var recipe_id: StringName
## How many units of recipe_id this order needs in total, and how many
## have been handed over so far — orders larger than 1 (driven by a
## location's difficulty, see GameState.get_order_quantity) are
## fulfilled incrementally as matching dishes land in the window.
var quantity_needed: int
var quantity_fulfilled: int = 0

func _init(p_id: int, p_recipe_id: StringName, p_quantity_needed: int = 1) -> void:
	id = p_id
	recipe_id = p_recipe_id
	quantity_needed = p_quantity_needed
