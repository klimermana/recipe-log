# Development

Back to the [README](../README.md). See [ARCHITECTURE.md](../ARCHITECTURE.md) for the code map and manual checks, [AGENTS.md](../AGENTS.md) for contribution conventions and [DECISIONS.md](../DECISIONS.md) for past design choices.

## Building and testing

The Xcode target compiles the files in `App/` and `Sources/RecipeCore/` directly. Swift Package Manager exposes the same core as a library for tests and builds a command-line launchable Mac executable. Tests in `Tests/RecipeCoreTests/` use Swift Testing. Use a temporary store or `Library(memory: true)` for persistence tests. Follow the four-space indentation and 110-column line length in `.swift-format`. Run these checks from the repository root.

```sh
xcrun swift-format format --in-place --recursive App Sources Tests Package.swift
xcrun swift-format lint --strict --recursive App Sources Tests Package.swift
swift test
BENCHMARK=1 swift test -c release
```

The repository scripts wrap these: `./fix` formats the tree, and `./check` runs the strict lint, a warnings-as-errors build and the tests. Run both before a commit.

Benchmarks and README screenshots are opt-in tests:

```sh
BENCHMARK=1 swift test -c release
SCREENSHOTS=docs/images swift test --filter readmeScreenshots
```

Screenshots are rendered offscreen from an invented demo library, never your own recipes.

## Ingredient catalog

Ingredient search ranks exact matches, name prefixes, word prefixes and substrings ahead of fuzzy results. Starting at four characters, a query can have one missing, extra, replaced or transposed character. Seven or more characters allow two edits. For example, both `canol` and `canloa` find Canola oil. Recent ingredients break ties.

The offline catalog in `Sources/RecipeCore/Resources/Ingredients.txt` is hand-curated, with aliases separated by pipes. To expand it, extract `food.csv` from the [USDA FoodData Central SR Legacy CSV download](https://fdc.nal.usda.gov/download-datasets/) and run `python3 Tools/import_ingredients.py /path/to/food.csv`. Review the added names for food-specific terminology and duplicates. USDA publishes its data under [CC0](https://fdc.nal.usda.gov/api-guide/). No network access is needed at runtime.

## Performance baseline

On an Apple silicon Mac with macOS 15.7, a release test generated 500 recipes, 5,000 batches and 100,000 ingredient rows. It queried a catalog with 10,000 additional entries and measured 200 samples per operation.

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
