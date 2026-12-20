import Foundation

/// A whole recipe written by a script or an agent, for the `recipe-cli` command. Ingredient IDs are
/// the recipe's permanent reference numbers: steps refer to them as `[3]` or `[3:⅓]`.
public struct RecipeSpec: Codable, Sendable {
    public var name: String
    public var tags: String?
    /// A built-in drawing such as "bowl"; see `RecipeArt`. Leave out to pick one from the name.
    public var art: String?
    public var batch: BatchSpec
}

public struct BatchSpec: Codable, Sendable {
    public var title: String?
    public var yieldAmount: String?
    public var yieldUnit: String?
    public var ingredients: [IngredientSpec]
    public var steps: [String]
    public var stepIDs: [UUID?]?
    public var notes: [String]?
    public var next: [String]?
    /// One dated tasting, as bullets.
    public var tasting: [String]?
}

public struct IngredientSpec: Codable, Sendable {
    public var id: Int
    public var name: String
    public var amount: String?
    public var unit: String?
    public var prep: String?
    public var group: String?
    /// Another recipe's name or ID. The row links to that recipe's newest batch.
    public var component: String?
}

public enum SpecError: LocalizedError, Equatable {
    case invalidStepIDs
    case emptyName
    case noIngredients
    case badID(Int)
    case duplicateID(Int)
    case unknownComponent(String)
    case ambiguousComponent(String)
    case badStep(Int, String)
    case existingName(String)
    case reusedID(Int, next: Int)
    case selfComponent
    case unknownArt(String)
    public var errorDescription: String? {
        switch self {
        case .invalidStepIDs: "Provide one step ID or null per step. IDs must be unique."
        case .emptyName: "The recipe needs a name."
        case .noIngredients: "The batch needs at least one ingredient."
        case .badID(let id): "Ingredient ID \(id) must be a positive whole number."
        case .duplicateID(let id): "Ingredient ID \(id) is used twice."
        case .unknownComponent(let name): "No recipe called \"\(name)\" to link as a component."
        case .ambiguousComponent(let name): "More than one recipe matches \"\(name)\". Use its ID."
        case .badStep(let n, let text): "Step \(n) has an empty step or an invalid reference: \(text)"
        case .existingName(let name): "A recipe called \"\(name)\" already exists."
        case .reusedID(let id, let next):
            "Ingredient ID \(id) belongs to an earlier ingredient or tracked value. Give a new ingredient an ID of \(next) or more."
        case .selfComponent: "A recipe cannot be a component of itself."
        case .unknownArt(let name):
            "No drawing called \"\(name)\". Choose one of: "
                + RecipeArt.allCases.map(\.rawValue).joined(separator: ", ") + "."
        }
    }
}

extension RecipeSpec {
    /// Builds a new recipe with one batch. `library` resolves component links.
    public func build(library: [Recipe]) throws -> Recipe {
        let name = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !name.isEmpty else { throw SpecError.emptyName }
        guard !library.contains(where: { $0.name.caseInsensitiveCompare(name) == .orderedSame }) else {
            throw SpecError.existingName(name)
        }
        var recipe = Recipe(name)
        recipe.tags = tags ?? ""
        recipe.art = try RecipeArt.named(art)?.rawValue
        recipe.batches[0] = try batch.fill(recipe.batches[0], library: library, owner: recipe.id)
        recipe.nextReferenceID = (recipe.batches[0].ingredients.map(\.id).max() ?? 0) + 1
        recipe.normalizeIngredientCase()
        return recipe
    }
}

