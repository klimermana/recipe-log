import AppKit
import RecipeCore
import Testing

@testable import RecipeLog

@Test func arrowsSelectAndWrapWithoutCommitting() throws {
    var cursor = SuggestionCursor<String>()
    let names = Catalog.shared.matches("oil")
    let first = try #require(names.first)
    let last = try #require(names.last)
    #expect(cursor.handle(.accept, choices: names) == .passThrough)
    #expect(cursor.handle(.next, choices: names) == .moved)
    #expect(cursor.highlighted == first)
    #expect(cursor.handle(.previous, choices: names) == .moved)
    #expect(cursor.handle(.accept, choices: names) == .accept(last))
    #expect(cursor.handle(.next, choices: names) == .moved)
    #expect(cursor.handle(.accept, choices: names) == .accept(first))
    #expect(cursor.handle(.dismiss, choices: names) == .dismiss)
}

@Test func stepChoicesRespectIdentityAndRemovedMatches() {
    var cursor = SuggestionCursor<Int>()
    #expect(cursor.handle(.previous, choices: [7, 12]) == .moved)
    #expect(cursor.handle(.accept, choices: [12, 7]) == .accept(12))
    #expect(cursor.handle(.accept, choices: [7]) == .passThrough)
    #expect(cursor.handle(.next, choices: []) == .passThrough)
    #expect(cursor.handle(.next, choices: [7]) == .moved)
    #expect(cursor.handle(.accept, choices: [7]) == .accept(7))
}

@Test func suggestionKeysPreserveTabAndTextEditingShortcuts() {
    #expect(SuggestionKey(keyCode: 125, modifiers: [.function, .numericPad]) == .next)
    #expect(SuggestionKey(keyCode: 126, modifiers: []) == .previous)
    #expect(SuggestionKey(keyCode: 36, modifiers: []) == .accept)
    #expect(SuggestionKey(keyCode: 76, modifiers: [.numericPad]) == .accept)
    #expect(SuggestionKey(keyCode: 53, modifiers: []) == .dismiss)
    for code: UInt16 in [48, 123, 124] {
        #expect(SuggestionKey(keyCode: code, modifiers: []) == nil)
    }
    for modifier: NSEvent.ModifierFlags in [.command, .control, .option, .shift] {
        #expect(SuggestionKey(keyCode: 125, modifiers: modifier) == nil)
    }
}
