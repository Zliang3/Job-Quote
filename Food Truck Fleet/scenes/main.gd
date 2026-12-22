extends Control

## UI layer only. Reads from and calls into the GameState / OrderQueue
## autoloads; holds no economy or queue logic of its own (see
## CLAUDE.md).

@onready var currency_label: Label = %CurrencyLabel
@onready var truck_level_label: Label = %TruckLevelLabel
@onready var queue_container: HBoxContainer = %QueueContainer
@onready var ingredients_container: HBoxContainer = %IngredientsContainer
@onready var location_selector: HBoxContainer = %LocationSelector
@onready var recipe_selector: HBoxContainer = %RecipeSelector
@onready var food_display: ColorRect = %FoodDisplay
@onready var cooked_count_label: Label = %CookedCountLabel
@onready var cook_button: Button = %CookButton
@onready var ready_chip: ColorRect = %ReadyChip
@onready var window_container: HBoxContainer = %WindowContainer
@onready var penalty_label: Label = %PenaltyLabel
@onready var level_up_button: Button = %LevelUpButton
@onready var new_truck_button: Button = %NewTruckButton
@onready var upgrades_container: GridContainer = %UpgradesContainer
@onready var setup_overlay: ColorRect = %SetupOverlay
@onready var setup_location_list: HBoxContainer = %SetupLocationList

const EMPTY_WINDOW_SLOT_COLOR := Color(0.25, 0.25, 0.3, 1)

var _cooking: bool = false
## One ColorRect per window slot, built once in _ready since window
## size (GameState.WINDOW_SIZE) is fixed for this pass.
var _window_slot_rects: Array = []

## recipe_id -> Button. Built once in _ready for every recipe
## GameState knows about; _update_recipe_buttons() shows/hides per the
## current location's roster and swaps each between a normal selectable
## state and a locked "unlock to use" state.
var _recipe_buttons: Dictionary = {}
## location_id -> Button. Same idea as _recipe_buttons.
var _location_buttons: Dictionary = {}
## ingredient_id -> { column: VBoxContainer, stock_label: Label, buy_button: Button }.
## Built once for every ingredient GameState knows about;
## _update_ingredient_visibility() shows/hides per the current
## location's cuisine (see GameState.get_current_location_ingredient_ids).
var _ingredient_rows: Dictionary = {}
## upgrade_id -> { info_label: Label, buy_button: Button }
var _upgrade_rows: Dictionary = {}

func _ready() -> void:
	_build_location_selector()
	_build_recipe_selector()
	_build_ingredient_rows()
	_build_window_slots()
	_build_upgrade_rows()
	_build_setup_overlay()

	cook_button.pressed.connect(_on_cook_pressed)
	level_up_button.pressed.connect(_on_level_up_pressed)

	ready_chip.mouse_filter = Control.MOUSE_FILTER_STOP
	ready_chip.set_drag_forwarding(
		_get_ready_chip_drag_data,
		func(_p, _d): return false,
		func(_p, _d): pass,
	)

	GameState.currency_changed.connect(_on_currency_changed)
	GameState.truck_level_changed.connect(_on_truck_level_changed)
	GameState.ingredient_stock_changed.connect(_on_ingredient_stock_changed)
	GameState.cooked_inventory_changed.connect(_on_cooked_inventory_changed)
	GameState.selected_recipe_changed.connect(_on_selected_recipe_changed)
	GameState.window_changed.connect(_on_window_changed)
	GameState.upgrade_levels_changed.connect(_on_upgrade_levels_changed)
	GameState.location_changed.connect(_on_location_changed)
	GameState.unlocks_changed.connect(_on_unlocks_changed)
	GameState.wrong_order_penalized.connect(_on_wrong_order_penalized)
	OrderQueue.queue_changed.connect(_on_queue_changed)

	new_truck_button.disabled = true
	new_truck_button.tooltip_text = "Coming soon — second truck (Phase 4)"

	_on_currency_changed(GameState.currency)
	_on_truck_level_changed(GameState.truck_level)
	_on_ingredient_stock_changed(GameState.ingredient_stock)
	_on_cooked_inventory_changed(GameState.cooked_inventory)
	_on_selected_recipe_changed(GameState.selected_recipe_id)
	_on_window_changed(GameState.window_slots)
	_on_upgrade_levels_changed(GameState.upgrade_levels)
	_on_queue_changed(OrderQueue.queue)
	_update_location_buttons()
	_update_recipe_buttons()
	_update_ingredient_visibility()

