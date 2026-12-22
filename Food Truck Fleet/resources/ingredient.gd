extends Resource
class_name Ingredient

## Data-driven definition of a purchasable ingredient that recipes
## consume when cooking. Ingredients are bought with currency (see
## GameState.buy_ingredient), not gathered directly — the player earns
## currency by serving food, then reinvests it into ingredient stock.

@export var id: StringName = &""
@export var display_name: String = ""
@export var buy_cost_per_unit: float = 1.0
@export var buy_batch_size: int = 5
@export var placeholder_color: Color = Color.WHITE
