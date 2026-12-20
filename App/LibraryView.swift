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
            sidebar.navigationSplitViewColumnWidth(min: 225, ideal: 260)
        } detail: {
            if journal.hasOpenRecipe {
                Editor(journal: journal, batch: $journal.batch).id(journal.batch.id)
                    .toolbar {
                        ToolbarItemGroup(placement: .primaryAction) {
                            Button("Favorite", systemImage: journal.recipe.favorite ? "heart.fill" : "heart")
                            {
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
                            Button("History", systemImage: "clock.arrow.circlepath") {
                                journal.panel = .history
                            }
                            .help("View changes and tastings over time")
                            Menu("More", systemImage: "ellipsis.circle") {
                                Button("Scale", systemImage: "scalemass") { journal.panel = .scale }.help(
                                    "Preview a different yield or multiplier")
                                Divider()
                                Button(journal.recipe.archived ? "Unarchive Recipe" : "Archive Recipe") {
                                    journal.snapshot()
                                    journal.recipe.archived.toggle()
                                    journal.flush()
                                }.help(
                                    journal.recipe.archived
                                        ? "Return this recipe to the library"
                                        : "Move this recipe to the archive")
                                Divider()
                                deleteButton(journal.batch)
                                Button("Delete Recipe…", role: .destructive) { journal.confirmDelete = true }
                                    .help(
                                        "Review before deleting this recipe and its batches")
                            }.help("Scale, archive or delete").menuIndicator(.hidden)
                        }
                        ToolbarItem(placement: .primaryAction) {
                            // Keep the label stable to avoid rebuilding the AppKit toolbar.
                            Toggle(isOn: $journal.isEditing) {
                                Label("Edit", systemImage: "pencil").labelStyle(.titleAndIcon)
                                    .fontWeight(.semibold).padding(.horizontal, 12).padding(.vertical, 5)
                                    .foregroundStyle(journal.isEditing ? colors.herb : colors.paper)
                                    .background(
                                        journal.isEditing ? colors.selection : colors.herb, in: Capsule())
                            }.toggleStyle(.button).buttonStyle(.plain)
                                .help(
                                    "Edit ingredients and method (⌘E). Turn off to read, cook and take notes."
                                )
                        }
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
        .background(colors.tray.ignoresSafeArea())
        .containerBackground(colors.tray, for: .window)
        .toolbarBackgroundVisibility(.hidden, for: .windowToolbar)
        .tint(colors.herb)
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

    @Environment(\.colorScheme) private var scheme
    @State private var collapsed = false
    @State private var showingAll = false
    private var colors: CookbookColors { CookbookColors(dark: scheme == .dark) }

    private var sidebar: some View {
        VStack(spacing: 12) {
            HStack(spacing: 12) {
                Text(journal.filter == .archive ? "Archive" : "Recipes")
                    .font(.system(size: 23, weight: .semibold, design: .serif))
                Spacer()
                Button {
                    journal.filter = journal.filter == .favorites ? .all : .favorites
                } label: {
                    Label("Favorites", systemImage: journal.filter == .favorites ? "heart.fill" : "heart")
                        .foregroundStyle(journal.filter == .favorites ? colors.paprika : Color.secondary)
                }.help(journal.filter == .favorites ? "Show all recipes" : "Show favorites")
                Button("New Recipe", systemImage: "plus") { journal.open(nil) }
                    .disabled(journal.library == nil).help("Start a new recipe (⌘N)")
            }.labelStyle(.iconOnly).font(.title3).padding(.horizontal, 5)
            HStack {
                Image(systemName: "magnifyingglass").foregroundStyle(.secondary)
                TextField("Search library", text: $journal.search)
                    .help("Find recipes, ingredients and tags").focused($searching).textFieldStyle(.plain)
                if !journal.search.isEmpty {
                    Button("Clear search", systemImage: "xmark.circle.fill") { journal.search = "" }
                        .labelStyle(.iconOnly).foregroundStyle(.secondary)
                }
            }.padding(8).background(colors.paper, in: RoundedRectangle(cornerRadius: 8))
            ScrollView {
                LazyVStack(spacing: 3) {
                    ForEach(journal.filtered, id: \.key) { record in
                        recipeRow(record)
                    }
                }
            }
            Divider()
            VStack(alignment: .leading, spacing: 14) {
                Button("Ingredient Notes", systemImage: "carrot") {
                    journal.noteFor = nil
                    journal.panel = .ingredients
                }.help("Notes about ingredients: brands to use or avoid (⇧⌘I)").disabled(
                    journal.library == nil)
                Button {
                    journal.filter = journal.filter == .archive ? .all : .archive
                } label: {
                    Label(
                        journal.filter == .archive ? "All Recipes" : "Archive",
                        systemImage: journal.filter == .archive ? "books.vertical" : "archivebox")
                }
            }.frame(maxWidth: .infinity, alignment: .leading).padding(6).foregroundStyle(colors.herb)
        }.buttonStyle(.plain).padding(12).background(colors.tray)
            .onChange(of: journal.recipe.id) {
                collapsed = false
                showingAll = false
            }
            .onChange(of: journal.selected) { collapsed = false }
    }

    private func recipeRow(_ record: Record) -> some View {
        let current = journal.hasOpenRecipe && journal.recipe.id == record.key
        let expanded = current && !collapsed
        return VStack(spacing: 0) {
            HStack(spacing: 2) {
                Button {
                    if current { collapsed.toggle() } else { journal.open(record) }
                } label: {
                    HStack {
                        Image(systemName: expanded ? "chevron.down" : "chevron.right")
                            .font(.caption.bold()).foregroundStyle(colors.herb).frame(width: 12)
                        VStack(alignment: .leading, spacing: 3) {
                            Text(record.name.isEmpty ? "Untitled recipe" : record.name)
                                .font(.system(size: 16, weight: .semibold, design: .serif)).lineLimit(2)
                                .foregroundStyle(current ? colors.herb : Color.primary)
                            Text(
                                "\(record.count) \(record.count == 1 ? "batch" : "batches") · \(record.last.formatted(date: .abbreviated, time: .omitted))"
                            )
                            .font(.caption).foregroundStyle(.secondary)
                        }
                        Spacer(minLength: 0)
                        if record.favorite { Image(systemName: "heart.fill").foregroundStyle(colors.paprika) }
                    }.padding(.vertical, 8).padding(.horizontal, 4).contentShape(Rectangle())
                }.buttonStyle(.plain).accessibilityValue(expanded ? "Expanded" : "Collapsed")
                    .contextMenu {
                        Button("Rename Recipe") {
                            if !current { journal.open(record) }
                            if journal.recipe.id == record.key { journal.renaming = .recipe }
                        }
                    }
                if expanded {
                    Button("New Batch", systemImage: "plus") { journal.duplicate(journal.batch) }
                        .labelStyle(.iconOnly).foregroundStyle(colors.herb).padding(5)
                        .help("Copy batch #\(journal.batch.number) into a new batch (⇧⌘N)")
                }
            }
            if expanded { batchList }
        }
    }

    private var batchList: some View {
        let batches = journal.sidebarBatches(showingAll: showingAll)
        return VStack(spacing: 3) {
            ForEach(batches) { batch in
                batchRow(batch)
            }
            if journal.recipe.batches.count > journal.sidebarBatches(showingAll: false).count {
                Button(showingAll ? "Show fewer" : "Show all \(journal.recipe.batches.count) batches") {
                    showingAll.toggle()
                }.padding(.vertical, 5)
            }
        }.font(.callout.weight(.medium)).foregroundStyle(colors.herb).buttonStyle(.plain)
            .padding(.leading, 17).padding(.bottom, 6)
    }

    private func batchRow(_ batch: Batch) -> some View {
        let selected = journal.selected == batch.id
        return Button {
            if !selected {
                journal.recase()
                journal.selected = batch.id
                journal.isEditing = journal.batch.isBlank
            }
        } label: {
            VStack(alignment: .leading, spacing: 3) {
                HStack {
                    Text(batch.title.isEmpty ? "Batch #\(batch.number)" : "#\(batch.number)  \(batch.title)")
                        .fontWeight(.semibold).lineLimit(2)
                    Spacer(minLength: 2)
                    Text(batch.date.formatted(date: .numeric, time: .omitted)).font(.caption).foregroundStyle(
                        Color.primary.opacity(0.72))
                }
                if let base = journal.recipe.base(of: batch) {
                    let summary = Comparison.summary(from: base, to: batch)
                    if !summary.isEmpty {
                        Text(summary).font(.caption).foregroundStyle(Color.primary.opacity(0.72)).lineLimit(2)
                            .help(
                                "Changed since #\(base.number)")
                    }
                }
            }.padding(7).foregroundStyle(selected ? colors.herb : Color.primary)
                .background(selected ? colors.selection : Color.clear, in: RoundedRectangle(cornerRadius: 7))
                .contentShape(Rectangle())
        }.accessibilityAddTraits(selected ? .isSelected : [])
            .contextMenu {
                Button("Rename Batch") {
                    journal.recase()
                    journal.selected = batch.id
                    journal.renaming = .batch
                }
                Button("New Batch from This") { journal.duplicate(batch) }
                Divider()
                deleteButton(batch)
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
