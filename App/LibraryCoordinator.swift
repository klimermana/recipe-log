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
    var recipe = Recipe() { didSet { if hasOpenRecipe && !loading { schedule() } } }
    var selected: UUID?
    var hasOpenRecipe = false
    var panel: Panel?
    var importedMethodID: UUID?
    var timerStep: UUID?
    var error: String?
    var confirmDelete = false
    var search = ""
    var filter = LibraryFilter.all
    var isEditing = true { didSet { if !isEditing { recase() } } }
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
    private(set) var pending: Task<Void, Never>?
    private var dirty = false
    private var notesDirty = false
    private(set) var reloadPending = false
    private(set) var recent = [String]()
    var current: Record? { records.first { $0.key == recipe.id } }
    init(store: Library? = nil, isolated: Bool = false) {
        do {
            library = try store ?? Library(memory: isolated)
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
        guard hasOpenRecipe else { return }
        var next = recipe
        if next.normalizeIngredientCase(in: selected) { recipe = next }
    }
    // Autosave can run mid-word. Only commit a name to suggestions after editing.
    func rememberIngredient(_ value: String) {
        recase()
        let name = Casing.sentence(value.trimmingCharacters(in: .whitespacesAndNewlines))
        guard !name.isEmpty else { return }
        recent = [name] + recent.filter { $0.caseInsensitiveCompare(name) != .orderedSame }.prefix(149)
    }
    func schedule(recipeChanged: Bool = true) {
        if recipeChanged { dirty = true }
        pending?.cancel()
        let deadline = ContinuousClock.now + .milliseconds(450)
        pending = Task { [weak self] in
            do {
                try await Task.sleep(until: deadline, clock: .continuous)
                try Task.checkCancellation()
                self?.flush()
            } catch {}
        }
    }
    @discardableResult func flush() -> Bool {
        guard flushNotes() else { return false }
        guard hasOpenRecipe, dirty else { return true }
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
        let editing = isEditing
        let tab = page
        let before = current?.data
        library.refresh()
        do { try reload() } catch {
            self.error = error.localizedDescription
            return
        }
        guard hasOpenRecipe else { return }
        guard let record = current else {
            hasOpenRecipe = false
            undo?.removeAllActions(withTarget: self)
            if let first = records.first(where: { !$0.archived }) { open(first) }
            return
        }
        guard record.data != before else { return }
        open(record)
        guard recipe.id == id else { return }
        if let batchID, recipe.batches.contains(where: { $0.id == batchID }) { selected = batchID }
        isEditing = editing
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
            hasOpenRecipe = true
            loading = false
            if recased { schedule() }
            isEditing = batch.isBlank
            undo?.removeAllActions(withTarget: self)
            if record == nil {
                search = ""
                filter = .all
                dirty = true
                flush()
            }
            recent = Array((record?.names ?? []).map(Casing.sentence) + recent).prefix(150).map { $0 }
        } catch { self.error = error.localizedDescription }
    }
    func delete() {
        guard flushNotes(), let current else { return }
        do {
            try library?.remove(current)
            components.remove(current.key)
            hasOpenRecipe = false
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
    func note(for name: String) -> IngredientNote {
        ingredientNotes[name] ?? IngredientNote(name.trimmingCharacters(in: .whitespacesAndNewlines))
    }
    func setNote(_ note: IngredientNote) {
        guard ingredientNotes[note.name] != note else { return }
        if let notesError {
            error = notesError
            return
        }
        ingredientNotes[note.name] = note
        notesDirty = true
        schedule(recipeChanged: false)
    }
    private func flushNotes() -> Bool {
        guard notesDirty else { return true }
        guard let library else { return false }
        do {
            try library.save(ingredientNotes)
            notesDirty = false
            return true
        } catch {
            self.error = error.localizedDescription
            return false
        }
    }

}
