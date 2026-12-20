import Foundation

public struct Portion: Equatable, Sendable {
    public let id: Int
    public let share: Double

    public init?(id: Int, share: Double) {
        guard share > 0, share <= 1 else { return nil }
        self.id = id
        self.share = share
    }
    public init?(_ token: String) {
        guard let match = token.wholeMatch(of: /\[([0-9]+)(?::([^\]]+))?\]/),
            let id = Int(match.1), let share = Amount.parse(String(match.2 ?? "1"))
        else { return nil }
        self.init(id: id, share: share)
    }
    public var token: String { share == 1 ? "[\(id)]" : "[\(id):\(Amount.show(share))]" }
    public func label(for item: Ingredient) -> String {
        guard share != 1, Amount.parse(item.amount) != nil else { return item.label(share) }
        return Amount.show(share) + " · " + item.label(share)
    }
}

extension Batch {
    public func allocated(_ id: Int, before stepID: UUID? = nil) -> Double {
        steps.prefix { $0.id != stepID }.reduce(0.0) { total, step in
            MethodToken.parse(step.text).reduce(total) { sum, token in
                guard case .ingredient(let ref) = token.kind, ref.id == id else { return sum }
                return sum + ref.share
            }
        }
    }
}
