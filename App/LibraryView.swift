import SwiftUI

#if SWIFT_PACKAGE
    import RecipeCore
#endif

struct LibraryView: View {
    @Bindable var j: Journal
    @Environment(\.undoManager) var undo
    @State var columns: NavigationSplitViewVisibility = .all
    @State private var pendingDeletion: Batch?
    @FocusState var searching: Bool
    var filtered: [Record] {
        j.records.filter { r in
            guard r.archived == (j.filter == "Archive"), j.filter != "Favorites" || r.favorite else {
                return false
            }
            return j.search.isEmpty || r.name.localizedCaseInsensitiveContains(j.search)
                || r.tags.localizedCaseInsensitiveContains(j.search)
                || r.names.contains { $0.localizedCaseInsensitiveContains(j.search) }
        }
    }
    var body: some View {
        NavigationSplitView(columnVisibility: $columns) {
            VStack(spacing: 10) {
                TextField("Find recipes or ingredients", text: $j.search).focused($searching).textFieldStyle(
                    .roundedBorder
                ).padding(.horizontal, 10)
                Picker("Show", selection: $j.filter) {
                    ForEach(["All", "Favorites", "Archive"], id: \.self) { Text($0) }
                }.help("Filter recipes by favorites or archive").padding(.horizontal, 10)
                List(
                    selection: Binding<UUID?>(
                        get: { j.active ? j.recipe.id : nil },
                        set: { id in if let r = j.records.first(where: { $0.key == id }) { j.open(r) } })
                ) {
                    ForEach(filtered, id: \.key) { r in
                        VStack(alignment: .leading, spacing: 4) {
                            HStack {
                                if r.favorite { Image(systemName: "heart.fill").foregroundStyle(.pink) }
                                Text(r.name.isEmpty ? "Untitled recipe" : r.name).font(
                                    .system(size: 16, weight: .semibold, design: .serif)
                                ).lineLimit(2)
                            }
                            Text(
                                "\(r.count) \(r.count==1 ? "batch" : "batches") · \(r.last.formatted(date:.abbreviated,time:.omitted))"
                            ).font(.caption).foregroundStyle(.secondary)
                        }.padding(.vertical, 5).tag(r.key)
                            .contextMenu {
                                Button("Rename Recipe") {
                                    if j.recipe.id != r.key { j.open(r) }
                                    j.renaming = .recipe
                                }.help("Edit this recipe's name")
                            }
                    }
                }
            }.navigationSplitViewColumnWidth(min: 190, ideal: 230)
                .toolbar {
                    ToolbarItemGroup {
                        Button("Ingredient Notes", systemImage: "carrot") {
                            j.noteFor = nil
                            j.panel = .ingredients
                        }.help("Notes about ingredients: brands to use or avoid (⇧⌘I)").disabled(
                            j.library == nil)
                        Button("New Recipe", systemImage: "square.and.pencil") { j.open(nil) }.help(
                            "Start a new recipe (⌘N)"
                        ).disabled(j.library == nil)
                    }
                }
        } content: {
            if j.active {
                List(
                    selection: Binding(
                        get: { j.selected },
                        set: { id in
                            if let id {
                                j.selected = id
                                j.edit = j.batch.isBlank
                            }
                        })
                ) {
                    Section("Batches") {
                        ForEach(j.recipe.batches.reversed()) { batch in
                            VStack(alignment: .leading, spacing: 5) {
                                Text(batch.label).fontWeight(.medium)
                                if let base = j.recipe.base(of: batch) {
                                    let summary = Comparison(base, batch, names: j.components.names).summary
                                    if !summary.isEmpty {
                                        Text(summary).font(.caption).foregroundStyle(.secondary).lineLimit(2)
                                            .help("Changed since #\(base.number)")
                                    }
                                }
                                if !batch.title.isEmpty {
                                    Text(batch.date, style: .date).font(.caption).foregroundStyle(.secondary)
                                }
                            }.padding(.vertical, 6).tag(batch.id)
                                .contextMenu {
                                    Button("Rename Batch") {
                                        j.selected = batch.id
                                        j.renaming = .batch
                                    }.help("Edit this batch's title")
                                    Button("New Batch from This") { j.duplicate(batch) }.help(
                                        "Copy this batch into a new batch")
                                    Divider()
                                    deleteButton(batch)
                                }
                        }
                    }
                }.navigationSplitViewColumnWidth(min: 150, ideal: 195)
                    .toolbar {
                        Button("New Batch", systemImage: "plus") { j.duplicate(j.batch) }.help(
                            "Start a new batch from the selected batch (⇧⌘N)")
                    }
            } else {
                Text("No selection").foregroundStyle(.secondary)
            }
        } detail: {
            if j.active {
                Editor(j: j, b: $j.batch).id(j.batch.id)
                    .toolbar {
                        Button("Favorite", systemImage: j.recipe.favorite ? "heart.fill" : "heart") {
                            j.snapshot()
                            j.recipe.favorite.toggle()
                        }.help(j.recipe.favorite ? "Remove from Favorites" : "Add to Favorites")
                        Button("Compare", systemImage: "rectangle.split.2x1") { j.panel = .compare }.help(
                            j.recipe.batches.count < 2
                                ? "Add a second batch to compare changes"
                                : "Compare ingredients, steps and tasting notes (⇧⌘C)"
                        ).disabled(
                            j.recipe.batches.count < 2)
                        Button("History", systemImage: "clock.arrow.circlepath") { j.panel = .history }
                            .help("View changes and tastings over time")
                        Button("Scale", systemImage: "scalemass") { j.panel = .scale }.help(
                            "Preview a different yield or multiplier")
                        // A fixed label: changing a toolbar item's label or image rebuilds the AppKit toolbar.
                        Toggle(isOn: $j.edit) { Label("Edit", systemImage: "pencil") }
                            .toggleStyle(.button).help(
                                "Edit ingredients and method (⌘E). Turn off to read, cook and take notes.")
                        Menu("More", systemImage: "ellipsis.circle") {
                            Button(j.recipe.archived ? "Unarchive Recipe" : "Archive Recipe") {
                                j.snapshot()
                                j.recipe.archived.toggle()
                                j.flush()
                            }.help(
                                j.recipe.archived
                                    ? "Return this recipe to the library" : "Move this recipe to the archive")
                            Divider()
                            deleteButton(j.batch)
                            Button("Delete Recipe…", role: .destructive) { j.confirmDelete = true }.help(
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
                    Button("New Recipe") { j.open(nil) }.help("Start a new recipe (⌘N)").buttonStyle(
                        .borderedProminent
                    ).disabled(
                        j.library == nil)
                }
            }
        }
        .onAppear { j.undo = undo }
        .background {
            Button("Find") {
                columns = .all
                searching = true
            }.help("Search recipes, ingredients and tags").keyboardShortcut("f").hidden()
        }
        .alert("Recipe Log", isPresented: Binding(get: { j.error != nil }, set: { _ in j.error = nil })) {
            Button("OK") { j.error = nil }.help("Dismiss this message")
        } message: {
            Text(j.error ?? "")
        }
        .alert("Delete this recipe and all its batches?", isPresented: $j.confirmDelete) {
            Button("Cancel", role: .cancel) {}.help("Keep the recipe")
            Button("Delete", role: .destructive) { j.delete() }.help("Delete this recipe and its batches")
        }
        .alert(
            "Delete batch #\(pendingDeletion?.number ?? 0)?",
            isPresented: Binding(
                get: { pendingDeletion != nil }, set: { if !$0 { pendingDeletion = nil } }
            ), presenting: pendingDeletion
        ) { batch in
            Button("Cancel", role: .cancel) {}.help("Keep this batch")
            Button("Delete Batch", role: .destructive) { j.deleteBatch(batch.id) }.help(
                "Delete this batch and its notes")
        } message: { batch in
            Text(deletionMessage(batch))
        }
        .sheet(item: $j.panel) { panel in
            switch panel {
            case .scale: ScaleView(j: j)
            case .compare: CompareView(j: j)
            case .history: HistorySheet(j: j)
            case .ingredients: IngredientNotesPanel(j: j)
            }
        }
    }

    private func deleteButton(_ batch: Batch) -> some View {
        Button("Delete Batch…", role: .destructive) { pendingDeletion = batch }
            .help("Review before deleting batch #\(batch.number)")
    }
    private func deletionMessage(_ batch: Batch) -> String {
        let name = j.recipe.name.isEmpty ? "Untitled recipe" : j.recipe.name
        let message =
            "This removes batch #\(batch.number) from \(name), including its ingredients, method, notes and tastings."
        if j.recipe.batches.count == 1 {
            return message + " The recipe will remain with a new blank batch."
        }
        return message
    }
}
