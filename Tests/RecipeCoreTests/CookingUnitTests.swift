import Foundation
import RecipeCore
import Testing

@Test func standardizedCookingUnits() {
    for (input, expected) in [
        (" grams ", "g"), ("mL", "ml"), ("tablespoons", "tbsp"), ("tbsp", "tbsp"), ("", ""),
        ("pinches", "pinch"),
    ] {
        #expect(CookingUnits.selection(input, forYield: false) == expected)
    }
    for yield in [true, false] {
        let choices = CookingUnits.groups(forYield: yield).flatMap(\.units)
        #expect(Set(choices).count == choices.count)
        #expect(choices.contains("g"))
        #expect(choices.contains("jars") == yield)
        for unit in choices {
            #expect(CookingUnits.selection(unit, forYield: yield) == unit)
        }
    }
}

@Test func preserveHistoricalMeasurements() throws {
    var recipe = Recipe("Chili crisp")
    recipe.batches[0].ingredients = [Ingredient(1, "Chiles", "½", "handful")]
    recipe.batches[0].yieldUnit = "small crocks"
    let backup = try JSONEncoder().encode(Backup([recipe]))
    let restored = try #require(Backup.read(backup).recipes.first)
    #expect(restored == recipe)
    #expect(CookingUnits.selection(restored.latest.ingredients[0].unit, forYield: false) == "handful")
    #expect(CookingUnits.selection(restored.latest.yieldUnit, forYield: true) == "small crocks")
    #expect(restored.latest.scaled(2).ingredients[0].label() == "1 handful Chiles")
}
