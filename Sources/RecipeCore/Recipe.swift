import Foundation

public enum Amount {
    static let glyphs: [Character: Double] = [
        "½": 0.5, "¼": 0.25, "¾": 0.75, "⅓": 1 / 3, "⅔": 2 / 3, "⅛": 0.125, "⅜": 0.375, "⅝": 0.625,
        "⅞": 0.875, "⅕": 0.2, "⅖": 0.4, "⅗": 0.6, "⅘": 0.8, "⅙": 1 / 6, "⅚": 5 / 6,
    ]
    public static func parse(_ input: String) -> Double? {
        let s = input.trimmingCharacters(in: .whitespacesAndNewlines)
        func number(_ token: String) -> Double? {
            guard let n = Double(token.replacingOccurrences(of: ",", with: ".")), n.isFinite, n >= 0,
                n <= 1e12
            else { return nil }
            return n
        }
        if let last = s.last, let v = glyphs[last] {
            let head = s.dropLast().trimmingCharacters(in: .whitespaces)
            return head.isEmpty ? v : number(head).map { $0 + v }
        }
        let parts = s.split(whereSeparator: \.isWhitespace).map(String.init)
        guard let tail = parts.last, parts.count <= 2 else { return nil }
        let pair = tail.split(separator: "/", omittingEmptySubsequences: false)
        guard pair.count == 2, let a = number(String(pair[0])), let b = number(String(pair[1])), b > 0,
            a / b <= 1e12
        else { return number(s) }
        return parts.count == 1 ? a / b : number(parts[0]).map { $0 + a / b }
    }
    public static func show(_ value: Double) -> String {
        guard value.isFinite else { return "—" }
        let base = floor(value)
        if let glyph = glyphs.first(where: { abs(value - base - $0.value) < 1e-9 })?.key {
            return (base == 0 ? "" : String(format: "%.0f", base)) + String(glyph)
        }
        return String(format: "%.12g", value)
    }
}

/// Notes are stored one bullet per line, so free text written before bullets reads as a list.
public enum Bullets {
    public static func lines(_ text: String) -> [String] {
        text.isEmpty ? [] : split(text)
    }
    /// Splits on any line break, treating a Windows CRLF as one.
    public static func split(_ text: String) -> [String] {
        text.replacingOccurrences(of: "\r\n", with: "\n").components(separatedBy: .newlines)
    }
    public static func join(_ lines: [String]) -> String { lines.joined(separator: "\n") }
    /// Non-empty bullets, for reading and printing.
    public static func items(_ text: String) -> [String] {
        lines(text).map { $0.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty }
    }
}

