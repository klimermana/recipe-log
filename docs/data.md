# Your data

Where Recipe Log keeps your recipes, how to back them up, and how agents can help. Back to the [README](../README.md).

## Storage and backups

SwiftData stores a local versioned record per recipe with searchable summary fields and an encoded batch history. The app autosaves after a short pause and flushes changes on recipe switches and deactivation. iCloud and AI are disabled. Future sync requires enabling CloudKit capabilities, testing migration and resolving concurrent edits to a recipe.

Use File → Export Library to save a versioned JSON backup. Restore Library validates the backup and asks before replacing the entire library. Export the current library first. Keep exports and method files outside the project. The default export name is `Recipe Log.json`. Renamed backups may fall outside the ignore rules.

## Agent-assisted methods

The project-local [Recipe Log skill](../skills/recipe-log/SKILL.md) includes a read-only library inspector and a method file generator. Give an agent that path to use it. Choose **File → Import Method…** to fill one blank method from a generated `.method.json` file. The app checks the saved recipe, batch and ingredient rows before importing and opens the Method tab. Use ⌘Z to undo. Method files contain personal recipe data and are excluded from source control.
