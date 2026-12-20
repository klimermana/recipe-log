import Foundation
import RecipeCore
import Testing

func chili() -> Recipe {
    var r = Recipe("Chili Crisp")
    var b = r.latest
    b.ingredients = [
        Ingredient(1, "peanut oil", "150", "ml"), Ingredient(2, "shallots", "35", "g"),
        Ingredient(3, "salt", "to taste"),
    ]
    b.yieldAmount = "2"
    b.yieldUnit = "jars"
    b.steps = [Step("Heat [1:⅔] to 140°C. Add [2]."), Step("Reserve [1:⅓]. Add [3].")]
    b.notes = "Garlic browned quickly."
    b.next = "Lower temperature."
    b.tastings[0].notes = "Too bitter"
    r.batches = [b]
    r.nextReferenceID = 4
    return r
}
@Test func amounts() {
    for (s, n) in [("½", 0.5), ("1 1/4", 1.25), ("1½", 1.5), ("0.125", 0.125), ("1/3", 1 / 3)] {
        #expect(Amount.parse(s) == n)
        #expect(Amount.parse(Amount.show(n)) == n)
    }
    for s in ["to taste", "pinch", "1/0", "NaN", "-1", "∞", ""] { #expect(Amount.parse(s) == nil) }
}
@Test func scaleAndRender() {
    let b = chili().latest
    #expect(b.factor(for: "3") == 1.5)
    #expect(b.factor(for: "0") == nil)
    var scaled = b.scaled(2)
    scaled.ingredients.reverse()
    #expect(scaled.render(scaled.steps[0].text) == "Heat 200 ml peanut oil to 140°C. Add 70 g shallots.")
    #expect(scaled.render(scaled.steps[1].text) == "Reserve 100 ml peanut oil. Add to taste salt.")
    #expect(b.ingredients[0].amount == "150")
    #expect(Comparison(b, scaled).factor == 2)
    #expect(scaled.warnings.isEmpty)
    scaled.steps.append(Step("Add [1] and shallots"))
    #expect(scaled.warnings == ["More than 100% allocated for peanut oil"])
    scaled.ingredients.removeLast()
    #expect(scaled.render("[1]").contains("Missing"))
}
@Test func newBatchCopiesLatestOrChosenBatchWithFreshNotes() {
    var r = chili()
    let original = r.latest
    r.duplicate()
    #expect(r.batches[1].parent == original.id)
    #expect(r.batches[1].notes.isEmpty && r.batches[1].tastings.allSatisfy { $0.notes.isEmpty })
    r.batches[1].ingredients[0].amount = "120"
    r.duplicate()
    #expect(r.batches[2].ingredients[0].amount == "120")
    #expect(r.base(of: r.batches[2])?.id == r.batches[1].id)
    r.duplicate(original)
    #expect(r.batches[3].ingredients == original.ingredients)
    let diff = Comparison(original, r.batches[2])
    #expect(diff.factor == nil && diff.changes.count == 1)
}
@Test func librariesWithRetiredStatesAndRatingsStillLoad() throws {
    let r = chili()
    var json = try #require(
        JSONSerialization.jsonObject(with: JSONEncoder().encode(Backup([r]))) as? [String: Any])
    var recipes = try #require(json["recipes"] as? [[String: Any]])
    var batches = try #require(recipes[0]["batches"] as? [[String: Any]])
    var tastings = try #require(batches[0]["tastings"] as? [[String: Any]])
    tastings[0]["stars"] = 4
    batches[0]["tastings"] = tastings
    batches[0]["complete"] = true
    recipes[0]["batches"] = batches
    recipes[0]["preferred"] = r.latest.id.uuidString
    json["recipes"] = recipes
    let restored = try Backup.read(JSONSerialization.data(withJSONObject: json))
    #expect(restored.recipes == [r])
}
@Test func aliasAndCustom() {
    #expect(Catalog.shared.matches("green onion").contains("Scallions"))
    #expect(Catalog.shared.matches("jalapeno").contains("Jalapeño"))
    #expect(Catalog.shared.matches("pep", recent: ["Pepper blend"]).first == "Pepper blend")
}
@Test @MainActor func persistenceAndRestore() throws {
    let library = try Library(memory: true)
    var r = chili()
    try library.save(r, existing: nil)
    let first = try #require(library.records().first)
    #expect(try first.load() == r)
    r.duplicate(factor: 2)
    try library.save(r, existing: first)
    let data = try JSONEncoder().encode(Backup([r]))
    try library.remove(first)
    #expect(try library.records().isEmpty)
    try library.restore(data)
    #expect(try library.records().first?.load() == r)
    var corrupt = r
    corrupt.batches = []
    for invalid in [
        Data(), try JSONEncoder().encode(Backup([corrupt])), try JSONEncoder().encode(Backup([r, r])),
    ] {
        #expect(throws: (any Error).self) { try library.restore(invalid) }
        #expect(try library.records().first?.load() == r)
    }
}

