# Changelog

All notable changes to this project are documented here. The format follows
[Keep a Changelog](https://keepachangelog.com/en/1.1.0/).

## [Unreleased]

### Added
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
- Tracked values: select a temperature, time or amount in a step and choose Track Value to turn it
  into a named value that Compare, History and the batch list diff between batches.

### Changed
- Notes, Try next time, tasting notes and Changes for this batch are bullet points, written in Read
  mode. Edit mode has only Ingredients and Method. Older notes show one bullet per line.
- Read and Edit are a fixed segmented control in the toolbar.
- Read mode filters method steps by ingredient group with tabs instead of a menu.
- A new batch keeps the source batch's "Try next time" as its own "Changes for this batch", shown at the
  top and editable.
- Compare and History match steps by identity: inserting a step no longer marks every later step as
  changed, and moved steps are labelled.
- New Batch (⇧⌘N) copies the batch being viewed. Opening a recipe or batch starts in Read mode unless
  the batch is blank.

### Fixed
- Switching between Read and Edit, or from Notes to Recipe, no longer stalls the window for seconds.

### Removed
- Complete and preferred batch states, the Drafts filter and ⌘D. Libraries saved with them still load.
- Star ratings and the ratings chart. Dated tasting notes remain.
