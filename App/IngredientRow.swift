import SwiftUI

#if SWIFT_PACKAGE
    import RecipeCore
#endif

// Compare row values, not bindings to the entire editable batch. Commands resolve
// the current ingredient by identity so a reorder never redirects a pending edit.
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
            TextField("Prep", text: field(\.prep)).textFieldStyle(.plain).autocorrectionDisabled()
                .foregroundStyle(.secondary).padding(.vertical, 4)
                .containerRelativeFrame(.horizontal) { width, _ in min(175, width * 0.225) }
                .onSubmit(add)
        }
    }
}
