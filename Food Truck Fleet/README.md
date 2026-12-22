# Food Truck Tycoon (working title)

Mobile clicker/idle game skeleton. Godot 4.x, GDScript. See `CLAUDE.md`
for full project context, architecture principles, and phase tracking.

## What's implemented (Phase 1 + Phase 2 + Phase 3 in progress)

- Landscape-locked viewport (1280x720, `canvas_items` stretch mode).
- `GameState` autoload singleton (`autoload/game_state.gd`): owns
  currency, truck level, ingredient stock, the recipe catalog, cooked
  inventory (per recipe), and the service window. UI never touches
  economy values directly — it calls methods and listens to signals
  (`currency_changed`, `truck_level_changed`, `ingredient_stock_changed`,
  `cooked_inventory_changed`, `selected_recipe_changed`,
  `window_changed`).
- `OrderQueue` autoload singleton (`autoload/order_queue.gd`): owns the
  customer line — who's waiting and what they ordered — as its own
  concern, separate from the economy. Spawns a new `Customer` every
  4-8s (random) up to a 5-customer cap.
- `Customer` (`resources/customer.gd`): plain runtime object (not a
  Resource asset) holding an id and the requested `recipe_id`.
- **Service window** (in `GameState`): 3 slots. `place_in_window()`
  moves a cooked unit into the first empty slot; `_try_serve_from_window()`
  runs automatically afterward (and whenever the customer queue
  changes) to match window contents against *any* waiting customer —
  not strictly the front of the line, mirroring how a real pass-through
  window works — and pays out on a match. This is the actual "put it at
  the window to get it" hand-off; it replaces the earlier direct-serve
  stand-in.
- `Recipe` resource (`resources/recipe.gd`): data-driven food item
  (cook time, yield, sell price, placeholder color, required
  ingredients + quantities). Three instances now:
  `resources/items/taco.tres`, `burrito.tres`, `quesadilla.tres` — each
  with a different cook time and ingredient mix, so cooking has real
  variety and meaningful downtime per item.
- `Ingredient` resource (`resources/ingredient.gd`): data-driven
  purchasable ingredient (buy cost, batch size, placeholder color).
  Five instances now: `tortilla`, `meat`, `cheese`, `lettuce`, `salsa`
  — different prices/batch costs so recipes trade off differently.
- Main scene (`scenes/main.tscn` + `main.gd`): ingredient buy rows, the
  recipe selector, and the window slots are all built dynamically from
  `GameState`'s data (not hand-authored per item), so adding another
  ingredient or recipe later doesn't require touching the scene file.
  Flow: pick a recipe → tap **Cook** (per-recipe delay + scale-punch
  animation, consumes that recipe's ingredients, disabled if stock is
  short) → tap **Put in Window** to hand it off (disabled unless you
  have stock and an empty slot) → it auto-clears once a matching
  customer is served. Customers show up in a queue row with a
  placeholder color chip for what they want; the front customer is
  highlighted (though the window can serve any of them, not just the
  front one). Placeholder art only — colored rectangles and labels.
- **New Truck** button is present but permanently disabled/locked —
  no multi-truck logic exists yet.

## Decisions made this pass

- **Manual "Serve" tap chosen over auto-sell for v1**, later superseded
  by the window hand-off — still active/manual, not passive.
- **Ingredients are bought with currency**, not gathered by tapping or
  grown passively over time. Loop: window sales earn currency →
  currency buys ingredient stock → stock is consumed by Cook → repeat.
- **Player starts with $100** (`GameState.STARTING_CURRENCY`) as a
  generous testing value; real balance minimum is one batch of every
  ingredient (~$47.50 across all five now). Revisit for real balance
  during a later polish pass.
- **Customer queue is its own autoload (`OrderQueue`), not part of
  `GameState`.** Keeps "who wants what and when" separate from "the
  economy that fulfills it" — the window logic in `GameState` is the
  only place the two talk to each other.
- **The food window auto-matches any waiting customer, not just the
  front of the line.** Chosen because that's how a real service window
  behaves — whoever ordered what's ready picks it up. Flagged as worth
  revisiting if playtesting shows players expect strict FIFO.
- **Multiple locations and ethnic-cuisine menu variety were explicitly
  named as future features, not built.** Recipes/ingredients stay
  data-driven so both can layer on later without a rewrite.

## Explicitly out of scope (not built)

- Multi-step prep / plating depth for the cooking mini-game (chopping,
  assembly stages) — only single-tap-per-recipe cooking exists so far.
- Multiple locations to run the truck at.
- Ethnic-cuisine menu variety (different recipe rosters per cuisine).
- Multiple simultaneous trucks (Phase 4) — button is a locked stub.
- Time-locked vs. infinite session decision (Phase 5).
- Real art/sound/animation polish (Phase 6).
- Save/load persistence — currency and level reset on relaunch
  (Phase 7).
- Monetization (Phase 8).

## Opening the project

Open this folder in Godot 4.x (4.3+ recommended) and run `main.tscn`,
or just hit Play — it's set as the main scene.
