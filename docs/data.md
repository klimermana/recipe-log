# Your data

Where Recipe Log keeps your recipes, how to back them up, and how to import a method. Back to the [README](../README.md).

## Storage and backups

SwiftData stores a local versioned record per recipe with searchable summary fields and an encoded batch history. The app autosaves after a short pause and flushes changes on recipe switches and deactivation. iCloud and AI are disabled. Future sync requires enabling CloudKit capabilities, testing migration and resolving concurrent edits to a recipe.

Use File → Export Library to save a versioned JSON backup. Restore Library validates the backup and asks before replacing the entire library. Export the current library first. Keep exports and method files outside the project. The default export name is `Recipe Log.json`. Renamed backups may fall outside the ignore rules.

## Importing a method

**File → Import Method…** fills one blank method from a `.method.json` file, for example one prepared by a script or an assistant. The file names the recipe and batch, repeats the batch's ingredients as they are now, and lists the steps:

```json
{
  "recipeID": "…", "batchID": "…",
  "ingredients": [{ "id": 1, "name": "Neutral oil", "amount": "1/2", "unit": "cup", "prep": "", "group": "Aroma oil" }],
  "steps": ["Warm [1] to 250°F.", "Reserve [1:⅓] for the bowl."]
}
```

Steps refer to ingredients by ID: `[1]` uses all of ingredient 1 and `[1:⅓]` a share of it. The app checks that the recipe and batch exist, that the ingredients still match and that the batch has no method yet, then imports and opens the Method tab. Use ⌘Z to undo. Method files contain personal recipe data; keep them out of source control.
