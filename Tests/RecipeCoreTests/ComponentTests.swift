import Foundation
import RecipeCore
import Testing

@testable import RecipeLog

func broth() -> Recipe {
    var r = Recipe("Chicken broth")
    r.batches[0].ingredients = [Ingredient(1, "chicken backs", "2", "kg")]
    r.batches[0].yieldAmount = "4"
    r.batches[0].yieldUnit = "l"
    r.duplicate()
    return r
}

func ramen(using broth: Recipe) -> Recipe {
    var r = Recipe("Ramen")
    var stock = Ingredient(1, "Chicken broth", "1", "l")
    stock.component = ComponentLink(recipe: broth.id, batch: nil)
    r.batches[0].ingredients = [stock, Ingredient(2, "noodles", "2", "portions")]
    r.batches[0].steps = [Step("Simmer [1].")]
    r.nextReferenceID = 3
    return r
}

@Test func componentIndexTracksTheBatchUsedAndWhereItWasUsed() {
    let stock = broth()
    var dish = ramen(using: stock)
    var index = ComponentIndex([stock, dish])
    #expect(index.latest(stock.id)?.number == 2)
    index.refresh(&dish.batches[0])
    #expect(dish.batches[0].ingredients[0].component?.batch == stock.batches[1].id)
    #expect(dish.batches[0].ingredients[1].component == nil)
    index.update(dish)
    #expect(index.uses(of: stock.id, batch: stock.batches[1].id).map(\.batch.number) == [1])
    #expect(index.uses(of: stock.id, batch: stock.batches[0].id).isEmpty)

    var scaled = dish.batches[0].scaled(2)
    #expect(scaled.ingredients[0].amount == "2")
    #expect(scaled.ingredients[0].component == dish.batches[0].ingredients[0].component)
    scaled.ingredients[0].component = ComponentLink(
        recipe: stock.id, batch: index.batches[stock.id]?.first)
    let diff = Comparison(dish.batches[0], scaled)
    #expect(diff.factor == 2)
    #expect(diff.changes == ["Chicken broth: batch #2 → #1"])
    #expect(diff.summary == "Scaled 2×, Chicken broth")
    #expect(scaled.document(notes: false).contains("2 l Chicken broth · batch #1"))

    let other = Recipe("Pork broth")
    var swapped = dish.batches[0]
    var pork = ComponentLink(recipe: other.id, batch: nil)
    pork.batch = other.latest.id
    pork.number = 2
    swapped.ingredients[0].component = pork
    let names = [stock.id: stock.name, other.id: other.name]
    #expect(
        Comparison(dish.batches[0], swapped, names: names).changes == [
            "Chicken broth: Chicken broth #2 → Pork broth #2"
        ])

    index.remove(dish.id)
    #expect(index.uses(of: stock.id, batch: stock.batches[1].id).isEmpty)
}

@Test @MainActor func linkedIngredientFollowsTheNewestComponentBatchOnNewBatch() throws {
    var stock = broth()
    let db = try Library(memory: true)
    try db.save(stock, existing: nil)
    var dish = Recipe("Ramen")
    dish.batches[0].ingredients = [Ingredient(1, "", "1", "l")]
    dish.nextReferenceID = 2
    try db.save(dish, existing: nil)
    let journal = Journal(store: db)
    let undo = UndoManager()
    journal.undo = undo
    try journal.open(record(journal, dish.id))
    #expect(journal.componentChoices.map(\.id) == [stock.id])

    journal.link(1, to: stock.id)
    #expect(journal.batch.ingredients[0].name == "Chicken broth")
    #expect(journal.batch.ingredients[0].component?.number == 2)
    #expect(journal.flush())
    let firstDish = journal.batch.id
    #expect(journal.components.uses(of: stock.id, batch: stock.batches[1].id).map(\.batch.id) == [firstDish])

    try journal.open(record(journal, stock.id))
    journal.duplicate()
    stock = journal.recipe
    try journal.open(record(journal, dish.id))
    journal.duplicate()
    #expect(journal.batch.ingredients[0].component?.batch == stock.latest.id)
    #expect(journal.recipe.batches[0].ingredients[0].component?.number == 2)

    journal.open(journal.recipe.batches[0].ingredients[0].component!)
    #expect(journal.recipe.id == stock.id && journal.batch.number == 2)
    try journal.open(record(journal, dish.id))
    journal.relink(1, to: nil)
    #expect(journal.batch.ingredients[0].component == nil)
    undo.undo()
    #expect(journal.batch.ingredients[0].component?.number == 3)
}

@MainActor func record(_ journal: Journal, _ id: UUID) throws -> Record {
    try #require(journal.records.first { $0.key == id })
}
