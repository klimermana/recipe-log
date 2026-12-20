import SwiftUI

#if SWIFT_PACKAGE
    import RecipeCore
#endif

struct Report<Content: View>: View {
    @Environment(\.dismiss) var dismiss
    let title: String
    @ViewBuilder var content: () -> Content
    init(_ title: String, @ViewBuilder content: @escaping () -> Content) {
        self.title = title
        self.content = content
    }
    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            HStack {
                Text(title).font(.title.bold())
                Spacer()
                Button("Close") { dismiss() }.help("Close this window (Esc)").keyboardShortcut(.cancelAction)
            }
            Divider()
            content()
        }.padding(24).frame(width: 760, height: 570).textSelection(.enabled)
    }
}

struct ScaleView: View {
    let journal: Journal
    enum ScaleMode { case multiplier, target }
    @State var mode = ScaleMode.multiplier
    @State var value = "2"
    var factor: Double? {
        guard let n = mode == .multiplier ? Amount.parse(value) : journal.batch.factor(for: value), n > 0,
            n.isFinite,
            n <= 100000
        else { return nil }
        return n
    }
    var body: some View {
        Report("Scale " + journal.batch.label) {
            HStack {
                Picker("By", selection: $mode) {
                    Text("Multiplier").tag(ScaleMode.multiplier)
                    Text("Target yield").tag(ScaleMode.target).disabled(
                        (Amount.parse(journal.batch.yieldAmount) ?? 0) <= 0)
                }.help("Choose a multiplier or a target yield").frame(width: 180)
                TextField("Amount", text: $value).frame(width: 90)
                Text(mode == .multiplier ? "×" : journal.batch.yieldUnit)
                Spacer()
                Button("Save as New Batch") {
                    if let factor { journal.duplicate(journal.batch, factor: factor) }
                }.help(
                    "Create a draft with these amounts and keep the original"
                )
                .disabled(factor == nil).keyboardShortcut(.defaultAction)
            }
            Text(
                "Text amounts, temperatures and cooking times stay unchanged. Check the method before cooking."
            ).foregroundStyle(.secondary)
            if let factor {
                ScrollView {
                    Text(journal.batch.scaled(factor).document(notes: false)).lineSpacing(5).frame(
                        maxWidth: .infinity, alignment: .leading)
                }
            } else {
                Text("Enter a positive multiplier or yield.").foregroundStyle(.orange)
                Spacer()
            }
        }
    }
}

struct CompareView: View {
    let journal: Journal
    @State var left: UUID
    @State var right: UUID
    init(journal: Journal) {
        self.journal = journal
        let other =
            journal.recipe.base(of: journal.batch)?.id ?? journal.recipe.batches.last(where: {
                $0.id != journal.batch.id
            })?.id
            ?? journal.batch.id
        _left = State(initialValue: other)
        _right = State(initialValue: journal.batch.id)
    }
    func outcome(_ batch: Batch) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text("Batch #\(batch.number)").font(.headline)
            if let plan = batch.plan, !plan.isEmpty { Text(plan).italic() }
            ForEach(batch.tastings.filter { !$0.notes.isEmpty }) { tasting in
                Text(tasting.date.formatted(date: .abbreviated, time: .omitted)).font(.caption)
                Text(tasting.notes)
            }
        }.frame(maxWidth: .infinity, alignment: .leading)
    }
    func picker(_ title: String, _ value: Binding<UUID>) -> some View {
        Picker(title, selection: value) {
            ForEach(journal.recipe.batches) { b in Text(b.label).tag(b.id) }
        }.help("Choose the batch to compare")
    }
    var body: some View {
        Report("Compare batches") {
            HStack {
                picker("From", $left)
                picker("To", $right)
            }
            if let a = journal.recipe.batches.first(where: { $0.id == left }),
                let b = journal.recipe.batches.first(where: { $0.id == right })
            {
                ScrollView {
                    VStack(alignment: .leading, spacing: 12) {
                        let comparison = Comparison(a, b, names: journal.components.names)
                        ChangeList(diff: comparison, columns: (a.number, b.number))
                        HStack(alignment: .top) {
                            outcome(a)
                            Divider()
                            outcome(b)
                        }
                        Divider()
                        HStack(alignment: .top, spacing: 18) {
                            Text(a.document(notes: true)).frame(maxWidth: .infinity, alignment: .leading)
                            Divider()
                            Text(b.document(notes: true)).frame(maxWidth: .infinity, alignment: .leading)
                        }.lineSpacing(4)
                    }
                }
            }
        }
    }
}
struct ChangeList: View {
    var diff: Comparison
    var columns: (Int, Int)?
    var body: some View {
        if let k = diff.factor { Text("Scaled \(Amount.show(k))× · ingredient ratios unchanged").bold() }
        if diff.details.isEmpty && diff.factor == nil {
            Text("No ingredient, yield or method changes.").foregroundStyle(.secondary)
        }
        if let columns, diff.details.contains(where: { $0.before != nil && $0.after != nil }) {
            Grid(alignment: .leading, horizontalSpacing: 22, verticalSpacing: 8) {
                GridRow {
                    Text("Variable")
                    Text("#\(columns.0)")
                    Text("#\(columns.1)")
                    Text("Change")
                }.font(.headline)
                ForEach(Array(diff.details.enumerated()), id: \.offset) { _, item in
                    if let from = item.before, let to = item.after {
                        GridRow {
                            Text(item.name)
                            Text(from)
                            Text(to)
                            Text(item.difference ?? "—").bold()
                        }
                    }
                }
            }.monospacedDigit()
        }
        ForEach(Array(diff.details.enumerated()), id: \.offset) { _, item in
            if columns == nil || item.before == nil || item.after == nil {
                Text(item.description).foregroundStyle(
                    item.action == .addition
                        ? Color.green : item.action == .removal ? Color.red : Color.primary)
            }
        }
    }
}

struct HistorySheet: View {
    let journal: Journal
    var body: some View {
        Report("History · " + journal.recipe.name) {
            ScrollView {
                VStack(alignment: .leading, spacing: 12) {
                    ForEach(journal.recipe.batches.reversed()) { b in
                        Text(b.label).font(.headline)
                        if let base = journal.recipe.base(of: b) {
                            Text("Changes from #\(base.number)").font(.caption).foregroundStyle(.secondary)
                            ChangeList(diff: Comparison(base, b, names: journal.components.names))
                        }
                        ForEach(b.tastings.filter { !$0.notes.isEmpty }.sorted { $0.date < $1.date }) { t in
                            Text(t.date.formatted(date: .abbreviated, time: .omitted) + "   " + t.notes)
                        }
                        Divider()
                    }
                }.frame(maxWidth: .infinity, alignment: .leading)
            }
        }
    }
}
