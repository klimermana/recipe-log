# User guide

How to log, compare and refine recipes in Recipe Log. Back to the [README](../README.md).

## Appearance and navigation

Recipe Log opens in dark mode. Choose **View → Appearance** to use Light, Dark or System. The app remembers your choice.

In the sidebar, click the heart beside **Recipes** to show favorites and click it again to show all recipes. The plus beside **Recipes** starts a recipe. The plus beside the open recipe starts a batch. **Ingredient Notes** and **Archive** are at the bottom.

## Log your first batch

1. Press ⌘N, name the recipe and enter its yield, for example 2 jars. Enter a quantity, pick a unit, and add the ingredient and preparation. Choose No unit for counts or an amount like “to taste.” Changing the unit does not convert the quantity. Existing units outside the list remain visible. Tab through a row and press Return in Prep to add another.
2. Choose **Method**. In a step, type `Heat @oil` and choose an ingredient. Click the green ingredient amount to change its share. Enter a fraction such as `1/3`, choose a preset, or use Rest to assign the unused portion. For example, ⅔ of 150 ml shows **⅔ · 100 ml peanut oil** in the editor. The share scales with the batch. Choose Remove link to delete a duplicate occurrence.
3. Turn off **Edit** in the toolbar (⌘E) and open **Notes** for cooking notes, ideas for next time and dated tastings. Notes are bullet points: press Return for the next one, and empty bullets are dropped when you move on. Notes are written in Read mode, so you can take them while cooking; Edit mode has only **Ingredients** and **Method**. Use **Add Tasting** as the batch ages. Notes written before bullets show one bullet per line.
4. Use ⇧⌘N to start a new batch from the batch you are viewing, the newest by default. To go back to an older version, select it first. Use ⇧⌘C to compare any pair.
5. Choose **More → Scale**, then enter a multiplier or a target yield in the original unit. Save the preview as a separate batch. Qualitative quantities, temperatures, times and manually typed numbers stay unchanged. Link ingredients for automatic updates. Check plain-text mentions and allocation warnings before cooking.

If you prepare an ingredient in one step and use it in another, link the quantity where you prepare it. For example, link the shallots in “Chop the shallots” and type “Add the chopped shallots” as plain text later. Once earlier steps account for the full amount, later mentions no longer repeat the quantity or trigger a warning. If you linked it twice, click the second amount and choose **Use name only**. The resulting text stays the same if you rename the ingredient.

## Manage batches

Click a recipe in the sidebar to open it and see its three newest batches. Click it again to collapse or reopen the list. **Show all** reveals older batches. **Show fewer** keeps the selected batch visible even when it falls outside the newest three.

In Read mode the **Recipe** tab shows ingredients beside the method when the window is wide enough, and stacks them otherwise. Each batch in the list shows the names of ingredients that changed since the batch it started from, then Yield and Method when those changed. A scaled copy shows its multiplier.

**History** lists every batch with its changes from the batch it started from, and its tasting notes. **New Batch** (the plus beside the open recipe) copies the selected batch. The ingredient count appears beside the batch number above the recipe name. Cooking notes, plans and tastings start fresh. The source batch’s **Try next time** is copied into the new batch’s **Changes for this batch**, shown at its top. It stays with the batch even if the source is edited or deleted. Compare and History match method steps by identity, so inserting a step does not mark later steps as changed; reordered steps show where they moved from.

Right-click a batch or choose **More → Delete Batch…** and review the confirmation. Deleting the only batch keeps the recipe with a fresh blank batch. Existing batches keep their numbers. Use ⌘Z before switching recipes to undo.

## Organize ingredients

Ingredient names, prep notes and group names use sentence case: Recipe Log capitalizes the first letter and keeps the rest as typed, so `black cardamom` becomes `Black cardamom` while `MSG` and `Red Sichuan peppercorns` stay as they are. The change applies when you finish a field (Return, or moving on), never mid-word, and existing recipes are updated when opened.

Use **Add Group** above the ingredient list for sections such as “Levain” and “Final dough.” Edit the heading directly and add ingredients beneath it. Drag a header’s handle to move the whole section. Removing a header sends its rows to Ungrouped.

Click the circles or ⌘-click to toggle individual rows. ⇧-click selects a range. Drag the three-line grip beside a selected ingredient to move all selected rows, or choose **Move to → New Group** or an existing group. The line shows where the rows will land. Drop on a header to move rows to the start of that group, on the upper or lower half of a row to insert before or after it, or on Add Ingredient to append. Dragging a group header moves the entire group. Hover over toolbar icons for help. Reordering keeps linked instructions intact. ⌘Z undoes a move.

Each method step is tagged with the named groups of the ingredients it links, so one list keeps steps that interleave, such as toasting spices while the oil heats. In Read mode, folder tabs above the method (**All** and one per group) narrow it to one group's steps.

## Tracked values

