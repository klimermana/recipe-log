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
    /// Replaced by `refresh()`, because a context keeps serving the rows it already fetched.
    private var context: ModelContext
    /// Posted by other processes, such as `recipe-cli`, after they change the store.
    public static let changed = Notification.Name("local.recipelog.journal.library-changed")
    /// The recipe changed in the store since it was loaded here, for example by `recipe-cli`.
    public struct Conflict: LocalizedError {
        public let name: String
        public var errorDescription: String? {
            "“\(name)” changed in the library since it was read. Nothing was saved; read it again and retry."
        }
    }
    /// Held around every check-and-write, so the app and `recipe-cli` never interleave a save.
    private let lockURL: URL?
    /// Ingredient notes live in a JSON file beside the store, so the SwiftData schema is unchanged.
    private let notesURL: URL?
    private var memoryNotes = IngredientNotebook()
    public init(memory: Bool = false, url: URL? = nil) throws {
        let schema = Schema(versionedSchema: LibraryV1.self)
        let config =
            url.map { ModelConfiguration("RecipeLog", schema: schema, url: $0, cloudKitDatabase: .none) }
            ?? ModelConfiguration(
                "RecipeLog", schema: schema, isStoredInMemoryOnly: memory, cloudKitDatabase: .none)
        container = try ModelContainer(for: schema, configurations: [config])
        context = ModelContext(container)
        notesURL =
            config.isStoredInMemoryOnly
            ? nil
            : config.url.deletingLastPathComponent().appendingPathComponent(
                config.url.lastPathComponent + "-ingredient-notes.json")
        lockURL =
            config.isStoredInMemoryOnly
            ? nil
            : config.url.deletingLastPathComponent().appendingPathComponent(
                config.url.lastPathComponent + "-lock")
        context.autosaveEnabled = false
    }
    private func locked<T>(_ body: () throws -> T) throws -> T {
        guard let lockURL else { return try body() }
        let fd = open(lockURL.path, O_CREAT | O_RDWR, 0o644)
        guard fd >= 0 else { throw CocoaError(.fileWriteNoPermission) }
        defer { close(fd) }
        guard flock(fd, LOCK_EX) == 0 else { throw CocoaError(.fileLocking) }
        return try body()
    }
    public func ingredientNotes() throws -> IngredientNotebook {
        guard let notesURL else { return memoryNotes }
        guard FileManager.default.fileExists(atPath: notesURL.path) else { return IngredientNotebook() }
        return try JSONDecoder().decode(IngredientNotebook.self, from: Data(contentsOf: notesURL))
    }
    public func save(_ notebook: IngredientNotebook) throws {
        guard let notesURL else {
            memoryNotes = notebook
            return
        }
        try JSONEncoder().encode(notebook).write(to: notesURL, options: .atomic)
    }
    public func records() throws -> [Record] {
        try context.fetch(FetchDescriptor<Record>(sortBy: [SortDescriptor(\.last, order: .reverse)]))
    }
    /// Drops cached rows so the next fetch reads what other processes saved.
    public func refresh() {
        context = ModelContext(container)
        context.autosaveEnabled = false
    }
    /// Saves a recipe. An existing record is only overwritten if the store still holds the data it
    /// was loaded with; otherwise this throws `Conflict` and changes nothing.
    public func save(_ recipe: Recipe, existing: Record?) throws {
        try locked {
            if let existing { try verify(existing) }
            let record = existing ?? Record()
            try record.update(recipe)
            if existing == nil { context.insert(record) }
            try commit()
        }
    }
    private func verify(_ existing: Record) throws {
        // A record from a context that `refresh()` replaced would save nothing.
        guard existing.modelContext === context else { throw Conflict(name: existing.name) }
        let key = existing.key
        let fresh = ModelContext(container)
        let stored = try fresh.fetch(FetchDescriptor<Record>(predicate: #Predicate { $0.key == key }))
        if stored.first?.data != existing.data { throw Conflict(name: existing.name) }
    }
    public func remove(_ record: Record) throws {
        try locked {
            try verify(record)
            context.delete(record)
            try commit()
        }
    }
    public func restore(_ data: Data) throws {
        let backup = try Backup.read(data)
        let replacements = try backup.recipes.map { recipe in
            let r = Record()
            try r.update(recipe)
            return r
        }
        try locked {
            let original = try ingredientNotes()
            let transaction = ModelContext(container)
            transaction.autosaveEnabled = false
            let previous = try transaction.fetch(FetchDescriptor<Record>())
            if let notes = backup.ingredients { try save(IngredientNotebook(notes)) }
            do {
                for r in previous { transaction.delete(r) }
                for r in replacements { transaction.insert(r) }
                try transaction.save()
                refresh()
            } catch {
                if backup.ingredients != nil { try save(original) }
                throw error
            }
        }
    }
    private func commit() throws {
        do { try context.save() } catch {
            context.rollback()
            throw error
        }
    }
}

/// Notes about an ingredient across all recipes: brands to use or avoid and anything else worth
/// remembering. Each field holds bullets, one per line.
public struct IngredientNote: Codable, Equatable, Sendable, Identifiable {
    public var name: String
    public var notes = "", use = "", avoid = ""
    public var id: String { IngredientNotebook.key(name) }
    public init(_ name: String) { self.name = name }
    enum CodingKeys: CodingKey { case name, notes, use, avoid }
    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        name = try c.decode(String.self, forKey: .name)
        notes = try c.decodeIfPresent(String.self, forKey: .notes) ?? ""
        use = try c.decodeIfPresent(String.self, forKey: .use) ?? ""
        avoid = try c.decodeIfPresent(String.self, forKey: .avoid) ?? ""
    }
    public var isEmpty: Bool { [notes, use, avoid].allSatisfy { Bullets.items($0).isEmpty } }
}

/// Ingredient notes keyed by name, ignoring case and surrounding spaces.
public struct IngredientNotebook: Codable, Equatable, Sendable {
    public private(set) var notes = [String: IngredientNote]()
    public init(_ list: [IngredientNote] = []) { for note in list { self[note.name] = note } }
    public static func key(_ name: String) -> String {
        name.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
    }
    public subscript(name: String) -> IngredientNote? {
        get { notes[Self.key(name)] }
        set { notes[Self.key(name)] = newValue.flatMap { $0.isEmpty ? nil : $0 } }
    }
    public var sorted: [IngredientNote] {
        notes.values.sorted { $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending }
    }
}
