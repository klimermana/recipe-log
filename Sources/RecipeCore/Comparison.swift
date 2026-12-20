import Foundation

public struct BatchChange: Sendable {
    public enum Subject: Hashable, Sendable {
        case ingredient(Int)
        case component(Int)
        case yield
        case tracked(Int)
        case step(UUID)
    }
    public enum Action: Sendable { case addition, removal, edit, move }
    public let subject: Subject
    public let action: Action
    public let name: String
    public let before: String?
    public let after: String?
    public let difference: String?
    public let description: String
    init(
        _ subject: Subject, _ name: String, _ description: String, action: Action = .edit,
        before: String? = nil, after: String? = nil, difference: String? = nil
    ) {
        self.subject = subject
        self.action = action
        self.name = name
        self.before = before
        self.after = after
        self.difference = difference
        self.description = description
    }
    static func delta(_ old: String, _ new: String, unit: String, percent: Bool) -> String? {
        guard let a = Amount.parse(old), let b = Amount.parse(new), a != b else { return nil }
        let sign = b > a ? "+" : "−"
        if percent && a > 0 {
            return sign
                + String(format: "%.1f", abs(b - a) / a * 100).replacingOccurrences(
                    of: ".0$", with: "", options: .regularExpression) + "%"
        }
        return sign + Amount.show(abs(b - a)) + (unit.hasPrefix("°") ? "" : " ") + unit
    }
}

public struct Comparison: Sendable {
    public var factor: Double?
    public private(set) var details = [BatchChange]()
    public var changes: [String] { details.map(\.description) }
    /// Names of changed ingredients, then "Yield" and "Method" when those changed.
    public var changed = [String]()
    /// A short line for lists: changed names only, so it never needs generated prose.
    public var summary: String {
        let names = factor == nil ? changed : changed.filter { $0 != "Yield" }
        var shown = names.prefix(3).joined(separator: ", ")
        if names.count > 3 { shown += " +\(names.count - 3)" }
        guard let factor else { return shown }
        return (["Scaled \(Amount.show(factor))×"] + (shown.isEmpty ? [] : [shown])).joined(separator: ", ")
    }
    /// Pass component recipe names so a row relinked to another recipe reads clearly.
    public init(_ a: Batch, _ b: Batch, names: [UUID: String] = [:]) {
        self.init(a, b, names: names, summaryOnly: false)
    }
    public static func summary(from a: Batch, to b: Batch) -> String {
        Comparison(a, b, names: [:], summaryOnly: true).summary
    }
    private init(_ a: Batch, _ b: Batch, names: [UUID: String], summaryOnly: Bool) {
        if a.ingredients == b.ingredients && a.values == b.values && a.steps == b.steps
            && a.yieldUnit == b.yieldUnit && a.yieldAmount == b.yieldAmount
        {
            return
        }
        let old = Dictionary(uniqueKeysWithValues: a.ingredients.map { ($0.id, $0) })
        let new = Dictionary(uniqueKeysWithValues: b.ingredients.map { ($0.id, $0) })
        let ratios = a.ingredients.compactMap { item -> Double? in
            guard let n = Amount.parse(item.amount), n > 0, let other = new[item.id],
                let m = Amount.parse(other.amount)
            else { return nil }
            return m / n
        }
        if let k = ratios.first, k > 0, abs(k - 1) > 1e-8, old.count == new.count,
            ratios.allSatisfy({ abs($0 - k) < 1e-7 }),
            a.scaled(k).ingredients.allSatisfy({ item in
                var other = new[item.id]
                other?.component = item.component
                return other == item
            }),
            ratios.count > 1 || (a.scaled(k).yieldAmount == b.yieldAmount && a.yieldAmount != b.yieldAmount)
        {
            factor = k
        }
        func description(_ i: Ingredient) -> String {
            [
                i.label(), i.prep, i.group,
                i.component.map { "batch #\($0.number.map(String.init) ?? "?")" } ?? "",
            ]
            .filter { !$0.isEmpty }.joined(separator: ", ")
        }
        for item in a.ingredients {
            guard let next = new[item.id] else {
                details.append(
                    BatchChange(.ingredient(item.id), item.name, "− " + description(item), action: .removal))
                changed.append(item.name)
                continue
            }
            var rest = item
            if item.component != next.component {
                func label(_ link: ComponentLink) -> String {
                    let number = link.number.map { "#" + String($0) } ?? "?"
                    if item.component?.recipe == next.component?.recipe { return number }
                    return (names[link.recipe] ?? "another recipe") + " " + number
                }
                let from = item.component.map(label)
                let to = next.component.map(label)
                let message: String
                switch (from, to) {
                case (let old?, let new?):
                    message =
                        (item.component?.recipe == next.component?.recipe ? "batch " : "") + old + " → " + new
                case (nil, let new?): message = "linked to " + new
                default: message = "unlinked"
                }
                details.append(
                    BatchChange(
                        .component(item.id), next.name, next.name + ": " + message, before: from, after: to))
                rest.component = next.component
            }
            if rest != next && factor == nil {
                let delta =
                    item.unit == next.unit
                    ? BatchChange.delta(item.amount, next.amount, unit: item.unit, percent: true) : nil
                details.append(
                    BatchChange(
                        .ingredient(item.id), next.name, description(item) + " → " + description(next),
                        before: description(item), after: description(next), difference: delta))
            }
            if item != next && (factor == nil || item.component != next.component) {
                changed.append(next.name)
            }
        }
        for item in b.ingredients where old[item.id] == nil {
            details.append(
                BatchChange(.ingredient(item.id), item.name, "+ " + description(item), action: .addition))
            changed.append(item.name)
        }
        if a.yieldAmount != b.yieldAmount || a.yieldUnit != b.yieldUnit {
            let from = a.yieldAmount + " " + a.yieldUnit
            let to = b.yieldAmount + " " + b.yieldUnit
            details.append(
                BatchChange(.yield, "Yield", "Yield: " + from + " → " + to, before: from, after: to))
            changed.append("Yield")
        }
        let before = Dictionary(a.values.map { ($0.id, $0) }, uniquingKeysWith: { x, _ in x })
        let after = Set(b.values.map(\.id))
        for v in a.values where !after.contains(v.id) {
            details.append(
                BatchChange(.tracked(v.id), v.name, "− " + v.name + " " + v.label, action: .removal))
            changed.append(v.name)
        }
        for v in b.values {
            guard let old = before[v.id] else {
                details.append(
                    BatchChange(.tracked(v.id), v.name, "+ " + v.name + " " + v.label, action: .addition))
                changed.append(v.name)
                continue
            }
            if old != v {
                let name = old.name == v.name ? v.name : old.name + " → " + v.name
                let delta =
                    old.unit == v.unit && old.kind == v.kind
                    ? BatchChange.delta(old.value, v.value, unit: v.unit, percent: v.kind == .amount) : nil
                details.append(
                    BatchChange(
                        .tracked(v.id), name, name + ": " + old.label + " → " + v.label, before: old.label,
                        after: v.label, difference: delta))
                changed.append(v.name)
            }
        }
        changed = changed.filter { !$0.isEmpty }
        if summaryOnly {
            if a.steps != b.steps {
                let existing = Set(a.steps.map(\.id)).intersection(b.steps.map(\.id))
                let relevant = { (step: Step) in
                    existing.contains(step.id)
                        || !step.text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                }
                if a.steps.filter(relevant) != b.steps.filter(relevant) { changed.append("Method") }
            }
            return
        }
        let steps = Self.steps(a, b)
        if !steps.isEmpty { changed.append("Method") }
        details += steps
    }

