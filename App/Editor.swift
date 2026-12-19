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
    @State private var page = Page.ingredients
    @State private var width: CGFloat = 0
    @State private var stepFilter: String?
    private var cooking: Bool { !j.edit && page != .notes }
    @FocusState private var naming: Bool
    @Environment(\.colorScheme) private var scheme
    private var colors: CookbookColors { CookbookColors(dark: scheme == .dark) }
    var body: some View {
        VStack(spacing: 0) {
            HStack {
                Picker(
                    "Batch section",
                    selection: Binding(get: { cooking ? .ingredients : page }, set: { page = $0 })
                ) {
                    if j.edit {
                        ForEach(Page.allCases, id: \.self) { tab in Text(tab.rawValue).tag(tab) }
                    } else {
                        Text("Recipe").tag(Page.ingredients)
                        Text(Page.notes.rawValue).tag(Page.notes)
                    }
                }.help(
                    j.edit
                        ? "Switch between Ingredients, Method and Notes. Notes includes dated tastings."
                        : "Show ingredients and method together, or notes and tastings"
                )
                .labelsHidden().pickerStyle(
                    .segmented
                ).frame(maxWidth: 420)
                Spacer(minLength: 4)
                // Keep the popover outside the split view toolbar. On macOS 15 it can
                // trigger repeated AppKit toolbar reconstruction during window layout.
                TimerButton().fixedSize()
            }.padding(.horizontal, 20).padding(.vertical, 12)
            Divider()
            ScrollViewReader { scroll in
                ScrollView {
                    VStack(alignment: .leading, spacing: 18) {
                        header
                        plan
                        if cooking {
                            recipe(scroll)
                        } else {
                            heading(page.rawValue)
                            switch page {
                            case .ingredients: ingredients(scroll)
                            case .method: method
                            case .notes:
                                note("Cooking notes", text: $b.notes)
                                note("Try next time", text: $b.next)
                                heading("Tastings")
                                tastings
                                usedIn
                            }
                        }
                    }.padding(.horizontal, 24).padding(.vertical, 22).frame(
                        maxWidth: 1080, alignment: .leading
                    ).onGeometryChange(for: CGFloat.self, of: { $0.size.width }, action: { width = $0 })
                        .frame(maxWidth: .infinity)
                }.id(cooking ? .ingredients : page)
                    .modifier(ReadingSelection(reading: !j.edit))
            }
        }
        .background(colors.paper)
        .tint(colors.paprika)
        .onAppear { if j.recipe.name.isEmpty { naming = true } }
        .onChange(of: j.importedMethodID, initial: true) { _, id in
            if id == b.id {
                page = .method
                j.importedMethodID = nil
            }
        }
    }
    // Read mode shows ingredients beside the method when there is room, so cooking needs no tab switch.
    @ViewBuilder func recipe(_ scroll: ScrollViewProxy) -> some View {
        let wide = width >= 860
        let layout =
            wide
            ? AnyLayout(HStackLayout(alignment: .top, spacing: 32))
            : AnyLayout(VStackLayout(alignment: .leading, spacing: 18))
        layout {
            VStack(alignment: .leading, spacing: 10) {
                heading("Ingredients")
                ingredients(scroll)
            }.frame(width: wide ? min(380, width * 0.38) : nil, alignment: .leading)
            VStack(alignment: .leading, spacing: 14) {
                heading("Method")
                method
            }.frame(maxWidth: .infinity, alignment: .leading)
        }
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
    @ViewBuilder var plan: some View {
        let text = b.plan ?? ""
        if j.edit || !text.isEmpty {
            VStack(alignment: .leading, spacing: 6) {
                Label(
                    "Changes for this batch"
                        + (j.recipe.base(of: b).map { " · from #\($0.number)" } ?? ""),
                    systemImage: "lightbulb"
                ).font(.headline).foregroundStyle(.secondary)
                if j.edit {
                    TextField(
                        "What are you changing this time, and why?",
                        text: Binding(get: { text }, set: { b.plan = $0.isEmpty ? nil : $0 }), axis: .vertical
                    ).textFieldStyle(.plain).lineLimit(1...)
                } else {
                    Text(text)
                }
            }.padding(12).frame(maxWidth: .infinity, alignment: .leading).background(
                .orange.opacity(0.1), in: RoundedRectangle(cornerRadius: 10))
        }
    }
    @ViewBuilder var tastings: some View {
        ForEach($b.tastings) { $t in
            VStack(alignment: .leading) {
                HStack {
                    DatePicker("Tasted", selection: $t.date).help("Change the date and time of this tasting")
                        .labelsHidden().disabled(!j.edit)
                    Spacer()
                    if j.edit {
                        Button("Remove tasting", systemImage: "minus.circle") {
                            let id = t.id
                            j.snapshot()
                            b.tastings.removeAll { $0.id == id }
                        }.help("Remove this tasting and its notes").labelStyle(.iconOnly)
                    }
                }
                note("Tasting notes", text: $t.notes)
            }.padding().background(
                .quaternary.opacity(0.45), in: RoundedRectangle(cornerRadius: 12))
        }
        Button("Add Tasting", systemImage: "plus") {
            j.snapshot()
            j.edit = true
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
    @ViewBuilder func note(_ label: String, text: Binding<String>) -> some View {
        VStack(alignment: .leading) {
            Text(label).font(.headline).foregroundStyle(.secondary)
            if j.edit {
                TextField(
                    label == "Try next time"
                        ? "What would you change?"
                        : label == "Cooking notes" ? "What happened in the kitchen?" : "How did it taste?",
                    text: text, axis: .vertical
                )
                .lineLimit(2...).textFieldStyle(.plain).padding(10).background(
                    colors.herb.opacity(0.065), in: RoundedRectangle(cornerRadius: 8))
            } else {
                Text(text.wrappedValue.isEmpty ? "—" : text.wrappedValue)
            }
        }
    }
    @ViewBuilder var header: some View {
        HStack(spacing: 12) {
            VStack(alignment: .leading, spacing: 8) {
                Text("BATCH  \(b.number)")
                    .font(.caption.bold()).tracking(1.5).foregroundStyle(colors.paprika)
                if j.edit {
                    TextField("Recipe name", text: $j.recipe.name).textFieldStyle(.plain).focused($naming)
                        .font(.system(size: 36, weight: .bold, design: .serif))
                    TextField("Add tags, separated by commas", text: $j.recipe.tags).textFieldStyle(.plain)
                        .foregroundStyle(colors.herb)
                } else {
                    Text(j.recipe.name.isEmpty ? "Untitled recipe" : j.recipe.name).font(
                        .system(size: 36, weight: .bold, design: .serif))
                    if !j.recipe.tags.isEmpty { Text(j.recipe.tags).foregroundStyle(colors.herb) }
                }
            }.frame(maxWidth: .infinity, alignment: .leading)
            ChiliMark().frame(width: 86, height: 64)
        }
        if j.edit {
            HStack(spacing: 8) {
                TextField("Give this batch a title", text: $b.title).font(.headline).textFieldStyle(.plain)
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
                if !b.title.isEmpty { Text(b.title).font(.headline) }
                Text(b.date, style: .date)
                if !b.yieldAmount.isEmpty { Text("·  Makes \(b.yieldAmount) \(b.yieldUnit)") }
            }
        }
    }
    @ViewBuilder func ingredients(_ scroll: ScrollViewProxy) -> some View {
        if j.edit {
            IngredientList(journal: j, batch: $b, scroll: scroll)
            trackedValues
        } else {
            let sections = b.layout.sections
            ForEach(sections) { section in
                if section.id != 0 || (sections.count > 1 && !section.rows.isEmpty) {
                    Text(section.label).font(.headline).foregroundStyle(colors.herb)
                }
                ForEach(section.rows) { i in
                    HStack(alignment: .firstTextBaseline) {
                        Text(i.amount + " " + i.unit).monospacedDigit().bold().frame(
                            width: 78, alignment: .trailing
                        ).foregroundStyle(colors.paprika)
                        VStack(alignment: .leading, spacing: 2) {
                            HStack(spacing: 6) {
                                Text(i.name).font(.headline)
                                if let link = i.component {
                                    ComponentBadge(journal: j, id: i.id, link: link, editable: false)
                                }
                            }
                            if !i.prep.isEmpty { Text(i.prep).foregroundStyle(.secondary) }
                        }
                    }
                }
            }
            trackedValues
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
    @ViewBuilder var trackedValues: some View {
        if j.edit || !b.values.isEmpty {
            heading("Tracked values")
        }
        if j.edit {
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
    @ViewBuilder var method: some View {
        let groups = b.stepGroups
        let filter = j.edit ? nil : stepFilter.flatMap { groups.contains($0) ? $0 : nil }
        if j.edit {
            Text("Type @ to insert an ingredient. Click a green amount to change its share.").foregroundStyle(
                .secondary)
        } else if groups.count > 1 {
            Picker("Show steps", selection: $stepFilter) {
                Text("All steps").tag(String?.none)
                ForEach(groups, id: \.self) { Text($0).tag(String?.some($0)) }
            }.help("Show only the steps that use one ingredient group").fixedSize()
        }
        ForEach(b.steps.filter { filter == nil || b.groups(of: $0).contains(filter!) }) { step in
            HStack(alignment: .top) {
                Text("\((b.steps.firstIndex(where:{$0.id==step.id}) ?? 0)+1)").bold().frame(
                    width: 25, height: 25
                ).foregroundStyle(colors.paper).background(colors.herb, in: Circle())
                VStack(alignment: .leading, spacing: 4) {
                    let tags = b.groups(of: step)
                    if !tags.isEmpty {
                        HStack(spacing: 4) {
                            ForEach(tags, id: \.self) { tag in
                                Text(tag).font(.caption.weight(.medium)).foregroundStyle(colors.herb)
                                    .padding(.horizontal, 6).padding(.vertical, 1)
                                    .background(colors.herb.opacity(0.12), in: Capsule())
                            }
                        }.help("Ingredient groups used in this step")
                    }
                    stepBody(step)
                }
            }
        }
        if j.edit {
            Button("Add Step", systemImage: "plus") {
                j.snapshot()
                b.steps.append(Step())
            }.help("Add another cooking instruction")
            ForEach(Array(b.warnings.enumerated()), id: \.offset) { _, line in
                Text(line).foregroundStyle(.orange)
            }
        }
    }
    @ViewBuilder func stepBody(_ step: Step) -> some View {
        HStack(alignment: .top) {
            if j.edit {
                StepEditor(
                    step: Binding(
                        get: { step },
                        set: { updated in
                            if let index = b.steps.firstIndex(where: { $0.id == updated.id }) {
                                b.steps[index] = updated
                            }
                        }), batch: b, track: addValue, update: updateValue)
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
            } else {
                TimedInstruction(
                    batchID: b.id, stepID: step.id, text: b.render(step.text), recipe: j.recipe.name,
                    batch: b.number,
                    step: (b.steps.firstIndex { $0.id == step.id } ?? 0) + 1)
            }
        }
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
            } else {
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
private struct ReadingSelection: ViewModifier {
    let reading: Bool
    @ViewBuilder func body(content: Content) -> some View {
        if reading { content.textSelection(.enabled) } else { content }
    }
}
