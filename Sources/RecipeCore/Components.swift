import Foundation

/// An ingredient made from another recipe. Records the specific batch used, because bulk-made
/// components are often not the newest version. The number is kept for display and comparison.
public struct ComponentLink: Codable, Equatable, Sendable {
    public var recipe: UUID
    public var batch: UUID?
    public var number: Int?
    public init(recipe: UUID, batch: BatchRef?) {
        self.recipe = recipe
        self.batch = batch?.id
        number = batch?.number
    }
}

public struct BatchRef: Equatable, Sendable, Identifiable {
    public let id: UUID
    public let number: Int
    public let date: Date
}

/// Cross-recipe links in both directions, rebuilt from the library and updated on each save.
public struct ComponentIndex: Sendable {
    public struct Use: Equatable, Sendable, Identifiable {
        public let recipe: UUID
        public let recipeName: String
        public let batch: BatchRef
        public let link: ComponentLink
        public var id: String { "\(batch.id)-\(link.recipe)-\(link.batch?.uuidString ?? "")" }
    }
    public private(set) var names = [UUID: String]()
    public private(set) var archived = Set<UUID>()
    /// Recipes by name, for choosing a component without touching the store.
    public private(set) var choices = [(id: UUID, name: String)]()
    public private(set) var batches = [UUID: [BatchRef]]()
    private var uses = [UUID: [Use]]()

    public init(_ recipes: [Recipe] = []) {
        for recipe in recipes { index(recipe) }
        sortChoices()
    }

    public mutating func update(_ recipe: Recipe) {
        index(recipe)
        sortChoices()
    }

    private mutating func sortChoices() {
        choices = names.filter { !archived.contains($0.key) }.map { (id: $0.key, name: $0.value) }.sorted {
            $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending
        }
    }

    private mutating func index(_ recipe: Recipe) {
        drop(recipe.id)
        names[recipe.id] = recipe.name
        if recipe.archived { archived.insert(recipe.id) }
        batches[recipe.id] = recipe.batches.map { BatchRef(id: $0.id, number: $0.number, date: $0.date) }
        for batch in recipe.batches {
            let ref = BatchRef(id: batch.id, number: batch.number, date: batch.date)
            var seen = Set<String>()
            for link in batch.ingredients.compactMap(\.component)
            where seen.insert("\(link.recipe) \(link.batch?.uuidString ?? "")").inserted {
                uses[link.recipe, default: []].append(
                    Use(recipe: recipe.id, recipeName: recipe.name, batch: ref, link: link))
            }
        }
    }

    public mutating func remove(_ id: UUID) {
        drop(id)
        sortChoices()
    }

    private mutating func drop(_ id: UUID) {
        names[id] = nil
        archived.remove(id)
        batches[id] = nil
        for key in uses.keys { uses[key]?.removeAll { $0.recipe == id } }
    }

    public func contains(_ link: ComponentLink) -> Bool {
        guard let choices = batches[link.recipe] else { return false }
        return link.batch.map { id in choices.contains { $0.id == id } } ?? false
    }
    public func latest(_ recipe: UUID) -> BatchRef? { batches[recipe]?.last }

    /// Dish batches that used this component batch, newest first.
    public func uses(of recipe: UUID, batch: UUID) -> [Use] {
        (uses[recipe] ?? []).filter { $0.link.batch == batch }.sorted { $0.batch.date > $1.batch.date }
    }

    /// Points every linked ingredient at its component's newest batch.
    public func refresh(_ batch: inout Batch) {
        for i in batch.ingredients.indices {
            guard let link = batch.ingredients[i].component, let newest = latest(link.recipe) else {
                continue
            }
            batch.ingredients[i].component = ComponentLink(recipe: link.recipe, batch: newest)
        }
    }
}
