import Foundation

public enum CookingUnits {
    public struct Group: Sendable {
        public let title: String
        public let units: [String]
    }
    private static let measures = [
        Group(title: "Weight", units: ["g", "kg", "mg", "oz", "lb"]),
        Group(title: "Volume", units: ["ml", "L", "tsp", "tbsp", "cup", "fl oz", "pt", "qt", "gal"]),
    ]
    private static let ingredients =
        measures + [
            Group(title: "Small amounts", units: ["pinch", "dash", "drop", "splash"]),
            Group(
                title: "Count",
                units: [
                    "piece", "clove", "slice", "sprig", "leaf", "stick", "bunch", "head", "stalk", "can",
                    "jar", "packet", "bag",
                ]),
        ]
    private static let yields =
        [
            Group(
                title: "Yield",
                units: ["servings", "portions", "pieces", "jars", "bottles", "loaves", "batches"])
        ] + measures

    public static func groups(forYield: Bool) -> [Group] { forYield ? yields : ingredients }

    // Map familiar spellings for display only. Keep unknown units and original data intact.
    private static let aliases: [String: String] = [
        "grams": "g", "gram": "g", "kilogram": "kg", "kilograms": "kg",
        "milliliters": "ml", "millilitres": "ml", "liter": "L", "liters": "L", "litres": "L",
        "teaspoon": "tsp", "teaspoons": "tsp", "tablespoon": "tbsp", "tablespoons": "tbsp",
        "ounces": "oz", "ounce": "oz", "pounds": "lb", "pound": "lb", "lbs": "lb",
        "cups": "cup", "cloves": "clove", "slices": "slice", "sprigs": "sprig", "pinches": "pinch",
    ]
    public static func selection(_ value: String, forYield: Bool) -> String {
        let key = value.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        let mapped = aliases[key] ?? key
        for group in groups(forYield: forYield) {
            if let unit = group.units.first(where: { $0.caseInsensitiveCompare(mapped) == .orderedSame }) {
                return unit
            }
        }
        return value
    }
}
