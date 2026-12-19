import Foundation
import Testing

@testable import RecipeLog

@Test func staleRecipeNameCursorCannotIndexEmptyStep() {
    let step = StepInsertion(text: "", selection: NSRange(location: 11, length: 0))
    #expect(step.query == nil)
    #expect(step.replacement == NSRange(location: 0, length: 0))
}

@Test func staleSelectionCannotReplacePartialCharactersOrShorterText() {
    for text in ["a", "🌶️", "e\u{301}"] {
        let range = text == "a" ? NSRange(location: 0, length: 3) : NSRange(location: 1, length: 0)
        let step = StepInsertion(text: text, selection: range)
        #expect(step.query == nil)
        #expect(step.replacement == NSRange(location: text.utf16.count, length: 0))
    }
}
@Test func validCursorPreservesSuffixWhenInsertingIngredient() {
    let text = "Heat 🌶️ ½ @oil gently"
    let range = (text as NSString).range(of: "@oil")
    let step = StepInsertion(text: text, selection: NSRange(location: NSMaxRange(range), length: 0))
    #expect(step.query == "oil")
    #expect(step.replacement == range)
    let selected = StepInsertion(text: text, selection: range)
    #expect(selected.replacement == range)
}
