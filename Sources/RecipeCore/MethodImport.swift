import Foundation

/// A narrow update that can only fill a blank method on the original batch.
public struct MethodImport: Codable, Sendable {
    public let recipeID: UUID
    public let batchID: UUID
    public let ingredients: [Ingredient]
    public let steps: [String]

    public init(recipe: Recipe, batch: Batch, steps: [String]) {
        recipeID = recipe.id
        batchID = batch.id
        ingredients = batch.ingredients
        self.steps = steps
    }

    public enum Failure: LocalizedError {
        case missing, changed, populated, invalid
        public var errorDescription: String? {
            switch self {
            case .missing: "The original recipe or batch could not be found."
            case .changed:
                "The ingredients have changed. Prepare the method again with the current ingredient list."
            case .populated: "This batch already has a method. No steps were changed."
            case .invalid: "The method has an empty step or an invalid ingredient reference."
            }
        }
    }

    public func apply(to recipe: inout Recipe) throws {
        guard recipe.id == recipeID, let index = recipe.batches.firstIndex(where: { $0.id == batchID }) else {
            throw Failure.missing
        }
        let batch = recipe.batches[index]
        // Files made before sentence case still match the batch they were made from.
        guard batch.ingredients.map(\.normalizedCase) == ingredients.map(\.normalizedCase) else {
            throw Failure.changed
        }
        guard batch.steps.allSatisfy({ $0.text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty })
        else { throw Failure.populated }
        guard !steps.isEmpty else { throw Failure.invalid }
        for text in steps {
            let rendered = batch.render(text)
            guard !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
                !rendered.contains("⚠"), !rendered.contains("["), !rendered.contains("]")
            else { throw Failure.invalid }
        }
        recipe.batches[index].steps = steps.map(Step.init)
    }
}
