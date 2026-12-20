import AppKit
import SwiftUI

#if SWIFT_PACKAGE
    import RecipeCore
#endif

struct Editor: View {
    @Bindable var journal: Journal
    @Binding var batch: Batch
    enum Page: String, CaseIterable {
        case ingredients = "Ingredients"
        case method = "Method"
        case notes = "Notes"
    }
    var page: Page { journal.page }
    @State var stepFilter: String?
    @State var activeStep: UUID?
    @FocusState var naming: Bool
    @FocusState var titling: Bool
    @FocusState var tagging: Bool
    @Environment(\.colorScheme) var scheme
    var colors: CookbookColors { CookbookColors(dark: scheme == .dark) }
    /// Read mode has Recipe and Notes; Edit mode has Ingredients and Method. Notes are taken while reading.
    var shown: Page {
        if journal.isEditing { return page == .notes ? .ingredients : page }
        return page == .notes ? .notes : .ingredients
    }
    var body: some View {
        VStack(spacing: 0) {
            HStack(alignment: .bottom) {
                FolderTabs(
                    tabs: journal.isEditing
                        ? [
                            (Page.ingredients, Page.ingredients.rawValue),
                            (Page.method, Page.method.rawValue),
                        ]
                        : [(Page.ingredients, "Recipe"), (Page.notes, Page.notes.rawValue)],
                    selection: Binding(get: { shown }, set: { journal.page = $0 }), paper: colors.paper,
                    tray: colors.paper.opacity(0.6)
                ).help("Recipe and Notes while reading; Ingredients and Method while editing")
                Spacer(minLength: 4)
                // Keep the popover outside the split view toolbar. On macOS 15 it can
                // trigger repeated AppKit toolbar reconstruction during window layout.
                TimerButton().fixedSize().padding(.bottom, 6)
            }.padding(.horizontal, 20).padding(.top, 10).background(colors.tray)
            ScrollViewReader { scroll in
                ScrollView {
                    VStack(alignment: .leading, spacing: 18) {
                        header
                        plan
                        switch (journal.isEditing, shown) {
                        case (false, .notes): notes
                        case (false, _): recipe(scroll)
                        case (true, .method):
                            heading(Page.method.rawValue)
                            method(editing: true)
                        case (true, _):
                            heading(Page.ingredients.rawValue)
                            ingredients(scroll, editing: true)
                        }
                    }.padding(.horizontal, 24).padding(.vertical, 22).frame(
                        maxWidth: 1080, alignment: .leading
                    )
                    .frame(maxWidth: .infinity)
                }.id(shown)
            }.background(colors.paper)
        }
        .background(colors.tray)
        .tint(colors.paprika)
        .onAppear { if journal.recipe.name.isEmpty { naming = true } }
        .onChange(of: journal.renaming, initial: true) { _, request in
            switch request {
            case .recipe: naming = true
            case .batch: titling = true
            case nil: return
            }
            journal.renaming = nil
        }
        .onChange(of: journal.importedMethodID, initial: true) { _, id in
            if id == batch.id {
                journal.page = .method
                journal.importedMethodID = nil
            }
        }
    }
    // Read mode shows ingredients beside the method when there is room, so cooking needs no tab switch.
    func recipe(_ scroll: ScrollViewProxy) -> some View {
        CookingColumns(leftMinimum: CookingColumns.ingredientMinimum(batch.ingredients)) {
            VStack(alignment: .leading, spacing: 10) {
                heading("Ingredients")
                ingredients(scroll, editing: false)
            }.frame(maxWidth: .infinity, alignment: .leading)
            VStack(alignment: .leading, spacing: 14) {
                heading("Method")
                method(editing: false)
            }.frame(maxWidth: .infinity, alignment: .leading)
        }.textSelection(.enabled)
    }
}
