import AppKit
import SwiftUI

#if SWIFT_PACKAGE
    import RecipeCore
#endif

struct Editor: View {
    @Bindable var j: Journal
    @Binding var b: Batch
    enum Page: String, CaseIterable {
        case ingredients = "Ingredients"
        case method = "Method"
        case notes = "Notes"
    }
    private var page: Page { j.page }
    @State private var stepFilter: String?
    @State private var activeStep: UUID?
    @FocusState private var naming: Bool
    @FocusState private var titling: Bool
    @FocusState private var tagging: Bool
    @Environment(\.colorScheme) private var scheme
    private var colors: CookbookColors { CookbookColors(dark: scheme == .dark) }
    /// Read mode has Recipe and Notes; Edit mode has Ingredients and Method. Notes are taken while reading.
    private var shown: Page {
        if j.edit { return page == .notes ? .ingredients : page }
        return page == .notes ? .notes : .ingredients
    }
    var body: some View {
        VStack(spacing: 0) {
            HStack(alignment: .bottom) {
                FolderTabs(
                    tabs: j.edit
                        ? [
                            (Page.ingredients, Page.ingredients.rawValue),
                            (Page.method, Page.method.rawValue),
                        ]
                        : [(Page.ingredients, "Recipe"), (Page.notes, Page.notes.rawValue)],
                    selection: Binding(get: { shown }, set: { j.page = $0 }), paper: colors.paper,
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
                        switch (j.edit, shown) {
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
        .onAppear { if j.recipe.name.isEmpty { naming = true } }
        .onChange(of: j.renaming, initial: true) { _, request in
            switch request {
            case .recipe: naming = true
            case .batch: titling = true
            case nil: return
            }
            j.renaming = nil
        }
        .onChange(of: j.importedMethodID, initial: true) { _, id in
            if id == b.id {
                j.page = .method
                j.importedMethodID = nil
            }
        }
    }
    // Read mode shows ingredients beside the method when there is room, so cooking needs no tab switch.
    func recipe(_ scroll: ScrollViewProxy) -> some View {
        CookingColumns(leftMinimum: CookingColumns.ingredientMinimum(b.ingredients)) {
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
    @ViewBuilder var notes: some View {
        bullets("Cooking notes", "What happened in the kitchen?", text: $b.notes)
        bullets("Try next time", "What would you change?", text: $b.next)
        heading("Tastings")
        tastings
        usedIn
    }
    @ViewBuilder var usedIn: some View {
        let uses = j.components.uses(of: j.recipe.id, batch: b.id)
        if !uses.isEmpty {
            heading("Used in")
            ForEach(uses) { use in
                Button(
                    (use.recipeName.isEmpty ? "Untitled recipe" : use.recipeName) + " #\(use.batch.number) · "
                        + use.batch.date.formatted(date: .abbreviated, time: .omitted)
                ) { j.open(recipe: use.recipe, batch: use.batch.id) }.buttonStyle(.link).help(
                    "Open the dish batch that used this batch, with its notes and tastings")
            }
        }
    }
    /// Shown on every page once filled, and always on Notes so it can be written while reading.
    @ViewBuilder var plan: some View {
        if shown == .notes || !(b.plan ?? "").isEmpty {
            VStack(alignment: .leading, spacing: 6) {
                Label(
                    "Changes for this batch"
                        + (j.recipe.base(of: b).map { " · from #\($0.number)" } ?? ""),
                    systemImage: "lightbulb"
                ).font(.headline).foregroundStyle(.secondary)
                BulletList(
                    text: Binding(get: { b.plan ?? "" }, set: { b.plan = $0.isEmpty ? nil : $0 }),
                    placeholder: "What are you changing this time, and why?", snapshot: j.snapshot)
            }.padding(12).frame(maxWidth: .infinity, alignment: .leading).background(
                .orange.opacity(0.1), in: RoundedRectangle(cornerRadius: 10))
        }
    }
    @ViewBuilder var tastings: some View {
        ForEach($b.tastings) { $t in
            VStack(alignment: .leading, spacing: 6) {
                HStack {
                    DatePicker("Tasted", selection: $t.date).help("Change the date and time of this tasting")
                        .labelsHidden()
                    Spacer()
                    Button("Remove tasting", systemImage: "minus.circle") {
                        let id = t.id
                        j.snapshot()
                        b.tastings.removeAll { $0.id == id }
                    }.help("Remove this tasting and its notes").labelStyle(.iconOnly).buttonStyle(.borderless)
                }
                BulletList(text: $t.notes, placeholder: "How did it taste?", snapshot: j.snapshot)
            }.padding().background(.quaternary.opacity(0.45), in: RoundedRectangle(cornerRadius: 12))
        }
        Button("Add Tasting", systemImage: "plus") {
            j.snapshot()
            b.tastings.append(Tasting())
        }.help("Record another dated tasting")
    }
    func heading(_ text: String) -> some View {
        HStack(spacing: 12) {
            Text(text).font(.system(size: 24, weight: .semibold, design: .serif))
            if text == "Ingredients" {
                Text("\(b.ingredients.filter{!$0.name.isEmpty}.count)").font(.callout.bold()).foregroundStyle(
                    colors.herb)
            }
            Rectangle().fill(colors.herb.opacity(0.28)).frame(height: 1)
        }.padding(.top, 10)
    }
    func bullets(_ label: String, _ placeholder: String, text: Binding<String>) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(label).font(.headline).foregroundStyle(.secondary)
            BulletList(text: text, placeholder: placeholder, snapshot: j.snapshot)
        }
    }
    @ViewBuilder var header: some View {
        HStack(spacing: 12) {
            VStack(alignment: .leading, spacing: 8) {
                Text("BATCH  \(b.number)")
                    .font(.caption.bold()).tracking(1.5).foregroundStyle(colors.paprika)
                // Names and titles can be changed in either mode.
                TextField("Recipe name", text: $j.recipe.name).textFieldStyle(.plain).focused($naming)
                    .font(.system(size: 36, weight: .bold, design: .serif))
                if j.edit || !j.recipe.tags.isEmpty || tagging {
                    TextField("Add tags, separated by commas", text: $j.recipe.tags).textFieldStyle(.plain)
                        .foregroundStyle(colors.herb).focused($tagging)
                }
            }.frame(maxWidth: .infinity, alignment: .leading)
            RecipePicture(j: j)
        }
        if j.edit {
            HStack(spacing: 8) {
                TextField("Give this batch a title", text: $b.title).font(.headline).textFieldStyle(.plain)
                    .focused($titling)
                DatePicker("Prepared", selection: $b.date, displayedComponents: .date).help(
                    "Change the date you made this batch"
                ).labelsHidden()
                    .controlSize(.small)
            }
            HStack(spacing: 6) {
                Text("Makes").foregroundStyle(.secondary)
                TextField("Qty", text: $b.yieldAmount).frame(width: 50).monospacedDigit()
                UnitPicker(value: $b.yieldUnit, yield: true)
            }
        } else {
            HStack {
                TextField("Add a batch title", text: $b.title).font(.headline).textFieldStyle(.plain)
                    .focused($titling).fixedSize()
                Text(b.date, style: .date)
                if !b.yieldAmount.isEmpty { Text("·  Makes \(b.yieldAmount) \(b.yieldUnit)") }
            }
        }
    }
    @ViewBuilder func ingredients(_ scroll: ScrollViewProxy, editing: Bool) -> some View {
        if editing {
            IngredientList(journal: j, batch: $b, scroll: scroll)
            trackedValues(editing: editing)
        } else {
            let sections = b.layout.sections
            ForEach(sections) { section in
                if section.id != 0 || (sections.count > 1 && !section.rows.isEmpty) {
                    Text(section.label).font(.headline).foregroundStyle(colors.herb)
                }
                ForEach(section.rows) { i in
                    HStack(alignment: .top, spacing: 8) {
                        Text(i.amount + " " + i.unit).monospacedDigit().bold().frame(
                            width: 78, alignment: .trailing
                        ).foregroundStyle(colors.paprika)
                        if i.prep.isEmpty {
                            Text(i.name).font(.headline)
                        } else {
                            Text(
                                "\(Text(i.name).font(.headline))\n\(Text(i.prep).foregroundStyle(.secondary))"
                            )
                        }
                        if let link = i.component {
                            ComponentBadge(journal: j, id: i.id, link: link, editable: false)
                        }
                        if !i.name.isEmpty { IngredientNoteButton(j: j, name: i.name) }
                    }
                }
            }
            trackedValues(editing: editing)
        }
    }
    func addValue(_ value: TrackedValue) -> TrackedValue {
        j.snapshot()
        var value = value
        value.id = j.recipe.nextKey
        j.recipe.nextKey += 1
        b.values.append(value)
        return value
    }
    func updateValue(_ value: TrackedValue) {
        guard let i = b.values.firstIndex(where: { $0.id == value.id }), b.values[i] != value else { return }
        j.snapshot()
        b.values[i] = value
    }
    @ViewBuilder func trackedValues(editing: Bool) -> some View {
        if editing || !b.values.isEmpty {
            heading("Tracked values")
        }
        if editing {
            if b.values.isEmpty {
                Text(
                    "Track a temperature, time or amount to compare it between batches. Or select one in a step and choose Track Value."
                )
                .foregroundStyle(.secondary)
            }
            ForEach($b.values) { $value in
                HStack {
                    TextField("Name", text: $value.name).textFieldStyle(.plain).font(.body.weight(.medium))
                    ValueFields(value: $value)
                    Button("Remove value", systemImage: "minus.circle") {
                        let id = value.id
                        j.snapshot()
                        b.values.removeAll { $0.id == id }
                    }.labelStyle(.iconOnly).buttonStyle(.borderless).help(
                        "Stop tracking this value. Steps that still use it show a warning.")
                }.controlSize(.small)
            }
            Button("Add Value", systemImage: "plus") {
                _ = addValue(TrackedValue(0, kind: .temperature, "", "°F"))
            }
            .help("Track another temperature, time or amount")
        } else {
            ForEach(b.values) { value in
                HStack(alignment: .firstTextBaseline) {
                    Text(value.label).monospacedDigit().bold().frame(width: 78, alignment: .trailing)
                        .foregroundStyle(colors.paprika)
                    Text(value.name).font(.headline)
                }
            }
        }
    }
    func moveStep(_ id: UUID, _ delta: Int) {
        guard let index = b.steps.firstIndex(where: { $0.id == id }), b.steps.indices.contains(index + delta)
        else { return }
        j.snapshot()
        b.steps.swapAt(index, index + delta)
    }
    /// Takes the mode explicitly so a page being replaced is not re-rendered in the new mode.
    @ViewBuilder func steps(editing: Bool, filter: String?, tagged: [UUID: [String]]) -> some View {
        ForEach(Array(b.steps.enumerated()), id: \.element.id) { index, step in
            let tags = tagged[step.id] ?? []
            if filter == nil || tags.contains(filter!) {
                HStack(alignment: .top, spacing: 10) {
                    Text("\(index + 1)").bold().frame(width: 25, height: 25).foregroundStyle(colors.paper)
                        .background(colors.herb, in: Circle())
                    VStack(alignment: .leading, spacing: 4) {
                        if !tags.isEmpty {
                            Text(tags.joined(separator: " · ")).font(.caption.weight(.medium))
                                .foregroundStyle(colors.herb).help("Ingredient groups used in this step")
                        }
                        if editing {
                            stepEditor(step)
                        } else {
                            TimedInstruction(
                                batchID: b.id, stepID: step.id, text: b.render(step.text),
                                recipe: j.recipe.name,
                                batch: b.number, step: index + 1)
                        }
                    }
                }
            }
        }
    }
    @ViewBuilder func method(editing: Bool) -> some View {
        let tagged = b.groupsByStep
        var seen = Set<String>()
        let groups = b.layout.sections.map(\.title).filter { title in
            tagged.values.contains { $0.contains(title) } && seen.insert(title).inserted
        }
        let filter = editing || groups.count < 2 ? nil : stepFilter.flatMap { groups.contains($0) ? $0 : nil }
        if editing {
            Text("Type @ to insert an ingredient. Click a green amount to change its share.").foregroundStyle(
                .secondary)
        }
        if !editing && groups.count > 1 {
            // The same folder tabs as the page, on a folder of their own inside the page.
            let folder = colors.tray.opacity(0.4)
            VStack(alignment: .leading, spacing: 0) {
                FolderTabs(
                    tabs: [(String?.none, "All")] + groups.map { (String?.some($0), $0) },
                    selection: $stepFilter, paper: folder, tray: colors.tray, compact: true
                ).help("Show only the steps that use one ingredient group")
                VStack(alignment: .leading, spacing: 14) {
                    steps(editing: false, filter: filter, tagged: tagged)
                }
                .padding(14).frame(maxWidth: .infinity, alignment: .leading)
                .background(
                    folder,
                    in: UnevenRoundedRectangle(
                        bottomLeadingRadius: 10, bottomTrailingRadius: 10, topTrailingRadius: 10))
            }
        } else {
            steps(editing: editing, filter: filter, tagged: tagged)
        }
        if editing {
            Button("Add Step", systemImage: "plus") {
                j.snapshot()
                b.steps.append(Step())
            }.help("Add another cooking instruction")
            ForEach(Array(b.warnings.enumerated()), id: \.offset) { _, line in
                Text(line).foregroundStyle(.orange)
            }
        }
    }
    func stepEditor(_ step: Step) -> some View {
        HStack(alignment: .top) {
            StepEditor(
                step: Binding(
                    get: { step },
                    set: { updated in
                        if let index = b.steps.firstIndex(where: { $0.id == updated.id }) {
                            b.steps[index] = updated
                        }
                    }), batch: b, track: addValue, update: updateValue, active: activeStep == step.id,
                activate: { activeStep = step.id })
            Menu("Step options", systemImage: "ellipsis") {
                Button("Move Up") { moveStep(step.id, -1) }.help("Move this step earlier")
                Button("Move Down") { moveStep(step.id, 1) }.help("Move this step later")
                Button("Remove Step", role: .destructive) {
                    let id = step.id
                    j.snapshot()
                    b.steps.removeAll { $0.id == id }
                }.help("Delete this instruction")
            }.help("Reorder or remove this step").labelStyle(.iconOnly).menuStyle(.borderlessButton)
                .fixedSize()
        }
    }
}

/// Ingredients beside the method while both columns fit their text, stacked otherwise. Reading the
/// proposal directly avoids a measured-width state that re-renders the whole page.
struct CookingColumns: Layout {
    /// The narrowest ingredients column that fits its longest unbreakable word; see `ingredientMinimum`.
    var leftMinimum: CGFloat = 220
    /// About 45 characters of method text per line, the shortest that still reads comfortably.
    var rightMinimum: CGFloat = 300
    var spacing: CGFloat = 32
    var stacked: CGFloat = 18
    func columns(_ width: CGFloat) -> (CGFloat, CGFloat)? {
        let left = max(leftMinimum, min(380, width * 0.38))
        guard width - left - spacing >= rightMinimum else { return nil }
        return (left, width - left - spacing)
    }
    /// Amount column, gaps and buttons, plus the widest word in any name, which cannot wrap.
    static func ingredientMinimum(_ rows: [Ingredient]) -> CGFloat {
        let font = NSFont.systemFont(ofSize: NSFont.systemFontSize, weight: .bold)
        let widest =
            rows.lazy.flatMap { $0.name.split(whereSeparator: \.isWhitespace) }
            .map { (String($0) as NSString).size(withAttributes: [.font: font]).width }.max() ?? 0
        let badge: CGFloat = rows.contains { $0.component != nil } ? 64 : 0
        return max(220, (78 + 8 + widest + 8 + badge + 30).rounded(.up))
    }
    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        guard subviews.count == 2 else { return .zero }
        guard let width = proposal.width else {
            let sizes = subviews.map { $0.sizeThatFits(.unspecified) }
            return CGSize(
                width: sizes.map(\.width).max() ?? 0, height: sizes.map(\.height).reduce(stacked, +))
        }
        if let (left, right) = columns(width) {
            let heights = [
                subviews[0].sizeThatFits(ProposedViewSize(width: left, height: nil)).height,
                subviews[1].sizeThatFits(ProposedViewSize(width: right, height: nil)).height,
            ]
            return CGSize(width: width, height: heights.max() ?? 0)
        }
        let heights = subviews.map { $0.sizeThatFits(ProposedViewSize(width: width, height: nil)).height }
        return CGSize(width: width, height: heights.reduce(stacked, +))
    }
    // The default asks every subview for alignment guides, which costs a full layout pass.
    func explicitAlignment(
        of guide: HorizontalAlignment, in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews,
        cache: inout ()
    ) -> CGFloat? { nil }
    func explicitAlignment(
        of guide: VerticalAlignment, in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews,
        cache: inout ()
    ) -> CGFloat? { nil }
    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        guard subviews.count == 2 else { return }
        if let (left, right) = columns(bounds.width) {
            subviews[0].place(at: bounds.origin, proposal: ProposedViewSize(width: left, height: nil))
            subviews[1].place(
                at: CGPoint(x: bounds.minX + left + spacing, y: bounds.minY),
                proposal: ProposedViewSize(width: right, height: nil))
        } else {
            let full = ProposedViewSize(width: bounds.width, height: nil)
            subviews[0].place(at: bounds.origin, proposal: full)
            let top = subviews[0].sizeThatFits(full).height + stacked
            subviews[1].place(at: CGPoint(x: bounds.minX, y: bounds.minY + top), proposal: full)
        }
    }
}

/// Editable bullets with stable identities. An empty bullet being typed exists only here: the stored
/// String cannot tell "no bullets" from "one empty bullet".
struct BulletDraft: Equatable {
    struct Item: Identifiable, Equatable {
        let id = UUID()
        var text: String
    }
    private(set) var items: [Item]
    init(_ text: String) { items = Bullets.lines(text).map { Item(text: $0) } }
    var text: String { Bullets.join(items.map(\.text)) }

    mutating func add(after id: Item.ID? = nil) -> Item.ID {
        let item = Item(text: "")
        if let id, let i = items.firstIndex(where: { $0.id == id }) {
            items.insert(item, at: i + 1)
        } else {
            items.removeAll { $0.text.trimmingCharacters(in: .whitespaces).isEmpty }
            items.append(item)
        }
        return item.id
    }
    /// Pasted or typed line breaks become separate bullets. Returns the bullet to focus.
    mutating func update(_ id: Item.ID, to value: String) -> Item.ID? {
        guard let i = items.firstIndex(where: { $0.id == id }) else { return nil }
        let parts = Bullets.split(value)
        items[i].text = parts[0]
        let extra = parts.dropFirst().map { Item(text: $0) }
        items.insert(contentsOf: extra, at: i + 1)
        return extra.last?.id
    }
    mutating func remove(_ id: Item.ID) { items.removeAll { $0.id == id } }
    mutating func prune() { items.removeAll { $0.text.trimmingCharacters(in: .whitespaces).isEmpty } }
}

struct BulletList: View {
    @Binding var text: String
    let placeholder: String
    let snapshot: () -> Void
    @State private var draft: BulletDraft
    @FocusState private var focus: BulletDraft.Item.ID?

    init(text: Binding<String>, placeholder: String, snapshot: @escaping () -> Void) {
        _text = text
        self.placeholder = placeholder
        self.snapshot = snapshot
        _draft = State(initialValue: BulletDraft(text.wrappedValue))
    }

    private func change(_ edit: (inout BulletDraft) -> Void) {
        edit(&draft)
        if draft.text != text { text = draft.text }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            ForEach(draft.items) { item in
                HStack(alignment: .firstTextBaseline, spacing: 6) {
                    Text("•").foregroundStyle(.secondary)
                    TextField(
                        placeholder,
                        text: Binding(
                            get: { draft.items.first { $0.id == item.id }?.text ?? "" },
                            set: { value in
                                var next: BulletDraft.Item.ID?
                                change { next = $0.update(item.id, to: value) }
                                if let next { focus = next }
                            }), axis: .vertical
                    )
                    .textFieldStyle(.plain).lineLimit(1...).focused($focus, equals: item.id)
                    .onSubmit {
                        guard !item.text.trimmingCharacters(in: .whitespaces).isEmpty else { return }
                        var next: BulletDraft.Item.ID?
                        change { next = $0.add(after: item.id) }
                        focus = next
                    }
                    Button("Remove note", systemImage: "xmark") {
                        snapshot()
                        change { $0.remove(item.id) }
                    }.labelStyle(.iconOnly).buttonStyle(.borderless).foregroundStyle(.tertiary)
                        .help("Remove this note")
                }
            }
            Button(draft.items.isEmpty ? placeholder : "Add note", systemImage: "plus") {
                snapshot()
                var next: BulletDraft.Item.ID?
                change { next = $0.add() }
                focus = next
            }.buttonStyle(.borderless).foregroundStyle(.secondary).help("Add a bullet point")
        }
        // Empty bullets are dropped once editing moves on, so a stray Return leaves nothing behind.
        .onChange(of: focus) { _, now in if now == nil { change { $0.prune() } } }
        // Undo, switching batches or other outside edits replace the draft.
        .onChange(of: text) { _, now in if now != draft.text { draft = BulletDraft(now) } }
    }
}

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
            .focused($focused)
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

struct StepEditor: View {
    @Binding var step: Step
    let batch: Batch
    let track: (TrackedValue) -> TrackedValue
    let update: (TrackedValue) -> Void
    /// Only the step being edited shows its tools; building every step's menus made tab switches slow.
    var active = true
    var activate: () -> Void = {}
    @State private var session = StepSession()
    @State private var naming: (value: TrackedValue, range: NSRange, phrase: String)?
    @State private var notice: String?
    @State private var mode = 0
    @State private var input = "½"
    @State private var dismissed: String?

