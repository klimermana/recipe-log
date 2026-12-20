import SwiftUI

#if SWIFT_PACKAGE
    import RecipeCore
#endif

// Compare row values, not bindings to the entire editable batch. Commands resolve
// the current ingredient by identity so a reorder never redirects a pending edit.
/// The batch of another recipe this ingredient uses. Click to open it; in Edit mode, to choose another.
struct ComponentBadge: View {
    let journal: Journal
    let id: Int
    let link: ComponentLink
    let editable: Bool

    private var label: String {
        guard journal.components.names[link.recipe] != nil else { return "⚠ recipe removed" }
        if link.batch != nil && !journal.components.contains(link) { return "⚠ batch removed" }
        return link.number.map { "↗ #\($0)" } ?? "↗ no batch"
    }

    var body: some View {
        let name = journal.components.names[link.recipe]
        if editable {
            Menu(label) {
                if let name {
                    Button("Open \(name)") { journal.open(link) }.disabled(!journal.components.contains(link))
                        .help("Go to the batch used here")
                    Divider()
                    ForEach((journal.components.batches[link.recipe] ?? []).reversed()) { ref in
                        Toggle(
                            "#\(ref.number) · " + ref.date.formatted(date: .abbreviated, time: .omitted),
                            isOn: Binding(
                                get: { link.batch == ref.id }, set: { _ in journal.relink(id, to: ref) })
                        )
                    }
                    Divider()
                }
                Button("Unlink Recipe") { journal.relink(id, to: nil) }.help(
                    "Keep the ingredient but stop linking it to a recipe")
            }.menuStyle(.borderlessButton).fixedSize().help(
                name.map { "Batch of \($0) used here. Click to open or choose another batch." }
                    ?? "The linked recipe was deleted")
        } else {
            Button(label) { journal.open(link) }.buttonStyle(.link).disabled(
                !journal.components.contains(link)
            ).help(
                name.map { "Open the \($0) batch used here" } ?? "The linked recipe was deleted")
        }
    }
}

struct IngredientRow: View, Equatable {
    let journal: Journal
    let batchID: UUID
    let item: Ingredient
    let amountFocus: FocusState<Int?>.Binding
    let sectionID: Int
    let add: () -> Void

    nonisolated static func == (lhs: Self, rhs: Self) -> Bool {
        lhs.sectionID == rhs.sectionID && lhs.batchID == rhs.batchID && lhs.item == rhs.item
            && lhs.journal === rhs.journal
    }

    private func field(_ path: WritableKeyPath<Ingredient, String>) -> Binding<String> {
        Binding(
            get: { item[keyPath: path] },
            set: { value in
                journal.updateIngredient(item.id, in: batchID, field: path, value: value)
            })
    }

    var body: some View {
        HStack(alignment: .top, spacing: 5) {
            TextField("Qty", text: field(\.amount)).monospacedDigit()
                .multilineTextAlignment(.trailing).textFieldStyle(.plain)
                .padding(.vertical, 4).frame(width: 50)
                .focused(amountFocus, equals: item.id).accessibilityLabel("Quantity")
                .onSubmit(add)
            UnitPicker(value: field(\.unit)).padding(.top, 2)
            NameField(name: field(\.name), recent: { journal.recent }, commit: journal.rememberIngredient)
                .frame(minWidth: 100, maxWidth: .infinity, alignment: .leading)
            if let link = item.component {
                ComponentBadge(journal: journal, id: item.id, link: link, editable: true).padding(.top, 3)
            }
            TextField("Prep", text: field(\.prep)).textFieldStyle(.plain).autocorrectionDisabled()
                .foregroundStyle(.secondary).padding(.vertical, 4)
                .containerRelativeFrame(.horizontal) { width, _ in min(175, width * 0.225) }
                .onSubmit {
                    journal.recase()
                    add()
                }
        }
    }
}
