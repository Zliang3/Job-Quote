extends Node

## Owns the customer line: who's waiting, what they ordered, and when
## new customers arrive. Deliberately separate from GameState — this is
## "who wants what, and when" (queueing), while GameState is "the
## economy that fulfills it" (cooking, stock, currency, the service
## window). The bridge between the two is GameState's window logic,
## which scans queue here and calls remove_customer() on a match.

signal queue_changed(new_queue: Array)

const MAX_QUEUE_SIZE := 5
const MIN_SPAWN_INTERVAL := 4.0
const MAX_SPAWN_INTERVAL := 8.0

var queue: Array[Customer] = []

var _next_customer_id: int = 1
var _spawn_timer: Timer

func _ready() -> void:
	_spawn_timer = Timer.new()
	_spawn_timer.one_shot = true
	add_child(_spawn_timer)
	_spawn_timer.timeout.connect(_on_spawn_timer_timeout)
	_queue_next_spawn()

func front() -> Customer:
	return queue[0] if not queue.is_empty() else null

func remove_customer(customer: Customer) -> void:
	var had_customer := queue.has(customer)
	queue.erase(customer)
	if had_customer:
		queue_changed.emit(queue)

## Re-broadcasts the current queue as-is — used when a customer's
## order progresses (GameState.Customer.quantity_fulfilled increments)
## without actually leaving the queue, so listeners like the UI still
## refresh to show updated progress.
func notify_changed() -> void:
	queue_changed.emit(queue)

func _queue_next_spawn() -> void:
	## Marketing upgrade and the current location's difficulty both
	## shorten the interval between arrivals.
	var interval := randf_range(MIN_SPAWN_INTERVAL, MAX_SPAWN_INTERVAL)
	interval *= GameState.get_upgrade_multiplier(&"marketing")
	interval *= GameState.get_customer_spawn_interval_multiplier()
	_spawn_timer.start(interval)

func _on_spawn_timer_timeout() -> void:
	## Waiting Area upgrade raises how many customers can be in line.
	var effective_max_size := MAX_QUEUE_SIZE + GameState.get_upgrade_flat_bonus(&"waiting_area")
	var recipe_ids := GameState.get_available_recipe_ids()
	if queue.size() < effective_max_size and not recipe_ids.is_empty():
		var recipe_id: StringName = recipe_ids[randi() % recipe_ids.size()]
		var quantity := GameState.get_order_quantity()
		queue.append(Customer.new(_next_customer_id, recipe_id, quantity))
		_next_customer_id += 1
		queue_changed.emit(queue)
	_queue_next_spawn()

## TODO / Future Notes:
## - No patience/timeout yet — customers wait indefinitely once queued,
##   they just can't join if the line is full. A later pass could add
##   a per-customer timer and a "left angry" penalty.
## - Order recipe is uniform-random across the current location's
##   unlocked roster (GameState.get_available_recipe_ids), and order
##   quantity scales with location difficulty
##   (GameState.get_order_quantity) — customers never ask for a dish
##   the current menu can't make.
