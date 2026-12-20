import SwiftUI

#if SWIFT_PACKAGE
    import RecipeCore
#endif

struct LibraryView: View {
    @Bindable var journal: Journal
    @Environment(\.undoManager) var undo
    @State var columns: NavigationSplitViewVisibility = .all
    @State private var pendingDeletion: Batch?
    @FocusState var searching: Bool
    var body: some View {
        NavigationSplitView(columnVisibility: $columns) {
            VStack(spacing: 10) {
                TextField("Search library", text: $journal.search).help("Find recipes, ingredients and tags")
                    .focused($searching)
                    .textFieldStyle(
                        .roundedBorder
                    ).padding(.horizontal, 10)
                Picker("Show", selection: $journal.filter) {
                    ForEach(LibraryFilter.allCases, id: \.self) { Text($0.rawValue) }
                }.help("Filter recipes by favorites or archive").padding(.horizontal, 10)
                List(
                    selection: Binding<UUID?>(
                        get: { journal.hasOpenRecipe ? journal.recipe.id : nil },
                        set: { id in
                            if let record = journal.records.first(where: { $0.key == id }) {
                                journal.open(record)
                            }
                        })
                ) {
                    ForEach(journal.filtered, id: \.key) { record in
                        VStack(alignment: .leading, spacing: 4) {
                            HStack {
                                if record.favorite { Image(systemName: "heart.fill").foregroundStyle(.pink) }
                                Text(record.name.isEmpty ? "Untitled recipe" : record.name).font(
                                    .system(size: 16, weight: .semibold, design: .serif)
                                ).lineLimit(2)
                            }
                            Text(
                                "\(record.count) \(record.count==1 ? "batch" : "batches") · \(record.last.formatted(date:.abbreviated,time:.omitted))"
                            ).font(.caption).foregroundStyle(.secondary)
                        }.padding(.vertical, 5).tag(record.key)
                            .contextMenu {
                                Button("Rename Recipe") {
                                    if journal.recipe.id != record.key { journal.open(record) }
                                    journal.renaming = .recipe
                                }.help("Edit this recipe's name")
                            }
                    }
                }
            }.navigationSplitViewColumnWidth(min: 190, ideal: 230)
                .toolbar {
                    ToolbarItemGroup {
                        Button("Ingredient Notes", systemImage: "carrot") {
                            journal.noteFor = nil
                            journal.panel = .ingredients
                        }.help("Notes about ingredients: brands to use or avoid (⇧⌘I)").disabled(
                            journal.library == nil)
                        Button("New Recipe", systemImage: "square.and.pencil") { journal.open(nil) }.help(
                            "Start a new recipe (⌘N)"
                        ).disabled(journal.library == nil)
                    }
                }
        } content: {
            if journal.hasOpenRecipe {
                VStack(spacing: 6) {
                    Button {
                        journal.duplicate(journal.batch)
                    } label: {
                        Label("New Batch", systemImage: "plus").frame(maxWidth: .infinity)
                    }
                    .controlSize(.large).padding(.horizontal, 10).padding(.top, 7)
                    .help("Copy batch #\(journal.batch.number) into a new batch (⇧⌘N)")
                    List(
                        selection: Binding(
                            get: { journal.selected },
                            set: { id in
                                if let id {
                                    journal.recase()
                                    journal.selected = id
                                    journal.isEditing = journal.batch.isBlank
                                }
                            })
                    ) {
                        ForEach(journal.recipe.batches.reversed()) { batch in
                            VStack(alignment: .leading, spacing: 5) {
                                Text(
                                    batch.title.isEmpty
                                        ? "Batch #\(batch.number)" : "#\(batch.number)  \(batch.title)"
                                ).fontWeight(.semibold).lineLimit(2)
                                Text(batch.date.formatted(date: .abbreviated, time: .omitted)).font(.callout)
                                    .foregroundStyle(.secondary)
                                if let base = journal.recipe.base(of: batch) {
                                    let summary = Comparison.summary(from: base, to: batch)
                                    if !summary.isEmpty {
                                        Text(summary).font(.caption).foregroundStyle(.secondary).lineLimit(2)
                                            .help("Changed since #\(base.number)")
                                    }
                                }
                            }.padding(.vertical, 6).tag(batch.id)
                                .contextMenu {
                                    Button("Rename Batch") {
                                        journal.recase()
                                        journal.selected = batch.id
                                        journal.renaming = .batch
                                    }.help("Edit this batch's title")
                                    Button("New Batch from This") { journal.duplicate(batch) }.help(
                                        "Copy this batch into a new batch")
                                    Divider()
                                    deleteButton(batch)
                                }
                        }
                    }
                }.navigationSplitViewColumnWidth(min: 150, ideal: 195)
            } else {
                Text("No selection").foregroundStyle(.secondary)
            }
        } detail: {
            if journal.hasOpenRecipe {
                Editor(journal: journal, batch: $journal.batch).id(journal.batch.id)
                    .toolbar {
                        Button("Favorite", systemImage: journal.recipe.favorite ? "heart.fill" : "heart") {
                            journal.snapshot()
                            journal.recipe.favorite.toggle()
                        }.help(journal.recipe.favorite ? "Remove from Favorites" : "Add to Favorites")
                        Button("Compare", systemImage: "rectangle.split.2x1") { journal.panel = .compare }
                            .help(
                                journal.recipe.batches.count < 2
                                    ? "Add a second batch to compare changes"
                                    : "Compare ingredients, steps and tasting notes (⇧⌘C)"
                            ).disabled(
                                journal.recipe.batches.count < 2)
                        Button("History", systemImage: "clock.arrow.circlepath") { journal.panel = .history }
                            .help("View changes and tastings over time")
                        Button("Scale", systemImage: "scalemass") { journal.panel = .scale }.help(
                            "Preview a different yield or multiplier")
                        // A fixed label: changing a toolbar item's label or image rebuilds the AppKit toolbar.
                        Toggle(isOn: $journal.isEditing) { Label("Edit", systemImage: "pencil") }
                            .toggleStyle(.button).help(
                                "Edit ingredients and method (⌘E). Turn off to read, cook and take notes.")
                        Menu("More", systemImage: "ellipsis.circle") {
                            Button(journal.recipe.archived ? "Unarchive Recipe" : "Archive Recipe") {
                                journal.snapshot()
                                journal.recipe.archived.toggle()
                                journal.flush()
                            }.help(
                                journal.recipe.archived
                                    ? "Return this recipe to the library" : "Move this recipe to the archive")
                            Divider()
                            deleteButton(journal.batch)
                            Button("Delete Recipe…", role: .destructive) { journal.confirmDelete = true }
                                .help(
                                    "Review before deleting this recipe and its batches")
                        }.help("Archive or delete this recipe, or delete this batch")
                    }
            } else {
                ContentUnavailableView {
                    VStack(spacing: 14) {
                        ChiliMark().frame(width: 116, height: 84)
                        Text("Your recipe notebook").font(.system(size: 30, weight: .bold, design: .serif))
                    }
                } description: {
                    Text("Record your first batch, then refine it one cook at a time.")
                } actions: {
                    TimerButton()
                    Button("New Recipe") { journal.open(nil) }.help("Start a new recipe (⌘N)").buttonStyle(
                        .borderedProminent
                    ).disabled(
                        journal.library == nil)
                }
            }
        }
        .safeAreaInset(edge: .bottom, spacing: 0) { TimerStrip(journal: journal) }
        .onAppear { journal.undo = undo }
        .background {
            Button("Find") {
                columns = .all
                searching = true
            }.help("Search recipes, ingredients and tags").keyboardShortcut("f").hidden()
        }
        .alert(
            "Recipe Log",
            isPresented: Binding(get: { journal.error != nil }, set: { _ in journal.error = nil })
        ) {
            Button("OK") { journal.error = nil }.help("Dismiss this message")
        } message: {
            Text(journal.error ?? "")
        }
        .alert("Delete this recipe and all its batches?", isPresented: $journal.confirmDelete) {
            Button("Cancel", role: .cancel) {}.help("Keep the recipe")
            Button("Delete", role: .destructive) { journal.delete() }.help(
                "Delete this recipe and its batches")
        }
        .alert(
            "Delete batch #\(pendingDeletion?.number ?? 0)?",
            isPresented: Binding(
                get: { pendingDeletion != nil }, set: { if !$0 { pendingDeletion = nil } }
            ), presenting: pendingDeletion
        ) { batch in
            Button("Cancel", role: .cancel) {}.help("Keep this batch")
            Button("Delete Batch", role: .destructive) { journal.deleteBatch(batch.id) }.help(
                "Delete this batch and its notes")
        } message: { batch in
            Text(deletionMessage(batch))
        }
        .sheet(item: $journal.panel) { panel in
            switch panel {
            case .scale: ScaleView(journal: journal)
            case .compare: CompareView(journal: journal)
            case .history: HistorySheet(journal: journal)
            case .ingredients: IngredientNotesPanel(journal: journal)
            }
        }
    }

    private func deleteButton(_ batch: Batch) -> some View {
        Button("Delete Batch…", role: .destructive) { pendingDeletion = batch }
            .help("Review before deleting batch #\(batch.number)")
    }
    private func deletionMessage(_ batch: Batch) -> String {
        let name = journal.recipe.name.isEmpty ? "Untitled recipe" : journal.recipe.name
        let message =
            "This removes batch #\(batch.number) from \(name), including its ingredients, method, notes and tastings."
        if journal.recipe.batches.count == 1 {
            return message + " The recipe will remain with a new blank batch."
        }
        return message
    }
}
