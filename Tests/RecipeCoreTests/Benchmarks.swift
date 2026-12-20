import Foundation
import RecipeCore
import Testing

@testable import RecipeLog

@Test(.enabled(if: ProcessInfo.processInfo.environment["BENCHMARK"] == "1"))
@MainActor func largeLibrary() throws {
    let db = try Library(memory: true)
    var seed = chili()
    for i in 4...20 { seed.batches[0].ingredients.append(Ingredient(i, "Ingredient \(i)", "2", "g")) }
    seed.nextReferenceID = 21
    for _ in 1...9 { seed.duplicate() }
    let recipes = (0..<500).map { i in
        var r = seed
        r.id = UUID()
        r.name = "Dish \(i)"
        return r
    }
    let data = try JSONEncoder().encode(Backup(recipes))
    try db.restore(data)
    let records = try db.records()
    #expect(records.count == 500)
    let catalog = Catalog(extra: (0..<10000).map { "Food \($0)" })
    let base = seed.latest
    let scaled = base.scaled(2)
    func measure(_ title: String, _ limit: Double, _ work: (Int) throws -> Int) rethrows {
        var samples = [Double]()
        var result = 0
        for i in 0..<200 {
            let start = DispatchTime.now().uptimeNanoseconds
            result += try work(i)
            samples.append(Double(DispatchTime.now().uptimeNanoseconds - start) / 1e6)
        }
        let p95 = samples.sorted()[189]
        print("\(title) p95 \(p95) ms")
        #expect(result > 0 && p95 < limit)
    }
    try measure("Decode recipe", 50) { try records[$0].load().batches.count }
    var indexSamples = [Double]()
    for _ in 0..<10 {
        let start = DispatchTime.now().uptimeNanoseconds
        let index = ComponentIndex(records.compactMap { try? $0.load() })
        indexSamples.append(Double(DispatchTime.now().uptimeNanoseconds - start) / 1e6)
        #expect(index.batches.count == 500)
    }
    let indexMax = indexSamples.max() ?? 0
    print("Component index, 500 recipes, max of 10: \(indexMax) ms")
    #expect(indexMax < 750)
    measure("Autocomplete", 20) { _ in catalog.matches("pep").count }
    measure("Fuzzy autocomplete", 20) { _ in catalog.matches("canloa oli").count }
    let journal = Journal(store: db)
    let batchID = journal.batch.id
    measure("Unit and prep model update", 5) { n in
        let key = (n % 20) + 1
        journal.updateIngredient(key, in: batchID, field: \.unit, value: n / 20 % 2 == 0 ? "g" : "oz")
        journal.updateIngredient(key, in: batchID, field: \.prep, value: "test \(n)")
        return journal.batch.ingredients[key - 1].prep.count
    }
    #expect(journal.flush())
    measure("Scale", 10) { _ in base.scaled(1.5).ingredients[0].amount.count }
    measure("Duplicate", 50) { _ in
        var r = seed
        r.duplicate()
        return r.batches.count
    }
    var long = base
    long.steps = (1...150).map { Step("Step \($0) with [1].") }
    var edited = long
    edited.steps[10].text = "Stir [1]."
    measure("Sidebar 150 steps", 50) { _ in Comparison.summary(from: long, to: edited).count }
    measure("Compare", 50) { _ in Comparison(base, scaled).changes.count }
}
