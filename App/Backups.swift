import AppKit
import UniformTypeIdentifiers

#if SWIFT_PACKAGE
    import RecipeCore
#endif

extension Journal {
    func automaticBackup() {
        do { if flush() { try library?.backUpIfDue() } } catch {
            self.error = "Automatic backup failed. " + error.localizedDescription
        }
    }
    func showBackups() {
        guard let library, let directory = library.backupDirectory else { return }
        do {
            let dates = try library.backups().compactMap {
                try $0.resourceValues(forKeys: [.contentModificationDateKey]).contentModificationDate
            }
            let alert = NSAlert()
            alert.messageText =
                dates.max().map { "Last automatic backup " + $0.formatted() } ?? "No automatic backups yet"
            alert.informativeText =
                "Seven daily and four weekly backups are kept on this Mac, plus a copy before each restore."
            if !dates.isEmpty { alert.addButton(withTitle: "Show in Finder") }
            alert.addButton(withTitle: "Close")
            if alert.runModal() == .alertFirstButtonReturn && !dates.isEmpty {
                NSWorkspace.shared.open(directory)
            }
        } catch { self.error = error.localizedDescription }
    }
    func recoverRecipe() {
        guard flush(), let library else { return }
        let panel = NSOpenPanel()
        panel.allowedContentTypes = [.json]
        panel.directoryURL = library.backupDirectory
        guard panel.runModal() == .OK, let url = panel.url else { return }
        do {
            let recipes = try Backup.read(Data(contentsOf: url)).recipes
            guard !recipes.isEmpty else { throw CocoaError(.fileReadCorruptFile) }
            let picker = NSPopUpButton(frame: NSRect(x: 0, y: 0, width: 300, height: 28))
            for (index, recipe) in recipes.enumerated() {
                picker.addItem(withTitle: "\(index+1). \(recipe.name) · \(recipe.batches.count) batches")
            }
            let alert = NSAlert()
            alert.messageText = "Recover one recipe"
            alert.informativeText =
                "Existing recipes stay intact. If this recipe exists, a copy will be created. Shared ingredient notes stay unchanged."
            alert.accessoryView = picker
            alert.addButton(withTitle: "Recover")
            alert.addButton(withTitle: "Cancel")
            if alert.runModal() == .alertFirstButtonReturn {
                try library.recover(recipes[picker.indexOfSelectedItem])
                libraryChanged()
            }
        } catch { self.error = error.localizedDescription }
    }
}
