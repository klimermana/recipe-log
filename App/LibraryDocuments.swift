import AppKit
import SwiftUI
import UniformTypeIdentifiers

#if SWIFT_PACKAGE
    import RecipeCore
#endif

extension Journal {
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
        if !hasOpenRecipe || recipe.id != updated.id { open(record) }
        guard hasOpenRecipe, recipe.id == updated.id else { throw MethodImport.Failure.missing }
        snapshot()
        updated.normalizeIngredientCase()
        recipe = updated
        selected = patch.batchID
        isEditing = false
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
            hasOpenRecipe = false
            undo?.removeAllActions(withTarget: self)
            try reload()
            search = ""
            filter = .all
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
