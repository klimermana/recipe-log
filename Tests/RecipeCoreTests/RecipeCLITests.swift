import Foundation
import RecipeCore
import Testing

@testable import RecipeLog
@testable import recipe_cli

private func spec(_ json: String) -> () -> Data { { Data(json.utf8) } }

private let stock = """
    {"name": "Chicken stock", "batch": {
      "yieldAmount": "4", "yieldUnit": "qt",
      "ingredients": [
        {"id": 1, "name": "chicken carcasses", "amount": "2", "group": "Bones"},
        {"id": 3, "name": "Yellow onion", "amount": "1", "group": "Aromatics"},
        {"id": 2, "name": "Chicken feet", "prep": "roasted", "group": "Bones"}
      ],
      "steps": ["Cover [1] and [2] with cold water.", "Add [3] and simmer gently for 5 hours."],
      "notes": ["Stovetop"], "next": ["Reduce by a third"], "tasting": ["Clean but thin"]
    }}
    """

private let ramen = """
    {"name": "Shoyu ramen", "batch": {
      "ingredients": [
        {"id": 1, "name": "Chicken stock", "amount": "1.5", "unit": "cups", "component": "chicken STOCK"},
        {"id": 2, "name": "Soy sauce", "amount": "2", "unit": "tbsp", "group": "Tare"}
      ],
      "steps": ["Spoon [2] into the bowl and add hot [1]."]
    }}
    """

@MainActor private func temporaryStore() throws -> (URL, () -> Void) {
    let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
    return (folder.appendingPathComponent("Test.store"), { try? FileManager.default.removeItem(at: folder) })
}

@Test @MainActor func cliCreatesLinkedRecipesBatchesAndMethods() throws {
    let (url, cleanup) = try temporaryStore()
    defer { cleanup() }
    let store = ["--store", url.path]
    let dry = try RecipeCLI.run(store + ["create", "-", "--dry-run"], stdin: spec(stock))
    #expect(dry.contains("Dry run") && dry.contains("2 Chicken carcasses"))
    #expect(try Library(url: url).records().isEmpty)

    _ = try RecipeCLI.run(store + ["create", "-"], stdin: spec(stock))
    _ = try RecipeCLI.run(store + ["create", "-"], stdin: spec(ramen))
    #expect(throws: SpecError.existingName("Chicken stock")) {
        try RecipeCLI.run(store + ["create", "-"], stdin: spec(stock))
    }

    let library = try Library(url: url)
    let recipes = try library.records().map { try $0.load() }
    let broth = try #require(recipes.first { $0.name == "Chicken stock" })
    let bowl = try #require(recipes.first { $0.name == "Shoyu ramen" })
    let b = broth.latest
    #expect(b.layout.sections.map(\.title) == ["", "Bones", "Aromatics"])
    #expect(b.ingredients.map(\.id) == [1, 2, 3])
    #expect(b.ingredients[0].name == "Chicken carcasses" && b.ingredients[1].prep == "Roasted")
    #expect(b.render(b.steps[0].text) == "Cover 2 Chicken carcasses and Chicken feet with cold water.")
    #expect(b.notes == "Stovetop" && b.next == "Reduce by a third" && b.tastings[0].notes == "Clean but thin")
    #expect(broth.nextKey == 4)
    let link = try #require(bowl.latest.ingredients[0].component)
    #expect(link.recipe == broth.id && link.batch == b.id && link.number == 1)

    let batchSpec = """
        {"ingredients": [
          {"id": 1, "name": "Chicken carcasses", "amount": "3", "group": "Bones"},
          {"id": 4, "name": "Ginger", "amount": "1", "unit": "knob", "group": "Aromatics"}
        ], "steps": []}
        """
    _ = try RecipeCLI.run(store + ["add-batch", "chicken stock", "-"], stdin: spec(batchSpec))
    let second = try #require(try Library(url: url).records().first { $0.name == "Chicken stock" }).load()
    #expect(second.batches.map(\.number) == [1, 2])
    #expect(second.latest.plan == "Reduce by a third" && second.latest.parent == b.id)
    #expect(second.nextKey == 5)

    let reused = #"{"ingredients": [{"id": 3, "name": "Leek"}], "steps": []}"#
    #expect(throws: SpecError.reusedID(3, next: 5)) {
        try RecipeCLI.run(store + ["add-batch", "Chicken stock", "-"], stdin: spec(reused))
    }
    let returning = #"{"ingredients": [{"id": 2, "name": "chicken feet"}], "steps": []}"#
    _ = try RecipeCLI.run(store + ["add-batch", "Chicken stock", "-", "--dry-run"], stdin: spec(returning))
    let selfLink =
        #"{"ingredients": [{"id": 1, "name": "Stock", "component": "Chicken stock"}], "steps": []}"#
    #expect(throws: SpecError.selfComponent) {
        try RecipeCLI.run(store + ["add-batch", "Chicken stock", "-"], stdin: spec(selfLink))
    }

    let filled = try RecipeCLI.run(
        store + ["method", "Chicken stock", "2", "-"], stdin: spec("Cover [1] with water.\n\nAdd [4].\n"))
    #expect(
        filled.contains("1. Cover 3 Chicken carcasses with water.")
            && filled.contains("2. Add 1 knob Ginger."))
    #expect(throws: MethodImport.Failure.self) {
        try RecipeCLI.run(store + ["method", "Chicken stock", "2", "-"], stdin: spec("Add [4]."))
    }
    for bad in ["Add [9].", "Add [1:2].", "Add [x]."] {
        let broken = ramen.replacingOccurrences(of: "Spoon [2] into the bowl and add hot [1].", with: bad)
            .replacingOccurrences(of: "Shoyu ramen", with: "Other")
        #expect(throws: SpecError.self) { try RecipeCLI.run(store + ["create", "-"], stdin: spec(broken)) }
    }
}