## One button per recipe GameState knows about (not just the current
## location's roster) so switching locations never needs to rebuild the
## row — _update_recipe_buttons() just shows/hides and re-skins them.
func _build_recipe_selector() -> void:
	for id in GameState.recipes:
		var button := Button.new()
		button.custom_minimum_size = Vector2(130, 48)
		button.pressed.connect(_on_recipe_button_pressed.bind(id))
		recipe_selector.add_child(button)
		_recipe_buttons[id] = button

## One button per location GameState knows about, same idea as
## _build_recipe_selector().
func _build_location_selector() -> void:
	for id in GameState.locations:
		var button := Button.new()
		button.custom_minimum_size = Vector2(150, 48)
		button.pressed.connect(_on_location_button_pressed.bind(id))
		location_selector.add_child(button)
		_location_buttons[id] = button

func _build_ingredient_rows() -> void:
	for id in GameState.ingredients:
		var ingredient: Ingredient = GameState.ingredients[id]
		var column := VBoxContainer.new()

		var stock_label := Label.new()
		stock_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		column.add_child(stock_label)

		var buy_button := Button.new()
		buy_button.text = "Buy %s x%d\n($%.0f)" % [
			ingredient.display_name,
			ingredient.buy_batch_size,
			GameState.get_ingredient_buy_cost(id),
		]
		buy_button.pressed.connect(_on_buy_ingredient_pressed.bind(id))
		column.add_child(buy_button)

		ingredients_container.add_child(column)
		_ingredient_rows[id] = {"column": column, "stock_label": stock_label, "buy_button": buy_button}

func _build_window_slots() -> void:
	for i in GameState.WINDOW_SIZE:
		_window_slot_rects.append(_create_window_slot(i))

## Each window slot is a drag-and-drop target: dropping a dragged food
## chip (see _get_ready_chip_drag_data) onto an empty slot serves it.
func _create_window_slot(index: int) -> ColorRect:
	var slot := ColorRect.new()
	slot.custom_minimum_size = Vector2(56, 56)
	slot.color = EMPTY_WINDOW_SLOT_COLOR
	slot.mouse_filter = Control.MOUSE_FILTER_STOP
	slot.set_drag_forwarding(
		func(_p): return null,
		_can_drop_on_window_slot.bind(index),
		_drop_on_window_slot.bind(index),
	)
	window_container.add_child(slot)
	return slot

## Shown once at launch (no save/load yet, see CLAUDE.md Phase 7 — this
## overlay reappears every run for now). Every location is offered here
## as an equally free starting pick, unlike select_location()'s
## mid-game unlock gate — see GameState.start_at_location().
func _build_setup_overlay() -> void:
	for id in GameState.locations:
		var location: Location = GameState.locations[id]
		var button := Button.new()
		button.custom_minimum_size = Vector2(200, 88)
		button.text = "%s\n(%s)" % [location.display_name, location.cuisine_name]
		button.pressed.connect(_on_setup_location_pressed.bind(id))
		setup_location_list.add_child(button)

func _on_setup_location_pressed(id: StringName) -> void:
	GameState.start_at_location(id)
	setup_overlay.visible = false

func _build_upgrade_rows() -> void:
	for id in GameState.upgrades:
		var column := VBoxContainer.new()

		var info_label := Label.new()
		info_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		column.add_child(info_label)

		var buy_button := Button.new()
		buy_button.custom_minimum_size = Vector2(150, 44)
		buy_button.pressed.connect(_on_buy_upgrade_pressed.bind(id))
		column.add_child(buy_button)

		upgrades_container.add_child(column)
		_upgrade_rows[id] = {"info_label": info_label, "buy_button": buy_button}

func _on_recipe_button_pressed(id: StringName) -> void:
	if GameState.unlocked_recipe_ids.get(id, false):
		GameState.select_recipe(id)
	else:
		GameState.unlock_recipe(id)

func _on_location_button_pressed(id: StringName) -> void:
	if GameState.unlocked_location_ids.get(id, false):
		GameState.select_location(id)
	else:
		GameState.unlock_location(id)

func _on_cook_pressed() -> void:
	if _cooking:
		return
	var recipe: Recipe = GameState.get_selected_recipe()
	var cook_time := GameState.get_effective_cook_time(recipe.id)
	_cooking = true
	_update_cook_button_enabled()

	## Sizzle in place for the whole cook duration so the wait actually
	## reads as "cooking," then a quick pop when the food's done.
	var sizzle := create_tween()
	sizzle.set_loops()
	sizzle.tween_property(food_display, "scale", Vector2(1.1, 0.92), 0.15).set_trans(Tween.TRANS_SINE)
	sizzle.tween_property(food_display, "scale", Vector2(0.92, 1.1), 0.15).set_trans(Tween.TRANS_SINE)
	sizzle.tween_property(food_display, "scale", Vector2.ONE, 0.15).set_trans(Tween.TRANS_SINE)

	await get_tree().create_timer(cook_time).timeout

	sizzle.kill()
	food_display.scale = Vector2.ONE
	GameState.cook(recipe.id)

	var pop := create_tween()
	pop.tween_property(food_display, "scale", Vector2(1.3, 1.3), 0.08)
	pop.tween_property(food_display, "scale", Vector2.ONE, 0.12)

	_cooking = false
	_update_cook_button_enabled()

