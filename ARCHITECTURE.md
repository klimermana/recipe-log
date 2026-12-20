# Architecture

## Code map

- App/RecipeLog.swift owns the scene, quit handling and menus. The observable Journal lives in
  App/LibraryCoordinator.swift with persistence and reload handling. Extensions in RecipeSession,
  LibraryIndex, LibraryDocuments and Backups group editing, search, document actions and recovery.
- `App/LibraryView.swift`: the two-column window, combined recipe and batch sidebar, and toolbar.
- `App/Editor/`: the batch page: Recipe and Notes in Read mode, Ingredients and Method in Edit mode,
  bullet lists and the side-by-side `CookingColumns` layout.
- `App/IngredientList.swift`, `IngredientRow.swift`, `IngredientDrag.swift`: ingredient editing,
  multi-selection and drag between groups.
- `App/MethodText.swift`: the method editor; stored ingredient references become inline chips.
- `App/Notebook.swift`: the recipe picture and drawing picker, ingredient notes and the folder tabs.
- `App/Timers.swift`: cooking timers and alerts.
- `Sources/RecipeCore/`: the model and logic, with no UI. `Recipe.swift` (recipes, batches, steps),
  `IngredientLayout.swift` (groups over flat rows), `Portion.swift` (linked shares that scale),
  `Comparison.swift` (batch diffs), `Components.swift` (links to other recipes), `TrackedValue.swift`,
  `CookingTime.swift`, `Catalog.swift` (offline autocomplete), `Storage.swift` (SwiftData and backups),
  `RecipeArt.swift` (built-in drawings and how one is picked from a name), `PictureFile.swift` (image files
  to stored pictures), `RecipeSpec.swift` (the `recipe-cli` input format).
- `App/Cookbook.swift`: palette and the built-in drawings (`RecipeMark`).
- `CLI/RecipeCLI.swift`: `recipe-cli`.

Each SwiftData record holds summary fields for search plus the recipe as JSON. Method steps refer to
ingredients by stable numeric IDs, never positions; structural ingredient changes go through
`Batch.layout`. The Xcode target compiles `App/` and `Sources/RecipeCore/` directly, while SwiftPM
builds `App/` as an executable target so tests can reach the views.

## Manual checks

The RecipeLogUI scheme covers creation, cooking mode, comparison and ingredient focus. Before a release, on a throwaway recipe:

1. Switch Read ↔ Edit (⌘E) and between tabs: no spinning wheel. Widen and narrow the window across
   the point where the method column would drop below 300 pt: ingredients sit beside the method until
   then and stack below it. A long unbreakable ingredient name stacks them sooner.
2. Ingredients: add groups, drag rows and whole groups, multi-select with ⌘ or ⇧, undo with ⌘Z.
   Names capitalize their first letter when a field is committed.
3. Method: insert an ingredient with `@`, click its chip to change the share, select a temperature and
   choose Track Value. Method group tabs in Read mode filter the steps.
4. Notes: add bullets with Return; an empty bullet disappears when focus leaves. Add a tasting.
5. New Batch carries Try next time into Changes for this batch; Compare and History show the changes.
6. Link an ingredient to another recipe; the badge shows the batch used and the component lists Used in.
7. Timers: start a duration from a method step, pause, add a minute, let one finish.
8. Rename from the header and the sidebar, choose a drawing, set and remove a recipe photo, and add ingredient notes
   from ⓘ and the Ingredients panel.
9. In an isolated test store, export, restore, then recover one recipe. Check that copies preserve batch history.
10. In Cook, check off multiple ingredients and steps, toggle Cook off and on, start a timer and switch recipes. Return through the timer strip.
    Check that leaving Cook releases the display sleep assertion. Verify the visual alert with sound off.
11. With VoiceOver, check chip descriptions, keyboard focus through rows and after deletion, and selection
    with Space. Move selected rows with Command-Option-Up or Down. Review contrast in both appearances.
12. Check the recipe issues menu with missing links, a partially allocated ingredient and an unused value.
    Verify navigation to each target. Confirm the earlier batch banner starts a copy.
