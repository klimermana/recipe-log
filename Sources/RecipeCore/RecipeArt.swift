import Foundation

/// The built-in drawing a recipe shows until it has a picture. A recipe can pick one; otherwise it is
/// chosen from the name and tags. Raw values are stored in recipes, so never rename a case.
public enum RecipeArt: String, CaseIterable, Sendable {
    case bowl, chili, bread, sweet, cookie, pizza, pasta, dumpling, taco, salad, fish, poultry, egg
    case cheese, mushroom, lemon, jar, drink, mug, herb

    public var title: String {
        switch self {
        case .bowl: "Soup bowl"
        case .chili: "Chili pepper"
        case .bread: "Loaf"
        case .sweet: "Cupcake"
        case .cookie: "Cookie"
        case .pizza: "Pizza"
        case .pasta: "Pasta"
        case .dumpling: "Dumpling"
        case .taco: "Taco"
        case .salad: "Salad"
        case .fish: "Fish"
        case .poultry: "Drumstick"
        case .egg: "Egg"
        case .cheese: "Cheese"
        case .mushroom: "Mushroom"
        case .lemon: "Lemon"
        case .jar: "Jar"
        case .drink: "Cocktail"
        case .mug: "Mug"
        case .herb: "Herbs"
        }
    }

    /// Checked in order, so specific dishes win over broad words: "pizza dough" is a pizza.
    static let words: [(RecipeArt, [String])] = [
        (.pizza, ["pizza", "calzone", "flatbread pizza"]),
        (
            .dumpling,
            [
                "dumpling", "dumplings", "gyoza", "potsticker", "potstickers", "wonton", "wontons", "bao",
                "pierogi", "momo", "momos", "xiaolongbao", "empanada", "empanadas",
            ]
        ),
        (.taco, ["taco", "tacos", "burrito", "burritos", "quesadilla", "enchilada", "enchiladas", "fajita"]),
        (
            .cookie,
            ["cookie", "cookies", "biscotti", "shortbread", "snickerdoodle", "snickerdoodles", "macaron"]
        ),
        (
            .sweet,
            [
                "cake", "cupcake", "cupcakes", "brownie", "brownies", "pie", "tart", "dessert", "muffin",
                "muffins", "pudding", "custard", "ice cream", "cheesecake", "fudge", "candy", "caramel",
                "frosting", "meringue", "donut", "doughnut", "scone", "scones", "sorbet", "gelato", "mousse",
            ]
        ),
        (
            .bread,
            [
                "bread", "loaf", "sourdough", "focaccia", "baguette", "brioche", "bagel", "bagels", "dough",
                "rolls", "buns", "ciabatta", "challah", "pita", "naan", "flatbread", "biscuits", "levain",
            ]
        ),
        (
            .bowl,
            [
                "soup", "stock", "broth", "ramen", "pho", "stew", "chowder", "bisque", "noodle soup",
                "curry", "congee", "porridge", "dashi", "consommé", "udon", "laksa", "gumbo",
                "chili con carne",
            ]
        ),
        (
            .pasta,
            [
                "pasta", "spaghetti", "linguine", "fettuccine", "penne", "rigatoni", "lasagna", "lasagne",
                "carbonara", "bolognese", "ragu", "ragù", "gnocchi", "ravioli", "noodles", "lo mein",
                "pad thai",
            ]
        ),
        (
            .drink,
            [
                "cocktail", "margarita", "negroni", "martini", "spritz", "punch", "lemonade", "smoothie",
                "shrub", "syrup", "soda", "kombucha", "sangria", "mocktail", "juice", "liqueur",
            ]
        ),
        (.mug, ["coffee", "tea", "latte", "chai", "cocoa", "hot chocolate", "cold brew", "espresso"]),
        (
            .jar,
            [
                "pickle", "pickles", "pickled", "jam", "jelly", "preserves", "chutney", "kimchi",
                "sauerkraut",
                "ferment", "fermented", "marmalade", "relish", "confit", "compote",
            ]
        ),
        (
            .poultry,
            [
                "chicken", "turkey", "duck", "wings", "drumsticks", "thighs", "roast", "pork", "beef", "lamb",
                "steak", "brisket", "ribs", "meatballs", "burger", "burgers", "sausage", "bbq", "barbecue",
            ]
        ),
        (
            .chili,
            [
                "chili", "chilli", "chile", "pepper", "peppers", "hot sauce", "salsa", "harissa", "sambal",
                "gochujang", "sriracha", "jalapeño", "jalapeno", "habanero", "spicy", "zhug", "nduja",
            ]
        ),
        (.salad, ["salad", "slaw", "coleslaw", "greens", "tabbouleh", "caesar", "vinaigrette"]),
        (
            .fish,
            [
                "fish", "salmon", "tuna", "cod", "trout", "halibut", "mackerel", "sardine", "sardines",
                "seafood", "shrimp", "prawn", "prawns", "crab", "lobster", "ceviche", "sushi", "poke",
            ]
        ),
        (
            .egg,
            ["egg", "eggs", "omelette", "omelet", "frittata", "quiche", "shakshuka", "ajitama", "tamago"]
        ),
        (.cheese, ["cheese", "fondue", "mac and cheese", "queso", "ricotta", "paneer", "mozzarella"]),
        (.mushroom, ["mushroom", "mushrooms", "risotto", "truffle", "shiitake", "porcini"]),
        (.lemon, ["lemon", "lime", "citrus", "orange", "yuzu", "grapefruit", "limoncello"]),
    ]

    /// Nil for nil or "auto"; throws for a name that is not a drawing.
    public static func named(_ name: String?) throws -> RecipeArt? {
        guard let name, name.lowercased() != "auto" else { return nil }
        guard let art = RecipeArt(rawValue: name.lowercased()) else { throw SpecError.unknownArt(name) }
        return art
    }

    /// One pattern per kind, compiled once: the picture is redrawn on every recipe edit.
    private static let patterns: [(RecipeArt, NSRegularExpression)] = words.map {
        art, list in
        let alternatives = list.map { NSRegularExpression.escapedPattern(for: $0) }.joined(separator: "|")
        return (art, try! NSRegularExpression(pattern: "(^|[^\\p{L}])(" + alternatives + ")($|[^\\p{L}])"))
    }

    /// The first kind whose word appears as a whole word in the name, then in the tags; otherwise herbs.
    /// Hyphens and repeated spaces count as one space, so "ice-cream" matches "ice cream".
    public static func of(name: String, tags: String = "") -> RecipeArt {
        for text in [name, tags] {
            let plain = text.lowercased().replacing(/[\s\-]+/, with: " ")
            let range = NSRange(plain.startIndex..., in: plain)
            for (art, pattern) in patterns where pattern.firstMatch(in: plain, range: range) != nil {
                return art
            }
        }
        return .herb
    }
}

extension Recipe {
    /// The chosen drawing, or the one that fits the name and tags.
    public var drawing: RecipeArt {
        art.flatMap(RecipeArt.init(rawValue:)) ?? RecipeArt.of(name: name, tags: tags)
    }
}