    private func portion(for item: Ingredient) -> Portion? {
        if mode == 0 { return Portion(id: item.id, share: 1) }
        guard let n = Amount.parse(input) else { return nil }
        if mode == 1 { return Portion(id: item.id, share: n) }
        guard let total = Amount.parse(item.amount), total > 0 else { return nil }
        return Portion(id: item.id, share: n / total)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            MethodText(text: $step.text, batch: batch, session: session)
                .background(.background, in: RoundedRectangle(cornerRadius: 7))
                .overlay {
                    RoundedRectangle(cornerRadius: 7).stroke(.secondary.opacity(0.25)).allowsHitTesting(false)
                }
                .help("Type @ to insert an ingredient. Click a green amount to edit its portion.")
            if let naming {
                ValuePanel(
                    value: naming.value, title: "Track this value",
                    save: { value in
                        self.naming = nil
                        guard session.text(at: naming.range) == naming.phrase else {
                            notice = "The step changed. Select the phrase again and choose Track Value."
                            return
                        }
                        session.insert(track(value), at: naming.range)
                    }, cancel: { self.naming = nil })
            } else if let edit = session.editing, edit.token.hasPrefix("[v"),
                let value = batch.values.first(where: { $0.token == edit.token })
            {
                ValuePanel(
                    value: value, title: "Tracked value",
                    save: { changed in
                        update(changed)
                        session.editing = nil
                    }, cancel: { session.editing = nil },
                    detach: { session.detach(value, existing: edit) }
                ).id(edit.id)
            } else if let edit = session.editing, let original = Portion(edit.token),
                let item = batch.ingredients.first(where: { $0.id == original.id })
            {
                PortionPanel(
                    item: item, original: original, used: batch.allocated(item.id),
                    save: { value in
                        session.replace(value, item: item, existing: edit)
                    }, cancel: { session.editing = nil }
                ).id(edit.id)
            } else if active {
                HStack {
                    Menu("Insert ingredient") {
                        ForEach(batch.ingredients) { item in
                            let value = portion(for: item)
                            Button(value?.label(for: item) ?? item.label()) {
                                if let value { session.replace(value, item: item) }
                            }.disabled(value == nil || item.name.isEmpty).help("Insert the displayed amount")
                        }
                    }.fixedSize().help("Insert a linked ingredient at the cursor")
                    Picker("Portion", selection: $mode) {
                        Text("All").tag(0)
                        Text("Fraction").tag(1)
                        Text("Amount").tag(2)
                    }.labelsHidden().frame(width: 98).help(
                        "Choose all, a share of the total, or a measured amount")
                    if mode != 0 { TextField(mode == 1 ? "1/2" : "Quantity", text: $input).frame(width: 68) }
                    Divider().frame(height: 14)
                    Button("Track Value") {
                        guard let (phrase, range) = session.selection(),
                            let guess = TrackedValue.guess(0, from: phrase)
                        else {
                            notice = "Select a temperature, time or amount in this step first."
                            return
                        }
                        notice = nil
                        naming = (guess, range, phrase)
                    }.help("Turn the selected temperature, time or amount into a value Compare can track")
                    if !batch.values.isEmpty {
                        Menu("Insert value") {
                            ForEach(batch.values) { value in
                                Button(
                                    [value.name, value.label].filter { !$0.isEmpty }.joined(separator: " · ")
                                ) {
                                    session.insert(value)
                                }.help("Insert this tracked value at the cursor")
                            }
                        }.fixedSize().help("Insert a tracked value at the cursor")
                    }
                }.controlSize(.small)
                if let notice { Text(notice).font(.caption).foregroundStyle(.orange) }
            }
            if let q = session.query, dismissed != q {
                let matches = batch.ingredients.filter {
                    !$0.name.isEmpty && portion(for: $0) != nil
                        && (q.isEmpty || $0.name.localizedCaseInsensitiveContains(q))
                }
                SuggestionList(
                    items: matches, id: \.id, label: { portion(for: $0)?.label(for: $0) ?? $0.label() },
                    choose: { item in
                        if let value = portion(for: item) { session.replace(value, item: item) }
                    }, dismiss: { dismissed = q }
                ).id(q)
            }
        }.onChange(of: session.query) { _, _ in dismissed = nil }
            .onAppear { session.focused = activate }
    }
}

