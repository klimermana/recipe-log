import AppKit
import SwiftUI
import UniformTypeIdentifiers

#if SWIFT_PACKAGE
    import RecipeCore
#endif

enum Panel: String, Identifiable {
    case compare, scale, history, ingredients
    var id: String { rawValue }
}
@Observable @MainActor final class Journal {
    var records = [Record]()
    var recipe = Recipe() { didSet { if active && !loading { schedule() } } }
    var selected: UUID?
    var active = false
    var panel: Panel?
    var importedMethodID: UUID?
    var error: String?
    var confirmDelete = false
    var search = ""
    var filter = "All"
    var edit = true { didSet { if !edit { recase() } } }
    /// The selected batch tab, kept when switching batches.
    var page = Editor.Page.ingredients { didSet { if page != oldValue { recase() } } }
    var library: Library?
    private(set) var components = ComponentIndex()
    private(set) var ingredientNotes = IngredientNotebook()
    /// Set when the notes file could not be read, so an edit never overwrites the notes it holds.
    private var notesError: String?
    /// Asks the editor to focus the recipe name or batch title, from Rename in the sidebar.
    var renaming: Rename?
    /// The ingredient to show first when the ingredient notes panel opens.
    var noteFor: String?
    func showNote(_ name: String) {
        noteFor = name.trimmingCharacters(in: .whitespacesAndNewlines)
        panel = .ingredients
    }
    enum Rename { case recipe, batch }
    weak var undo: UndoManager?
    private var loading = false
    private var pending: Task<Void, Never>?
    private var dirty = false
    private(set) var reloadPending = false
    private(set) var recent = [String]()
    var batch: Batch {
        get { recipe.batches.first { $0.id == selected } ?? recipe.latest }
        set {
            if let i = recipe.batches.firstIndex(where: { $0.id == newValue.id }) {
                recipe.batches[i] = newValue
            }
        }
    }
    func updateIngredient(
        _ id: Int, in batchID: UUID, field: WritableKeyPath<Ingredient, String>, value: String
    ) {
        guard active, selected == batchID,
            let batchIndex = recipe.batches.firstIndex(where: { $0.id == batchID }),
            let index = recipe.batches[batchIndex].ingredients.firstIndex(where: { $0.id == id }),
            recipe.batches[batchIndex].ingredients[index][keyPath: field] != value
        else { return }
        recipe.batches[batchIndex].ingredients[index][keyPath: field] = value
    }
    var current: Record? { records.first { $0.key == recipe.id } }
    init(store: Library? = nil) {
        do {
            library = try store ?? Library()
            try reload()
            if let first = records.first(where: { !$0.archived }) { open(first) }
        } catch { self.error = error.localizedDescription }
    }
    func reload() throws {
        guard let library else { return }
        records = try library.records()
        components = ComponentIndex(records.compactMap { try? $0.load() })
        do {
            ingredientNotes = try library.ingredientNotes()
            notesError = nil
        } catch {
            notesError = "Ingredient notes could not be read and are read-only: \(error.localizedDescription)"
            self.error = notesError
        }
        var usage = [String: Int]()
        for record in records { for name in record.names { usage[Casing.sentence(name), default: 0] += 1 } }
        recent = usage.keys.sorted { usage[$0] == usage[$1] ? $0 < $1 : usage[$0]! > usage[$1]! }.prefix(100)
            .map { $0 }
    }
    /// Applies sentence case once a field is committed, never per keystroke: rewriting a focused
    /// field's text moves the caret and breaks input methods.
    func recase() {
        guard active else { return }
        var next = recipe
        if next.normalizeIngredientCase() { recipe = next }
    }
    // Autosave can run mid-word. Only commit a name to suggestions after editing.
    func rememberIngredient(_ value: String) {
        recase()
        let name = Casing.sentence(value.trimmingCharacters(in: .whitespacesAndNewlines))
        guard !name.isEmpty else { return }
        recent = [name] + recent.filter { $0.caseInsensitiveCompare(name) != .orderedSame }.prefix(149)
    }
    func schedule() {
        dirty = true
        pending?.cancel()
        pending = Task { [weak self] in
            do {
                try await Task.sleep(for: .milliseconds(450))
                self?.flush()
            } catch {}
        }
    }
    @discardableResult func flush() -> Bool {
        guard active, dirty else { return true }
        pending?.cancel()
        do {
            guard let library else { return false }
            let record = current
            try library.save(recipe, existing: record)
            components.update(recipe)
            if record == nil {
                try reload()
            } else {
                records.sort { $0.last > $1.last }
            }
            dirty = false
            return true
        } catch let conflict as Library.Conflict {
            dirty = false
            libraryChanged()
            self.error =
                "“\(conflict.name)” was changed outside this window, for example by recipe-cli, and has been reloaded. Your last change was not saved; make it again."
            return false
        } catch {
            self.error = error.localizedDescription
            return false
        }
    }
    /// Picks up recipes another process saved, keeping the open recipe's batch, tab and mode.
    func libraryChanged() {
        guard let library else { return }
        // Reloading now would discard edits that could not be saved; try again on the next activation.
        guard flush() else {
            reloadPending = true
            return
        }
        reloadPending = false
        let id = recipe.id
        let batchID = selected
        let editing = edit
        let tab = page
        let before = current?.data
        library.refresh()
        do { try reload() } catch {
            self.error = error.localizedDescription
            return
        }
        guard active else { return }
        guard let record = current else {
            active = false
            undo?.removeAllActions(withTarget: self)
            if let first = records.first(where: { !$0.archived }) { open(first) }
            return
        }
        guard record.data != before else { return }
        open(record)
        guard recipe.id == id else { return }
        if let batchID, recipe.batches.contains(where: { $0.id == batchID }) { selected = batchID }
        edit = editing
        page = tab
    }
    func open(_ record: Record?) {
        guard flush() else { return }
        do {
            var next = try record?.load() ?? Recipe()
            let recased = next.normalizeIngredientCase()
            loading = true
            recipe = next
            selected = next.latest.id
            active = true
            loading = false
            if recased { schedule() }
            edit = batch.isBlank
            undo?.removeAllActions(withTarget: self)
            if record == nil {
                search = ""
                filter = "All"
                dirty = true
                flush()
            }
            recent = Array((record?.names ?? []).map(Casing.sentence) + recent).prefix(150).map { $0 }
        } catch { self.error = error.localizedDescription }
    }
    func snapshot() {
        let before = recipe
        let selection = selected
        undo?.registerUndo(withTarget: self) { j in
            j.snapshot()
            j.recipe = before
            j.selected = selection
        }
    }
    func duplicate(_ source: Batch? = nil, factor: Double = 1) {
        snapshot()
        recipe.duplicate(source, factor: factor)
        components.refresh(&recipe.batches[recipe.batches.count - 1])
        selected = recipe.batches.last?.id
        edit = true
        panel = nil
        flush()
    }
    func deleteBatch(_ id: UUID) {
        guard active, recipe.batches.contains(where: { $0.id == id }) else { return }
        snapshot()
        recipe.deleteBatch(id)
        if selected == id {
            selected = recipe.latest.id
            edit = batch.isBlank
        }
        flush()
    }
    func delete() {
        guard let current else { return }
        do {
            try library?.remove(current)
            components.remove(current.key)
            active = false
            dirty = false
            undo?.removeAllActions(withTarget: self)
            try reload()
        } catch let conflict as Library.Conflict {
            libraryChanged()
            self.error =
                "Nothing deleted. Review the updated recipe before deleting it. "
                + conflict.localizedDescription
        } catch { self.error = error.localizedDescription }
    }
    /// Other recipes that can be used as a component here, by name.
    var componentChoices: [(id: UUID, name: String)] { components.choices.filter { $0.id != recipe.id } }
    func link(_ id: Int, to component: UUID) {
        guard component != recipe.id, let i = batch.ingredients.firstIndex(where: { $0.id == id }) else {
            return
        }
        snapshot()
        var row = batch.ingredients[i]
        row.component = ComponentLink(recipe: component, batch: components.latest(component))
        if row.name.trimmingCharacters(in: .whitespaces).isEmpty {
            row.name = Casing.sentence(components.names[component] ?? "")
        }
        batch.ingredients[i] = row
    }
    func relink(_ id: Int, to ref: BatchRef?) {
        guard let i = batch.ingredients.firstIndex(where: { $0.id == id }),
            let link = batch.ingredients[i].component
        else { return }
        snapshot()
        batch.ingredients[i].component = ref.map { ComponentLink(recipe: link.recipe, batch: $0) }
    }
    func open(_ link: ComponentLink) {
        guard components.contains(link) else {
            error = "This component batch is unavailable. Choose a replacement in Edit mode."
            return
        }
        open(recipe: link.recipe, batch: link.batch)
    }
    func open(recipe id: UUID, batch: UUID?) {
        guard let record = records.first(where: { $0.key == id }) else { return }
        open(record)
        guard recipe.id == id else { return }
        if let batch, recipe.batches.contains(where: { $0.id == batch }) { selected = batch }
        edit = self.batch.isBlank
    }
    func note(for name: String) -> IngredientNote {
        ingredientNotes[name] ?? IngredientNote(name.trimmingCharacters(in: .whitespacesAndNewlines))
    }
    func setNote(_ note: IngredientNote) {
        guard ingredientNotes[note.name] != note else { return }
        if let notesError {
            error = notesError
            return
        }
        var next = ingredientNotes
        next[note.name] = note
        do {
            try library?.save(next)
            ingredientNotes = next
        } catch { self.error = error.localizedDescription }
    }
    /// Recipes whose ingredients include this name, for the ingredient notes page.
    func recipes(using name: String) -> [Record] {
        let key = IngredientNotebook.key(name)
        return records.filter { r in r.names.contains { IngredientNotebook.key($0) == key } }
    }
    func exportFile(recipesOnly: Bool = false, single: Bool = false) {
        guard flush() else { return }
        let panel = NSSavePanel()
        panel.allowedContentTypes = [.json]
        panel.nameFieldStringValue =
            single
            ? "Recipe.json" : recipesOnly ? "Recipes only - no ingredient notes.json" : "Recipe Log.json"
        guard panel.runModal() == .OK, let url = panel.url else { return }
        do {
            guard let library else { return }
            let data = try library.export(recipesOnly: recipesOnly, recipeID: single ? recipe.id : nil)
            try data.write(to: url, options: .atomic)
        } catch { self.error = error.localizedDescription }
    }
    func importMethod(_ patch: MethodImport) throws {
        guard flush() else { return }
        guard let record = records.first(where: { $0.key == patch.recipeID }) else {
            throw MethodImport.Failure.missing
        }
        var updated = try record.load()
        try patch.apply(to: &updated)
        if !active || recipe.id != updated.id { open(record) }
        guard active, recipe.id == updated.id else { throw MethodImport.Failure.missing }
        snapshot()
        updated.normalizeIngredientCase()
        recipe = updated
        selected = patch.batchID
        edit = false
        if flush() { importedMethodID = patch.batchID }
    }