public struct Ingredient: Codable, Identifiable, Equatable, Sendable {
    public var id: Int
    public var name = "", amount = "", unit = "", prep = "", group = ""
    public var component: ComponentLink?
    public init(_ id: Int, _ name: String = "", _ amount: String = "", _ unit: String = "") {
        self.id = id
        self.name = name
        self.amount = amount
        self.unit = unit
    }
    public func label(_ share: Double = 1) -> String {
        var text = amount
        if share != 1 {
            if let n = Amount.parse(amount) {
                text = Amount.show(n * share)
            } else {
                text = Amount.show(share) + " of " + amount
            }
        }
        return [text, unit, name].filter { !$0.isEmpty }.joined(separator: " ")
    }
}
public struct Step: Codable, Identifiable, Equatable, Sendable {
    public var id = UUID()
    public var text: String
    public init(_ text: String = "") { self.text = text }
}
public struct Tasting: Codable, Identifiable, Equatable, Sendable {
    public var id = UUID(), date = Date(), notes = ""
    public init() {}
}
public struct Batch: Codable, Identifiable, Equatable, Sendable {
    public var id = UUID(), parent: UUID?, number = 1, date = Date(), title = ""
    public var yieldAmount = "", yieldUnit = "", notes = "", next = ""
    /// The parent's "Try next time", kept with this batch as the reason for its changes.
    public var plan: String?
    var ingredientHeaders: [IngredientHeader]?
    var trackedValues: [TrackedValue]?
    public var ingredients = [Ingredient(1)], steps = [Step()], tastings = [Tasting()]
    public init() {}
    public var isBlank: Bool { ingredients.allSatisfy { $0.name.isEmpty } }
    public var label: String {
        "#\(number)  " + (title.isEmpty ? date.formatted(date: .abbreviated, time: .omitted) : title)
    }
    public func scaled(_ factor: Double) -> Batch {
        var result = self
        func scale(_ s: String) -> String {
            guard factor != 1, let n = Amount.parse(s) else { return s }
            return Amount.show(n * factor)
        }
        result.yieldAmount = scale(yieldAmount)
        for i in ingredients.indices { result.ingredients[i].amount = scale(ingredients[i].amount) }
        return result
    }
    public func factor(for target: String) -> Double? {
        guard let n = Amount.parse(yieldAmount), n > 0, let m = Amount.parse(target), m > 0 else {
            return nil
        }
        return m / n
    }
    // Reference numbers are permanent within a recipe, independent of row position.
    public func render(_ source: String) -> String {
        let rendered = renderValues(source).replacing(/\[([0-9]+)(?::([^\]]+))?\]/) { match in
            guard let item = ingredients.first(where: { $0.id == Int(match.1) }), !item.name.isEmpty else {
                return "⚠ Missing ingredient"
            }
            guard let share = Amount.parse(String(match.2 ?? "1")), share > 0, share <= 1 else {
                return "⚠ Invalid portion"
            }
            return item.label(share)
        }
        // Free text can be ambiguous. Show recipe amounts separately until linked.
        let mentions = ingredients.filter { item in
            !item.name.isEmpty && !item.amount.isEmpty && source.localizedCaseInsensitiveContains(item.name)
                && source.range(
                    of: "\\b" + NSRegularExpression.escapedPattern(for: item.name) + "\\b",
                    options: [.regularExpression, .caseInsensitive]) != nil
        }
        if mentions.isEmpty { return rendered }
        return rendered + "\nRecipe amounts: " + mentions.map { $0.label() }.joined(separator: ", ")
    }
    public var warnings: [String] {
        var problems = [String]()
        var totals = [Int: Double]()
        for (index, step) in steps.enumerated() {
            let prefix = "Step \(index+1): "
            for match in step.text.matches(of: /\[([0-9]+)(?::([^\]]+))?\]/) {
                guard let portion = Portion(String(match.0)) else {
                    problems.append(prefix + "Invalid portion")
                    continue
                }
                guard ingredients.contains(where: { $0.id == portion.id && !$0.name.isEmpty }) else {
                    problems.append(prefix + "Missing ingredient " + String(match.0))
                    continue
                }
                totals[portion.id, default: 0] += portion.share
            }
            for match in step.text.matches(of: /\[v([0-9]+)\]/)
            where !values.contains(where: { $0.id == Int(match.1) }) {
                problems.append(prefix + "Missing tracked value " + String(match.0))
            }
            for item in ingredients
            where !item.name.isEmpty
                && step.text.range(
                    of: "\\b" + NSRegularExpression.escapedPattern(for: item.name) + "\\b",
                    options: [.regularExpression, .caseInsensitive]) != nil
            { problems.append(prefix + "Check unlinked mention of " + item.name) }
        }
        for item in ingredients where totals[item.id, default: 0] > 1.00000001 {
            problems.append("More than 100% allocated for " + item.name)
        }
        return problems
    }
    public func document(notes include: Bool) -> String {
        var lines = [label, "Yield: " + yieldAmount + " " + yieldUnit, "", "INGREDIENTS"]
        for section in layout.sections {
            if section.id != 0 { lines.append(section.label) }
            lines += section.rows.map {
                [$0.label(), $0.prep, $0.component?.number.map { "batch #\($0)" } ?? ""].filter {
                    !$0.isEmpty
                }
                .joined(separator: " · ")
            }
        }
        if !values.isEmpty {
            lines +=
                ["", "TRACKED VALUES"]
                + values.map { [$0.name, $0.label].filter { !$0.isEmpty }.joined(separator: ": ") }
        }
        lines += ["", "METHOD"] + steps.enumerated().map { "\($0.offset+1). " + render($0.element.text) }
        if include {
            func list(_ text: String) -> [String] { Bullets.items(text).map { "• " + $0 } }
            if let plan, !Bullets.items(plan).isEmpty {
                lines += ["", "CHANGES FOR THIS BATCH"] + list(plan)
            }
            lines +=
                ["", "COOKING NOTES"] + list(notes) + ["", "TRY NEXT TIME"] + list(next) + ["", "TASTINGS"]
            for tasting in tastings {
                lines.append(tasting.date.formatted())
                lines += list(tasting.notes)
            }
        }
        return lines.joined(separator: "\n")
    }
}
public struct Recipe: Codable, Identifiable, Equatable, Sendable {
    public var id = UUID(), name = "", tags = "", favorite = false, archived = false
    public var batches = [Batch()], nextKey = 2
    /// A small JPEG shown beside the recipe name; nil shows the default illustration.
    public var picture: Data?
    /// A built-in drawing's raw value, chosen in the picture picker. Nil picks one from the name.
    public var art: String?
    private var highestDeletedNumber: Int?
    public mutating func deleteBatch(_ id: UUID) {
        guard let index = batches.firstIndex(where: { $0.id == id }) else { return }
        let removed = batches.remove(at: index)
        highestDeletedNumber = max(highestDeletedNumber ?? 0, removed.number)
        for i in batches.indices where batches[i].parent == id {
            batches[i].parent = nil
        }
        if batches.isEmpty {
            var draft = Batch()
            draft.number = nextBatchNumber
            batches = [draft]
        }
    }
    private var nextBatchNumber: Int {
        let highest = max(highestDeletedNumber ?? 0, batches.map(\.number).max() ?? 0)
        if highest < Int.max - 1 { return highest + 1 }
        let used = Set(batches.map(\.number))
        return (1...).first { !used.contains($0) }!
    }
    public init(_ name: String = "") { self.name = name }
    public var latest: Batch { batches.last! }
    /// The batch a batch was started from, or the one before it when that is unknown.
    public func base(of batch: Batch) -> Batch? {
        if let parent = batch.parent, let found = batches.first(where: { $0.id == parent }) { return found }
        guard let index = batches.firstIndex(where: { $0.id == batch.id }), index > 0 else { return nil }
        return batches[index - 1]
    }
    public mutating func duplicate(_ original: Batch? = nil, factor: Double = 1) {
        let source = original ?? latest
        var b = source.scaled(factor)
        b.plan = source.next.isEmpty ? nil : source.next
        b.parent = b.id
        b.id = UUID()
        b.date = Date()
        b.number = nextBatchNumber
        b.title = factor == 1 ? "" : Amount.show(factor) + "×"
        b.notes = ""
        b.next = ""
        b.tastings = [Tasting()]
        batches.append(b)
    }
}
public struct Backup: Codable, Sendable {
    public var version = 1, recipes: [Recipe]
    /// Absent in backups made before ingredient notes; restoring those keeps the current notes.
    public var ingredients: [IngredientNote]?
    public init(_ recipes: [Recipe], ingredients: [IngredientNote]? = nil) {
        self.recipes = recipes
        self.ingredients = ingredients
    }
    public static func read(_ data: Data) throws -> Backup {
        let backup = try JSONDecoder().decode(Self.self, from: data)
        guard backup.version == 1, Set(backup.recipes.map(\.id)).count == backup.recipes.count else {
            throw CocoaError(.fileReadCorruptFile)
        }
        if let notes = backup.ingredients, Set(notes.map(\.id)).count != notes.count {
            throw CocoaError(.fileReadCorruptFile)
        }
        for r in backup.recipes {
            var preceding = Set<UUID>()
            for batch in r.batches {
                if let parent = batch.parent, !preceding.contains(parent) {
                    throw CocoaError(.fileReadCorruptFile)
                }
                preceding.insert(batch.id)
            }
            guard Set(r.batches.map(\.number)).count == r.batches.count,
                Set(r.batches.flatMap { $0.ingredients.map(\.id) }).isDisjoint(
                    with: r.batches.flatMap { $0.values.map(\.id) })
            else { throw CocoaError(.fileReadCorruptFile) }
            let ids = Set(r.batches.map(\.id))
            guard !ids.isEmpty, ids.count == r.batches.count,
                r.nextKey > 0, r.nextKey < Int.max - 1,
                r.batches.allSatisfy({ b in
                    b.validHeaders && b.number > 0 && b.number < Int.max
                        && (b.parent.map(ids.contains) ?? true)
                        && b.ingredients.allSatisfy { $0.id > 0 && $0.id < r.nextKey }
                        && b.values.allSatisfy { $0.id > 0 && $0.id < r.nextKey }
                        && Set(b.values.map(\.id)).count == b.values.count
                        && Set(b.ingredients.map(\.id)).count == b.ingredients.count
                        && Set(b.steps.map(\.id)).count == b.steps.count
                        && Set(b.tastings.map(\.id)).count == b.tastings.count
                })
            else { throw CocoaError(.fileReadCorruptFile) }
        }
        return backup
    }
}

