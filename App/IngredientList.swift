import SwiftUI

#if SWIFT_PACKAGE
    import RecipeCore
#endif

struct RowSelection {
    var ids: Set<Int> = []
    var anchor: Int?

    mutating func click(_ id: Int, order: [Int], command: Bool, shift: Bool) {
        if shift, let anchor, let a = order.firstIndex(of: anchor), let b = order.firstIndex(of: id) {
            let range = Set(order[min(a, b)...max(a, b)])
            ids = command ? ids.union(range) : range
        } else {
            if command {
                if !ids.insert(id).inserted { ids.remove(id) }
            } else {
                ids = [id]
            }
            anchor = id
        }
    }
    func dragged(_ id: Int) -> Set<Int> { ids.contains(id) ? ids : [id] }
}

struct IngredientList: View {
    let journal: Journal
    @Binding var batch: Batch
    let scroll: ScrollViewProxy
    @GestureState private var drag: ListDrag?
    @State private var frames: [IngredientZone: CGRect] = [:]
    @State private var selection = RowSelection()
    @State private var pendingRemoval: Set<Int> = []
    @FocusState private var amountFocus: Int?
    @FocusState private var titleFocus: Int?

    private func change(_ edit: (inout IngredientLayout) -> Void) {
        var layout = batch.layout
        let old = layout
        edit(&layout)
        guard layout != old else { return }
        journal.snapshot()
        batch.layout = layout
    }

    private func addRow(_ section: Int) {
        journal.snapshot()
        let id = journal.recipe.nextReferenceID
        journal.recipe.nextReferenceID += 1
        batch.layout.add(Ingredient(id), to: section)
        selection = RowSelection()
        amountFocus = id
    }

    private func createGroup(including ids: Set<Int> = []) {
        var layout = batch.layout
        let id = layout.addGroup("Group \(layout.sections.count)", including: ids)
        journal.snapshot()
        batch.layout = layout
        selection = RowSelection()
        titleFocus = id
    }

    private var target: IngredientZone? {
        drag.flatMap { IngredientZone.target(for: $0, frames: frames) }
    }

    private func dragging(_ source: IngredientDrag) -> some Gesture {
        DragGesture(minimumDistance: 4, coordinateSpace: .named("ingredient-list"))
            .updating($drag) { value, state, _ in
                state = ListDrag(source: source, location: value.location)
            }
            .onEnded { value in
                let final = ListDrag(source: source, location: value.location)
                guard let zone = IngredientZone.target(for: final, frames: frames) else { return }
                change { zone.apply(source, to: &$0) }
                if case .rows(let ids) = source {
                    selection.ids = ids
                    selection.anchor = batch.ingredients.first { ids.contains($0.id) }?.id
                }
            }
    }

    @ViewBuilder private func dragOverlay(_ drag: ListDrag) -> some View {
        if let target, let rect = frames[target] {
            Capsule().fill(Color.accentColor).frame(width: rect.width, height: 3).offset(
                x: rect.minX, y: rect.minY)
        }
        Group {
            switch drag.source {
            case .rows(let ids):
                preview(
                    batch.ingredients.filter { ids.contains($0.id) },
                    title: ids.count > 1 ? "\(ids.count) ingredients" : nil)
            case .group(let id):
                if let section = batch.layout.sections.first(where: { $0.id == id }) {
                    preview(section.rows, title: section.label)
                }
            }
        }.fixedSize().shadow(radius: 6).offset(
            x: max(0, min(40, drag.location.x + 12)), y: drag.location.y + 12)
    }