@Test @MainActor func reopenDraft() throws {
    let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
    defer { try? FileManager.default.removeItem(at: folder) }
    let url = folder.appendingPathComponent("Test.store")
    var recipe = chili()
    recipe.duplicate(factor: 1.5)
    recipe.batches[1].notes = "Finish tomorrow"
    do {
        let library = try Library(url: url)
        try library.save(recipe, existing: nil)
    }
    let reopened = try Library(url: url)
    let record = try #require(reopened.records().first)
    #expect(try record.load() == recipe)
    #expect(record.names.contains("shallots"))
}

@Test func unlinkedIngredientShowsQuantity() {
    let b = chili().latest
    #expect(b.render("Fry shallots.").contains("35 g shallots"))
    #expect(b.scaled(2).render("Fry shallots.").contains("70 g shallots"))
}

@Test func insertingAStepLeavesTheOthersUnchanged() {
    let a = chili().latest
    var b = a
    b.steps.insert(Step("Fry [2] until golden."), at: 0)
    b.steps.append(Step())
    #expect(Comparison(a, b).changes == ["+ Step 1: Fry 35 g shallots until golden."])
    b.steps.removeLast()
    b.steps[2].text = "Reserve [1:⅓]. Add [3] and sugar."
    b.steps.swapAt(1, 2)
    let reserve = "Reserve 50 ml peanut oil. Add to taste salt."
    #expect(
        Comparison(a, b).changes == [
            "+ Step 1: Fry 35 g shallots until golden.",
            "Step 2: \(reserve) → Reserve 50 ml peanut oil. Add to taste salt and sugar.",
            "Step 3 (moved from step 1)",
        ])
    b.steps.removeAll { $0.id != a.steps[1].id }
    #expect(
        Comparison(a, b).changes == [
            "− Step 1: Heat 100 ml peanut oil to 140°C. Add 35 g shallots.",
            "Step 1: \(reserve) → Reserve 50 ml peanut oil. Add to taste salt and sugar.",
        ])
}

@Test func newBatchKeepsTheReasonForItsChanges() {
    var r = chili()
    r.duplicate()
    #expect(r.latest.plan == "Lower temperature.")
    r.batches[0].next = "Edited later"
    r.deleteBatch(r.batches[0].id)
    #expect(r.latest.plan == "Lower temperature.")
    #expect(r.latest.document(notes: true).contains("CHANGES FOR THIS BATCH\n• Lower temperature."))
    r.duplicate()
    #expect(r.latest.plan == nil)
}

@Test func summaryNamesChangedIngredientsOnly() {
    let a = chili().latest
    var b = a
    #expect(Comparison(a, b).summary.isEmpty)
    #expect(Comparison(a, a.scaled(2)).summary == "Scaled 2×")
    b.ingredients[0].amount = "120"
    b.ingredients.append(Ingredient(4, "sugar", "1", "tsp"))
    #expect(Comparison(a, b).summary == "peanut oil, sugar")
    b.ingredients.removeAll { $0.id == 2 }
    b.ingredients.append(Ingredient(5, "MSG", "1", "tsp"))
    b.steps[0].text = "Heat [1] slowly."
    #expect(Comparison(a, b).summary == "peanut oil, shallots, sugar +2")
    #expect(Comparison(a, b).changed == ["peanut oil", "shallots", "sugar", "MSG", "Method"])
}