## Drag source for the "Ready" food chip — starting a drag here is how
## the player hands a finished dish to the service window (see
## _can_drop_on_window_slot / _drop_on_window_slot).
func _get_ready_chip_drag_data(_at_position: Vector2) -> Variant:
	var recipe_id: StringName = GameState.selected_recipe_id
	if GameState.cooked_inventory.get(recipe_id, 0) <= 0:
		return null

	var preview := ColorRect.new()
	preview.custom_minimum_size = Vector2(64, 64)
	preview.size = Vector2(64, 64)
	preview.color = GameState.recipes[recipe_id].placeholder_color
	set_drag_preview(preview)

	return {"recipe_id": recipe_id}

func _can_drop_on_window_slot(_at_position: Vector2, data: Variant, slot_index: int) -> bool:
	if typeof(data) != TYPE_DICTIONARY or not data.has("recipe_id"):
		return false
	return GameState.window_slots[slot_index] == &""

func _drop_on_window_slot(_at_position: Vector2, data: Variant, slot_index: int) -> void:
	GameState.place_in_window_at(data["recipe_id"], slot_index)

func _on_level_up_pressed() -> void:
	GameState.level_up()

func _on_buy_ingredient_pressed(id: StringName) -> void:
	GameState.buy_ingredient(id)

func _on_buy_upgrade_pressed(id: StringName) -> void:
	GameState.buy_upgrade(id)

func _on_currency_changed(new_amount: float) -> void:
	currency_label.text = "$ %.1f" % new_amount
	level_up_button.disabled = new_amount < GameState.get_level_up_cost()
	for id in _ingredient_rows:
		_ingredient_rows[id].buy_button.disabled = new_amount < GameState.get_ingredient_buy_cost(id)
	_update_upgrade_buttons_enabled()
	_update_recipe_buttons()
	_update_location_buttons()

func _on_truck_level_changed(new_level: int) -> void:
	truck_level_label.text = "Truck Lv. %d" % new_level
	level_up_button.text = "Level Up ($%.0f)" % GameState.get_level_up_cost()
	level_up_button.disabled = GameState.currency < GameState.get_level_up_cost()
	_update_cook_button_enabled()

func _on_ingredient_stock_changed(new_stock: Dictionary) -> void:
	for id in _ingredient_rows:
		var ingredient: Ingredient = GameState.ingredients[id]
		_ingredient_rows[id].stock_label.text = "%s: %d" % [ingredient.display_name, new_stock.get(id, 0)]
	_update_cook_button_enabled()

func _on_cooked_inventory_changed(new_inventory: Dictionary) -> void:
	cooked_count_label.text = "Ready: %d" % new_inventory.get(GameState.selected_recipe_id, 0)
	_update_ready_chip()

func _on_selected_recipe_changed(new_id: StringName) -> void:
	var recipe: Recipe = GameState.recipes[new_id]
	food_display.color = recipe.placeholder_color
	cook_button.text = "Cook %s" % recipe.display_name
	cooked_count_label.text = "Ready: %d" % GameState.cooked_inventory.get(new_id, 0)
	_update_cook_button_enabled()
	_update_ready_chip()
	_update_recipe_buttons()

## Flashes a brief warning when a placed dish matched no one — the
## slot itself doesn't visually change (it still sits there normally,
## see GameState.place_in_window_at), so this is the only feedback the
## player gets that they guessed wrong.
func _on_wrong_order_penalized(recipe_id: StringName, penalty: float) -> void:
	var recipe: Recipe = GameState.recipes.get(recipe_id)
	var display_name: String = recipe.display_name if recipe else "?"
	penalty_label.text = "Wrong order — wasted %s (-$%.1f)" % [display_name, penalty]
	await get_tree().create_timer(1.5).timeout
	penalty_label.text = ""

func _on_location_changed(_new_location_id: StringName) -> void:
	_update_location_buttons()
	_update_recipe_buttons()
	_update_ingredient_visibility()

func _on_unlocks_changed() -> void:
	_update_location_buttons()
	_update_recipe_buttons()

