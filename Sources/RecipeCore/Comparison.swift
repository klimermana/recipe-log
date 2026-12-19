import Foundation

public struct Comparison: Sendable {
    public var factor: Double?
    public var changes = [String]()
    public init(_ a: Batch, _ b: Batch) {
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
            a.scaled(k).ingredients.allSatisfy({ new[$0.id] == $0 }),
            ratios.count > 1 || (a.scaled(k).yieldAmount == b.yieldAmount && a.yieldAmount != b.yieldAmount)
        {
            factor = k
        }
        func description(_ i: Ingredient) -> String {
            [i.label(), i.prep, i.group].filter { !$0.isEmpty }.joined(separator: ", ")
        }
        for i in a.ingredients {
            guard let j = new[i.id] else {
                changes.append("− " + description(i))
                continue
            }
            if i != j && factor == nil { changes.append(description(i) + " → " + description(j)) }
        }
        for j in b.ingredients where old[j.id] == nil { changes.append("+ " + description(j)) }
        if a.yieldAmount != b.yieldAmount || a.yieldUnit != b.yieldUnit {
            changes.append("Yield: \(a.yieldAmount) \(a.yieldUnit) → \(b.yieldAmount) \(b.yieldUnit)")
        }
        changes += Self.steps(a, b)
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
