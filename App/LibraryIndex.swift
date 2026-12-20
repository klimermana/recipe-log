import AppKit
import SwiftUI
import UniformTypeIdentifiers

#if SWIFT_PACKAGE
    import RecipeCore
#endif

extension Journal {
    var filtered: [Record] {
        records.filter { record in
            guard record.archived == (filter == .archive), filter != .favorites || record.favorite else {
                return false
            }
            return search.isEmpty || record.name.localizedCaseInsensitiveContains(search)
                || record.tags.localizedCaseInsensitiveContains(search)
                || record.names.contains { $0.localizedCaseInsensitiveContains(search) }
        }
    }

    func recipes(using name: String) -> [Record] {
        let key = IngredientNotebook.key(name)
        return records.filter { r in r.names.contains { IngredientNotebook.key($0) == key } }
    }

}

enum LibraryFilter: String, CaseIterable {
    case all = "All"
    case favorites = "Favorites"
    case archive = "Archive"
}

extension Journal {
    private static let recentBatchCount = 3

    func sidebarBatches(showingAll: Bool) -> [Batch] {
        let newestFirst = recipe.batches.reversed()
        if showingAll { return Array(newestFirst) }
        var recent = Array(newestFirst.prefix(Self.recentBatchCount))
        if !recent.contains(where: { $0.id == selected }),
            let older = recipe.batches.first(where: { $0.id == selected })
        {
            recent.append(older)
        }
        return recent
    }
}
