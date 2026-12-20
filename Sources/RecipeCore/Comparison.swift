import Foundation

public struct Comparison: Sendable {
    public var factor: Double?
    public var changes = [String]()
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
        for i in a.ingredients {
            guard let j = new[i.id] else {
                changes.append("− " + description(i))
                changed.append(i.name)
                continue
            }
            var rest = i
            if let from = i.component, let to = j.component, from != to {
                // A different component batch is a change even in a scaled copy.
                let number = { (link: ComponentLink) in link.number.map { "#\($0)" } ?? "?" }
                if from.recipe == to.recipe {
                    changes.append(j.name + ": batch " + number(from) + " → " + number(to))
                } else {
                    let name = { (link: ComponentLink) in names[link.recipe] ?? "another recipe" }
                    changes.append(
                        j.name + ": " + name(from) + " " + number(from) + " → " + name(to) + " " + number(to))
                }
                rest.component = to
            } else if i.component != j.component {
                if let link = j.component {
                    changes.append(
                        j.name + ": linked to " + (names[link.recipe] ?? "another recipe")
                            + (link.number.map { " #" + String($0) } ?? ""))
                } else {
                    changes.append(j.name + ": unlinked")
                }
                rest.component = j.component
            }
            if rest != j && factor == nil { changes.append(description(i) + " → " + description(j)) }
            if i != j && (factor == nil || i.component != j.component) { changed.append(j.name) }
        }
        for j in b.ingredients where old[j.id] == nil {
            changes.append("+ " + description(j))
            changed.append(j.name)
        }
        changed = changed.filter { !$0.isEmpty }
        if a.yieldAmount != b.yieldAmount || a.yieldUnit != b.yieldUnit {
            changes.append("Yield: \(a.yieldAmount) \(a.yieldUnit) → \(b.yieldAmount) \(b.yieldUnit)")
            changed.append("Yield")
        }
        let before = Dictionary(a.values.map { ($0.id, $0) }, uniquingKeysWith: { x, _ in x })
        let after = Set(b.values.map(\.id))
        for v in a.values where !after.contains(v.id) {
            changes.append("− " + v.name + " " + v.label)
            changed.append(v.name)
        }
        for v in b.values {
            guard let old = before[v.id] else {
                changes.append("+ " + v.name + " " + v.label)
                changed.append(v.name)
                continue
            }
            if old != v {
                let name = old.name == v.name ? v.name : old.name + " → " + v.name
                changes.append(name + ": " + old.label + " → " + v.label)
                changed.append(v.name)
            }
        }
        changed = changed.filter { !$0.isEmpty }
        let steps = Self.steps(a, b)
        if !steps.isEmpty { changed.append("Method") }
        changes += steps
    }

    // Steps keep their IDs across batches, so an inserted step leaves the others unchanged. A step
    // counts as moved only when it falls outside the longest run kept in the same relative order.
    static func steps(_ a: Batch, _ b: Batch) -> [String] {
        let before = Dictionary(a.steps.enumerated().map { ($1.id, $0) }, uniquingKeysWith: { x, _ in x })
        let after = Set(b.steps.map(\.id))
        let kept = inOrder(
            a.steps.map(\.id).filter(after.contains), b.steps.map(\.id).filter { before[$0] != nil })
        func blank(_ s: Step) -> Bool { s.text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }
        var lines = [String]()
        for (n, step) in a.steps.enumerated() where !after.contains(step.id) && !blank(step) {
            lines.append("− Step \(n + 1): " + a.render(step.text))
        }
        for (n, step) in b.steps.enumerated() {
            guard let i = before[step.id] else {
                if !blank(step) { lines.append("+ Step \(n + 1): " + b.render(step.text)) }
                continue
            }
            let moved = kept.contains(step.id) ? "" : " (moved from step \(i + 1))"
            if a.steps[i].text != step.text {
                lines.append(
                    "Step \(n + 1)\(moved): " + a.render(a.steps[i].text) + " → " + b.render(step.text))
            } else if !moved.isEmpty {
                lines.append("Step \(n + 1)" + moved)
            }
        }
        return lines
    }

    static func inOrder(_ x: [UUID], _ y: [UUID]) -> Set<UUID> {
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