    func chooseMethod() {
        let panel = NSOpenPanel()
        panel.allowedContentTypes = [.json]
        panel.message = "Choose a .method.json file to fill an empty batch method."
        panel.prompt = "Import Method"
        guard panel.runModal() == .OK, let url = panel.url else { return }
        do {
            let patch = try JSONDecoder().decode(MethodImport.self, from: Data(contentsOf: url))
            try importMethod(patch)
        } catch { self.error = error.localizedDescription }
    }

    func restoreFile() {
        guard flush() else { return }
        let panel = NSOpenPanel()
        panel.allowedContentTypes = [.json]
        guard panel.runModal() == .OK, let url = panel.url else { return }
        do {
            let data = try Data(contentsOf: url)
            let backup = try Backup.read(data)
            let alert = NSAlert()
            alert.messageText = "Replace this library with \(backup.recipes.count) recipes?"
            alert.informativeText =
                "This replaces all recipes with \(backup.recipes.reduce(0){$0+$1.batches.count}) batches. \(backup.ingredients.map{"Replace ingredient notes with "+String($0.count)+" entries."} ?? "Keep existing ingredient notes.") A local backup will be saved first."
            alert.addButton(withTitle: "Cancel").toolTip = "Keep the current library"
            alert.addButton(withTitle: "Replace").toolTip = "Replace all current recipes with the backup"
            guard alert.runModal() == .alertSecondButtonReturn else { return }
            try library?.restore(data)
            active = false
            undo?.removeAllActions(withTarget: self)
            try reload()
            search = ""
            filter = "All"
            if let r = records.first { open(r) }
        } catch { self.error = error.localizedDescription }
    }
    func printRecipe() {
        let alert = NSAlert()
        alert.messageText = "Include cooking and tasting notes?"
        alert.addButton(withTitle: "Include Notes").toolTip = "Print the recipe and your notes"
        alert.addButton(withTitle: "Recipe Only").toolTip = "Print ingredients and instructions without notes"
        alert.addButton(withTitle: "Cancel").toolTip = "Return without printing"
        let choice = alert.runModal()
        guard choice == .alertFirstButtonReturn || choice == .alertSecondButtonReturn else { return }
        let info = NSPrintInfo.shared.copy() as! NSPrintInfo
        info.horizontalPagination = .fit
        info.verticalPagination = .automatic
        info.isVerticallyCentered = false
        let view = NSTextView(
            frame: NSRect(
                x: 0, y: 0, width: info.paperSize.width - info.leftMargin - info.rightMargin, height: 1))
        view.isVerticallyResizable = true
        view.string = recipe.name + "\n" + batch.document(notes: choice == .alertFirstButtonReturn)
        view.font = NSFont.systemFont(ofSize: 13)
        view.textColor = .black
        view.drawsBackground = false
        view.sizeToFit()
        NSPrintOperation(view: view, printInfo: info).run()
    }
}