func _on_window_changed(new_window: Array) -> void:
	## Extra Window Slot upgrade can grow new_window past the slot count
	## built in _build_window_slots(), so add rects to match on demand.
	while _window_slot_rects.size() < new_window.size():
		_window_slot_rects.append(_create_window_slot(_window_slot_rects.size()))

	for i in new_window.size():
		var recipe_id: StringName = new_window[i]
		if recipe_id == &"":
			_window_slot_rects[i].color = EMPTY_WINDOW_SLOT_COLOR
		else:
			_window_slot_rects[i].color = GameState.recipes[recipe_id].placeholder_color

func _on_queue_changed(queue: Array) -> void:
	for child in queue_container.get_children():
		child.queue_free()

	for i in queue.size():
		var customer: Customer = queue[i]
		var recipe: Recipe = GameState.recipes.get(customer.recipe_id)
		var chip := VBoxContainer.new()

		var icon := ColorRect.new()
		icon.custom_minimum_size = Vector2(48, 48)
		icon.color = recipe.placeholder_color if recipe else Color.GRAY
		if i == 0:
			icon.color = icon.color.lightened(0.35)
		chip.add_child(icon)

		var label := Label.new()
		label.text = recipe.display_name if recipe else "?"
		if customer.quantity_needed > 1:
			label.text += " (%d/%d)" % [customer.quantity_fulfilled, customer.quantity_needed]
		label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		chip.add_child(label)

		queue_container.add_child(chip)

func _on_upgrade_levels_changed(new_levels: Dictionary) -> void:
	for id in _upgrade_rows:
		var upgrade: Upgrade = GameState.upgrades[id]
		var level: int = new_levels.get(id, 0)
		_upgrade_rows[id].info_label.text = "%s (Lv. %d)\n%s" % [upgrade.display_name, level, upgrade.description]
		_upgrade_rows[id].buy_button.text = "Upgrade ($%.0f)" % GameState.get_upgrade_cost(id)
	_update_upgrade_buttons_enabled()

func _update_upgrade_buttons_enabled() -> void:
	for id in _upgrade_rows:
		_upgrade_rows[id].buy_button.disabled = GameState.currency < GameState.get_upgrade_cost(id)

func _update_cook_button_enabled() -> void:
	cook_button.disabled = _cooking or not GameState.can_cook(GameState.selected_recipe_id)

## Shows only the current location's roster; each button is either a
## normal selectable recipe or, if not yet unlocked, a "🔒 buy to
## unlock" affordance (see _on_recipe_button_pressed).
func _update_recipe_buttons() -> void:
	var location := GameState.get_current_location()
	var roster: Array = location.recipe_ids if location else []
	for id in _recipe_buttons:
		var button: Button = _recipe_buttons[id]
		var recipe: Recipe = GameState.recipes[id]
		button.visible = roster.has(id)
		if GameState.unlocked_recipe_ids.get(id, false):
			button.text = recipe.display_name
			button.disabled = false
			button.modulate = Color.WHITE if id == GameState.selected_recipe_id else Color(0.7, 0.7, 0.7, 1)
		else:
			button.text = "🔒 %s\n($%.0f)" % [recipe.display_name, recipe.unlock_cost]
			button.disabled = GameState.currency < recipe.unlock_cost
			button.modulate = Color.WHITE

## Same idea as _update_recipe_buttons() but for locations themselves
## (see _on_location_button_pressed).
func _update_location_buttons() -> void:
	for id in _location_buttons:
		var button: Button = _location_buttons[id]
		var location: Location = GameState.locations[id]
		if GameState.unlocked_location_ids.get(id, false):
			button.text = "%s\n(%s)" % [location.display_name, location.cuisine_name]
			button.disabled = false
			button.modulate = Color.WHITE if id == GameState.current_location_id else Color(0.7, 0.7, 0.7, 1)
		else:
			button.text = "🔒 %s\n($%.0f)" % [location.display_name, location.unlock_cost]
			button.disabled = GameState.currency < location.unlock_cost
			button.modulate = Color.WHITE

## Shows only the ingredients the current location's cuisine actually
## uses (e.g. Little Italy has no use for Lettuce or Salsa).
func _update_ingredient_visibility() -> void:
	var cuisine_ingredient_ids := GameState.get_current_location_ingredient_ids()
	for id in _ingredient_rows:
		_ingredient_rows[id].column.visible = cuisine_ingredient_ids.has(id)

## Shows the draggable "Ready" chip only when there's stock of the
## selected recipe to hand off; dragging it onto a window slot is what
## actually serves it (see _get_ready_chip_drag_data).
func _update_ready_chip() -> void:
	var recipe_id: StringName = GameState.selected_recipe_id
	var count: int = GameState.cooked_inventory.get(recipe_id, 0)
	ready_chip.visible = count > 0
	if count > 0:
		ready_chip.color = GameState.recipes[recipe_id].placeholder_color
		ready_chip.tooltip_text = "Drag to the service window"