@Test func selectedPhrasesBecomeTypedValues() {
    let oil = TrackedValue.guess(1, from: " 275°F ")
    #expect(oil == TrackedValue(1, "Temperature", kind: .temperature, "275", "°F"))
    #expect(TrackedValue.guess(1, from: "140 C")?.unit == "°C")
    #expect(
        TrackedValue.guess(1, from: "15–20 minutes") == TrackedValue(1, "Time", kind: .time, "15–20", "min"))
    #expect(TrackedValue.guess(1, from: "1 1/2 hours")?.label == "1 1/2 hr")
    #expect(TrackedValue.guess(1, from: "2 tbsp") == TrackedValue(1, "", kind: .amount, "2", "tbsp"))
    #expect(TrackedValue.guess(1, from: "2 c") == TrackedValue(1, "", kind: .amount, "2", "c"))
    #expect(TrackedValue.guess(1, from: "350 f")?.unit == "°F")
    #expect(TrackedValue.guess(1, from: "180C")?.unit == "°C")
    #expect(TrackedValue.guess(1, from: "350 degrees F")?.unit == "°F")
    #expect(TrackedValue.guess(1, from: "3") == TrackedValue(1, "", kind: .amount, "3"))
    #expect(TrackedValue.guess(1, from: "until golden") == TrackedValue(1, "", kind: .text, "until golden"))
    #expect(TrackedValue.guess(1, from: "Add [2]") == nil)
    #expect(TrackedValue.guess(1, from: "  ") == nil)
}

@Test func trackedValuesRenderInStepsAndDiffByIdentity() throws {
    var r = chili()
    r.batches[0].values = [
        TrackedValue(4, "Oil temperature", kind: .temperature, "250", "°F"),
        TrackedValue(5, "Steep", kind: .time, "20", "min"),
    ]
    r.batches[0].steps[0].text = "Heat [1:⅔] to [v4]. Add [2] and steep [v5]."
    r.nextReferenceID = 6
    let a = r.batches[0]
    #expect(
        a.render(a.steps[0].text) == "Heat 100 ml peanut oil to 250°F. Add 35 g shallots and steep 20 min.")
    #expect(CookingTime.find(in: a.render(a.steps[0].text)).map(\.seconds) == [1200])
    #expect(a.render("[v9]") == "⚠ Missing value")
    #expect(a.warnings.isEmpty)
    var orphaned = a
    orphaned.values.removeLast()
    #expect(orphaned.warnings == ["Step 1: Missing tracked value [v5]"])
    #expect(a.scaled(2).values == a.values)
    r.duplicate()
    var b = r.latest
    b.values[0].value = "275"
    b.values.removeLast()
    b.values.append(TrackedValue(6, "Toast", kind: .text, "until fragrant"))
    let diff = Comparison(a, b)
    #expect(
        diff.changes == [
            "− Steep 20 min", "Oil temperature: 250°F → 275°F", "+ Toast until fragrant",
        ])
    #expect(diff.summary == "Steep, Oil temperature, Toast")
    #expect(
        b.document(notes: false).contains("TRACKED VALUES\nOil temperature: 275°F\nToast: until fragrant"))
    r.batches[1] = b
    r.nextReferenceID = 7
    let restored = try Backup.read(JSONEncoder().encode(Backup([r])))
    #expect(restored.recipes == [r])
    r.nextReferenceID = 6
    #expect(throws: (any Error).self) { try Backup.read(JSONEncoder().encode(Backup([r]))) }
}

@Test func notesReadAsBulletsIncludingOlderFreeText() {
    #expect(Bullets.lines("") == [])
    #expect(
        Bullets.items("Garlic browned quickly.\n\n  Oil too hot ") == [
            "Garlic browned quickly.", "Oil too hot",
        ])
    #expect(Bullets.join(["a", "", "b"]) == "a\n\nb")
    var b = chili().latest
    b.notes = "Toasted spices\nUsed less salt"
    b.tastings[0].notes = "Too bitter"
    let printed = b.document(notes: true)
    #expect(
        printed.contains(
            "COOKING NOTES\n• Toasted spices\n• Used less salt\n\nTRY NEXT TIME\n• Lower temperature."))
    #expect(printed.contains("\n• Too bitter"))
}

