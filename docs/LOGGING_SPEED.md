# Meal logging speed — tap audit

Taps from Home to a food saved in a meal, for the five commonest ways of logging.
Typing (search text) and the camera pointing at a barcode are not taps. Audit of
16 Dec 2026.

The starting point is Home's quick-log **Log meal** tile, which opens a new meal
(`AppRoute.mealEdit(id: nil)`). A new meal is already named for the time of day
(breakfast 5–11, lunch 11–14, snack 14–17, dinner 17–22, late), and that name
needs no tap.

## Before / after

| Path | Before | After | What changed |
|---|---|---|---|
| Search | 6: Log meal → Add food → search field → result → Add to meal → Save | **5**: Log meal → search field → result → Add to meal → Save | The picker opens by itself on a new empty meal; a searched food starts at the portion logged last time (it used to start at 100 g) |
| Recent | 5: Log meal → Add food → recent food → Add to meal → Save | **4**: Log meal → recent food → Add to meal → Save | Picker opens by itself |
| Favourite | 3: Meals tab → long-press the favourite → Log meal | **2**: Meals tab → ⊕ on the favourite's row | One-tap log button on the row, with an "Added N foods · Undo" toast (Undo deletes the logged meal) |
| Barcode (own food) | 5: Log meal → Add food → Scan barcode → (scan) → Add to meal → Save | **4**: Log meal → Scan barcode → (scan) → Add to meal → Save | Picker opens by itself; the amount starts at the last portion from the 90-day habits, not only from the recent list |
| Repeat a past meal | 5: Log meal → Add food → Repeat a past meal → the meal → Save | **4**: Log meal → Repeat a past meal → the meal → Save | Picker opens by itself |
| Each further food in the same meal | 3: Add food → food → Add to meal | **2**: food → Add and keep adding | "Add and keep adding" adds the food and goes back to the list; the close button then reads "Done", and a line says how many foods were added |

Portion adjustments aren't counted above. Starting at the last portion everywhere
(search, recent, barcode, multi-add: `MealLoggingDefaults.startingAmount`) removes
the stepper taps whenever the user eats their usual amount.

## The defaults (tested)

- `MealLoggingDefaults.slot(at:)` / `MealFeatureStore.newMealSlot`: the new meal's
  slot and name from the store's injected clock.
- `MealLoggingDefaults.opensFoodPicker`: only a new meal with no foods, and only
  once. Closing the picker leaves the editor (quick add, name, time) as before.
- `MealLoggingDefaults.startingAmount`: the last logged portion in display units,
  else the usual amount (100 g, 250 ml, 1 piece…).
- `MealFeatureStore.logTemplate`: a favourite logged now, with current numbers.

Tests: `MealLoggingDefaultsTests` (domain) and `MealLoggingSpeedTests` (store, injected clock).

## Considered, not done

- **Focus the search field when the picker opens**: one tap fewer on the search path,
  but the keyboard would cover the recent foods, barcode and repeat rows. That makes
  the other four paths slower.
- **Save without the Save tap** (log straight from the picker into a new meal):
  the editor is where the time, name and foods are checked, and a saved meal
  nobody reviewed is harder to undo than one more tap.
- **Favourites on Home**: would make the favourite path one tap, but Home files are
  out of this area.
