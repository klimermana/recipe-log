# Changelog

All notable changes to this project are documented here. The format follows
[Keep a Changelog](https://keepachangelog.com/en/1.1.0/).

## [Unreleased]

### Fixed
- Align recipe checks with Cook and Timers. Give both buttons visible borders and keep the Timers label visible even when no timers are running.
- Later plain-text mentions of fully allocated ingredients no longer trigger a warning or repeat the recipe amount.
- Keep the insertion point stable when typing a new method step and remove the persistent step highlight after leaving Cook.
- Keep the Ingredients heading on one line by shortening the decorative rule on narrower batch pages.
- Improve contrast for ingredient note icons and method warnings, and allow more room for cooking checkboxes.
- Listing drawings no longer touches the library. Sidebar summaries skip detailed method rendering.
- Debounce notebook writes and cancel quitting when pending changes cannot be saved.
- Validate method references directly so bracketed ingredient labels import correctly.
- Preserve unchanged CLI step identities, show scaled component changes and prevent navigation to a different batch after deletion. Compare uses the History baseline. Unfiltered methods show all steps when group tabs disappear.
- Correct decimal-comma timers, edited countdowns, broken method warnings and sidebar order after changing dates. Reject ambiguous backups.
- Deletion refuses stale recipes. Failed restores preserve ingredient notes and recipes.

### Added
- Dark appearance by default, with Light and System options in View → Appearance. Updated the cookbook palette, softened the folder tabs, simplified the sidebar and moved Scale into More.
- Browse recipes and recent batches in one cookbook-style sidebar. Expand the full history or keep an older selection beside the three newest batches.
- Choose **Use name only** on an ingredient amount to refer to it again as plain text.
- Cook with a modest text increase and optional display wakefulness. Click ingredient and method rows to check off multiple items. Checkmarks only appear in Cook mode. Return from the timer strip to an instruction. Select focused ingredient rows with Space and reorder with Command-Option-Up or Down.
- Compare quantities and tasting notes side by side. Jump from recipe checks to issues, and start a new batch directly from an earlier edit.
- Fresh, validated exports, recipes-only recovery, single recipe import and export, restore previews and rotating local backups.
- `recipe-cli` command for scripts and agents: list and show recipes as JSON, create a whole recipe
  (ingredient groups, linked method, notes, tasting and component links) from a JSON spec, add a batch,
  or fill a blank method, choose a drawing or set a picture. Writes go through the same validation as the app, and an open app reloads them.
- The app reloads the library when `recipe-cli` changes it, and never overwrites a recipe that changed
  outside the window: it reloads that recipe and says so instead.
- macOS recipe journal: recipes with numbered batches, ingredient groups, linked method portions,
  cooking notes, "Try next time" and dated tastings.
- Batch comparison, scaling by multiplier or target yield, and cooking timers from method durations.
- Offline ingredient autocomplete with typo tolerance and an optional USDA catalog importer.
- Library export and restore, and method import from agent-prepared files.
- History sheet listing each batch's changes and tasting notes.
- Read mode shows ingredients and method side by side on a wide window.
- The batch list shows the names of ingredients changed since the batch it started from.
- Method steps are tagged with the ingredient groups they link; Read mode can show one group's steps.
- Ingredients can link to another recipe, such as a chicken broth. The row records the batch used,
  defaults to the newest, and opens it on click. Component batches list the dish batches that used them.
- Ingredient notes: brands to use or avoid and other notes, shared by every recipe using the
  ingredient, from an ingredient's ⓘ button or the Ingredients panel (⇧⌘I). Included in exports.
- Recipe pictures: click or drop an image beside the recipe name.
- Rename recipes and batches in Read mode, from the sidebar context menu, or the Batch menu.
- Tracked values: select a temperature, time or amount in a step and choose Track Value to turn it
  into a named value that Compare, History and the batch list diff between batches.

### Changed
- Read mode keeps ingredients beside the method on much narrower windows: they stack only when the
  method would get narrower than a comfortable line or the longest ingredient word would no longer fit.
- A recipe without a photo shows one of 20 built-in drawings (soup bowl, chili, loaf, cupcake, cookie,
  pizza, pasta, dumpling, taco, salad, fish, drumstick, egg, cheese, mushroom, lemon, jar, cocktail, mug,
  herbs). Automatic picks one from the name and tags; click the picture to choose another or a photo.
- Recipe pictures can be SVG or PDF art, and transparent images keep their transparency (stored as PNG)
  instead of being flattened onto white.
- Notes, tastings and "Changes for this batch" bullets wrap long text onto more lines instead of
  scrolling sideways.
- The cooking timers list shows the least time left first, with finished timers on top.
- Notes, Try next time, tasting notes and Changes for this batch are bullet points, written in Read
  mode. Edit mode has only Ingredients and Method. Older notes show one bullet per line.
- Edit is one toolbar toggle (⌘E); turning it off reads the recipe.
- Page tabs look like folder tabs joined to the page; the method's ingredient group tabs match.
- Ingredient names, prep notes and group names use sentence case; existing recipes update when
  opened.
- New Recipe and Ingredient Notes appear in the sidebar toolbar. A labeled New Batch button sits above the batch list. Ingredient totals appear beside the batch number on the recipe page.
- Read mode filters method steps by ingredient group with tabs instead of a menu.
- A new batch keeps the source batch's "Try next time" as its own "Changes for this batch", shown at the
  top and editable.
- Compare and History match steps by identity: inserting a step no longer marks every later step as
  changed, and moved steps are labelled.
- New Batch (⇧⌘N) copies the batch being viewed. Opening a recipe or batch starts in Read mode unless
  the batch is blank.

### Fixed
- Switching between Read and Edit, or from Notes to Recipe, no longer stalls the window for seconds.
- Switching between Ingredients and Method in Edit mode is faster.

### Removed
- Complete and preferred batch states, the Drafts filter and ⌘D. Libraries saved with them still load.
- Star ratings and the ratings chart. Dated tasting notes remain.
