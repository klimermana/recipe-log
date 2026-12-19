import Foundation

public struct Catalog: Sendable {
    private struct Entry: Sendable {
        var name: String
        var terms: [String]
        init(_ name: String, aliases: [String] = []) {
            self.name = name
            terms = ([name] + aliases).map(Catalog.key)
        }
    }
    private let entries: [Entry]
    public static let shared = Catalog()
    public init(extra: [String] = []) {
        #if SWIFT_PACKAGE
            let resources = Bundle.module
        #else
            let resources = Bundle.main
        #endif
        let data =
            resources.url(forResource: "Ingredients", withExtension: "txt").flatMap {
                try? String(contentsOf: $0, encoding: .utf8)
            } ?? ""
        entries = (extra + data.components(separatedBy: .newlines)).compactMap { line in
            let names = line.split(separator: "|").map(String.init)
            guard let first = names.first else { return nil }
            return Entry(first, aliases: Array(names.dropFirst()))
        }
    }
    static func key(_ s: String) -> String {
        s.folding(options: [.caseInsensitive, .diacriticInsensitive], locale: Locale(identifier: "en_US"))
    }
    public func matches(_ query: String, recent: [String] = []) -> [String] {
        let q = Self.key(query.trimmingCharacters(in: .whitespacesAndNewlines))
        guard !q.isEmpty else { return [] }
        let chars = Array(q)
        let budget = chars.count < 4 ? 0 : chars.count < 7 ? 1 : 2
        let word = " " + q

        func rank(_ term: String, alias: Bool) -> Int? {
            if term == q { return 0 }
            if term.hasPrefix(q) { return alias ? 2 : 1 }
            if term.contains(word) { return 2 }
            if term.contains(q) { return 3 }
            guard budget > 0 else { return nil }
            let candidate = Array(term)
            var best: Int?
            for start in candidate.indices where start == 0 || candidate[start - 1].isWhitespace {
                if let distance = Self.prefixDistance(chars[...], candidate[start...], budget) {
                    if distance <= 1 { return 4 }
                    best = 5
                }
            }
            return best
        }

        // Within a quality tier, preserve recent order, then catalog order.
        var buckets = Array(repeating: [Entry](), count: 6)
        func consider(_ entry: Entry) {
            let scores = entry.terms.enumerated().compactMap { index, term in rank(term, alias: index != 0) }
            if let score = scores.min(), buckets[score].count < 6 {
                if !buckets[score].contains(where: { $0.terms[0] == entry.terms[0] }) {
                    buckets[score].append(entry)
                }
            }
        }
        for name in recent { consider(Entry(name)) }
        for entry in entries { consider(entry) }
        var seen = Set<String>()
        var results = [String]()
        for entry in buckets.joined() where seen.insert(entry.terms[0]).inserted {
            results.append(entry.name)
            if results.count == 6 { break }
        }
        return results
    }

    // Bounded Damerau-Levenshtein on a prefix. Unfinished suffixes are free.
    // Branch only at mismatches, with at most two edits per query.
    private static func prefixDistance(
        _ query: ArraySlice<Character>, _ term: ArraySlice<Character>, _ remaining: Int
    ) -> Int? {
        guard query.count <= term.count + remaining else { return nil }
        var q = query
        var t = term
        while let first = q.first, first == t.first {
            q = q.dropFirst()
            t = t.dropFirst()
        }
        if q.isEmpty { return 0 }
        guard remaining > 0 else { return nil }
        if t.isEmpty { return q.count }
        let rest = q.dropFirst()
        let tail = t.dropFirst()
        let limit = remaining - 1
        var best = remaining + 1
        if q.first == tail.first && t.first == rest.first,
            let cost = prefixDistance(rest.dropFirst(), tail.dropFirst(), limit)
        {
            best = cost + 1
        }
        if let cost = prefixDistance(rest, tail, limit) { best = min(best, cost + 1) }
        if let cost = prefixDistance(rest, t, limit) { best = min(best, cost + 1) }
        if let cost = prefixDistance(q, tail, limit) { best = min(best, cost + 1) }
        return best <= remaining ? best : nil
    }
}