@Test @MainActor func ingredientNotesPersistBesideTheStoreAndTravelInBackups() throws {
    let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
    defer { try? FileManager.default.removeItem(at: folder) }
    var recipe = chili()
    recipe.picture = Data([0xFF, 0xD8, 0xFF])
    var note = IngredientNote(" Gochugaru")
    note.use = "Taekyung\nCrown"
    note.avoid = "Generic chili flakes"
    do {
        let library = try Library(url: folder.appendingPathComponent("Test.store"))
        try library.save(recipe, existing: nil)
        var notebook = try library.ingredientNotes()
        notebook[note.name] = note
        notebook["shallots"] = IngredientNote("shallots")
        try library.save(notebook)
    }
    let reopened = try Library(url: folder.appendingPathComponent("Test.store"))
    let notebook = try reopened.ingredientNotes()
    #expect(notebook["GOCHUGARU"]?.use == note.use && notebook["shallots"] == nil)
    #expect(try reopened.records().first?.load().picture == recipe.picture)

    let backup = try JSONEncoder().encode(Backup([recipe], ingredients: notebook.sorted))
    let other = try Library(memory: true)
    try other.restore(backup)
    #expect(try other.ingredientNotes().sorted == notebook.sorted)
    try other.restore(JSONEncoder().encode(Backup([recipe])))
    #expect(try other.ingredientNotes().sorted == notebook.sorted)
}

@Test func defaultPictureFitsTheRecipe() {
    #expect(RecipeArt.of(name: "Shoyu ramen") == .bowl)
    #expect(RecipeArt.of(name: "Chicken stock") == .bowl)
    #expect(RecipeArt.of(name: "Chili Crisp") == .chili)
    #expect(RecipeArt.of(name: "Pepper soup") == .bowl)
    #expect(RecipeArt.of(name: "Sourdough loaf") == .bread)
    #expect(RecipeArt.of(name: "Chocolate chip cookies") == .cookie)
    #expect(RecipeArt.of(name: "Roast chicken") == .poultry)
    #expect(RecipeArt.of(name: "Grandma's special", tags: "dessert, holiday") == .sweet)
    #expect(RecipeArt.of(name: "Stockholm meatballs") == .poultry)
    #expect(RecipeArt.of(name: "Stockholm salad") == .salad)
    #expect(RecipeArt.of(name: "Pizza dough") == .pizza)
    #expect(RecipeArt.of(name: "Lemon tart") == .sweet)
    #expect(RecipeArt.of(name: "Pork gyoza") == .dumpling)
    #expect(RecipeArt.of(name: "Quick pickled onions") == .jar)
    #expect(RecipeArt.of(name: "Cold brew") == .mug)
    #expect(RecipeArt.of(name: "Toasted rice") == .herb)
    #expect(RecipeArt.of(name: "Pepper steak") == .poultry)
    #expect(RecipeArt.of(name: "Ice-cream  sundae") == .sweet)
    #expect(RecipeArt.of(name: "Bean curd") == .herb)
    var chosen = Recipe("Shoyu ramen")
    #expect(chosen.drawing == .bowl)
    chosen.art = "egg"
    #expect(chosen.drawing == .egg)
    chosen.art = "retired-drawing"
    #expect(chosen.drawing == .bowl)
    #expect(RecipeArt.of(name: "Jalapeño poppers") == .chili)
}

@Test func comparisonMeasuresOnlyCompatibleQuantities() {
    var original = chili().latest
    original.values = [TrackedValue(4, "Oil", kind: .temperature, "250", "°F")]
    var copy = original
    copy.ingredients[0].amount = "180"
    copy.values[0].value = "265"
    #expect(Comparison(original, copy).details.compactMap(\.difference) == ["+20%", "+15°F"])
    copy.ingredients[0].unit = "cups"
    copy.values[0].unit = "°C"
    #expect(Comparison(original, copy).details.compactMap(\.difference).isEmpty)
}

@Test func sidebarSummariesMatchFullComparisons() {
    let original = groupedRecipe().latest
    var edited = original
    edited.steps.insert(Step(), at: 0)
    var moved = original
    moved.steps.swapAt(0, 1)
    var changed = original
    changed.steps[0].text = "Simmer."
    changed.ingredients[1].amount = "9"
    for next in [original, edited, moved, changed, original.scaled(2)] {
        #expect(Comparison.summary(from: original, to: next) == Comparison(original, next).summary)
    }
}