/// The CLI writes through its own connection while the app has the recipe open, as two processes do.
@Test @MainActor func appReloadsExternalChangesAndNeverOverwritesThem() throws {
    let (url, cleanup) = try temporaryStore()
    defer { cleanup() }
    _ = try RecipeCLI.run(["--store", url.path, "create", "-"], stdin: spec(stock))
    let journal = Journal(store: try Library(url: url))
    #expect(journal.recipe.name == "Chicken stock")
    journal.page = .method

    let next = #"{"ingredients": [{"id": 1, "name": "Chicken carcasses", "amount": "3"}], "steps": []}"#
    _ = try RecipeCLI.run(["--store", url.path, "add-batch", "Chicken stock", "-"], stdin: spec(next))
    journal.libraryChanged()
    #expect(journal.recipe.batches.count == 2)
    #expect(journal.page == .method && journal.error == nil)

    _ = try RecipeCLI.run(["--store", url.path, "add-batch", "Chicken stock", "-"], stdin: spec(next))
    journal.batch.notes = "Edited in the window before it heard about the change"
    #expect(!journal.flush())
    #expect(journal.error?.contains("changed outside") == true)
    #expect(journal.recipe.batches.count == 3)
    let stored = try #require(try Library(url: url).records().first).load()
    #expect(stored.batches.count == 3 && stored.batches.allSatisfy { !$0.notes.contains("Edited") })
    journal.batch.notes = "Edited after reloading"
    #expect(journal.flush())
    let saved = try #require(try Library(url: url).records().first).load()
    #expect(saved.batches.first { $0.id == journal.selected }?.notes == "Edited after reloading")
    #expect(journal.selected == saved.batches[0].id)
}

@Test @MainActor func recordsFromAReplacedContextNeverSaveSilently() throws {
    let (url, cleanup) = try temporaryStore()
    defer { cleanup() }
    _ = try RecipeCLI.run(["--store", url.path, "create", "-"], stdin: spec(stock))
    let library = try Library(url: url)
    let old = try #require(try library.records().first)
    var changed = try old.load()
    changed.name = "Renamed"
    library.refresh()
    #expect(throws: Library.Conflict.self) { try library.save(changed, existing: old) }
    let fresh = try #require(try library.records().first)
    try library.save(changed, existing: fresh)
    #expect(try Library(url: url).records().first?.name == "Renamed")
}