    // Steps keep their IDs across batches, so an inserted step leaves the others unchanged. A step
    // counts as moved only when it falls outside the longest run kept in the same relative order.
    static func steps(_ a: Batch, _ b: Batch) -> [BatchChange] {
        guard a.steps != b.steps else { return [] }
        let before = Dictionary(a.steps.enumerated().map { ($1.id, $0) }, uniquingKeysWith: { x, _ in x })
        let after = Set(b.steps.map(\.id))
        let kept = inOrder(
            a.steps.map(\.id).filter(after.contains), b.steps.map(\.id).filter { before[$0] != nil })
        func blank(_ s: Step) -> Bool { s.text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }
        var lines = [BatchChange]()
        for (n, step) in a.steps.enumerated() where !after.contains(step.id) && !blank(step) {
            lines.append(
                BatchChange(
                    .step(step.id), "Method", "− Step \(n + 1): " + a.render(step.text), action: .removal))
        }
        for (n, step) in b.steps.enumerated() {
            guard let i = before[step.id] else {
                if !blank(step) {
                    lines.append(
                        BatchChange(
                            .step(step.id), "Method", "+ Step \(n + 1): " + b.render(step.text),
                            action: .addition))
                }
                continue
            }
            let moved = kept.contains(step.id) ? "" : " (moved from step \(i + 1))"
            if a.steps[i].text != step.text {
                lines.append(
                    BatchChange(
                        .step(step.id), "Method",
                        "Step \(n + 1)\(moved): " + a.render(a.steps[i].text) + " → " + b.render(step.text)))
            } else if !moved.isEmpty {
                lines.append(BatchChange(.step(step.id), "Method", "Step \(n + 1)" + moved, action: .move))
            }
        }
        return lines
    }

    static func inOrder(_ x: [UUID], _ y: [UUID]) -> Set<UUID> {
        if x == y { return Set(x) }
        var table = Array(repeating: Array(repeating: 0, count: y.count + 1), count: x.count + 1)
        for i in stride(from: x.count - 1, through: 0, by: -1) {
            for j in stride(from: y.count - 1, through: 0, by: -1) {
                table[i][j] = x[i] == y[j] ? table[i + 1][j + 1] + 1 : max(table[i + 1][j], table[i][j + 1])
            }
        }
        var result = Set<UUID>()
        var (i, j) = (0, 0)
        while i < x.count && j < y.count {
            if x[i] == y[j] {
                result.insert(x[i])
                i += 1
                j += 1
            } else if table[i + 1][j] >= table[i][j + 1] {
                i += 1
            } else {
                j += 1
            }
        }
        return result
    }
}
