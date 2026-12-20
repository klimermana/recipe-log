import Foundation
import RecipeCore
import Testing

@testable import RecipeLog

@Test @MainActor func autosaveSwitchAndUndo() async throws {
    let db = try Library(memory: true)
    try db.save(chili(), existing: nil)
    let journal = Journal(store: db)
    let undo = UndoManager()
    journal.undo = undo
    journal.batch.next = "Toast the spices"
    let original = try #require(journal.current)
    // Await the actual debounce task even when layout benchmarks occupy the main actor.
    let pending = try #require(journal.pending)
    await pending.value
    #expect(try original.load().latest.next == "Toast the spices")
    journal.duplicate(factor: 2)
    #expect(journal.batch.ingredients.first?.amount == "300")
    undo.undo()
    #expect(journal.recipe.batches.count == 1)
    undo.redo()
    #expect(journal.recipe.batches.count == 2)
    journal.batch.title = "Scaled batch"
    journal.open(nil)
    journal.open(original)
    #expect(journal.recipe.batches.last?.title == "Scaled batch")
    #expect(journal.error == nil)
}

@Test @MainActor func ingredientEditsFollowRowsAndStayInTheirBatch() throws {
    let db = try Library(memory: true)
    try db.save(chili(), existing: nil)
    let journal = Journal(store: db)
    let batchID = journal.batch.id
    let key = try #require(journal.batch.ingredients.first?.id)
    journal.batch.ingredients.reverse()
    journal.updateIngredient(key, in: batchID, field: \.unit, value: "tbsp")
    journal.updateIngredient(key, in: batchID, field: \.prep, value: "toasted")
    #expect(journal.batch.ingredients.last?.unit == "tbsp")
    #expect(journal.batch.ingredients.last?.prep == "toasted")
    journal.duplicate()
    journal.updateIngredient(key, in: batchID, field: \.prep, value: "late event")
    #expect(journal.batch.ingredients.last?.prep == "toasted")
    journal.batch.ingredients.removeLast()
    journal.updateIngredient(key, in: journal.batch.id, field: \.unit, value: "oz")
    #expect(!journal.batch.ingredients.contains { $0.unit == "oz" })
    #expect(journal.flush())
    let saved = try #require(journal.current).load()
    #expect(saved.batches[0].ingredients.last?.prep == "toasted")
    #expect(saved.batches[0].ingredients.last?.unit == "tbsp")
}

@Test @MainActor func deleteParentBatchPreservesSelectionAndSupportsUndo() throws {
    var recipe = chili()
    let first = recipe.latest.id
    recipe.duplicate()
    recipe.duplicate()
    let db = try Library(memory: true)
    try db.save(recipe, existing: nil)
    let journal = Journal(store: db)
    let undo = UndoManager()
    journal.undo = undo
    journal.selected = recipe.batches[2].id
    journal.deleteBatch(first)
    #expect(journal.selected == recipe.batches[2].id)
    #expect(journal.recipe.batches.first?.parent == nil)
    let saved = try #require(journal.current).load()
    #expect(saved == journal.recipe)
    _ = try Backup.read(JSONEncoder().encode(Backup([saved])))
    undo.undo()
    recipe.normalizeIngredientCase()
    #expect(journal.recipe == recipe)
}

@Test @MainActor func deleteSelectedAndLastBatchKeepsRecipeAndDistinctNumbers() throws {
    let db = try Library(memory: true)
    let recipe = chili()
    try db.save(recipe, existing: nil)
    let journal = Journal(store: db)
    journal.duplicate()
    journal.deleteBatch(journal.batch.id)
    #expect(journal.selected == recipe.latest.id)
    #expect(!journal.isEditing)
    journal.deleteBatch(recipe.latest.id)
    #expect(journal.recipe.id == recipe.id)
    #expect(journal.recipe.name == recipe.name)
    #expect(journal.isEditing)
    #expect(journal.batch.notes.isEmpty)
    #expect(journal.batch.number == 3)
    #expect(journal.selected == journal.batch.id)
    #expect(journal.recipe.batches.count == 1)
    _ = try Backup.read(JSONEncoder().encode(Backup([journal.recipe])))
}

@Test @MainActor func notesTabKeepsMultipleTastingsAlongsideCookingNotes() throws {
    #expect(Editor.Page.allCases.map(\.rawValue) == ["Ingredients", "Method", "Notes"])
    let db = try Library(memory: true)
    try db.save(chili(), existing: nil)
    let journal = Journal(store: db)
    let original = journal.batch
    var later = Tasting()
    later.date = original.tastings[0].date.addingTimeInterval(86400)
    later.notes = "Mellower on day two"
    journal.batch.tastings.append(later)
    journal.batch.notes = "Toasted spices"
    #expect(journal.flush())
    let saved = try #require(journal.current).load().latest
    #expect(saved.notes == "Toasted spices")
    #expect(saved.next == original.next)
    #expect(saved.tastings == original.tastings + [later])
}

