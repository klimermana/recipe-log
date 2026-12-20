# Your data

Where Recipe Log keeps your recipes, how to back them up, and how to import a method. Back to the [README](../README.md).

## Storage and backups

SwiftData stores a local versioned record per recipe with searchable summary fields and an encoded batch history. The app autosaves after a short pause and flushes changes on recipe switches and deactivation. iCloud and AI are disabled. Future sync requires enabling CloudKit capabilities, testing migration and resolving concurrent edits to a recipe.

Use File → Export Library to save a versioned JSON backup. Restore Library validates the backup and asks before replacing the entire library. Export the current library first. Keep exports and method files outside the project. The default export name is `Recipe Log.json`. Renamed backups may fall outside the ignore rules.

## Scripts and agents: recipe-cli

`recipe-cli` reads and changes the library from the command line. It saves through the same code as the app, so changes are validated and stored the same way, and an open Recipe Log window reloads them. Build it with `swift build -c release --product recipe-cli` and run `.build/release/recipe-cli`:

```sh
recipe-cli list                                  # recipes and batch numbers, as JSON
recipe-cli show "Chicken stock" 1                # one batch, as JSON (omit the number for the recipe)
recipe-cli create recipe.json --dry-run          # preview, then run again without --dry-run
recipe-cli add-batch "Chicken stock" batch.json  # a new batch, carrying the last "Try next time"
recipe-cli method "Chili Crisp" 2 steps.txt      # fill a blank method, one step per line
recipe-cli art --list                            # the built-in drawings
recipe-cli art "Chicken stock" bowl              # show a drawing (auto picks from the name)
recipe-cli picture "Chili Crisp" art.svg         # a picture from PNG, JPEG, SVG or PDF (none removes it)
```

A file argument of `-` reads standard input, and `--store PATH` works on another store file. A recipe spec gives the name and one batch. Ingredient IDs are the recipe's permanent reference numbers, and `component` links a row to another recipe's newest batch by name or ID:

```json
{
  "name": "Shoyu ramen",
  "batch": {
    "ingredients": [
      { "id": 1, "name": "Chicken stock", "amount": "1.5", "unit": "cups", "group": "Broth", "component": "Chicken stock" },
      { "id": 2, "name": "Soy sauce", "amount": "2", "unit": "tbsp", "group": "Tare" }
    ],
    "steps": ["Spoon [2] into the bowl and add hot [1]."],
    "notes": ["Cooking note"], "next": ["Try next time"], "tasting": ["Tasting note"]
  }
}
```

`title`, `yieldAmount`, `yieldUnit`, and on the recipe `tags` and `art` (a drawing from `art --list`), are optional. `picture` prints the path of a preview of exactly what it stores. `add-batch` takes the `batch` object alone; reuse the IDs from `show` for ingredients that carry over. If a recipe changed in the window and in `recipe-cli` at the same time, the window keeps the `recipe-cli` version, reloads it and says so.

## Importing a method

**File → Import Method…** fills one blank method from a `.method.json` file, for example one prepared by a script or an assistant. The file names the recipe and batch, repeats the batch's ingredients as they are now, and lists the steps:

```json
{
  "recipeID": "…", "batchID": "…",
  "ingredients": [{ "id": 1, "name": "Neutral oil", "amount": "1/2", "unit": "cup", "prep": "", "group": "Aroma oil" }],
  "steps": ["Warm [1] to 250°F.", "Reserve [1:⅓] for the bowl."]
}
```

Steps refer to ingredients by ID: `[1]` uses all of ingredient 1 and `[1:⅓]` a share of it. The app checks that the recipe and batch exist, that the ingredients still match and that the batch has no method yet, then imports and shows the instructions on the Recipe tab in Read mode. Use ⌘Z to undo. Method files contain personal recipe data; keep them out of source control.
### Matching instructions across batches

An optional `stepIDs` array accepts one UUID or null per step. Use an existing step UUID from `show` to record an edit. Without a supplied identity, unchanged instructions reuse IDs in occurrence order. New text gets a new identity. Only referenced tracked values carry over through `add-batch`.

### Local recovery

On activation, a nonempty library gets up to seven daily and four weekly snapshots beside the store. File → Automatic Backups shows the most recent date and opens the folder. A separate snapshot is saved before each full restore and retained until you remove it. Keep separate off-device backups. These files contain your personal recipes.

Full export requires readable recipes and ingredient notes. Export Recipes Without Ingredient Notes omits the notebook and preserves existing notes on restore. Export Selected Recipe includes all its batches. Use Recover One Recipe to import a single recipe without replacing the library. If the recipe already exists, recovery creates a copy. Linked recipes remain separate.
