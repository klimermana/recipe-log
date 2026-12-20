import Foundation

public struct CookingTime: Equatable, Sendable {
    public let range: NSRange
    public let label: String
    public let seconds: TimeInterval
    public let isRange: Bool

    private static let words: [String: Double] = [
        "a": 1, "an": 1, "one": 1, "two": 2, "three": 3, "four": 4, "five": 5, "six": 6,
        "seven": 7, "eight": 8, "nine": 9, "ten": 10, "half": 0.5, "quarter": 0.25,
    ]
    private static let pattern: NSRegularExpression = {
        let n =
            #"(?:\d+(?:[.,]\d+)?\s*[¼½¾⅓⅔⅛⅜⅝⅞]|\d+(?:\s+\d+)?/\d+|\d+(?:[.,]\d+)?|[¼½¾⅓⅔⅛⅜⅝⅞]|(?:one|two|three|four|five|six|seven|eight|nine|ten|half|quarter|an?)\b)"#
        let unit = #"(seconds?|secs?|s|minutes?|mins?|m|hours?|hrs?|h|days?|d)"#
        let expression =
            #"(?:(?<![\p{L}\d.,/:])|(?<=\d[hm]))("# + n + #")(?:\s*(?:[-–—]|to)\s*("# + n
            + #"))?(?:\s+an?)?[\s-]*"# + unit + #"(?!\p{L})"#
        return try! NSRegularExpression(pattern: expression, options: .caseInsensitive)
    }()
    public static func find(in text: String) -> [Self] {
        let string = text as NSString
        let matches = pattern.matches(in: text, range: NSRange(location: 0, length: string.length))
        var result: [Self] = []
        var lastUnit: Double = 0
        for match in matches {
            func value(_ index: Int) -> Double? {
                guard match.range(at: index).location != NSNotFound else { return nil }
                let raw = string.substring(with: match.range(at: index)).lowercased()
                return words[raw] ?? Amount.parse(raw)
            }
            let unit = string.substring(with: match.range(at: 3)).lowercased()
            let factor: Double =
                switch unit.first {
                case "d": 86400
                case "h": 3600
                case "m": 60
                default: 1
                }
            guard let a = value(1), a > 0 else { continue }
            let b = value(2) ?? a
            guard b > 0, max(a, b) * factor <= 31_536_000 else { continue }
            var range = match.range
            var duration = min(a, b) * factor
            var isRange = a != b

            // Treat "1 hour and 30 minutes" as one countdown.
            if let last = result.last, !last.isRange, a == b {
                let start = NSMaxRange(last.range)
                let gap = string.substring(with: NSRange(location: start, length: range.location - start))
                    .trimmingCharacters(in: .whitespaces).lowercased()
                if ["-", "–", "—", "to"].contains(gap) {
                    result.removeLast()
                    duration = min(last.seconds, duration)
                    range = NSUnionRange(last.range, range)
                    isRange = true
                } else if lastUnit > factor && (gap.isEmpty || gap == "and") {
                    result.removeLast()
                    duration += last.seconds
                    range = NSUnionRange(last.range, range)
                }
            }
            result.append(
                Self(range: range, label: string.substring(with: range), seconds: duration, isRange: isRange))
            lastUnit = factor
        }
        return result
    }
}

public struct CookingTimer: Identifiable, Codable, Sendable {
    public let id: UUID
    public struct Source: Codable, Equatable, Sendable {
        public let batchID: UUID
        public let stepID: UUID
        let index: Int
        public init(batchID: UUID, stepID: UUID, index: Int) {
            self.batchID = batchID
            self.stepID = stepID
            self.index = index
        }
    }
    public let source: Source?
    public let recipe: String
    public let batch: Int
    public let step: Int
    public let instruction: String
    public let duration: String
    public private(set) var end: Date

    public private(set) var paused: Date?

    public private(set) var finished = false

    public init(
        recipe: String, batch: Int, step: Int, instruction: String, time: CookingTime, source: Source? = nil,
        now: Date = .now
    ) {
        id = UUID()
        self.source = source
        self.recipe = recipe
        self.batch = batch
        self.step = step
        self.instruction = instruction
        duration =
            time.isRange
            ? Duration.seconds(time.seconds).formatted(
                .units(allowed: [.hours, .minutes, .seconds], width: .wide)) : time.label
        end = now.addingTimeInterval(time.seconds)

    }
    public var nextAlert: Date? {
        if paused != nil || finished { return nil }
        return end
    }
    public mutating func advance(at date: Date) -> Bool {
        guard let nextAlert, date >= nextAlert else { return false }
        finished = true
        return true
    }
    public mutating func extend(at date: Date) {
        end = max(end, paused ?? date).addingTimeInterval(60)
        finished = false
    }
    public mutating func togglePause(at date: Date) {
        guard !finished else { return }
        if let paused {
            let delay = date.timeIntervalSince(paused)
            end = end.addingTimeInterval(delay)

            self.paused = nil
        } else if date < end {
            paused = date
        }
    }
    public func remaining(at now: Date) -> Int {
        Int(ceil(max(0, end.timeIntervalSince(paused ?? now))))
    }
}