extension BatchSpec {
    /// Adds this as a new batch started from the latest one, carrying its "Try next time".
    public func append(to recipe: inout Recipe, library: [Recipe]) throws {
        // Reference numbers are permanent: a new ingredient takes a fresh ID, as the app gives it.
        let earlier = recipe.batches.flatMap { b in b.ingredients.map { ($0.id, $0.name) } }
        for item in ingredients where item.id < recipe.nextReferenceID {
            let same = earlier.contains {
                $0.0 == item.id && $0.1.caseInsensitiveCompare(item.name) == .orderedSame
            }
            if !same && !recipe.latest.ingredients.contains(where: { $0.id == item.id }) {
                throw SpecError.reusedID(item.id, next: recipe.nextReferenceID)
            }
        }
        var next = recipe
        next.duplicate()
        let index = next.batches.count - 1
        next.batches[index] = try fill(next.batches[index], library: library, owner: recipe.id)
        next.nextReferenceID = max(
            next.nextReferenceID, (next.batches[index].ingredients.map(\.id).max() ?? 0) + 1)
        next.normalizeIngredientCase()
        recipe = next
    }

    func fill(_ base: Batch, library: [Recipe], owner: UUID) throws -> Batch {
        guard !ingredients.isEmpty else { throw SpecError.noIngredients }
        var seen = Set<Int>()
        for item in ingredients {
            guard item.id > 0, item.id < Int.max - 2 else { throw SpecError.badID(item.id) }
            guard seen.insert(item.id).inserted else { throw SpecError.duplicateID(item.id) }
        }
        // Rows of one group sit together, ungrouped rows first, groups in order of first use.
        var order = [""]
        for item in ingredients where !order.contains(item.group ?? "") { order.append(item.group ?? "") }
        let sorted = order.flatMap { group in ingredients.filter { ($0.group ?? "") == group } }
        var b = base
        b.title = title ?? ""
        b.yieldAmount = yieldAmount ?? ""
        b.yieldUnit = yieldUnit ?? ""
        b.notes = Bullets.join(notes ?? [])
        b.next = Bullets.join(next ?? [])
        var tastingEntry = Tasting()
        tastingEntry.notes = Bullets.join(tasting ?? [])
        b.tastings = [tastingEntry]
        b.ingredients = try sorted.map { item in
            var row = Ingredient(item.id, item.name, item.amount ?? "", item.unit ?? "")
            row.prep = item.prep ?? ""
            row.group = item.group ?? ""
            if let component = item.component { row.component = try link(component, library, owner: owner) }
            return row
        }
        b.ingredientHeaders = nil
        b.layout = b.layout
        let explicit = stepIDs?.compactMap { $0 } ?? []
        guard (stepIDs?.count ?? steps.count) == steps.count, Set(explicit).count == explicit.count else {
            throw SpecError.invalidStepIDs
        }
        var reserved = Set(explicit)
        b.steps = steps.enumerated().map { index, text in
            var step = Step(text)
            if let id = stepIDs?[index] {
                step.id = id
            } else if let previous = base.steps.first(where: { $0.text == text && !reserved.contains($0.id) })
            {
                step.id = previous.id
                reserved.insert(previous.id)
            }
            return step
        }
        if b.steps.isEmpty { b.steps = [Step()] }
        let referenced = Set(
            steps.flatMap(MethodToken.parse).compactMap { token -> Int? in
                if case .tracked(let id) = token.kind { return id }
                return nil
            })
        b.values = base.values.filter { referenced.contains($0.id) }
        for (n, text) in steps.enumerated() {
            guard b.accepts(text) else { throw SpecError.badStep(n + 1, text) }
        }
        return b
    }

    private func link(_ query: String, _ library: [Recipe], owner: UUID) throws -> ComponentLink {
        let matches = library.filter {
            $0.id.uuidString.caseInsensitiveCompare(query) == .orderedSame
                || $0.name.caseInsensitiveCompare(query) == .orderedSame
        }
        guard let target = matches.first else { throw SpecError.unknownComponent(query) }
        guard matches.count == 1 else { throw SpecError.ambiguousComponent(query) }
        guard target.id != owner else { throw SpecError.selfComponent }
        let newest = target.latest
        return ComponentLink(
            recipe: target.id, batch: BatchRef(id: newest.id, number: newest.number, date: newest.date))
    }
}
