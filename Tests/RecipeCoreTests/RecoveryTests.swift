import Foundation
import RecipeCore
import Testing

@testable import RecipeLog

@MainActor func temporaryLibrary(_ body: (Library, URL) throws -> Void) throws {
    let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
    defer { try? FileManager.default.removeItem(at: directory) }
    let url = directory.appendingPathComponent("test.store")
    try body(Library(url: url), url)
}

@Test @MainActor func staleDeletionPreservesAnotherWritersBatch() throws {
    try temporaryLibrary { library, url in
        var recipe = Recipe("Soup")
        try library.save(recipe, existing: nil)
        let stale = try #require(library.records().first)
        let writer = try Library(url: url)
        recipe.duplicate()
        try writer.save(recipe, existing: writer.records().first)
        #expect(throws: Library.Conflict.self) { try library.remove(stale) }
        library.refresh()
        #expect(try library.records().first?.load().batches.count == 2)
    }
}
@Test @MainActor func failedRestorePreservesRecipesAndNotes() throws {
    try temporaryLibrary { library, url in
        try library.save(Recipe("Original"), existing: nil)
        var note = IngredientNote("salt")
        note.notes = "Original"
        try library.save(IngredientNotebook([note]))
        note.notes = "Replacement"
        let data = try JSONEncoder().encode(Backup([Recipe("New")], ingredients: [note]))
        let lock = URL(fileURLWithPath: url.path + "-lock")
        try FileManager.default.moveItem(at: lock, to: lock.appendingPathExtension("old"))
        try FileManager.default.createDirectory(at: lock, withIntermediateDirectories: false)
        #expect(throws: Error.self) { try library.restore(data) }
        #expect(try library.records().first?.name == "Original")
        #expect(try library.ingredientNotes()["salt"]?.notes == "Original")
    }
}