/// Ingredient text uses sentence case: the first letter is capitalized and the rest is kept as typed,
/// so names such as "MSG" and "Red Sichuan peppercorns" stay intact.
public enum Casing {
    public static func sentence(_ text: String) -> String {
        guard let first = text.first, first.isLowercase else { return text }
        return first.uppercased() + text.dropFirst()
    }
}

extension Ingredient {
    public var normalizedCase: Ingredient {
        var copy = self
        copy.name = Casing.sentence(name)
        copy.prep = Casing.sentence(prep)
        copy.group = Casing.sentence(group)
        return copy
    }
}

extension Recipe {
    /// Applies sentence case to every batch's ingredients. Returns whether anything changed.
    @discardableResult public mutating func normalizeIngredientCase() -> Bool {
        var changed = false
        for b in batches.indices {
            let normalized = batches[b].ingredients.map(\.normalizedCase)
            if normalized != batches[b].ingredients {
                batches[b].ingredients = normalized
                changed = true
            }
            // Group headers are the source of group names whenever a batch has them.
            for h in batches[b].ingredientHeaders?.indices ?? 0..<0 {
                let title = Casing.sentence(batches[b].ingredientHeaders![h].title)
                if title != batches[b].ingredientHeaders![h].title {
                    batches[b].ingredientHeaders![h].title = title
                    changed = true
                }
            }
        }
        return changed
    }
}
