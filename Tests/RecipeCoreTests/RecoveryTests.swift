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

@Test @MainActor func fullBackupRejectsUnreadableNotesAndIncludesExternalWrites() throws {
    try temporaryLibrary { library, url in
        let journal = Journal(store: library)
        try Library(url: url).save(Recipe("External"), existing: nil)
        try Data("invalid".utf8).write(to: URL(fileURLWithPath: url.path + "-ingredient-notes.json"))
        journal.libraryChanged()
        #expect(journal.error != nil)
        #expect(throws: Error.self) { try library.export() }
        let partial = try Backup.read(library.export(recipesOnly: true))
        #expect(partial.ingredients == nil)
        #expect(partial.recipes.first?.name == "External")
    }
}
@Test @MainActor func automaticBackupsRotateAndRecoveryPreservesOtherRecipes() throws {
    try temporaryLibrary { library, _ in
        var recipe = Recipe("Bread")
        recipe.duplicate()
        try library.save(recipe, existing: nil)
        for day in 0..<70 { try library.backUpIfDue(now: Date(timeIntervalSince1970: Double(day) * 86400)) }
        #expect(try library.backups().count == 11)
        try library.restore(JSONEncoder().encode(Backup([Recipe("Soup")])))
        let previous = try #require(try library.backups().first { $0.lastPathComponent.hasPrefix("Before") })
        let saved = try #require(try Backup.read(Data(contentsOf: previous)).recipes.first)
        try library.recover(saved)
        #expect(try library.records().count == 2)
        #expect(try library.records().first { $0.key == recipe.id }?.load().batches.count == 2)
        try library.recover(saved)
        #expect(try library.records().count == 3)
    }
}
