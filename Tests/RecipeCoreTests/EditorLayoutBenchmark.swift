import AppKit
import Foundation
import RecipeCore
import SwiftUI
import Testing

@testable import RecipeLog

/// A recipe shaped like a real chili crisp: four groups, linked steps with timings.
func groupedRecipe() -> Recipe {
    var r = Recipe("Chili Crisp")
    var b = r.batches[0]
    b.ingredients = (1...28).map { Ingredient($0, "Ingredient \($0)", "\($0 % 4 + 1)", "tbsp") }
    for i in b.ingredients.indices where i % 3 == 0 { b.ingredients[i].prep = "Peeled, thick slices" }
    var layout = b.layout
    for (n, title) in ["Oil", "Dry in bowl", "Toast then crack", "Finish"].enumerated() {
        layout.addGroup(title, including: Set((n * 7 + 1)...(n * 7 + 7)))
    }
    b.layout = layout
    b.steps = (0..<12).map { n in
        Step("Heat [\(n + 1):½] and [\(n + 8)] for 5–10 minutes, then add [\(n + 15)] and rest 30 seconds.")
    }
    b.values = [TrackedValue(29, "Oil temperature", kind: .temperature, "275", "°F")]
    b.notes = "Garlic browned quickly."
    b.tastings[0].notes = "Too bitter"
    r.batches = [b]
    r.nextReferenceID = 30
    return r
}

@Test(.enabled(if: ProcessInfo.processInfo.environment["BENCHMARK"] == "1"))
@MainActor func editorLayout() throws {
    _ = NSApplication.shared
    let db = try Library(memory: true)
    try db.save(groupedRecipe(), existing: nil)
    let journal = Journal(store: db)
    let suite = "editor-layout-\(UUID().uuidString)"
    let defaults = try #require(UserDefaults(suiteName: suite))
    defer { defaults.removePersistentDomain(forName: suite) }
    let board = TimerBoard(defaults: defaults)
    func time(_ title: String, _ work: () -> Void) -> Double {
        let start = DispatchTime.now().uptimeNanoseconds
        for _ in 0..<5 { CFRunLoopRunInMode(.defaultMode, 0, true) }
        work()
        let ms = Double(DispatchTime.now().uptimeNanoseconds - start) / 1e6
        print("\(title): \(String(format: "%.1f", ms)) ms")
        return ms
    }
    var worst = 0.0
    for page in Editor.Page.allCases {
        for edit in [false, true] {
            journal.isEditing = edit
            journal.page = page
            let view = NSHostingView(
                rootView: AnyView(
                    Editor(
                        journal: journal, batch: Binding(get: { journal.batch }, set: { journal.batch = $0 })
                    ).environment(board)))
            view.frame = NSRect(x: 0, y: 0, width: 1100, height: 800)
            let mode = edit ? "Edit" : "Read"
            worst = max(
                worst, time("First layout, \(page.rawValue), \(mode)") { view.layoutSubtreeIfNeeded() })
            journal.search += "x"
            _ = time("  Unrelated change") { view.layoutSubtreeIfNeeded() }
            for n in 1...3 {
                journal.isEditing.toggle()
                worst = max(worst, time("  Toggle \(n)") { view.layoutSubtreeIfNeeded() })
            }
            view.rootView = AnyView(EmptyView())
            view.layoutSubtreeIfNeeded()
        }
    }
    #expect(worst < 250)
}

@Test(.enabled(if: ProcessInfo.processInfo.environment["BENCHMARK"] == "1"))
@MainActor func windowToggle() throws {
    let app = NSApplication.shared
    app.setActivationPolicy(.accessory)
    let db = try Library(memory: true)
    for n in 0..<8 {
        var r = groupedRecipe()
        r.id = UUID()
        r.name = "Recipe \(n)"
        for _ in 0..<6 { r.duplicate() }
        try db.save(r, existing: nil)
    }
    let journal = Journal(store: db)
    let suite = "window-toggle-\(UUID().uuidString)"
    let defaults = try #require(UserDefaults(suiteName: suite))
    defer { defaults.removePersistentDomain(forName: suite) }
    let controller = NSHostingController(
        rootView: LibraryView(journal: journal).environment(TimerBoard(defaults: defaults)))
    let window = NSWindow(contentViewController: controller)
    window.setContentSize(NSSize(width: 1250, height: 810))
    window.setFrameOrigin(NSPoint(x: -4000, y: -4000))
    window.orderFrontRegardless()
    func settle(_ title: String) -> Double {
        let start = DispatchTime.now().uptimeNanoseconds
        for _ in 0..<10 { CFRunLoopRunInMode(.defaultMode, 0.001, true) }
        window.contentView?.layoutSubtreeIfNeeded()
        window.displayIfNeeded()
        let ms = Double(DispatchTime.now().uptimeNanoseconds - start) / 1e6
        print("\(title): \(String(format: "%.1f", ms)) ms")
        return ms
    }
    _ = settle("Window first layout")
    _ = settle("Idle")
    var worst = 0.0
    for n in 1...4 {
        journal.isEditing.toggle()
        worst = max(worst, settle("Window toggle \(n) to \(journal.isEditing ? "Edit" : "Read")"))
    }
    window.close()
    journal.isEditing = true
    journal.page = .ingredients
    _ = settle("Edit, Ingredients")
    for n in 1...4 {
        journal.page = journal.page == .ingredients ? .method : .ingredients
        worst = max(worst, settle("Edit tab switch \(n) to \(journal.page.rawValue)"))
    }
    #expect(worst < 300)
}

@Test @MainActor func ingredientsHeadingStaysOnOneLineAtMinimumColumnWidth() throws {
    _ = NSApplication.shared
    let journal = Journal(store: try Library(memory: true))
    let batch = groupedRecipe().latest
    let editor = Editor(journal: journal, batch: .constant(batch))
    func height(at width: CGFloat) -> CGFloat {
        NSHostingView(rootView: editor.heading("Ingredients").frame(width: width)).fittingSize.height
    }
    let singleLine = height(at: 500)
    #expect(singleLine > 0)
    for width in [CookingColumns().leftMinimum, 250, 280, 310] {
        #expect(height(at: width) == singleLine)
    }
}
