# CLAUDE.md — Food Truck Tycoon (working title)

This file gives Claude (via Claude Code) persistent context on this project.
Read this before making changes. Keep it updated as the project evolves —
it's the source of truth for what exists, what's stubbed, and what's next.

## Project Overview

A mobile clicker/idle game about building a food truck empire.
Core fantasy: tap to cook food, sell it, level up your truck, eventually
run multiple trucks. Later phases add resource management and an
active "Overcooked-style" cooking mini-game.

- **Engine:** Godot 4.x, GDScript
- **Platforms:** Android + iOS (single codebase, exported separately)
- **Orientation:** Landscape (fixed)
- **Session model:** Undecided — may become time-locked (energy/stamina
  gated sessions) or free-play idle. Do not hardcode assumptions about
  this; keep the game-state layer agnostic until decided.

## Architecture Principles

- **Game state is decoupled from UI.** All economy logic (currency,
  truck level, yield rates, sell prices) lives in an autoload/singleton
  script, not in UI node scripts. UI reads from and calls into this
  singleton; it never owns economy logic itself.
- **Data-driven items/recipes.** Even with one food item, it should be
  represented as a resource/data structure (e.g. an `Item` or `Recipe`
  class), not hardcoded values scattered across scripts. This is so
  Phase 3 (multi-step cooking mini-game) can plug in without a rewrite.
- **Placeholder-first art.** Colored rectangles, primitive shapes, and
  text labels are fine until a phase explicitly calls for real art or
  animation. Don't spend effort on visual polish ahead of schedule.
- **No premature systems.** Don't build multi-truck logic, save/load,
  monetization, or energy systems until a phase explicitly asks for them,
  even if it seems like "just a little more work" while already in that
  file. Flag it as a future TODO instead.

## Phase Status

Update this table as phases complete. Mark status as `not started`,
`in progress`, or `done`.

| Phase | Description | Status |
|-------|-------------|--------|
| 1 | Core loop skeleton: tap to cook, sell (auto or manual), currency, level-up single truck, locked stub for 2nd truck | done |
| 2 | Resource-building layer (ingredients, sourcing/growing resources feeding into recipes) | done |
| 3 | Active cooking mini-game (Overcooked-style, multi-step prep, lower complexity than the original) | in progress |
| 4 | Multi-truck management | not started |
| 5 | Session model decision (time-locked vs. infinite) + implementation | not started |
| 6 | Real art, sound, animation pass | not started |
| 7 | Save/load persistence | not started |
| 8 | Monetization (if any) | not started |

## Current Scope Boundaries

When working on any phase, explicitly avoid touching future-phase concerns
unless asked. If you notice something that *should* change later because
of current work, note it in a `## TODO / Future Notes` section at the
bottom of the relevant script or in this file — don't implement it early.

## Decisions Log

Record decisions here as they're made, so future sessions don't
re-litigate settled questions.

- **2026-07-07:** Manual "Serve" tap chosen over auto-sell for v1
  economy. Simpler to implement without a passive-income timer; keeps
  the Phase 1 skeleton minimal. Auto-sell remains a candidate future
  toggle (noted as a TODO in `autoload/game_state.gd`), not built.
- **2026-07-07:** Phase 2 ingredients are bought with currency, not
  gathered by tapping or grown passively — loop is Serve → currency →
  buy ingredient stock → Cook consumes it → repeat. Two ingredients for
  v1 (Tortilla, Meat), each in batches of 5. Player starts with
  currency (`GameState.STARTING_CURRENCY`) instead of $0 so the buy
  loop can bootstrap — a $0 start would deadlock (no money to buy, no
  stock to cook/sell to earn money). Set to $100 for now as a generous
  testing value (real balance minimum is $25, one batch of each
  ingredient); revisit before Phase 6 balance/polish pass.
- **2026-07-07:** Phase 3 started per user request: customers now queue
  up (Overcooked-style) and request a specific recipe; cooking that
  recipe and tapping Serve fulfills whoever's at the front of the line.
  Customer queueing lives in its own autoload, `OrderQueue`
  (`autoload/order_queue.gd`), kept separate from `GameState` — queueing
  ("who wants what, when") and economy ("what fulfills it") are
  different concerns. `GameState.serve_front_customer()` is the only
  bridge between them. Went from 1 recipe/2 ingredients to 3
  recipes (Taco, Burrito, Quesadilla) / 5 ingredients (Tortilla, Meat,
  Cheese, Lettuce, Salsa) for variety, each recipe with a different
  cook time so downtime feels distinct per item. The recipe selector
  and ingredient buy rows in `main.gd` are now built dynamically from
  `GameState`'s registries rather than hand-authored per item in the
  scene, so future recipe/ingredient additions won't need scene edits.
  Explicitly NOT built this pass (all confirmed as "later" by the
  user): choosing between multiple truck locations, and ethnic-cuisine
  menu variety. Multi-step prep/plating (chopping, assembly stages)
  also remains unbuilt, so Phase 3 stays `in progress` rather than
  `done`.
