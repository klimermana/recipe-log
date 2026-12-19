import Charts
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
    let j: Journal
    @State var mode = 0
    @State var value = "2"
    var factor: Double? {
        guard let n = mode == 0 ? Amount.parse(value) : j.batch.factor(for: value), n > 0, n.isFinite,
            n <= 100000
        else { return nil }
        return n
    }
    var body: some View {
        Report("Scale " + j.batch.label) {
            HStack {
                Picker("By", selection: $mode) {
                    Text("Multiplier").tag(0)
                    Text("Target yield").tag(1).disabled((Amount.parse(j.batch.yieldAmount) ?? 0) <= 0)
                }.help("Choose a multiplier or a target yield").frame(width: 180)
                TextField("Amount", text: $value).frame(width: 90)
                Text(mode == 0 ? "×" : j.batch.yieldUnit)
                Spacer()
                Button("Save as New Batch") { if let factor { j.duplicate(j.batch, factor: factor) } }.help(
                    "Create a draft with these amounts and keep the original"
                )
                .disabled(factor == nil).keyboardShortcut(.defaultAction)
            }
            Text(
                "Text amounts, temperatures and cooking times stay unchanged. Check the method before cooking."
            ).foregroundStyle(.secondary)
            if let factor {
                ScrollView {
                    Text(j.batch.scaled(factor).document(notes: false)).lineSpacing(5).frame(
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
    let j: Journal
    @State var left: UUID
    @State var right: UUID
    init(j: Journal) {
        self.j = j
        let other = j.batch.parent ?? j.recipe.batches.last(where: { $0.id != j.batch.id })?.id ?? j.batch.id
        _left = State(initialValue: other)
        _right = State(initialValue: j.batch.id)
    }
    func picker(_ title: String, _ value: Binding<UUID>) -> some View {
        Picker(title, selection: value) {
            ForEach(j.recipe.batches) { b in Text(b.label).tag(b.id) }
        }.help("Choose the batch to compare")
    }
    var body: some View {
        Report("Compare batches") {
            HStack {
                picker("From", $left)
                picker("To", $right)
            }
            if let a = j.recipe.batches.first(where: { $0.id == left }),
                let b = j.recipe.batches.first(where: { $0.id == right })
            {
                ScrollView {
                    VStack(alignment: .leading, spacing: 12) {
                        ChangeList(diff: Comparison(a, b))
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
    var body: some View {
        if let k = diff.factor { Text("Scaled \(Amount.show(k))× · ingredient ratios unchanged").bold() }
        if diff.changes.isEmpty && diff.factor == nil {
            Text("No ingredient, yield or method changes.").foregroundStyle(.secondary)
        }
        ForEach(Array(diff.changes.enumerated()), id: \.offset) { _, line in
            Text(line).foregroundStyle(
                line.hasPrefix("+ ") ? Color.green : line.hasPrefix("− ") ? Color.red : Color.primary)
        }
    }
}

struct ProgressViewSheet: View {
    let j: Journal
    var body: some View {
        let completed = j.recipe.batches.filter(\.complete).sorted { $0.date < $1.date }
        let rated = completed.filter { $0.rating != nil }
        Report("Progress · " + j.recipe.name) {
            HStack {
                Text("\(completed.count) completed").bold()
                if let best = rated.max(by: { ($0.rating ?? 0) < ($1.rating ?? 0) }) {
                    Text("Best #\(best.number) · \(best.rating ?? 0) ★")
                }
                if j.recipe.preferred != nil { Text("Preferred #\(j.recipe.source.number)") }
            }
            if rated.isEmpty {
                Text("Rate a completed batch to start your chart.").foregroundStyle(.secondary)
            } else {
                Chart(rated) { b in
                    LineMark(x: .value("Prepared", b.date), y: .value("Rating", b.rating ?? 0)).symbol(
                        .circle)
                }.chartYScale(domain: 1...5).chartYAxis { AxisMarks(values: [1, 2, 3, 4, 5]) }.frame(
                    height: 135)
            }
            ScrollView {
                VStack(alignment: .leading, spacing: 12) {
                    ForEach(Array(completed.enumerated()), id: \.element.id) { index, b in
                        Text(b.label).font(.headline)
                        if index > 0 { ChangeList(diff: Comparison(completed[index - 1], b)) }
                        ForEach(b.tastings.sorted { $0.date < $1.date }) { t in
                            Text(
                                t.date.formatted() + "   " + String(repeating: "★", count: t.stars ?? 0)
                                    + "  " + t.notes)
                        }
                        Divider()
                    }
                }.frame(maxWidth: .infinity, alignment: .leading)
            }
        }
    }
}
