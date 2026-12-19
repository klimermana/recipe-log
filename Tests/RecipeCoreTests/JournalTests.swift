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
    // The release benchmark also runs on the main actor and can delay the save task.
    let timeout = ContinuousClock.now + .seconds(8)
    while try original.load().source.next != "Toast the spices", ContinuousClock.now < timeout {
        try await Task.sleep(for: .milliseconds(50))
    }
    #expect(try original.load().source.next == "Toast the spices")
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
    #expect(saved.source.ingredients.last?.prep == "toasted")
    #expect(saved.source.ingredients.last?.unit == "tbsp")
}

@Test @MainActor func deletePreferredBatchPreservesSelectedDraftAndSupportsUndo() throws {
    var recipe = chili()
    let first = recipe.source.id
    recipe.duplicate()
    let second = recipe.batches[1].id
    recipe.complete(second)
    recipe.duplicate()
    let db = try Library(memory: true)
    try db.save(recipe, existing: nil)
    let journal = Journal(store: db)
    let undo = UndoManager()
    journal.undo = undo
    journal.selected = recipe.batches[2].id
    journal.deleteBatch(first)
    #expect(journal.selected == recipe.batches[2].id)
    #expect(journal.recipe.preferred == second)
    #expect(journal.recipe.batches.allSatisfy { $0.parent == nil })
    let saved = try #require(journal.current).load()
    #expect(saved == journal.recipe)
    _ = try Backup.read(JSONEncoder().encode(Backup([saved])))
    undo.undo()
    #expect(journal.recipe == recipe)
}

@Test @MainActor func deleteSelectedAndLastBatchKeepsRecipeAndDistinctNumbers() throws {
    let db = try Library(memory: true)
    let recipe = chili()
    try db.save(recipe, existing: nil)
    let journal = Journal(store: db)
    journal.duplicate()
    journal.deleteBatch(journal.batch.id)
    #expect(journal.selected == recipe.source.id)
    #expect(!journal.edit)
    journal.deleteBatch(recipe.source.id)
    #expect(journal.recipe.id == recipe.id)
    #expect(journal.recipe.name == recipe.name)
    #expect(journal.recipe.preferred == nil)
    #expect(journal.edit)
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
    later.stars = 4
    journal.batch.tastings.append(later)
    journal.batch.notes = "Toasted spices"
    #expect(journal.flush())
    let saved = try #require(journal.current).load().source
    #expect(saved.notes == "Toasted spices")
    #expect(saved.next == original.next)
    #expect(saved.tastings == original.tastings + [later])
    #expect(saved.rating == 4)
}
