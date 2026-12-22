extends Resource
class_name Recipe

## Data-driven definition of a food item a truck can cook and sell.
## Exists as a resource even with a single recipe in v1 so Phase 2
## (ingredients) and Phase 3 (multi-step prep) can extend it later
## without reworking how items are represented.

@export var id: StringName = &""
@export var display_name: String = ""
@export var base_cook_time: float = 0.6
@export var base_yield: int = 1
@export var base_sell_price: float = 1.0
@export var placeholder_color: Color = Color.WHITE

## 0 = available as soon as this recipe's location is active. >0 =
## must be bought once (GameState.unlock_recipe) before it's
## selectable/cookable — the mechanism for higher-tier recipes that
## need more ingredients but pay out more.
@export var unlock_cost: float = 0.0

## Ingredients (by Ingredient.id) consumed per single unit of this
## recipe produced, and how many of each. Parallel arrays rather than
## embedded Ingredient sub-resources, so recipe .tres files stay simple
## to hand-edit; GameState resolves ids against its ingredient registry.
@export var required_ingredient_ids: Array[StringName] = []
@export var required_ingredient_quantities: Array[int] = []
