import AppKit
import SwiftUI

#if SWIFT_PACKAGE
    import RecipeCore
#endif

struct StepEditor: View {
    let journal: Journal
    let stepID: UUID
    let batch: Batch
    let track: (TrackedValue) -> TrackedValue
    let update: (TrackedValue) -> Void
    /// Only the step being edited shows its tools; building every step's menus made tab switches slow.
    var active = true
    var activate: () -> Void = {}
    @State private var session = StepSession()
    @State private var naming: (value: TrackedValue, range: NSRange, phrase: String)?
    @State private var notice: String?
    enum PortionMode { case all, fraction, amount }
    @State private var mode = PortionMode.all
    @State private var input = "½"
    @State private var dismissed: String?

    private func portion(for item: Ingredient) -> Portion? {
        if mode == .all { return Portion(id: item.id, share: 1) }
        guard let n = Amount.parse(input) else { return nil }
        if mode == .fraction { return Portion(id: item.id, share: n) }
        guard let total = Amount.parse(item.amount), total > 0 else { return nil }
        return Portion(id: item.id, share: n / total)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            MethodText(journal: journal, stepID: stepID, batch: batch, session: session)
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
                    }, useName: { session.detach(item, existing: edit) }, cancel: { session.editing = nil }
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
                        Text("All").tag(PortionMode.all)
                        Text("Fraction").tag(PortionMode.fraction)
                        Text("Amount").tag(PortionMode.amount)
                    }.labelsHidden().frame(width: 98).help(
                        "Choose all, a share of the total, or a measured amount")
                    if mode != .all {
                        TextField(mode == .fraction ? "1/2" : "Quantity", text: $input).frame(width: 68)
                    }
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
