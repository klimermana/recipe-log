import AppKit
import SwiftUI
import UniformTypeIdentifiers

#if SWIFT_PACKAGE
    import RecipeCore
#endif

extension Journal {
    var batch: Batch {
        get { recipe.batches.first { $0.id == selected } ?? recipe.latest }
        set {
            if let i = recipe.batches.firstIndex(where: { $0.id == newValue.id }) {
                recipe.batches[i] = newValue
            }
        }
    }
    func updateStep(_ id: UUID, in batchID: UUID, text: String) {
        guard hasOpenRecipe, selected == batchID,
            let index = batch.steps.firstIndex(where: { $0.id == id }), batch.steps[index].text != text
        else { return }
        batch.steps[index].text = text
    }
    func updateIngredient(
        _ id: Int, in batchID: UUID, field: WritableKeyPath<Ingredient, String>, value: String
    ) {
        guard hasOpenRecipe, selected == batchID,
            let batchIndex = recipe.batches.firstIndex(where: { $0.id == batchID }),
            let index = recipe.batches[batchIndex].ingredients.firstIndex(where: { $0.id == id }),
            recipe.batches[batchIndex].ingredients[index][keyPath: field] != value
        else { return }
        recipe.batches[batchIndex].ingredients[index][keyPath: field] = value
    }
    func snapshot() {
        let before = recipe
        let selection = selected
        undo?.registerUndo(withTarget: self) { journal in
            journal.snapshot()
            journal.recipe = before
            journal.selected = selection
        }
    }
    func duplicate(_ source: Batch? = nil, factor: Double = 1) {
        snapshot()
        recipe.duplicate(source, factor: factor)
        components.refresh(&recipe.batches[recipe.batches.count - 1])
        selected = recipe.batches.last?.id
        isEditing = true
        panel = nil
        flush()
    }
    func deleteBatch(_ id: UUID) {
        guard hasOpenRecipe, recipe.batches.contains(where: { $0.id == id }) else { return }
        snapshot()
        recipe.deleteBatch(id)
        if selected == id {
            selected = recipe.latest.id
            isEditing = batch.isBlank
        }
        flush()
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
        isEditing = self.batch.isBlank
    }

}
