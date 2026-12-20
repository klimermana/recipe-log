import AppKit
import SwiftUI

#if SWIFT_PACKAGE
    import RecipeCore
#endif

struct NameField: View {
    @Binding var name: String
    let recent: () -> [String]
    let commit: (String) -> Void
    @FocusState private var focused: Bool
    @State private var suggestions = [String]()

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            TextField(
                "Ingredient",
                text: Binding(
                    get: { name },
                    set: { input in
                        name = input
                        suggestions = Catalog.shared.matches(input, recent: recent()).filter { $0 != input }
                    }), axis: .vertical
            )
            .textFieldStyle(.plain).font(.body.weight(.medium)).lineLimit(1...)
            .padding(.vertical, 4)
            .autocorrectionDisabled()
            .focused($focused).accessibilityIdentifier("ingredientName")
            .onChange(of: focused) { _, editing in
                if !editing {
                    suggestions = []
                    commit(name)
                }
            }
            .onSubmit {
                suggestions = []
                commit(name)
            }

            if focused {
                SuggestionList(
                    items: suggestions, id: \.self, label: { $0 },
                    choose: { match in
                        name = match
                        suggestions = []
                        commit(match)
                    }, dismiss: { suggestions = [] }
                )
                .id(name)
            }
        }
    }
}