- **2026-07-07:** Food window hand-off implemented (`GameState`,
  3 slots via `WINDOW_SIZE`): `place_in_window()` moves one cooked unit
  into an empty slot; `_try_serve_from_window()` runs automatically
  after that and whenever `OrderQueue.queue_changed` fires, matching
  window contents against *any* waiting customer (not strictly the
  front of the line — mirrors a real pass-through window) and paying
  out on a match. This replaces the earlier `serve_front_customer()`
  direct-serve stand-in entirely; the "Serve" button became
  "Put in Window". `OrderQueue.fulfill_front()` was replaced by a
  general `remove_customer()` to support non-FIFO matches.
- **2026-07-08:** Found an economy-wide upgrade system already built in
  `GameState`/`resources/upgrade.gd` (7 tracks: Grill, Marketing, Prep
  Station, Menu Pricing, Bulk Buying, Waiting Area, Extra Window Slot)
  and referenced from `main.gd`, but never mentioned in this log — a
  prior session left it mid-implementation without updating CLAUDE.md
  per the working agreement below. The UI was broken: `main.gd`
  connected signals to `_on_upgrade_levels_changed` and
  `_on_buy_upgrade_pressed`, neither of which existed, so the scene
  would throw on load. Finished wiring both (upgrade rows now show
  name/level/description and a priced, enabled/disabled buy button).
  Also found and fixed a second bug while verifying: buying "Extra
  Window Slot" grows `GameState.window_slots`, but `main.gd`'s
  `_window_slot_rects` was built once at a fixed size and never grew,
  so `_on_window_changed` indexed out of bounds on the first such
  purchase — it now grows `_window_slot_rects` on demand. Verified via
  a headless Godot smoke test (instancing `main.tscn`, buying every
  upgrade twice, asserting no script errors) rather than visually,
  because this sandbox's screen capture could not show real
  interactive app windows — worth a real in-editor click-through next
  session to confirm the upgrade panel actually looks right.
