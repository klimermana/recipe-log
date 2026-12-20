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

## Install

Recipe Log is distributed as source. You need a Mac with macOS 15 or newer and Xcode 16 or newer (it is developed with Xcode 26). No Apple developer account is needed: the app is signed for local use.

```sh
git clone https://github.com/klimermana/recipe-log.git
cd recipe-log
xcodebuild -project RecipeLog.xcodeproj -scheme RecipeLog -configuration Release \
  -destination 'platform=macOS' -derivedDataPath DerivedData build
cp -R DerivedData/Build/Products/Release/RecipeLog.app /Applications/
open /Applications/RecipeLog.app
```

Or open `RecipeLog.xcodeproj` in Xcode, choose the RecipeLog scheme and My Mac, and press ⌘R.

To update, run `git pull` in the clone, rebuild, quit Recipe Log and copy the new app over the old one. Your recipes live outside the app in Application Support, so replacing or deleting the app keeps them; see [Your data](docs/data.md). Export the library (File → Export Library…) before major updates.

## Quick start

1. Press ⌘N and name the recipe. Add ingredients with a quantity and unit; group them with **Add Group**.
2. Open **Method** and write the steps. Type `@` to link an ingredient, so its amount follows scaling.
3. Turn off **Edit** (⌘E) to cook from the recipe. Write what happened and what to try next under **Notes**.
4. Next time, press ⇧⌘N for **New Batch**. It starts from the last batch with your "Try next time" ideas on top. Afterwards, **Compare** shows what changed.

## Documentation

- [User guide](docs/guide.md): batches, ingredient groups, linked method steps, tracked values, components, ingredient notes, timers and shortcuts.
- [Your data](docs/data.md): storage, export and restore, and agent-prepared method files.
- [Development](docs/development.md): building, testing, benchmarks and the ingredient catalog.
- [Architecture](ARCHITECTURE.md), [contributing](docs/development.md#contributing), [design decisions](DECISIONS.md) and the [changelog](CHANGELOG.md).

## License

[MIT](LICENSE)
