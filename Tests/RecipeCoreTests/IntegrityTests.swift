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
    try rejects { $0.nextReferenceID = Int.max - 1 }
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

@Test func unchangedImportedStepsRetainIdentityAcrossInsertions() throws {
    var recipe = Recipe("Soup")
    let input = #"{"ingredients":[{"id":1,"name":"Salt"}],"steps":["Mix [1].","Rest."]}"#
    let spec = try JSONDecoder().decode(BatchSpec.self, from: Data(input.utf8))
    try spec.append(to: &recipe, library: [])
    let first = recipe.latest
    try spec.append(to: &recipe, library: [])
    #expect(Comparison(first, recipe.latest).changes.isEmpty)
    let extra = input.replacingOccurrences(of: "\"Mix", with: "\"Heat.\",\"Mix")
    try JSONDecoder().decode(BatchSpec.self, from: Data(extra.utf8)).append(to: &recipe, library: [])
    #expect(Array(recipe.latest.steps.dropFirst()) == first.steps)
    let explicit = input.replacingOccurrences(
        of: "\"steps\"", with: "\"stepIDs\":[\"\(first.steps[0].id)\",null],\"steps\""
    ).replacingOccurrences(of: "Mix", with: "Stir")
    try JSONDecoder().decode(BatchSpec.self, from: Data(explicit.utf8)).append(to: &recipe, library: [])
    #expect(recipe.latest.steps.first?.id == first.steps.first?.id)
}
@Test func scalingRetainsDetailedLinkAndUnlinkChanges() {
    let original = chili().latest
    var scaled = original.scaled(2)
    scaled.ingredients[0].component = ComponentLink(recipe: UUID(), batch: nil)
    #expect(Comparison(original, scaled).changes.contains { $0.contains("linked to") })
    #expect(Comparison(scaled, original).changes.contains { $0.contains("unlinked") })
}
@Test @MainActor func deletedComponentBatchDoesNotOpenAnotherBatch() throws {
    let library = try Library(memory: true)
    var component = Recipe("Stock")
    let link = ComponentLink(recipe: component.id, batch: ComponentIndex([component]).latest(component.id))
    component.deleteBatch(component.latest.id)
    try library.save(component, existing: nil)
    let journal = Journal(store: library)
    journal.open(nil)
    let id = journal.recipe.id
    journal.open(link)
    #expect(journal.recipe.id == id)
    #expect(journal.error != nil)
}

@Test func recipeChecksProvideStableEditorDestinations() {
    var batch = chili().latest
    batch.steps.removeLast()
    batch.values = [TrackedValue(4, "Oil")]
    batch.ingredients[1].component = ComponentLink(recipe: UUID(), batch: nil)
    let issues = batch.issues(components: ComponentIndex())
    #expect(issues.map(\.target) == [.ingredient(1), .ingredient(2), .ingredient(3), .value(4)])
}

@Test func preparedShallotsCanBeNamedAgainAfterTheFullAmountIsLinked() {
    var batch = Batch()
    batch.ingredients = [Ingredient(7, "Shallots", "35", "g")]
    batch.steps = [Step("Chop [7]."), Step("Add the chopped shallots.")]
    #expect(batch.warnings.isEmpty)
    #expect(batch.render(batch.steps[1]) == "Add the chopped shallots.")
    batch.steps.reverse()
    #expect(batch.render(batch.steps[0]).contains("35 g Shallots"))
    #expect(batch.warnings == ["Step 1: Check unlinked mention of Shallots"])
    batch.steps.reverse()
    batch.steps[0].text = "Chop [7:½]."
    #expect(batch.warnings.count == 2)
    batch.steps.insert(Step("Slice [7:½]."), at: 1)
    #expect(batch.warnings.isEmpty)
    batch.steps.append(Step("Add [7]."))
    #expect(batch.warnings == ["More than 100% allocated for Shallots"])
}

@Test @MainActor func shorterSidebarKeepsAnOlderSelectionVisibleWithoutDuplicatingRecentBatches() throws {
    let library = try Library(memory: true)
    var recipe = Recipe("Stock")
    for _ in 1...5 { recipe.duplicate() }
    try library.save(recipe, existing: nil)
    let journal = Journal(store: library)
    journal.open(recipe: recipe.id, batch: recipe.latest.id)
    #expect(journal.sidebarBatches(showingAll: false).map(\.number) == [6, 5, 4])
    journal.selected = recipe.batches[1].id
    #expect(journal.sidebarBatches(showingAll: false).map(\.number) == [6, 5, 4, 2])
    #expect(journal.sidebarBatches(showingAll: true).map(\.number) == [6, 5, 4, 3, 2, 1])
}
