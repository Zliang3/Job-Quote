extends Resource
class_name Upgrade

## Data-driven definition of a truck upgrade track. Percentage tracks
## compound per level (e.g. 5% per level means level 3 is 0.95^3, not
## a flat 15%) so gains shrink as the level climbs — a deliberate
## slow-grind curve rather than linear scaling. Flat tracks (queue
## capacity, window slots) add a fixed whole-number amount per level
## instead, since those stats can't be fractional.

@export var id: StringName = &""
@export var display_name: String = ""
@export var description: String = ""
@export var base_cost: float = 20.0
@export var cost_multiplier: float = 1.6

@export var is_percentage: bool = true
## Fraction applied per level for percentage tracks (e.g. 0.05 = 5%).
@export var percent_per_level: float = 0.05
## Whether this percentage track raises the stat (true) or lowers it
## (false) — e.g. Prep Station raises yield, Grill lowers cook time.
@export var increases_stat: bool = true

## Whole units added per level for flat tracks (e.g. +1 queue slot).
@export var flat_per_level: int = 1
