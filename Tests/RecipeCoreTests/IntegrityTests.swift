import Foundation
import RecipeCore
import Testing

@testable import RecipeLog

@Test func commaDurationsAreNeverReadAsTrailingDigits() throws {
    let value = try #require(TrackedValue.guess(1, from: "1,5 minutes"))
    #expect(CookingTime.find(in: value.label).map(\.seconds) == [90])
    #expect(CookingTime.find(in: "1,5–2,5 hours and 1/4 min").map(\.seconds) == [5400, 15])
    #expect(CookingTime.find(in: "1.2,5 minutes").isEmpty)
}
@Test func warningsLocateBrokenLinksWithoutMatchingInsideWords() {
    var batch = Batch()
    batch.ingredients = [Ingredient(1, "Oil", "1", "cup")]
    batch.steps = [Step("Boil water. Add [99]."), Step("Add [1:0].")]
    #expect(batch.warnings.count == 2)
    #expect(batch.warnings.first?.contains("Step 1") == true)
    #expect(batch.warnings.last?.contains("Step 2") == true)
}
@Test @MainActor func backdatingNewestRecipeUpdatesSidebarOrder() throws {
    let library = try Library(memory: true)
    for day in [1, 2] {
        var recipe = Recipe(String(day))
        recipe.batches[0].date = Date(timeIntervalSince1970: Double(day) * 86400)
        try library.save(recipe, existing: nil)
    }
    let journal = Journal(store: library)
    journal.batch.date = Date(timeIntervalSince1970: 0)
    #expect(journal.flush())
    #expect(journal.records.map(\.name) == ["1", "2"])
}
@Test func backupsRejectAmbiguousIdentitiesAndParentCycles() throws {
    var recipe = chili()
    recipe.duplicate()
    func rejects(_ edit: (inout Recipe) -> Void) throws {
        var copy = recipe
        edit(&copy)
        let data = try JSONEncoder().encode(Backup([copy]))
        #expect(throws: Error.self) { try Backup.read(data) }
    }
    try rejects { $0.batches[1].number = 1 }
    try rejects { $0.batches[0].parent = $0.latest.id }
    try rejects { $0.batches[0].values = [TrackedValue(1)] }
    try rejects { $0.nextKey = Int.max - 1 }
    let notes = [IngredientNote(" Salt"), IngredientNote("salt")]
    let data = try JSONEncoder().encode(Backup([], ingredients: notes))
    #expect(throws: Error.self) { try Backup.read(data) }
}
@Test @MainActor func changedDurationStartsADistinctCountdown() throws {
    let suite = UUID().uuidString
    let defaults = try #require(UserDefaults(suiteName: suite))
    defer { defaults.removePersistentDomain(forName: suite) }
    let board = TimerBoard(defaults: defaults)
    let source = CookingTimer.Source(batchID: UUID(), stepID: UUID(), index: 0)
    for duration in ["2 min", "3 min"] {
        let time = try #require(CookingTime.find(in: duration).first)
        board.start(
            CookingTimer(
                recipe: "Stock", batch: 1, step: 1, instruction: duration, time: time, source: source))
    }
    #expect(board.timers.count == 2)
    for timer in board.timers { board.remove(timer.id) }
}
