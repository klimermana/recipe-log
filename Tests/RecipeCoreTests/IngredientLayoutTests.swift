import Foundation
import RecipeCore
import Testing

@testable import RecipeLog

@Test func legacyGroupsKeepOrderAndEmptyHeadersRoundTrip() throws {
    var recipe = chili()
    recipe.batches[0].ingredients[0].group = "Base"
    recipe.batches[0].ingredients[2].group = "Base"
    let legacy = try JSONEncoder().encode(Backup([recipe]))
    #expect(!String(decoding: legacy, as: UTF8.self).contains("ingredientHeaders"))
    var decoded = try Backup.read(legacy).recipes[0]
    let original = decoded.latest.layout.sections
    #expect(original.map(\.title) == ["", "Base", "", "Base"])
    #expect(original.flatMap(\.rows) == recipe.latest.ingredients)
    let id = decoded.batches[0].layout.addGroup("Finish")
    let data = try JSONEncoder().encode(Backup([decoded]))
    let restored = try Backup.read(data).recipes[0]
    #expect(restored == decoded)
    #expect(restored.latest.layout.sections.last?.id == id)
    #expect(restored.latest.layout.sections.last?.rows.isEmpty == true)
    #expect(restored.latest.scaled(2).layout.sections.map(\.title) == ["", "Base", "", "Base", "Finish"])
}

@Test func moveSelectedRowsAcrossGroupsWithoutBreakingMethodLinks() {
    var b = chili().latest
    let heat = b.layout.addGroup("Heat", including: [1, 3])
    let finish = b.layout.addGroup("Finish")
    b.layout.move([1, 2], to: finish)
    #expect(b.ingredients.map(\.id) == [3, 2, 1])
    b.layout.move([2, 1], to: heat, before: 3)
    #expect(b.ingredients.map(\.id) == [2, 1, 3])
    b.layout.rename(heat, to: "Fry")
    #expect(b.layout.sections[1].title == "Fry")
    #expect(b.render(b.steps[0].text) == "Heat 100 ml peanut oil to 140°C. Add 35 g shallots.")
    b.layout.moveGroup(finish, before: heat)
    #expect(b.layout.sections.map(\.title) == ["", "Finish", "Fry"])
    b.layout.moveGroup(finish, before: nil)
    #expect(b.layout.sections.map(\.title) == ["", "Fry", "Finish"])
    b.layout.removeGroup(heat)
    #expect(b.layout.sections[0].rows.map(\.id) == [2, 1, 3])
    #expect(b.ingredients.allSatisfy { $0.group.isEmpty })
}

@Test func moveWithinListAndRemovePreserveOtherRows() {
    var b = chili().latest
    b.layout.move([1], to: 0, before: 3)
    #expect(b.ingredients.map(\.id) == [2, 1, 3])
    b.layout.move([2, 1], to: 0)
    #expect(b.ingredients.map(\.id) == [3, 2, 1])
    b.layout.nudge([2, 1], up: true)
    #expect(b.ingredients.map(\.id) == [2, 1, 3])
    b.layout.nudge([2, 1], up: false)
    #expect(b.ingredients.map(\.id) == [3, 2, 1])
    b.layout.remove([2, 3])
    #expect(b.ingredients.map(\.id) == [1])
}

@Test func multiSelectionUsesDisplayOrder() {
    var s = RowSelection()
    let order = [4, 2, 3, 1]
    s.click(2, order: order, command: false, shift: false)
    s.click(1, order: order, command: true, shift: false)
    #expect(s.dragged(2) == [1, 2])
    #expect(s.dragged(4) == [4])
    s.click(2, order: order, command: false, shift: true)
    #expect(s.ids == [2, 3, 1])
    s.click(3, order: order, command: true, shift: false)
    #expect(s.ids == [1, 2])
    s.click(4, order: order, command: true, shift: true)
    #expect(s.ids == Set(order))
}

@Test @MainActor func undoGroupCreationAndMove() throws {
    let db = try Library(memory: true)
    try db.save(chili(), existing: nil)
    let journal = Journal(store: db)
    let undo = UndoManager()
    journal.undo = undo
    let original = journal.batch
    journal.snapshot()
    journal.batch.layout.addGroup("Base", including: [2, 3])
    #expect(journal.batch.layout.sections.count == 2)
    undo.undo()
    #expect(journal.batch == original)
    undo.redo()
    #expect(journal.batch.layout.sections.last?.rows.map(\.id) == [2, 3])
    #expect(journal.flush())
    #expect(try journal.current?.load().latest.layout.sections.count == 2)
}

@Test func stepsAreTaggedWithTheGroupsTheyUse() {
    var b = chili().latest
    var layout = b.layout
    let oil = layout.addGroup("Oil", including: [1])
    layout.addGroup("Aromatics", including: [2])
    layout.addGroup("Unused")
    b.layout = layout
    #expect(b.groups(of: b.steps[0]) == ["Oil", "Aromatics"])
    #expect(b.groups(of: b.steps[1]) == ["Oil"])
    #expect(b.groups(of: Step("Stir well.")) == [])
    #expect(b.stepGroups == ["Oil", "Aromatics"])
    b.layout.moveGroup(oil, before: nil)
    #expect(b.stepGroups == ["Aromatics", "Oil"])
}

@Test func repeatedStructuralEditsPreserveReferencesAndRoundTrip() throws {
    var recipe = groupedRecipe()
    let original = recipe.latest
    let labels = original.steps.map { original.render($0.text) }
    var seed: UInt64 = 42
    func pick(_ count: Int) -> Int {
        seed = seed &* 6_364_136_223_846_793_005 &+ 1
        return Int((seed >> 32) % UInt64(count))
    }
    for index in 0..<400 {
        var layout = recipe.latest.layout
        let sections = layout.sections
        let group = sections[pick(sections.count)].id
        let ids: Set<Int> = [1 + pick(28), 1 + pick(28)]
        switch pick(5) {
        case 0: layout.addGroup("New \(index)", including: ids)
        case 1: layout.removeGroup(group)
        case 2: layout.moveGroup(group, before: sections[pick(sections.count)].id)
        case 3: layout.move(ids, to: group)
        default: layout.nudge(ids, up: pick(2) == 0)
        }
        recipe.batches[0].layout = layout
        let batch = recipe.latest
        #expect(batch.ingredients.map(\.id).sorted() == Array(1...28))
        #expect(batch.steps.map { batch.render($0.text) } == labels)
        let data = try JSONEncoder().encode(Backup([recipe]))
        #expect(try Backup.read(data).recipes.first == recipe)
    }
}
