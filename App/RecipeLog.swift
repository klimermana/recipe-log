import AppKit
import SwiftUI
import UniformTypeIdentifiers

#if SWIFT_PACKAGE
    import RecipeCore
#endif

@MainActor final class ApplicationDelegate: NSObject, NSApplicationDelegate {
    weak var journal: Journal?
    func applicationShouldTerminate(_ sender: NSApplication) -> NSApplication.TerminateReply {
        journal?.flush() == false ? .terminateCancel : .terminateNow
    }
}
private enum CookbookAppearance: String, CaseIterable {
    case dark = "Dark"
    case light = "Light"
    case system = "System"

    var scheme: ColorScheme? {
        switch self {
        case .dark: .dark
        case .light: .light
        case .system: nil
        }
    }
}

@main struct RecipeLogApp: App {
    @NSApplicationDelegateAdaptor(ApplicationDelegate.self) private var delegate
    @AppStorage("cookbookAppearance") private var appearance = CookbookAppearance.dark
    @State private var journal: Journal
    @State private var timers: TimerBoard
    init() {
        let testing = CommandLine.arguments.contains("--isolated-ui-tests")
        _journal = State(initialValue: Journal(isolated: testing))
        _timers = State(
            initialValue: TimerBoard(
                defaults: testing ? UserDefaults(suiteName: "RecipeLogUI-" + UUID().uuidString)! : .standard))
    }
    @Environment(\.scenePhase) private var phase
    var body: some Scene {
        Window("Recipe Log", id: "library") {
            LibraryView(journal: journal)
                .environment(timers)
                .preferredColorScheme(appearance.scheme)
                .onAppear {
                    delegate.journal = journal
                    timers.refresh()
                    journal.automaticBackup()
                }
                .onReceive(
                    NotificationCenter.default.publisher(for: NSApplication.didBecomeActiveNotification)
                ) { _ in
                    timers.refresh()
                    if journal.reloadPending { journal.libraryChanged() }
                    journal.automaticBackup()
                }
                .frame(minWidth: 900, minHeight: 580)
                .onReceive(
                    DistributedNotificationCenter.default().publisher(for: Library.changed).receive(
                        on: RunLoop.main)
                ) { _ in
                    journal.libraryChanged()
                }
                .onReceive(NotificationCenter.default.publisher(for: NSApplication.willTerminateNotification))
            { _ in journal.flush() }
                .onDisappear { journal.flush() }
        }
        .windowToolbarStyle(.unified(showsTitle: false))
        .defaultSize(width: 1250, height: 810)
        .onChange(of: phase) { _, new in if new != .active { journal.flush() } }
        .commands {
            CommandGroup(after: .toolbar) {
                Picker("Appearance", selection: $appearance) {
                    ForEach(CookbookAppearance.allCases, id: \.self) { Text($0.rawValue) }
                }.pickerStyle(.menu)
            }
            CommandGroup(replacing: .newItem) {
                Button("New Recipe") { journal.open(nil) }.help("Start a new recipe").keyboardShortcut("n")
                    .disabled(
                        journal.library == nil)
                Button("New Batch") { journal.duplicate(journal.batch) }.help(
                    "Start a new batch from the batch you are viewing"
                ).keyboardShortcut("n", modifiers: [.command, .shift]).disabled(!journal.hasOpenRecipe)
                Divider()
                Button("Import Method…") { journal.chooseMethod() }
                    .help("Fill a blank method from a batch-specific JSON file")
                    .disabled(journal.library == nil)
                Button("Export Library…") { journal.exportFile() }.help(
                    "Save all recipes and batches as a JSON backup"
                ).disabled(journal.library == nil)
                Button("Export Selected Recipe…") { journal.exportFile(single: true) }.disabled(
                    !journal.hasOpenRecipe)
                Button("Export Recipes Without Ingredient Notes…") { journal.exportFile(recipesOnly: true) }
                    .disabled(journal.library == nil)
                Button("Automatic Backups…") { journal.showBackups() }
                Button("Recover One Recipe…") { journal.recoverRecipe() }.disabled(journal.library == nil)
                Button("Restore Library…") { journal.restoreFile() }.help(
                    "Replace the library from a JSON backup"
                ).disabled(journal.library == nil)
            }
            CommandGroup(replacing: .printItem) {
                Button("Print Recipe…") { journal.printRecipe() }.help(
                    "Print the selected batch with or without notes"
                ).keyboardShortcut("p").disabled(
                    !journal.hasOpenRecipe)
            }
            CommandMenu("Batch") {
                Button("Compare…") { journal.panel = .compare }.help("Compare any two batches")
                    .keyboardShortcut(
                        "c", modifiers: [.command, .shift]
                    ).disabled(!journal.hasOpenRecipe || journal.recipe.batches.count < 2)
                Button("Scale…") { journal.panel = .scale }.help("Preview scaled quantities").disabled(
                    !journal.hasOpenRecipe)
                Button("History…") { journal.panel = .history }.help("See changes and tastings over time")
                    .disabled(!journal.hasOpenRecipe)
                Divider()
                Button(journal.isEditing ? "Read" : "Edit") { journal.isEditing.toggle() }.help(
                    "Switch between reading and editing"
                ).keyboardShortcut("e").disabled(!journal.hasOpenRecipe)
                Button("Rename Recipe") { journal.renaming = .recipe }.help("Edit the recipe name")
                    .disabled(!journal.hasOpenRecipe)
                Button("Rename Batch") { journal.renaming = .batch }.help("Edit the batch title")
                    .disabled(!journal.hasOpenRecipe)
                Divider()
                Button("Ingredient Notes…") {
                    journal.noteFor = nil
                    journal.panel = .ingredients
                }.help("Brands to use or avoid and other notes about ingredients").keyboardShortcut(
                    "i", modifiers: [.command, .shift]
                ).disabled(journal.library == nil)
            }
        }
    }
}
