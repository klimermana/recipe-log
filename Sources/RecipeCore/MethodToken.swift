import Foundation

/// Retain the original spelling and UTF-16 range for AppKit chip replacements.
public struct MethodToken: Sendable {
    public enum Kind: Sendable {
        case text
        case ingredient(Portion)
        case tracked(Int)
        case invalid
    }
    public let kind: Kind
    public let source: String
    public let range: NSRange
    public static func parse(_ text: String) -> [Self] {
        text.matches(of: /[^\[\]]+|\[[^\[\]]*\]|[\[\]]/).map { match in
            let source = String(match.0)
            let kind: Kind
            if let portion = Portion(source) {
                kind = .ingredient(portion)
            } else if let value = source.wholeMatch(of: /\[v([0-9]+)\]/), let id = Int(value.1) {
                kind = .tracked(id)
            } else if source.first == "[" || source.first == "]" {
                kind = .invalid
            } else {
                kind = .text
            }
            return Self(kind: kind, source: source, range: NSRange(match.range, in: text))
        }
    }
    func mentions(_ name: String) -> Bool {
        guard case .text = kind, !name.isEmpty, source.localizedCaseInsensitiveContains(name) else {
            return false
        }
        return source.range(
            of: "\\b" + NSRegularExpression.escapedPattern(for: name) + "\\b",
            options: [.regularExpression, .caseInsensitive]) != nil
    }
    func problem(in batch: Batch) -> String? {
        switch kind {
        case .ingredient(let portion):
            return batch.ingredients.contains { $0.id == portion.id && !$0.name.isEmpty }
                ? nil : "Missing ingredient"
        case .tracked(let id): return batch.values.contains { $0.id == id } ? nil : "Missing tracked value"
        case .invalid: return source.contains(":") ? "Invalid portion" : "Invalid reference"
        case .text: return nil
        }
    }
}

extension Batch {
    func accepts(_ text: String) -> Bool {
        !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            && MethodToken.parse(text).allSatisfy { $0.problem(in: self) == nil }
    }
    public func render(_ source: String) -> String {
        let tokens = MethodToken.parse(source)
        let rendered = tokens.map { token in
            switch token.kind {
            case .text: return token.source
            case .invalid: return "⚠ " + (token.problem(in: self) ?? "Invalid reference") + " " + token.source
            case .ingredient(let portion):
                return ingredients.first { $0.id == portion.id && !$0.name.isEmpty }?.label(portion.share)
                    ?? "⚠ Missing ingredient"
            case .tracked(let id): return values.first { $0.id == id }?.label ?? "⚠ Missing value"
            }
        }.joined()
        let mentions = ingredients.filter { item in
            !item.amount.isEmpty && tokens.contains { $0.mentions(item.name) }
        }
        if mentions.isEmpty { return rendered }
        return rendered + "\nRecipe amounts: " + mentions.map { $0.label() }.joined(separator: ", ")
    }
    public var warnings: [String] {
        var problems = [String]()
        var totals = [Int: Double]()
        for (index, step) in steps.enumerated() {
            let tokens = MethodToken.parse(step.text)
            let prefix = "Step \(index+1): "
            for token in tokens {
                if let issue = token.problem(in: self) {
                    problems.append(prefix + issue + " " + token.source)
                } else if case .ingredient(let portion) = token.kind {
                    totals[portion.id, default: 0] += portion.share
                }
            }
            for item in ingredients where tokens.contains(where: { $0.mentions(item.name) }) {
                problems.append(prefix + "Check unlinked mention of " + item.name)
            }
        }
        for item in ingredients where totals[item.id, default: 0] > 1.00000001 {
            problems.append("More than 100% allocated for " + item.name)
        }
        return problems
    }
}