struct ValuePanel: View {
    let title: String
    let save: (TrackedValue) -> Void
    let cancel: () -> Void
    let detach: (() -> Void)?
    @State private var value: TrackedValue
    init(
        value: TrackedValue, title: String, save: @escaping (TrackedValue) -> Void,
        cancel: @escaping () -> Void, detach: (() -> Void)? = nil
    ) {
        self.title = title
        self.save = save
        self.cancel = cancel
        self.detach = detach
        _value = State(initialValue: value)
    }
    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(title).font(.headline)
            HStack {
                TextField("Name, such as Oil temperature", text: $value.name).frame(minWidth: 160)
                ValueFields(value: $value)
            }.controlSize(.small)
            HStack {
                if let detach {
                    Button("Remove from step", role: .destructive) { detach() }.help(
                        "Keep the text in the step but stop tracking it here")
                }
                Spacer()
                Button("Cancel") { cancel() }.help("Leave the step unchanged")
                Button("Save") { save(value) }.disabled(
                    value.name.trimmingCharacters(in: .whitespaces).isEmpty
                )
                .buttonStyle(.borderedProminent).help("Save this tracked value")
            }
        }.padding(10).background(.quaternary, in: RoundedRectangle(cornerRadius: 8))
    }
}

/// Value, kind and unit controls shared by the step panel and the tracked values list.
struct ValueFields: View {
    @Binding var value: TrackedValue
    var body: some View {
        TextField("Value", text: $value.value).frame(width: 70).monospacedDigit()
        let units = value.kind.units
        if !units.isEmpty {
            Picker("Unit", selection: $value.unit) {
                ForEach(units.contains(value.unit) ? units : [value.unit] + units, id: \.self) { Text($0) }
            }.labelsHidden().fixedSize().help("Unit for this value")
        } else if value.kind == .amount {
            TextField("Unit", text: $value.unit).frame(width: 60)
        }
        Picker(
            "Kind",
            selection: Binding(
                get: { value.kind },
                set: { kind in
                    value.kind = kind
                    if !kind.units.isEmpty && !kind.units.contains(value.unit) { value.unit = kind.units[0] }
                    if kind == .text { value.unit = "" }
                })
        ) {
            ForEach(TrackedValue.Kind.allCases, id: \.self) { Text($0.rawValue.capitalized) }
        }.labelsHidden().fixedSize().help("Temperature, time, amount or text")
    }
}

