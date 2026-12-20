import Foundation

// Flat ingredients retain their permanent method reference numbers. Independent
// headers can share an offset, so an empty section survives saving and scaling.
struct IngredientHeader: Codable, Equatable, Sendable {
    var id: Int
    var title: String
    var offset: Int
}

public struct IngredientSection: Identifiable, Equatable, Sendable {
    public let id: Int
    public var title: String
    public var rows: [Ingredient]
    public var label: String { title.isEmpty ? "Ungrouped" : title }
}

extension Batch {
    var validHeaders: Bool {
        guard let headers = ingredientHeaders else { return true }
        var previous = 0
        var ids = Set<Int>()
        for header in headers {
            guard header.id > 0, header.id < Int.max, ids.insert(header.id).inserted,
                header.offset >= previous, header.offset <= ingredients.count
            else { return false }
            previous = header.offset
        }
        return true
    }

    /// Titled ingredient groups each step references, in ingredient order. Derived from links, so
    /// steps stay in one interleaved list without separate method sections.
    public var groupsByStep: [UUID: [String]] {
        var groupOf = [Int: Int]()
        let sections = layout.sections
        for (n, section) in sections.enumerated() where !section.title.isEmpty {
            for row in section.rows { groupOf[row.id] = n }
        }
        var result = [UUID: [String]]()
        for step in steps {
            let used = Set(
                MethodToken.parse(step.text).compactMap { token -> Int? in
                    guard case .ingredient(let portion) = token.kind else { return nil }
                    return groupOf[portion.id]
                })
            result[step.id] = used.sorted().map { sections[$0].title }
        }
        return result
    }
    public func groups(of step: Step) -> [String] {
        var copy = self
        copy.steps = [step]
        return copy.groupsByStep[step.id] ?? []
    }
    public var stepGroups: [String] {
        let used = Set(groupsByStep.values.joined())
        return layout.sections.map(\.title).filter(used.contains)
    }

    public var layout: IngredientLayout {
        get { IngredientLayout(ingredients, headers: ingredientHeaders) }
        set {
            var rows = [Ingredient]()
            var headers = [IngredientHeader]()
            for section in newValue.sections {
                if section.id != 0 {
                    headers.append(IngredientHeader(id: section.id, title: section.title, offset: rows.count))
                }
                for var ingredient in section.rows {
                    // Keep older exports and comparison labels readable.
                    ingredient.group = section.title
                    rows.append(ingredient)
                }
            }
            ingredientHeaders = headers
            ingredients = rows
        }
    }
}

public struct IngredientLayout: Equatable, Sendable {
    public private(set) var sections = [IngredientSection(id: 0, title: "", rows: [])]

    init(_ rows: [Ingredient], headers: [IngredientHeader]?) {
        if let headers {
            var start = 0
            for header in headers {
                let end = min(rows.count, max(start, header.offset))
                sections[sections.count - 1].rows = Array(rows[start..<end])
                sections.append(IngredientSection(id: header.id, title: header.title, rows: []))
                start = end
            }
            sections[sections.count - 1].rows = Array(rows[start...])
        } else {
            // Old batches store a repeated label on each row. Preserve every run
            // in place, including disjoint runs that happen to have the same name.
            for row in rows {
                if sections.last?.title != row.group {
                    sections.append(IngredientSection(id: sections.count, title: row.group, rows: []))
                }
                sections[sections.count - 1].rows.append(row)
            }
        }
    }

    @discardableResult public mutating func addGroup(_ title: String, including ids: Set<Int> = []) -> Int {
        var key = 1
        let used = Set(sections.map(\.id))
        while used.contains(key) { key += 1 }
        sections.append(IngredientSection(id: key, title: Casing.sentence(title), rows: []))
        move(ids, to: key)
        return key
    }
    public mutating func rename(_ id: Int, to title: String) {
        guard id != 0, let i = sections.firstIndex(where: { $0.id == id }) else { return }
        sections[i].title = title
    }
    public mutating func removeGroup(_ id: Int) {
        guard id != 0, let i = sections.firstIndex(where: { $0.id == id }) else { return }
        let rows = sections.remove(at: i).rows
        sections[0].rows.append(contentsOf: rows)
    }
    public mutating func moveGroup(_ id: Int, before target: Int?) {
        guard id != 0, target != id, target != 0, let start = sections.firstIndex(where: { $0.id == id })
        else { return }
        let end = sections.firstIndex { $0.id == target } ?? sections.count
        let group = sections.remove(at: start)
        sections.insert(group, at: start < end ? end - 1 : end)
    }
    public mutating func add(_ row: Ingredient, to group: Int) {
        guard let i = sections.firstIndex(where: { $0.id == group }) else { return }
        sections[i].rows.append(row)
    }
    public mutating func remove(_ ids: Set<Int>) {
        for index in sections.indices { sections[index].rows.removeAll { ids.contains($0.id) } }
    }
    public mutating func move(_ ids: Set<Int>, to group: Int, before target: Int? = nil) {
        guard !ids.isEmpty, let destination = sections.firstIndex(where: { $0.id == group }) else { return }
        let rows = sections[destination].rows
        let end = rows.firstIndex { $0.id == target } ?? rows.count
        guard target == nil || end < rows.count else { return }
        let index = rows[..<end].filter { !ids.contains($0.id) }.count
        let moved = sections.flatMap(\.rows).filter { ids.contains($0.id) }
        remove(ids)
        sections[destination].rows.insert(contentsOf: moved, at: index)
    }
    public mutating func nudge(_ ids: Set<Int>, up: Bool) {
        for index in sections.indices {
            var rows = sections[index].rows
            if !up { rows.reverse() }
            for i in rows.indices.dropFirst() where ids.contains(rows[i].id) && !ids.contains(rows[i - 1].id)
            {
                rows.swapAt(i, i - 1)
            }
            if !up { rows.reverse() }
            sections[index].rows = rows
        }
    }
}