@main struct RecipeLogApp: App {
    @State private var journal = Journal()
    @State private var timers = TimerBoard()
    @Environment(\.scenePhase) private var phase
    var body: some Scene {
        Window("Recipe Log", id: "library") {
            LibraryView(j: journal)
                .environment(timers)
                .onAppear { timers.refresh() }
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
        .defaultSize(width: 1250, height: 810)
        .onChange(of: phase) { _, new in if new != .active { journal.flush() } }
        .commands {
            CommandGroup(replacing: .newItem) {
                Button("New Recipe") { journal.open(nil) }.help("Start a new recipe").keyboardShortcut("n")
                    .disabled(
                        journal.library == nil)
                Button("New Batch") { journal.duplicate(journal.batch) }.help(
                    "Start a new batch from the batch you are viewing"
                ).keyboardShortcut("n", modifiers: [.command, .shift]).disabled(!journal.active)
                Divider()
                Button("Import Method…") { journal.chooseMethod() }
                    .help("Fill a blank method from a batch-specific JSON file")
                    .disabled(journal.library == nil)
                Button("Export Library…") { journal.exportFile() }.help(
                    "Save all recipes and batches as a JSON backup"
                ).disabled(journal.library == nil)
                Button("Export Selected Recipe…") { journal.exportFile(single: true) }.disabled(
                    !journal.active)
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
                    !journal.active)
            }
            CommandMenu("Batch") {
                Button("Compare…") { journal.panel = .compare }.help("Compare any two batches")
                    .keyboardShortcut(
                        "c", modifiers: [.command, .shift]
                    ).disabled(!journal.active || journal.recipe.batches.count < 2)
                Button("Scale…") { journal.panel = .scale }.help("Preview scaled quantities").disabled(
                    !journal.active)
                Button("History…") { journal.panel = .history }.help("See changes and tastings over time")
                    .disabled(!journal.active)
                Divider()
                Button(journal.edit ? "Read" : "Edit") { journal.edit.toggle() }.help(
                    "Switch between reading and editing"
                ).keyboardShortcut("e").disabled(!journal.active)
                Button("Rename Recipe") { journal.renaming = .recipe }.help("Edit the recipe name")
                    .disabled(!journal.active)
                Button("Rename Batch") { journal.renaming = .batch }.help("Edit the batch title")
                    .disabled(!journal.active)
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
