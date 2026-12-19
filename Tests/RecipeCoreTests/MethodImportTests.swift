import Foundation
import RecipeCore
import Testing

@testable import RecipeLog

@Test @MainActor func methodImportIsTargetedAndUndoable() throws {
    var r = chili()
    r.batches[0].steps = [Step()]
    let patch = MethodImport(recipe: r, batch: r.latest, steps: ["Heat [1].", "Add [2]."])
    r.duplicate()
    let db = try Library(memory: true)
    try db.save(r, existing: nil)
    let j = Journal(store: db)
    let undo = UndoManager()
    j.undo = undo
    j.selected = r.batches[1].id
    j.batch.notes = "Keep this pending edit"
    try j.importMethod(patch)
    let updated = try #require(j.current).load()
    #expect(updated.batches[0].steps.map(\.text) == patch.steps)
    #expect(updated.batches[1].notes == "Keep this pending edit")
    #expect(updated.batches[1].steps == r.batches[1].steps)
    #expect(throws: MethodImport.Failure.self) { try j.importMethod(patch) }
    undo.undo()
    #expect(j.recipe.batches[0].steps == r.batches[0].steps)
}

@Test func methodImportRejectsMismatches() throws {
    var r = chili()
    r.batches[0].steps = []
    let patch = MethodImport(recipe: r, batch: r.latest, steps: ["Heat [1]."])
    for invalid in [[], [""], ["Add [999]."], ["Add [2:3]."], ["Add [bad]."]] {
        let bad = MethodImport(recipe: r, batch: r.latest, steps: invalid)
        #expect(throws: MethodImport.Failure.self) { try bad.apply(to: &r) }
    }
    r.batches[0].ingredients[0].name = "Another oil"
    #expect(throws: MethodImport.Failure.self) { try patch.apply(to: &r) }
    r.id = UUID()
    #expect(throws: MethodImport.Failure.self) { try patch.apply(to: &r) }
    #expect(r.batches[0].steps.isEmpty)
}