- **2026-07-08:** Replaced the "Put in Window" button with drag-and-drop
  per user request: a draggable "Ready" chip (`main.gd`'s `ready_chip`)
  appears whenever there's cooked stock of the selected recipe, and the
  player drags it onto a specific service window slot to serve — each
  slot rejects the drop if already occupied (via Godot's
  `Control.set_drag_forwarding`, no per-node scripts needed).
  `GameState.place_in_window(recipe_id)` (auto first-empty-slot) was
  replaced with `place_in_window_at(recipe_id, slot_index)` (a specific
  slot, chosen by the drop target). Also gave the Cook action a real
  "sizzle" animation (a looping squash/stretch tween spanning the whole
  cook duration, ending in a pop) instead of the old instant tween, and
  fixed a bug found in the process: the cook wait was reading
  `recipe.base_cook_time` directly instead of
  `GameState.get_effective_cook_time()`, so the Grill upgrade was never
  actually doing anything.
- **2026-07-08:** Built the location/cuisine/difficulty/recipe-unlock
  system per user request (full design in
  `~/.claude/plans/misty-wibbling-river.md`), resolving the Open
  Questions entry below about how locations and ethnic cuisine map onto
  the data model. Key shape: a new `Location` resource
  (`resources/location.gd`) holds a cuisine name, a roster of recipe
  ids (recipes stay global data assets; a location just picks which are
  on its menu), an `unlock_cost`, and a single `difficulty` scalar that
  `GameState` derives two things from — `get_customer_spawn_interval_multiplier()`
  (faster arrivals at harder locations, combining multiplicatively with
  the existing Marketing upgrade in `OrderQueue`) and
  `get_order_quantity()` (orders bigger than 1 unit at harder
  locations). `Recipe` gained its own `unlock_cost` for higher-tier
  recipes that need more ingredients but pay out more (e.g. `nachos`,
  60 to unlock, in `taco_truck_alley`'s roster) — no separate "tier"
  concept needed. `Customer` gained `quantity_needed`/
  `quantity_fulfilled` so multi-unit orders are paid out and fulfilled
  incrementally per dish (`GameState._try_serve_from_window()`) rather
  than all at once. Per explicit user clarification, this is
  single-truck-switchable, not true concurrent multi-truck — currency,
  truck level, ingredient stock, and upgrade levels stay global across
  locations; only the recipe roster and spawn rate change when
  switching. The locked "New Truck" button and Phase 4 itself are
  untouched. Two locations shipped to prove it out: `taco_truck_alley`
  (starting, Mexican, difficulty 1.0, free) and `little_italy_corner`
  (Italian — Pizza Slice, Pasta — difficulty 1.8, $150 to unlock).
  Verified via headless smoke test (location switching filters the
  recipe selector correctly, locked recipes/locations reject
  selection until unlocked then succeed, a quantity-2 order requires
  two separate window drops before the customer leaves) plus a minute
  of live headless play with no errors.
- **2026-07-08:** Per user follow-up, the ingredients panel is now also
  cuisine-scoped, not just recipes: `GameState.get_current_location_ingredient_ids()`
  returns the union of `required_ingredient_ids` across the current
  location's recipe roster, and `main.gd` shows/hides each ingredient's
  whole column accordingly (same build-once/toggle-visibility pattern
  used for the recipe and location selectors). Shared ingredients
  (e.g. Cheese, used by both Mexican and Italian recipes) correctly
  stay visible at both locations — verified via headless smoke test.
- **2026-07-08:** Added a pre-game setup step per user request — a
  full-screen overlay (`main.tscn`'s `SetupOverlay`, drawn on top of
  the HUD and blocking input beneath it via `mouse_filter`) shown at
  launch, listing every `Location` as an equally free starting pick
  ("Chinese in downtown Manhattan or Italian in Oakland" kind of
  choice). Chosen as a lightweight overlay rather than a real separate
  `.tscn` scene transition, since there's no save/load yet (Phase 7) —
  it'll show on every launch either way for now, so scene-transition
  machinery wouldn't earn its keep yet; revisit as a real scene once
  Phase 7 exists and this should only run for brand-new saves.
  `GameState.start_at_location(id)` is the new entry point: unlike
  `select_location()` (mid-game switching, requires already-unlocked),
  it unlocks whichever location is chosen for free — it's the player's
  inaugural home base, not a paid expansion — while every other
  location keeps its normal `unlock_cost` gate for later expansion.
  Both functions now share recipe re-seeding logic via a new private
  `_set_current_location()`. Verified via headless smoke test (overlay
  visible at launch, hides on pick, chosen location unlocked for free
  with currency unchanged, recipe selector follows).
- **2026-07-08:** Added a wrong-order penalty per user request:
  `GameState.place_in_window_at()` now checks, at the moment a dish is
  placed, whether anyone currently in `OrderQueue.queue` actually wants
  that recipe — if not, `_penalize_wrong_order()` docks
  `WRONG_ORDER_PENALTY_RATE` (0.5) of the dish's sell price from
  currency (floored at 0), once. Deliberately does NOT discard the
  dish or otherwise change window/slot behavior — it still sits in the
  window exactly like before, so a customer who shows up later can
  still pick it up with no further penalty (verified: cooking+placing
  with an empty queue docks currency once and leaves the dish in its
  slot; a customer who then arrives wanting it gets served normally
  with no second penalty). This was a deliberate design choice against
  a simpler alternative (discard immediately on no-match) which would
  have made a dish's window presence always resolve instantly and made
  the multi-slot window — and the "Extra Window Slot" upgrade — mostly
  pointless. New `main.gd` `PenaltyLabel` shows a brief "Wrong order —
  wasted X (-$Y)" message (via the new `wrong_order_penalized` signal)
  since the slot itself gives no visual change on a wrong placement.

## Open Questions

- Time-locked sessions vs. infinite free-play?
- Will the cooking mini-game (Phase 3) share the same scene as idle mode,
  or be a separate mode the player switches into?

## Working Agreement for Claude Code Sessions

- Before starting a new phase, re-read this file and the Phase Status
  table.
- At the end of a session, update Phase Status, Decisions Log, and any
  new Open Questions before wrapping up.
- Keep commits/changes scoped to the phase being worked on. If a prompt
  asks for phase N, don't start phase N+1 work even if it's tempting.
- Prefer small, readable GDScript over clever/compressed code — this
  project will be picked back up intermittently, so clarity matters
  more than brevity.