@Test func bulletDraftAddsToEmptyNotesAndKeepsIdentityAcrossRemovals() {
    var draft = BulletDraft("")
    let first = draft.add()
    #expect(draft.items.map(\.text) == [""] && draft.text.isEmpty)
    _ = draft.update(first, to: "Garlic browned")
    let second = draft.add(after: first)
    _ = draft.update(second, to: "")
    #expect(draft.items.count == 2)
    let pasted = draft.update(second, to: "Oil too hot\r\nLess salt")
    #expect(draft.items.map(\.text) == ["Garlic browned", "Oil too hot", "Less salt"])
    #expect(pasted == draft.items[2].id)
    draft.remove(first)
    #expect(draft.items.first?.id == second && draft.text == "Oil too hot\nLess salt")
    _ = draft.add(after: second)
    draft.prune()
    #expect(draft.items.count == 2)
    #expect(BulletDraft("Old note\r\nSecond line").items.map(\.text) == ["Old note", "Second line"])
}

@Test @MainActor func sentenceCaseAppliesOnOpenAndCommitIncludingGroupHeaders() throws {
    var recipe = chili()
    var layout = recipe.latest.layout
    layout.addGroup("sauce", including: [1, 2])
    recipe.batches[0].layout = layout
    let db = try Library(memory: true)
    try db.save(recipe, existing: nil)
    let journal = Journal(store: db)
    #expect(journal.batch.layout.sections.map(\.title).contains("Sauce"))
    #expect(journal.batch.ingredients.filter { $0.group == "Sauce" }.count == 2)
    #expect(journal.batch.ingredients.allSatisfy { $0.name.first?.isUppercase == true })
    var touched = journal.batch.layout
    touched.add(Ingredient(9, "fish sauce"), to: touched.sections.last!.id)
    journal.batch.layout = touched
    #expect(journal.batch.ingredients.filter { $0.group == "Sauce" }.count == 3)
    journal.updateIngredient(1, in: journal.batch.id, field: \.name, value: "peanut oil")
    #expect(journal.batch.ingredients.first { $0.id == 1 }?.name == "peanut oil")
    journal.rememberIngredient("peanut oil")
    #expect(journal.batch.ingredients.first { $0.id == 1 }?.name == "Peanut oil")
    #expect(journal.batch.ingredients.first { $0.id == 9 }?.name == "Fish sauce")
}

@Test @MainActor func ingredientsStayBesideTheMethodUntilTextWouldNotFit() throws {
    let short = CookingColumns.ingredientMinimum([Ingredient(1, "Soy sauce"), Ingredient(2, "Mirin")])
    #expect(short == 220)
    let columns = CookingColumns(leftMinimum: short)
    #expect(columns.columns(552).map { $0.0 + $0.1 } == 520)
    #expect(columns.columns(551) == nil)
    let wide = try #require(columns.columns(1000))
    #expect(wide.0 == 380 && wide.1 == 588)
    var linked = Ingredient(1, "Worcestershire-sauce")
    linked.component = ComponentLink(recipe: UUID(), batch: nil)
    let long = CookingColumns.ingredientMinimum([linked])
    #expect(long > 300)
    #expect(CookingColumns(leftMinimum: long).columns(552) == nil)
}

@Test @MainActor func notebookFlushesWithoutAnOpenRecipeAndBeforeSwitching() throws {
    let database = try Library(memory: true)
    let journal = Journal(store: database)
    var note = IngredientNote("Salt")
    note.notes = "Coarse"
    journal.setNote(note)
    #expect(try database.ingredientNotes()["Salt"] == nil)
    #expect(journal.flush())
    #expect(try database.ingredientNotes()["Salt"] == note)
    note.notes = "Fine"
    journal.setNote(note)
    journal.open(nil)
    #expect(try database.ingredientNotes()["Salt"] == note)
}

@Test @MainActor func lateStepEditsCannotChangeADifferentBatchWithTheSameStepID() throws {
    let library = try Library(memory: true)
    let recipe = chili()
    try library.save(recipe, existing: nil)
    let journal = Journal(store: library)
    let source = journal.batch
    let step = source.steps[0]
    journal.duplicate()
    journal.updateStep(step.id, in: source.id, text: "Late edit")
    #expect(journal.batch.steps[0] == step)
    journal.batch.steps.reverse()
    journal.updateStep(step.id, in: journal.batch.id, text: "Updated")
    #expect(journal.batch.steps.last?.text == "Updated")
    #expect(journal.recipe.batches[0].steps[0] == step)
}
