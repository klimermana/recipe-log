import RecipeCore
import Testing

@testable import RecipeLog

@Test func canolaPrefixesAndTypos() {
    for query in ["can", "canol", "CANOL ", "canloa", "canolla", "canla", "canolo oil", "canloa oli"] {
        let results = Catalog.shared.matches(query, recent: ["oil", "Olive oil"])
        #expect(results.first == "Canola oil", "Query: \(query)")
        #expect(!results.contains("oil"))
    }
}

@Test func matchQualityPrecedesHistory() {
    let catalog = Catalog.shared
    #expect(catalog.matches("oil", recent: ["Peanut oil", "Oil"]).first == "Oil")
    #expect(catalog.matches("canol", recent: ["My canola blend"]).first == "Canola oil")
    #expect(catalog.matches("rapeseed").first == "Canola oil")
    #expect(
        catalog.matches("pep", recent: ["Pepper blend", "pepper blend"]).prefix(2) == [
            "Pepper blend", "Pepper",
        ])
    #expect(catalog.matches("pzx").isEmpty)
    #expect(catalog.matches("  ").isEmpty)
}

@Test @MainActor func autosaveDoesNotSuggestPartialInput() throws {
    let journal = Journal(store: try Library(memory: true))
    journal.open(nil)
    journal.batch.ingredients[0].name = "canol"
    let before = journal.recent
    #expect(journal.flush())
    #expect(journal.recent == before)
    #expect(try journal.current?.load().source.ingredients.first?.name == "canol")
    journal.rememberIngredient("Canola oil")
    #expect(journal.recent.first == "Canola oil")
}
