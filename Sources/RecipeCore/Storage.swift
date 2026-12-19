import Foundation
import SwiftData

public enum LibraryV1: VersionedSchema {
    public static var versionIdentifier: Schema.Version { Schema.Version(1, 0, 0) }
    public static var models: [any PersistentModel.Type] { [Record.self] }
    @Model public final class Record {
        public var key = UUID()
        public var name = ""
        public var tags = ""
        public var archived = false
        public var favorite = false
        // Retired fields stay in the schema so existing stores open without a migration.
        public var draft = false
        public var count = 0
        public var rating: Int?
        public var last = Date()
        public var names = [String]()
        public var data = Data()
        public init() {}
        func update(_ recipe: Recipe) throws {
            data = try JSONEncoder().encode(recipe)
            key = recipe.id
            name = recipe.name
            tags = recipe.tags
            archived = recipe.archived
            favorite = recipe.favorite
            draft = false
            last = recipe.batches.map(\.date).max() ?? Date()
            count = recipe.batches.count
            rating = nil
            names = recipe.batches.reversed().flatMap { $0.ingredients.map(\.name) }.filter { !$0.isEmpty }
        }
        public func load() throws -> Recipe { try JSONDecoder().decode(Recipe.self, from: data) }
    }
}
public typealias Record = LibraryV1.Record
@MainActor public final class Library {
    public let container: ModelContainer
    private var context: ModelContext { container.mainContext }
    public init(memory: Bool = false, url: URL? = nil) throws {
        let schema = Schema(versionedSchema: LibraryV1.self)
        let config =
            url.map { ModelConfiguration("RecipeLog", schema: schema, url: $0, cloudKitDatabase: .none) }
            ?? ModelConfiguration(
                "RecipeLog", schema: schema, isStoredInMemoryOnly: memory, cloudKitDatabase: .none)
        container = try ModelContainer(for: schema, configurations: [config])
        context.autosaveEnabled = false
    }
    public func records() throws -> [Record] {
        try context.fetch(FetchDescriptor<Record>(sortBy: [SortDescriptor(\.last, order: .reverse)]))
    }
    public func save(_ recipe: Recipe, existing: Record?) throws {
        let record = existing ?? Record()
        try record.update(recipe)
        if existing == nil { context.insert(record) }
        try commit()
    }
    public func remove(_ record: Record) throws {
        context.delete(record)
        try commit()
    }
    public func restore(_ data: Data) throws {
        let backup = try Backup.read(data)
        let replacements = try backup.recipes.map { recipe in
            let r = Record()
            try r.update(recipe)
            return r
        }
        for r in try records() { context.delete(r) }
        for r in replacements { context.insert(r) }
        try commit()
    }
    private func commit() throws {
        do { try context.save() } catch {
            context.rollback()
            throw error
        }
    }
}