    var body: some View {
        let sections = batch.layout.sections
        let order = batch.ingredients.map(\.id)
        let selected = selection.ids.intersection(order)
        let choices = journal.componentChoices
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                if !selected.isEmpty {
                    Button("Move selected up", systemImage: "arrow.up") {
                        change { $0.nudge(selected, up: true) }
                    }.keyboardShortcut(.upArrow, modifiers: [.command, .option]).labelStyle(.iconOnly)
                    Button("Move selected down", systemImage: "arrow.down") {
                        change { $0.nudge(selected, up: false) }
                    }.keyboardShortcut(.downArrow, modifiers: [.command, .option]).labelStyle(.iconOnly)
                }
                Button("Add Group", systemImage: "folder.badge.plus") { createGroup() }.help(
                    "Create an empty group and name it")
                Spacer()
                if !selected.isEmpty {
                    Text("\(selected.count) selected").foregroundStyle(.secondary)
                    Menu("Move to") {
                        Button("New Group…") { createGroup(including: selected) }.help(
                            "Create a group containing the selected ingredients")
                        Divider()
                        ForEach(sections) { section in
                            Button(section.label) { change { $0.move(selected, to: section.id) } }.help(
                                "Move the selection to \(section.label)")
                        }
                    }.help("Move selected ingredients to a new or existing group").fixedSize()
                    Button("Remove selected", systemImage: "trash") { pendingRemoval = selected }.help(
                        "Remove selected ingredients after confirmation"
                    )
                    .labelStyle(.iconOnly)
                    Button("Clear selection", systemImage: "xmark.circle") { selection = RowSelection() }
                        .help("Deselect all ingredients")
                        .labelStyle(.iconOnly)
                } else {
                    Text("⌘-click to select · ⇧-click for a range").font(.caption).foregroundStyle(
                        .secondary)
                }
            }.controlSize(.small)
            ForEach(sections) { section in
                VStack(alignment: .leading, spacing: 0) {
                    if sections.count > 1 {
                        header(section, sections: sections).ingredientZone(.header(section.id))
                    }
                    ForEach(section.rows) { item in
                        row(item, in: section, order: order, choices: choices).ingredientZone(
                            .row(section.id, item.id))
                    }
                    Button("Add Ingredient", systemImage: "plus") { addRow(section.id) }.help(
                        "Add an ingredient here or drop rows here to append"
                    )
                    .accessibilityIdentifier("addIngredient").buttonStyle(.link).padding(.vertical, 9).frame(
                        maxWidth: .infinity, alignment: .leading
                    )
                    .ingredientZone(.append(section.id))
                }
            }
            if sections.count > 2 {
                Text("Drop group here to move to end").font(.caption).foregroundStyle(.secondary)
                    .padding(6).frame(maxWidth: .infinity)
                    .ingredientZone(.end)
            }
        }
        .coordinateSpace(name: "ingredient-list")
        .onPreferenceChange(IngredientFrames.self) { frames = $0 }
        .overlay(alignment: .topLeading) {
            if let drag { ZStack(alignment: .topLeading) { dragOverlay(drag) }.allowsHitTesting(false) }
        }
        .onChange(of: target) { _, zone in
            if let zone { scroll.scrollTo(zone.scrollID) }
        }
        .onChange(of: order) { _, ids in selection.ids.formIntersection(ids) }
        .onChange(of: titleFocus) { _, id in
            if let id { scroll.scrollTo("section-\(id)") } else { journal.recase() }
        }
        .onChange(of: amountFocus) { _, id in if let id { scroll.scrollTo("ingredient-\(id)") } }
        .alert(
            pendingRemoval.count == 1 ? "Remove ingredient?" : "Remove \(pendingRemoval.count) ingredients?",
            isPresented: Binding(get: { !pendingRemoval.isEmpty }, set: { if !$0 { pendingRemoval = [] } }),
            presenting: pendingRemoval
        ) { ids in
            Button("Cancel", role: .cancel) {}.help("Keep these ingredients")
            Button("Remove", role: .destructive) {
                let index = order.firstIndex(where: ids.contains) ?? 0
                change { $0.remove(ids) }
                let remaining = batch.ingredients
                amountFocus = remaining.isEmpty ? nil : remaining[min(index, remaining.count - 1)].id
                selection = RowSelection()
            }.help("Remove these ingredients from this batch")
        } message: { _ in
            Text("Steps linked to removed ingredients will show a missing ingredient warning.")
        }
    }

    private func header(_ section: IngredientSection, sections: [IngredientSection]) -> some View {
        HStack {
            if section.id == 0 {
                Text("Ungrouped").foregroundStyle(.secondary)
            } else {
                Image(systemName: "line.3.horizontal").padding(6).contentShape(Rectangle())
                    .help("Drag to move this group and all its ingredients")
                    .gesture(dragging(.group(section.id)))
                TextField(
                    "Group name",
                    text: Binding(get: { section.title }, set: { batch.layout.rename(section.id, to: $0) })
                )
                .textFieldStyle(.plain).focused($titleFocus, equals: section.id)
                .onSubmit { journal.recase() }
            }
            Spacer()
            Button("Select group") {
                selection = RowSelection(ids: Set(section.rows.map(\.id)), anchor: section.rows.first?.id)
            }.help("Select all ingredients in \(section.label)")
                .buttonStyle(.link).font(.caption).disabled(section.rows.isEmpty)
            if section.id != 0, let index = sections.firstIndex(where: { $0.id == section.id }) {
                Menu {
                    Button("Rename") { titleFocus = section.id }.help("Edit this group’s name")
                    Button("Move Group Up") {
                        guard index > 1 else { return }
                        change { $0.moveGroup(section.id, before: sections[index - 1].id) }
                    }.help("Move this section up with all its rows").disabled(index <= 1)
                    Button("Move Group Down") {
                        let target = index + 2 < sections.count ? sections[index + 2].id : nil
                        change { $0.moveGroup(section.id, before: target) }
                    }.help("Move this section down with all its rows").disabled(index == sections.count - 1)
                    Button("Remove Header and Ungroup Ingredients") { change { $0.removeGroup(section.id) } }
                        .help("Keep the ingredients and move them to Ungrouped")
                } label: {
                    Image(systemName: "ellipsis.circle")
                }.help("Rename, move or remove this group").menuStyle(.borderlessButton).fixedSize()
            }
        }.font(.headline).padding(7).background(.quaternary, in: RoundedRectangle(cornerRadius: 7))

    }

    private func row(
        _ item: Ingredient, in section: IngredientSection, order: [Int], choices: [(id: UUID, name: String)]
    ) -> some View {
        let selected = selection.ids.contains(item.id)
        let ids = selection.dragged(item.id)
        return HStack(alignment: .top, spacing: 5) {
            Image(systemName: selected ? "checkmark.circle.fill" : "circle")
                .foregroundStyle(selected ? Color.accentColor : Color.secondary)
                .frame(width: 18, height: 24).accessibilityLabel("Select " + item.name).help(
                    selected ? "Deselect this ingredient" : "Add this ingredient to the selection")
            Image(systemName: "line.3.horizontal").foregroundStyle(.secondary).frame(width: 22, height: 24)
                .contentShape(Rectangle()).help("Drag to reorder or move the selection to another group")
                .gesture(dragging(.rows(ids)))
            IngredientRow(
                journal: journal, batchID: batch.id, item: item, amountFocus: $amountFocus,
                sectionID: section.id, add: { addRow(section.id) }
            ).equatable()
            Menu {
                Button("Move Up") { change { $0.nudge(ids, up: true) } }.help("Move up within the group")
                Button("Move Down") { change { $0.nudge(ids, up: false) } }.help("Move down within the group")
                Divider()
                Button("Ingredient Notes…") { journal.showNote(item.name) }.help(
                    "Brands to use or avoid and other notes about this ingredient"
                ).disabled(item.name.trimmingCharacters(in: .whitespaces).isEmpty)
                Menu("Link to Recipe") {
                    ForEach(choices, id: \.id) { choice in
                        Button(choice.name.isEmpty ? "Untitled recipe" : choice.name) {
                            journal.link(item.id, to: choice.id)
                        }.help("Use the newest batch of this recipe as the ingredient")
                    }
                }.help("Make this ingredient another recipe you make separately")
                    .disabled(choices.isEmpty)
                if item.component != nil {
                    Button("Unlink Recipe") { journal.relink(item.id, to: nil) }.help(
                        "Keep the ingredient but stop linking it to a recipe")
                }
                Divider()
                Button(
                    ids.count > 1 ? "Remove \(ids.count) Ingredients" : "Remove Ingredient",
                    role: .destructive
                ) { pendingRemoval = ids }.help("Review before removing ingredients")
            } label: {
                Image(systemName: "ellipsis")
            }.help("Move or remove ingredients").menuStyle(.borderlessButton).fixedSize()
        }
        .padding(.horizontal, 5).padding(.vertical, 6)
        .background(
            selected ? Color.accentColor.opacity(0.15) : Color.clear, in: RoundedRectangle(cornerRadius: 5)
        )
        .overlay(alignment: .bottom) { Divider().opacity(0.55) }
        .contentShape(Rectangle())
        .accessibilityAddTraits(selected ? .isSelected : [])
        .simultaneousGesture(
            SpatialTapGesture().onEnded { tap in
                let flags = NSEvent.modifierFlags
                let shift = flags.contains(.shift)
                let toggle = flags.contains(.command) || (!shift && tap.location.x < 26)
                selection.click(item.id, order: order, command: toggle, shift: shift)
            }
        )
        .focusable()
        .onKeyPress(.space) {
            selection.click(item.id, order: order, command: true, shift: false)
            return .handled
        }
        .accessibilityAction(named: "Move up") { change { $0.nudge(ids, up: true) } }
        .accessibilityAction(named: "Move down") { change { $0.nudge(ids, up: false) } }
        .accessibilityAction(named: "Toggle selection") {
            selection.click(item.id, order: order, command: true, shift: false)
        }

    }

    private func preview(_ rows: [Ingredient], title: String?) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            if let title { Text(title).font(.headline) }
            ForEach(rows.prefix(5)) { item in
                HStack {
                    Text(item.amount + " " + item.unit).monospacedDigit().foregroundStyle(.secondary)
                    Text(item.name.isEmpty ? "Ingredient" : item.name).bold()
                    Text(item.prep).foregroundStyle(.secondary)
                }.lineLimit(1)
            }
            if rows.count > 5 { Text("+ \(rows.count-5) more").foregroundStyle(.secondary) }
        }.padding(12).frame(maxWidth: 420, alignment: .leading).background(
            .regularMaterial, in: RoundedRectangle(cornerRadius: 9))
    }
}
