import Foundation
import RecipeCore
import Testing

@testable import RecipeLog

private func frame(_ y: CGFloat) -> CGRect { CGRect(x: 0, y: y, width: 600, height: 40) }

@Test func dragAcrossGroupsByPointerPosition() throws {
    var batch = chili().latest
    let base = batch.layout.addGroup("Base", including: [1, 2])
    let finish = batch.layout.addGroup("Finish", including: [3])
    let empty = batch.layout.addGroup("Garnish")
    let frames: [IngredientZone: CGRect] = [
        .header(base): frame(0), .row(base, 1): frame(40), .row(base, 2): frame(80),
        .append(base): frame(120),
        .header(finish): frame(160), .row(finish, 3): frame(200), .append(finish): frame(240),
        .header(empty): frame(280), .append(empty): frame(320), .end: frame(360),
    ]
    let rows = IngredientDrag.rows([1, 2])
    func target(_ y: CGFloat, _ x: CGFloat = 325) -> IngredientZone? {
        IngredientZone.target(for: ListDrag(source: rows, location: CGPoint(x: x, y: y)), frames: frames)
    }
    #expect(target(175) == .header(finish))
    #expect(target(205) == .row(finish, 3))
    #expect(target(235) == .append(finish))
    #expect(target(255) == .append(finish))
    #expect(target(395) == nil)
    #expect(target(200, 700) == nil)
    #expect(target(-20) == nil)
    let start = try #require(target(175))
    var copy = batch
    start.apply(rows, to: &copy.layout)
    #expect(copy.layout.sections[1].rows.isEmpty)
    #expect(copy.layout.sections[2].rows.map(\.id) == [1, 2, 3])
    let end = try #require(target(235))
    copy = batch
    end.apply(rows, to: &copy.layout)
    #expect(copy.layout.sections[2].rows.map(\.id) == [3, 1, 2])
    for y: CGFloat in [299, 335] {
        let zone = try #require(target(y))
        copy = batch
        zone.apply(rows, to: &copy.layout)
        #expect(copy.layout.sections[3].rows.map(\.id) == [1, 2])
        #expect(copy.render("[2]") == batch.render("[2]"))
    }
}

@Test func dragWholeGroupToEnd() throws {
    var batch = chili().latest
    let a = batch.layout.addGroup("Base", including: [1, 2])
    let b = batch.layout.addGroup("Finish", including: [3])
    let drag = ListDrag(source: .group(a), location: CGPoint(x: 24, y: 130))
    let zone = try #require(
        IngredientZone.target(
            for: drag, frames: [.header(a): frame(0), .header(b): frame(70), .end: frame(120)]))
    zone.apply(drag.source, to: &batch.layout)
    #expect(batch.layout.sections.map(\.id) == [0, b, a])
    #expect(batch.ingredients.map(\.id) == [3, 1, 2])
}
