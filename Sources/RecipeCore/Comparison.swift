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
        for i in 0..<max(a.steps.count, b.steps.count) {
            let left = a.steps.indices.contains(i) ? a.steps[i].text : ""
            let right = b.steps.indices.contains(i) ? b.steps[i].text : ""
            if left != right { changes.append("Step \(i+1): " + a.render(left) + " → " + b.render(right)) }
        }
    }
}
