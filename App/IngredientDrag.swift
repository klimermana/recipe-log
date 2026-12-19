import SwiftUI

#if SWIFT_PACKAGE
    import RecipeCore
#endif

// One coordinate space covers every section. Only the grip starts a drag;
// native field editors and unit menus never have to accept a drop.
enum IngredientDrag: Equatable {
    case rows(Set<Int>)
    case group(Int)
}

struct ListDrag: Equatable {
    var source: IngredientDrag
    var location: CGPoint
}

enum IngredientZone: Hashable {
    case header(Int)
    case row(Int, Int)
    case append(Int)
    case end

    var scrollID: String {
        switch self {
        case .header(let id): return "section-\(id)"
        case .row(_, let id): return "ingredient-\(id)"
        case .append(let id): return "append-\(id)"
        case .end: return "groups-end"
        }
    }

    func apply(_ source: IngredientDrag, to layout: inout IngredientLayout) {
        switch (source, self) {
        case (.group(let id), .header(let group)): layout.moveGroup(id, before: group)
        case (.group(let id), .end): layout.moveGroup(id, before: nil)
        case (.rows(let ids), .header(let group)):
            let first = layout.sections.first { $0.id == group }?.rows.first?.id
            layout.move(ids, to: group, before: first)
        case (.rows(let ids), .row(let group, let row)): layout.move(ids, to: group, before: row)
        case (.rows(let ids), .append(let group)): layout.move(ids, to: group)
        default: break
        }
    }

    // The lower half of a row inserts after it. A header accepts rows at
    // the start of its group even when there are no rows there yet.
    static func target(for drag: ListDrag, frames: [Self: CGRect]) -> Self? {
        let point = drag.location
        let ordered = frames.sorted { $0.value.minY < $1.value.minY }
        guard let first = ordered.first?.value, let last = ordered.last?.value,
            point.x >= first.minX - 8, point.x <= first.maxX + 8,
            point.y >= first.minY - 4, point.y <= last.maxY + 4
        else { return nil }
        switch drag.source {
        case .group:
            for (zone, rect) in ordered {
                if case .header(let id) = zone, id != 0, point.y <= rect.midY { return zone }
            }
            return frames[.end] == nil ? nil : .end
        case .rows:
            for (zone, rect) in ordered {
                switch zone {
                case .header where point.y <= rect.maxY: return zone
                case .row where point.y < rect.midY: return zone
                case .append where point.y <= rect.maxY: return zone
                default: continue
                }
            }
            return nil
        }
    }
}

struct IngredientFrames: PreferenceKey {
    static let defaultValue: [IngredientZone: CGRect] = [:]
    static func reduce(value: inout [IngredientZone: CGRect], nextValue: () -> [IngredientZone: CGRect]) {
        value.merge(nextValue(), uniquingKeysWith: { _, new in new })
    }
}

extension View {
    func ingredientZone(_ zone: IngredientZone) -> some View {
        background {
            GeometryReader { proxy in
                Color.clear.preference(
                    key: IngredientFrames.self, value: [zone: proxy.frame(in: .named("ingredient-list"))])
            }
        }.id(zone.scrollID)
    }
}
