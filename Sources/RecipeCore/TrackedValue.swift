import Foundation

/// A cooking variable such as oil temperature or steep time. Steps reference it as `[v12]`, so
/// Compare can diff it by identity like an ingredient. IDs come from the recipe's shared counter.
public struct TrackedValue: Codable, Identifiable, Equatable, Sendable {
    public enum Kind: String, Codable, CaseIterable, Sendable {
        case temperature, time, amount, text
        public var units: [String] {
            switch self {
            case .temperature: ["°F", "°C"]
            case .time: ["sec", "min", "hr"]
            case .amount, .text: []
            }
        }
    }
    public var id: Int
    public var name = "", kind = Kind.text, value = "", unit = ""
    public init(_ id: Int, _ name: String = "", kind: Kind = .text, _ value: String = "", _ unit: String = "")
    {
        self.id = id
        self.name = name
        self.kind = kind
        self.value = value
        self.unit = unit
    }
    public var token: String { "[v\(id)]" }
    public var label: String {
        if value.isEmpty { return "—" }
        if unit.isEmpty { return value }
        return value + (unit.hasPrefix("°") ? "" : " ") + unit
    }

    /// Reads a selected phrase such as "275°F", "15–20 minutes" or "2 tbsp" into a value.
    public static func guess(_ id: Int, from phrase: String) -> TrackedValue? {
        let text = phrase.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty, !text.contains("\u{fffc}"), !text.contains("[") else { return nil }
        let number = #"\d+(?:[.,]\d+)?(?:\s*[¼½¾⅓⅔⅛]|\s+\d+/\d+|/\d+)?"#
        let span = number + #"(?:\s*(?:[-–—]|to)\s*"# + number + ")?"
        func match(_ unit: String, anyCase: Bool = true) -> (String, String)? {
            let pattern = try? Regex("^(" + span + #")\s*"# + unit + "$")
            guard let pattern, let m = try? pattern.ignoresCase(anyCase).wholeMatch(in: text),
                let value = m.output[1].substring
            else { return nil }
            return (String(value), m.output[2].substring.map(String.init) ?? "")
        }
        // A bare lowercase "c" is more likely cups ("2 c"), so only an uppercase "C" or an "F" reads as a temperature.
        if let (value, unit) = match(#"(°\s*[FC]|degrees?\s+[FC])"#) ?? match("([FfC])", anyCase: false) {
            return TrackedValue(
                id, "Temperature", kind: .temperature, value, unit.uppercased().hasSuffix("C") ? "°C" : "°F")
        }
        if let (value, unit) = match(#"(seconds?|secs?|s|minutes?|mins?|m|hours?|hrs?|h)"#) {
            let short = ["s": "sec", "m": "min", "h": "hr"][String(unit.lowercased().prefix(1))] ?? unit
            return TrackedValue(id, "Time", kind: .time, value, short)
        }
        if let (value, unit) = match(#"(\p{L}[\p{L} .]*)?"#) {
            return TrackedValue(id, "", kind: .amount, value, unit)
        }
        return TrackedValue(id, "", kind: .text, text)
    }
}

extension Batch {
    public var values: [TrackedValue] {
        get { trackedValues ?? [] }
        set { trackedValues = newValue.isEmpty ? nil : newValue }
    }
    func renderValues(_ source: String) -> String {
        source.replacing(/\[v([0-9]+)\]/) { match in
            values.first { $0.id == Int(match.1) }?.label ?? "⚠ Missing value"
        }
    }
}
