# Recipe Log

A local kitchen notebook for macOS 15 and newer, for perfecting the dishes you already love. Every cook is a numbered batch: write down what you changed, how it went and what to try next, then start the next batch from it and compare.

![Reading a recipe: ingredients beside the method, with this batch's planned changes on top](docs/images/read.png)

- **Batches, not versions of a document.** New Batch copies the last one and carries its "Try next time" into "Changes for this batch", so each batch says why it differs.
- **Compare and History** diff ingredients, steps and tracked values between any two batches. Steps are matched by identity, so inserting one doesn't mark the rest as changed.
- **Linked ingredients.** Method steps reference ingredients by ID (`[3]`, `[3:⅓]`), so amounts follow scaling and edits; type `@` to insert one.
- **Tracked values** such as oil temperature or rest time, diffed between batches.
- **Components.** Link an ingredient to another recipe (a chicken broth in a ramen) and record which batch you used.
- **Notes while cooking.** Cooking notes, ideas for next time and dated tastings are bullet lists you can write in Read mode.
- **Ingredient notes** for brands to use or avoid, shared by every recipe.
- **Cooking timers** from durations in the method, scaling by multiplier or target yield, print, and JSON export.
- Local only: SwiftData on your Mac, no account, no network, no dependencies.

| Notes and tastings | Editing ingredients |
| --- | --- |
| ![Notes tab with bullet notes and tastings](docs/images/notes.png) | ![Edit mode with grouped ingredients](docs/images/edit.png) |

| Ingredient notes | Dark mode |
| --- | --- |
| ![Ingredient notes panel with brands to use and avoid](docs/images/ingredient-notes.png) | ![Read mode in dark appearance](docs/images/read-dark.png) |

Screenshots use invented demo recipes; regenerate them with `SCREENSHOTS=docs/images swift test --filter readmeScreenshots`.

## Run on a Mac

Open `RecipeLog.xcodeproj` in Xcode, select RecipeLog and My Mac, then press ⌘R. The project uses Swift 6, has no external dependencies and was built with Xcode 26.1.1. For a release build from the repository root, run

```sh
xcodebuild -project RecipeLog.xcodeproj -scheme RecipeLog -configuration Release \
  -destination 'platform=macOS' -derivedDataPath DerivedData build
open DerivedData/Build/Products/Release/RecipeLog.app
```

Quit any running copy before opening a rebuilt app. If an older build hangs on launch, use ⌥⌘Esc to quit RecipeLog, then open the Release build above. Leave the library in Application Support intact.

## Log your first batch

1. Press ⌘N, name the recipe and enter its yield, for example 2 jars. Enter a quantity, pick a unit, and add the ingredient and preparation. Choose No unit for counts or an amount like “to taste.” Changing the unit does not convert the quantity. Existing units outside the list remain visible. Tab through a row and press Return in Prep to add another.
2. Choose **Method**. In a step, type `Heat @oil` and choose an ingredient. Click the green ingredient amount to change its share. Enter a fraction such as `1/3`, choose a preset, or use Rest to assign the unused portion. For example, ⅔ of 150 ml shows **⅔ · 100 ml peanut oil** in the editor. The share scales with the batch. Choose Remove link to delete a duplicate occurrence.
3. Turn off **Edit** in the toolbar (⌘E) and open **Notes** for cooking notes, ideas for next time and dated tastings. Notes are bullet points: press Return for the next one, and empty bullets are dropped when you move on. Notes are written in Read mode, so you can take them while cooking; Edit mode has only **Ingredients** and **Method**. Use **Add Tasting** as the batch ages. Notes written before bullets show one bullet per line.
4. Use ⇧⌘N to start a new batch from the batch you are viewing, the newest by default. To go back to an older version, select it first. Use ⇧⌘C to compare any pair.
5. Choose Scale, then enter a multiplier or a target yield in the original unit. Save the preview as a separate batch. Qualitative quantities, temperatures, times and manually typed numbers stay unchanged. Link ingredients for automatic updates. Check plain-text mentions and allocation warnings before cooking.

## Manage batches

In Read mode the **Recipe** tab shows ingredients beside the method when the window is wide enough, and stacks them otherwise. Each batch in the list shows the names of ingredients that changed since the batch it started from, then Yield and Method when those changed. A scaled copy shows its multiplier.

**History** lists every batch with its changes from the batch it started from, and its tasting notes. **New Batch** copies the selected batch. Cooking notes, plans and tastings start fresh. The source batch’s **Try next time** is copied into the new batch’s **Changes for this batch**, shown at its top. It stays with the batch even if the source is edited or deleted. Compare and History match method steps by identity, so inserting a step does not mark later steps as changed; reordered steps show where they moved from.

Right-click a batch or choose **More → Delete Batch…** and review the confirmation. Deleting the only batch keeps the recipe with a fresh blank batch. Existing batches keep their numbers. Use ⌘Z before switching recipes to undo.

## Organize ingredients

Ingredient names, prep notes and group names use sentence case: Recipe Log capitalizes the first letter and keeps the rest as typed, so `black cardamom` becomes `Black cardamom` while `MSG` and `Red Sichuan peppercorns` stay as they are. The change applies when you finish a field (Return, or moving on), never mid-word, and existing recipes are updated when opened.

Use **Add Group** above the ingredient list for sections such as “Levain” and “Final dough.” Edit the heading directly and add ingredients beneath it. Drag a header’s handle to move the whole section. Removing a header sends its rows to Ungrouped.

Click the circles or ⌘-click to toggle individual rows. ⇧-click selects a range. Drag the three-line grip beside a selected ingredient to move all selected rows, or choose **Move to → New Group** or an existing group. The line shows where the rows will land. Drop on a header to move rows to the start of that group, on the upper or lower half of a row to insert before or after it, or on Add Ingredient to append. Dragging a group header moves the entire group. Hover over toolbar icons for help. Reordering keeps linked instructions intact. ⌘Z undoes a move.

Each method step is tagged with the named groups of the ingredients it links, so one list keeps steps that interleave, such as toasting spices while the oil heats. In Read mode, folder tabs above the method (**All** and one per group) narrow it to one group's steps.

## Tracked values

Key settings such as oil temperature or steep time often matter as much as quantities. In a method step, select a phrase such as `275°F`, `15–20 minutes` or `2 tbsp` and choose **Track Value**. Name it, and the phrase becomes an orange chip linked to a value listed under **Tracked values** on the Ingredients tab. Click the chip to change the value or remove it from the step. **Insert value** reuses a tracked value in another step. You can also add values directly under **Tracked values**.

Each value has a kind: temperature (°F or °C), time (sec, min or hr), amount with any unit, or text such as “until fragrant”. Tracked times in Read mode start timers like any other duration. Scaling leaves tracked values unchanged. Compare, History and the batch list show changed values, for example `Oil temperature: 250°F → 275°F`.

## Names and pictures

Click the recipe name or the batch title to rename it in Read or Edit mode, or right-click a recipe or batch in the sidebar and choose **Rename**. The **Batch** menu has **Rename Recipe** and **Rename Batch** too.

Click the picture beside the recipe name to choose one, or drop an image file on it. Right-click to remove it. Recipe Log stores a small copy (at most 320 pixels) in the recipe, so backups include it. A recipe without a picture shows the chili illustration.

## Ingredient notes

Click **ⓘ** beside an ingredient in Read mode to note brands to use, brands to avoid and anything else about it. Notes belong to the ingredient name, so every recipe using that name shares them; the marker is filled when notes exist and hovering shows a summary. In Edit mode, choose **Ingredient Notes…** in an ingredient's **…** menu. **Ingredients** at the bottom of the sidebar (⇧⌘I) lists every ingredient you use and the recipes using each. Type a new name in its search field and press Return to start notes for an ingredient you have not cooked with yet.

Ingredient notes are saved in `RecipeLog.store-ingredient-notes.json` beside the library store and are included in exports. Restoring an older backup without them keeps your current notes.

## Components made from other recipes

Make a separate recipe for anything you cook on its own or use in several dishes, such as a chicken broth or a chili crisp. Keep parts that only belong to one dish, such as a ramen tare, as an ingredient group in that dish.

In Edit mode, open an ingredient's **…** menu and choose **Link to Recipe**. The row records the newest batch of that recipe and shows it as **↗ #7**. **New Batch** moves each link to the component's newest batch. If you used an older batch, such as one from the freezer, click the badge and choose it. In Read mode, click the badge to open that batch. Scaling a dish scales the amount used, never the linked recipe. Compare and the batch list show a changed component batch, for example `Chicken broth: batch #5 → #7`.

A component batch's **Notes** tab lists **Used in**: the dish batches that used it, so their notes and tastings are one click away.

## Keyboard shortcuts

In ingredient and method `@` suggestions, press ↓ to highlight the first result or ↑ to start at the last. Use either arrow to move, Return to accept, or Escape to dismiss without changing the text. Tab keeps moving between fields.

Use ⌘F to search, ⌘E to switch between Read and Edit, ⇧⌘I for ingredient notes, ⌘Z and ⇧⌘Z for undo and redo, and ⌘P to print with or without notes.

## Cooking timers

In Read mode, click an underlined duration in a method step. For a range such as 15–20 minutes the timer runs once for 15 minutes. Hover over the instruction to see the duration before starting. Click the same time again to see its existing countdown. The timer button beside the recipe tabs opens a popover showing the batch, step and instruction across recipes. Timers keep running if you close the popover or delete the batch. Pause, resume, cancel or add a minute. Dismiss a finished timer before starting it again.

Recipe Log beeps when a timer expires and requests Dock attention if the app is inactive. Keep the app running for live alerts. Timers and their instruction snapshots are saved in local app preferences, outside recipe backups. After sleep or relaunch, expired timers are marked done when the app resumes.

## Agent-assisted methods

The project-local [Recipe Log skill](skills/recipe-log/SKILL.md) includes a read-only library inspector and a method file generator. Give an agent that path to use it. Choose **File → Import Method…** to fill one blank method from a generated `.method.json` file. The app checks the saved recipe, batch and ingredient rows before importing and opens the Method tab. Use ⌘Z to undo. Method files contain personal recipe data and are excluded from source control.

## Storage and backups

SwiftData stores a local versioned record per recipe with searchable summary fields and an encoded batch history. The app autosaves after a short pause and flushes changes on recipe switches and deactivation. iCloud and AI are disabled. Future sync requires enabling CloudKit capabilities, testing migration and resolving concurrent edits to a recipe.

Use File → Export Library to save a versioned JSON backup. Restore Library validates the backup and asks before replacing the entire library. Export the current library first. Keep exports and method files outside the project. The default export name is `Recipe Log.json`. Renamed backups may fall outside the ignore rules.

## Development

See [ARCHITECTURE.md](ARCHITECTURE.md) for the code map and manual checks, and [AGENTS.md](AGENTS.md) for contribution conventions.

The Xcode target compiles the files in `App/` and `Sources/RecipeCore/` directly. Swift Package Manager exposes the same core as a library for tests and builds a command-line launchable Mac executable. Tests in `Tests/RecipeCoreTests/` use Swift Testing. Use a temporary store or `Library(memory: true)` for persistence tests. Follow the four-space indentation and 110-column line length in `.swift-format`. Run these checks from the repository root.

```sh
xcrun swift-format format --in-place --recursive App Sources Tests Package.swift
xcrun swift-format lint --strict --recursive App Sources Tests Package.swift
swift test
BENCHMARK=1 swift test -c release
```

## Ingredient catalog

Ingredient search ranks exact matches, name prefixes, word prefixes and substrings ahead of fuzzy results. Starting at four characters, a query can have one missing, extra, replaced or transposed character. Seven or more characters allow two edits. For example, both `canol` and `canloa` find Canola oil. Recent ingredients break ties.

The offline catalog in `Sources/RecipeCore/Resources/Ingredients.txt` is hand-curated, with aliases separated by pipes. To expand it, extract `food.csv` from the [USDA FoodData Central SR Legacy CSV download](https://fdc.nal.usda.gov/download-datasets/) and run `python3 Tools/import_ingredients.py /path/to/food.csv`. Review the added names for food-specific terminology and duplicates. USDA publishes its data under [CC0](https://fdc.nal.usda.gov/api-guide/). No network access is needed at runtime.

## Performance baseline

On this Apple silicon Mac with macOS 15.7.7, a release test generated 500 recipes, 5,000 batches and 100,000 ingredient rows. It queried a catalog with 10,000 additional entries and measured 200 samples per operation.

| Operation | p95, ms | Target, ms |
| --- | ---: | ---: |
| Decode a recipe from a fetched record | 0.381 | 50 |
| Build the component index (all 500 recipes, max of 10) | 187 | 750 |
| Switch a full window to Edit / Read (28 ingredients, 12 steps, worst of 4) | 211 / 146 | 300 |
| Ingredient search (`pep`) | 3.843 | 20 |
| Fuzzy search (`canloa oli`) | 6.846 | 20 |
| Update unit and prep in memory | 0.003 | 5 |
| Scale quantities | 0.020 | 10 |
| Duplicate in memory | 0.002 | 50 |
| Compare | 0.045 | 50 |

These timings exclude rendering and disk writes. For desktop validation, time cold launch to an interactive library (goal below 750 ms), use Instruments to inspect scrolling and switching recipes, and record idle CPU and energy impact after autosave. Repeat the same editing session to compare builds. Check light and dark appearance, keyboard navigation, VoiceOver, drag reordering and print preview.

## License

[MIT](LICENSE)