Key settings such as oil temperature or steep time often matter as much as quantities. In a method step, select a phrase such as `275°F`, `15–20 minutes` or `2 tbsp` and choose **Track Value**. Name it, and the phrase becomes an orange chip linked to a value listed under **Tracked values** on the Ingredients tab. Click the chip to change the value or remove it from the step. **Insert value** reuses a tracked value in another step. You can also add values directly under **Tracked values**.

Each value has a kind: temperature (°F or °C), time (sec, min or hr), amount with any unit, or text such as “until fragrant”. Tracked times in Read mode start timers like any other duration. Scaling leaves tracked values unchanged. Compare, History and the batch list show changed values, for example `Oil temperature: 250°F → 275°F`.

## Components made from other recipes

Make a separate recipe for anything you cook on its own or use in several dishes, such as a chicken broth or a chili crisp. Keep parts that only belong to one dish, such as a ramen tare, as an ingredient group in that dish.

In Edit mode, open an ingredient's **…** menu and choose **Link to Recipe**. The row records the newest batch of that recipe and shows it as **↗ #7**. **New Batch** moves each link to the component's newest batch. If you used an older batch, such as one from the freezer, click the badge and choose it. In Read mode, click the badge to open that batch. Scaling a dish scales the amount used, never the linked recipe. Compare and the batch list show a changed component batch, for example `Chicken broth: batch #5 → #7`.

A component batch's **Notes** tab lists **Used in**: the dish batches that used it, so their notes and tastings are one click away.

## Names and pictures

Click the recipe name or the batch title to rename it in Read or Edit mode, or right-click a recipe or batch in the sidebar and choose **Rename**. The **Batch** menu has **Rename Recipe** and **Rename Batch** too.

Every recipe shows a drawing beside its name. There are 20 built in, such as a soup bowl, chili, loaf, dumpling, fish and jar. **Automatic** picks one from the recipe's name, then its tags, so a ramen gets the bowl. Click the picture to choose a different drawing, or choose **Choose Photo…** to use your own image: a photo, or PNG, SVG or PDF art. You can also drop an image file on the picture. Recipe Log stores a small copy (at most 320 pixels) in the recipe, so backups include it. Transparent art is stored as PNG, so it stays clean in dark mode. **Remove Photo** goes back to the drawing.

## Ingredient notes

Click **ⓘ** beside an ingredient in Read mode to note brands to use, brands to avoid and anything else about it. Notes belong to the ingredient name, so every recipe using that name shares them; the marker is filled when notes exist and hovering shows a summary. In Edit mode, choose **Ingredient Notes…** in an ingredient's **…** menu. **Ingredients** at the bottom of the sidebar (⇧⌘I) lists every ingredient you use and the recipes using each. Type a new name in its search field and press Return to start notes for an ingredient you have not cooked with yet.

Ingredient notes are saved in `RecipeLog.store-ingredient-notes.json` beside the library store and are included in exports. Restoring an older backup without them keeps your current notes.

## Cooking timers

In Read mode, click an underlined duration in a method step. For a range such as 15–20 minutes the timer runs once for 15 minutes. Hover over the instruction to see the duration before starting. Click the same time again to see its existing countdown. The timer button beside the recipe tabs opens a popover showing the batch, step and instruction across recipes. Timers keep running if you close the popover or delete the batch. Pause, resume, cancel or add a minute. Dismiss a finished timer before starting it again.

Recipe Log beeps when a timer expires and requests Dock attention if the app is inactive. Keep the app running for live alerts. Timers and their instruction snapshots are saved in local app preferences, outside recipe backups. After sleep or relaunch, expired timers are marked done when the app resumes.

## Keyboard shortcuts

In ingredient and method `@` suggestions, press ↓ to highlight the first result or ↑ to start at the last. Use either arrow to move, Return to accept, or Escape to dismiss without changing the text. Tab keeps moving between fields.

Use ⌘F to search, ⌘E to switch between Read and Edit, ⇧⌘I for ingredient notes, ⌘Z and ⇧⌘Z for undo and redo, and ⌘P to print with or without notes.

## Cooking and reviewing an experiment

In Read mode, choose Cook above the recipe to enlarge the instructions. Click anywhere on an ingredient or instruction row to mark it done, or click again to undo. With a row focused, Space does the same. Timer links and ingredient buttons keep their usual actions. Leaving Cook hides the checkmarks. Reset or switching batches clears them. Keep display awake is optional and only applies while this cooking view is visible. The timer strip below the window returns to the original step. Finished timers show a bell and open the timer controls while the app is active.

The triangle menu lists issues such as unused tracked values, invalid references, incomplete portions, quantities that stay unchanged during scaling and missing components. Select an issue to open the corresponding editor. A missing component batch must be explicitly replaced or unlinked.

Use Space on a focused ingredient row to select it, then ⌘⌥↑ or ⌘⌥↓ to move selected ingredients within their groups. When editing an older batch, Start New Batch From Here copies that batch. Compare shows percentages for amounts with matching units and absolute differences for numeric times and temperatures in the same unit.
