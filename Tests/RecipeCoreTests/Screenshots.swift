import AppKit
import Foundation
import RecipeCore
import SwiftUI
import Testing

@testable import RecipeLog

/// Demo library for README screenshots. Invented recipes only, never the user's library.
@MainActor func demoLibrary() throws -> Library {
    let db = try Library(memory: true)

    var broth = Recipe("Chicken broth")
    broth.tags = "stock, freezer"
    var b = broth.batches[0]
    b.yieldAmount = "3"
    b.yieldUnit = "qt"
    b.ingredients = [
        Ingredient(1, "Chicken backs", "3", "lb"), Ingredient(2, "Onion", "1", ""),
        Ingredient(3, "Ginger", "2", "in"), Ingredient(4, "Scallions", "4", ""),
        Ingredient(5, "Water", "4", "qt"),
    ]
    b.steps = [
        Step("Blanch [1] for 5 minutes, drain and rinse."),
        Step("Cover with [5], add [2], [3] and [4]. Simmer 3–4 hours without boiling."),
        Step("Strain and chill overnight; lift off the fat."),
    ]
    b.notes = "Gelled firmly overnight"
    broth.batches = [b]
    broth.nextReferenceID = 6
    broth.duplicate()
    broth.duplicate()
    try db.save(broth, existing: nil)

    var ramen = Recipe("Spicy miso ramen")
    ramen.tags = "noodles, weeknight"
    ramen.favorite = true
    var r = ramen.batches[0]
    r.yieldAmount = "4"
    r.yieldUnit = "bowls"
    r.ingredients = [
        Ingredient(1, "White miso", "4", "tbsp"), Ingredient(2, "Doubanjiang", "1", "tbsp"),
        Ingredient(3, "Tahini", "2", "tbsp"), Ingredient(4, "Garlic", "3", "clove"),
        Ingredient(5, "Neutral oil", "1/2", "cup"), Ingredient(6, "Scallion whites", "4", ""),
        Ingredient(7, "Sichuan peppercorns", "1", "tsp"), Ingredient(8, "Chicken broth", "2", "qt"),
        Ingredient(9, "Fresh ramen noodles", "4", "portion"), Ingredient(10, "Soft-boiled eggs", "4", ""),
    ]
    r.ingredients[3].prep = "Grated"
    r.ingredients[6].prep = "Toasted, ground"
    var layout = r.layout
    layout.addGroup("Tare", including: [1, 2, 3, 4])
    layout.addGroup("Aroma oil", including: [5, 6, 7])
    layout.addGroup("Bowl", including: [8, 9, 10])
    r.layout = layout
    r.steps = [
        Step("Whisk [1], [2], [3] and [4] into a paste."),
        Step("Warm [5] with [6] to 250°F; cook 8 minutes, then add [7] off the heat."),
        Step("Bring [8] to a simmer. Boil [9] for 90 seconds."),
        Step("Loosen the tare with a ladle of broth, pour over noodles, top with [10] and the oil."),
    ]
    r.values = [TrackedValue(11, "Oil temperature", kind: .temperature, "250", "°F")]
    r.steps[1].text = "Warm [5] with [6] to [v11]; cook 8 minutes, then add [7] off the heat."
    r.notes = "Tare a little salty with this broth\nOil could be more fragrant"
    r.next = "Cut miso to 3 tbsp\nTry 275°F for the oil"
    r.tastings[0].notes = "Great body, needs more numbing heat"
    ramen.batches = [r]
    ramen.nextReferenceID = 12
    ramen.duplicate()
    ramen.batches[1].ingredients[0].amount = "3"
    ramen.batches[1].values[0].value = "275"
    ramen.batches[1].ingredients[6].amount = "1 1/2"
    ramen.batches[1].title = "Hotter oil"
    ramen.batches[1].next = "Try a little more ginger"
    ramen.batches[1].tastings[0].notes = "The broth tastes balanced and the peppercorns come through."
    ramen.batches[1].notes = "Much more fragrant at 275°F"
    try db.save(ramen, existing: nil)

    for (name, tags, ingredient) in [
        ("Focaccia", "bread", "Bread flour"), ("Chili crisp", "condiment", "Dried chiles"),
        ("Braised short ribs", "", "Beef short ribs"),
    ] {
        var other = Recipe(name)
        other.tags = tags
        other.batches[0].ingredients = [Ingredient(1, ingredient, "1", "lb")]
        other.nextReferenceID = 2
        try db.save(other, existing: nil)
    }
    var notes = IngredientNotebook()
    var miso = IngredientNote("White miso")
    miso.use = "Hikari organic\nMarukome"
    miso.avoid = "Instant miso paste"
    miso.notes = "Keeps 6 months in the fridge"
    notes[miso.name] = miso
    try db.save(notes)
    return db
}

@Test(.enabled(if: ProcessInfo.processInfo.environment["SCREENSHOTS"] != nil))
@MainActor func readmeScreenshots() throws {
    let out = URL(fileURLWithPath: ProcessInfo.processInfo.environment["SCREENSHOTS"]!)
    try FileManager.default.createDirectory(at: out, withIntermediateDirectories: true)
    NSApplication.shared.setActivationPolicy(.accessory)
    let suite = "screenshots-\(UUID().uuidString)"
    let defaults = try #require(UserDefaults(suiteName: suite))
    defer { defaults.removePersistentDomain(forName: suite) }
    let board = TimerBoard(defaults: defaults)

    func shoot(
        _ name: String, dark: Bool = false, size: NSSize = NSSize(width: 1280, height: 820),
        notesPanel: Bool = false, _ setup: (Journal) -> Void
    ) throws {
        let journal = Journal(store: try demoLibrary())
        if let ramen = journal.records.first(where: { $0.name == "Spicy miso ramen" }) { journal.open(ramen) }
        setup(journal)
        let controller =
            notesPanel
            ? NSHostingController(
                rootView: AnyView(NavigationStack { IngredientNotesPanel(journal: journal) }))
            : NSHostingController(rootView: AnyView(LibraryView(journal: journal).environment(board)))
        let window = NSWindow(contentViewController: controller)
        window.styleMask = [.titled, .closable, .miniaturizable, .resizable, .fullSizeContentView]
        // This hosting window bypasses RecipeLogApp's unified toolbar configuration.
        if !notesPanel {
            window.toolbarStyle = .unified
        }
        window.appearance = NSAppearance(named: dark ? .darkAqua : .aqua)
        window.setContentSize(size)
        window.setFrameOrigin(NSPoint(x: -6000, y: -6000))
        window.orderFrontRegardless()
        let end = Date().addingTimeInterval(1.5)
        while Date() < end { CFRunLoopRunInMode(.defaultMode, 0.02, true) }
        window.title = ""
        window.titleVisibility = .hidden
        let view = try #require(window.contentView?.superview)
        view.layoutSubtreeIfNeeded()
        let rep = try #require(view.bitmapImageRepForCachingDisplay(in: view.bounds))
        view.cacheDisplay(in: view.bounds, to: rep)
        try #require(rep.representation(using: .png, properties: [:])).write(
            to: out.appendingPathComponent(name + ".png"))
        window.close()
    }

    try shoot("read") { $0.isEditing = false }
    try shoot("notes", dark: true) { journal in
        journal.isEditing = false
        journal.page = .notes
    }
    try shoot("edit") { journal in
        journal.isEditing = true
        journal.page = .ingredients
    }
    try shoot("read-dark", dark: true) { $0.isEditing = false }
    try shoot("ingredient-notes", dark: true, size: NSSize(width: 820, height: 520), notesPanel: true) {
        $0.noteFor = "White miso"
    }
}
