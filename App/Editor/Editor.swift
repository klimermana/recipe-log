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
    @State var cookMode = false
    @State var checked = Set<Int>()
    @State var completedSteps = Set<UUID>()
    @State var preventSleep = false
    @State var activity: NSObjectProtocol?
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
    @State var destination: String?
    @ViewBuilder var healthMenu: some View {
        let issues = batch.issues(components: journal.components)
        if !issues.isEmpty {
            Menu {
                ForEach(Array(issues.enumerated()), id: \.offset) { _, issue in
                    Button(issue.message) {
                        journal.isEditing = true
                        switch issue.target {
                        case .ingredient(let id):
                            journal.page = .ingredients
                            destination = "ingredient-\(id)"
                        case .value(let id):
                            journal.page = .ingredients
                            destination = "value-\(id)"
                        case .step(let id):
                            journal.page = .method
                            activeStep = id
                            destination = id.uuidString
                        }
                    }
                }
            } label: {
                Label("\(issues.count)", systemImage: "exclamationmark.triangle")
            }
            .fixedSize().help("Review recipe issues and jump to an affected step or ingredient")
            .accessibilityLabel("Recipe checks, \(issues.count) issues")
        }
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
                    accent: colors.herb
                ).help("Recipe and Notes while reading; Ingredients and Method while editing")
                Spacer(minLength: 4)
                // Keep the popover outside the split view toolbar. On macOS 15 it can
                // trigger repeated AppKit toolbar reconstruction during window layout.
                HStack {
                    if !journal.isEditing && shown != .notes {
                        Toggle("Cook", systemImage: "frying.pan", isOn: $cookMode).toggleStyle(.button)
                            .accessibilityIdentifier("cookMode")
                            .help("Enlarge the recipe, check off ingredients and mark the current step")
                    }
                    healthMenu
                    TimerButton().fixedSize()
                }.buttonStyle(.bordered).controlSize(.regular).padding(.bottom, 7)
            }.padding(.horizontal, 20).padding(.top, 6).background(colors.tray)
            if cooking {
                cookingControls.frame(maxWidth: .infinity, alignment: .leading).padding(.horizontal, 20)
                    .padding(.vertical, 4).background(colors.paper)
            }
            ScrollViewReader { scroll in
                ScrollView {
                    VStack(alignment: .leading, spacing: 18) {
                        if journal.isEditing && batch.id != journal.recipe.latest.id {
                            HStack {
                                Label(
                                    "Editing earlier batch #\(batch.number)",
                                    systemImage: "clock.arrow.circlepath")
                                Spacer()
                                Button("Start New Batch From Here") { journal.duplicate(batch) }
                            }.padding(8).background(.quaternary, in: RoundedRectangle(cornerRadius: 8))
                        }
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
                    .task(id: destination) {
                        guard let destination else { return }
                        await Task.yield()
                        withAnimation { scroll.scrollTo(destination, anchor: .center) }
                        self.destination = nil
                    }
            }.background(colors.paper)
        }
        .background(colors.tray)
        .tint(colors.herb)
        .onAppear { if journal.recipe.name.isEmpty { naming = true } }
        .onChange(of: journal.timerStep, initial: true) { _, step in
            if let step {
                stepFilter = nil
                destination = step.uuidString
                journal.timerStep = nil
            }
        }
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
        CookingColumns(leftMinimum: CookingColumns.ingredientMinimum(batch.ingredients, cooking: cooking)) {
            VStack(alignment: .leading, spacing: 10) {
                heading("Ingredients")
                ingredients(scroll, editing: false)
            }.frame(maxWidth: .infinity, alignment: .leading)
            VStack(alignment: .leading, spacing: 14) {
                heading("Method")
                method(editing: false)
            }.frame(maxWidth: .infinity, alignment: .leading)
        }.font(cooking ? .system(size: 15) : .body).textSelection(.enabled)
    }
}
