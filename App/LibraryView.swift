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
            guard r.archived == (j.filter == "Archive"), j.filter != "Favorites" || r.favorite,
                j.filter != "Drafts" || r.draft
            else { return false }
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
                    ForEach(["All", "Favorites", "Drafts", "Archive"], id: \.self) { Text($0) }
                }.help("Filter recipes by favorites, drafts or archive").padding(.horizontal, 10)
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
                            if let stars = r.rating {
                                Text(String(repeating: "★", count: stars)).foregroundStyle(.orange)
                            }
                        }.padding(.vertical, 5).tag(r.key)
                    }
                }
                Button("New Recipe", systemImage: "plus") { j.open(nil) }.help("Start a new recipe (⌘N)")
                    .disabled(j.library == nil).padding(
                        .bottom, 12)
            }.navigationSplitViewColumnWidth(min: 190, ideal: 230)
        } content: {
            if j.active {
                List(
                    selection: Binding(
                        get: { j.selected },
                        set: { id in
                            if let id {
                                j.selected = id
                                j.edit = !j.batch.complete
                            }
                        })
                ) {
                    Section("Batches") {
                        ForEach(j.recipe.batches.reversed()) { batch in
                            VStack(alignment: .leading, spacing: 5) {
                                Text(batch.label).fontWeight(.medium)
                                if !batch.title.isEmpty {
                                    Text(batch.date, style: .date).font(.caption).foregroundStyle(.secondary)
                                }
                                if !batch.complete {
                                    Label("In progress", systemImage: "pencil").font(.caption)
                                        .foregroundStyle(.secondary)
                                }
                                if j.recipe.preferred == batch.id {
                                    Label("Preferred", systemImage: "checkmark.seal.fill").foregroundStyle(
                                        .green)
                                }
                                if let stars = batch.rating {
                                    Text(String(repeating: "★", count: stars)).foregroundStyle(.orange)
                                }
                            }.padding(.vertical, 6).tag(batch.id)
                                .contextMenu {
                                    Button("Start from This Batch") { j.duplicate(batch) }.help(
                                        "Copy this batch into a new draft")
                                    Button("Make Preferred") {
                                        j.snapshot()
                                        j.recipe.preferred = batch.id
                                    }.help("Use this batch as the default for future batches").disabled(
                                        !batch.complete)
                                    Divider()
                                    deleteButton(batch)
                                }
                        }
                    }
                }.navigationSplitViewColumnWidth(min: 150, ideal: 195)
                    .safeAreaInset(edge: .bottom) {
                        Button("New Batch", systemImage: "plus") { j.duplicate() }.help(
                            "Start a new draft from the preferred batch (⇧⌘N)"
                        ).padding()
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
                        Button("Progress", systemImage: "chart.xyaxis.line") { j.panel = .progress }.help(
                            "View ratings and changes over time")
                        Button("Scale", systemImage: "scalemass") { j.panel = .scale }.help(
                            "Preview a different yield or multiplier")
                        Button(j.edit ? "Read" : "Edit", systemImage: j.edit ? "book" : "pencil") {
                            j.edit.toggle()
                        }.help(
                            j.edit
                                ? "Read mode — hide editing controls and show ingredient amounts"
                                : "Edit mode — change this recipe and batch")
                        Menu("More", systemImage: "ellipsis.circle") {
                            Button("Start from Selected Batch") { j.duplicate(j.batch) }.help(
                                "Start a draft from this specific batch (⌘D)")
                            Button("Make Preferred") {
                                j.snapshot()
                                j.recipe.preferred = j.batch.id
                            }.help("Use this batch as the default for future batches").disabled(
                                !j.batch.complete)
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
                        }.help("Duplicate a batch, set the preferred batch or manage this recipe")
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
            case .progress: ProgressViewSheet(j: j)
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
            return message + " The recipe will remain with a new blank draft."
        }
        if j.recipe.preferred == batch.id {
            if let replacement = j.recipe.batches.last(where: { $0.complete && $0.id != batch.id }) {
                return message + " Batch #\(replacement.number) will become preferred."
            }
            return message + " No batch will be marked preferred."
        }
        return message
    }
}