struct PortionPanel: View {
    let item: Ingredient
    let original: Portion
    let used: Double
    let save: (Portion?) -> Void
    let cancel: () -> Void
    @State private var input: String
    init(
        item: Ingredient, original: Portion, used: Double, save: @escaping (Portion?) -> Void,
        cancel: @escaping () -> Void
    ) {
        self.item = item
        self.original = original
        self.used = used
        self.save = save
        self.cancel = cancel
        _input = State(initialValue: Amount.show(original.share))
    }
    var body: some View {
        let value = Amount.parse(input).flatMap { Portion(id: item.id, share: $0) }
        let remainder = 1 - used + original.share
        VStack(alignment: .leading, spacing: 8) {
            Text("Total · " + item.label()).font(.headline)
            HStack {
                TextField("Fraction", text: $input).frame(width: 60)
                ForEach(["¼", "⅓", "½", "⅔", "¾", "1"], id: \.self) { fraction in
                    Button(fraction) { input = fraction }.help("Use \(fraction) of the total")
                }
                if remainder > 1e-8 && remainder < 1 {
                    Button("Rest") { input = Amount.show(remainder) }.help(
                        "Use everything not assigned elsewhere")
                }
            }.controlSize(.small)
            if let value {
                Text("This step · " + item.label(value.share)).bold()
                if value.share > remainder + 1e-8 {
                    Text("This would use more than the batch total.").foregroundStyle(.orange)
                } else if remainder - value.share > 1e-8 {
                    Text("Left to assign · " + item.label(remainder - value.share))
                }
            } else {
                Text("Enter a share above 0 and up to 1, such as 1/3.").foregroundStyle(.orange)
            }
            HStack {
                Button("Remove link", role: .destructive) { save(nil) }.help(
                    "Remove this occurrence from the instruction")
                Spacer()
                Button("Cancel") { cancel() }.help("Keep the original amount")
                Button("Apply") { if let value { save(value) } }.disabled(value == nil).buttonStyle(
                    .borderedProminent
                ).help("Update this ingredient in the step")
            }
        }.padding(10).background(.quaternary, in: RoundedRectangle(cornerRadius: 8))
    }
}
