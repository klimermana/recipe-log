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
        try locked { try writeNotes(notebook) }
    }
    private func writeNotes(_ notebook: IngredientNotebook) throws {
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
            try automaticBackup(previous, original, kind: "Before restore", now: .now)
            if let notes = backup.ingredients { try writeNotes(IngredientNotebook(notes)) }
            do {
                for r in previous { transaction.delete(r) }
                for r in replacements { transaction.insert(r) }
                try transaction.save()
                refresh()
            } catch {
                if backup.ingredients != nil { try writeNotes(original) }
                throw error
            }
        }
    }
    public var backupDirectory: URL? {
        guard let lockURL else { return nil }
        return lockURL.deletingLastPathComponent().appendingPathComponent(
            String(lockURL.lastPathComponent.dropLast(5)) + "-backups", isDirectory: true)
    }
    public func backups() throws -> [URL] {
        guard let directory = backupDirectory, FileManager.default.fileExists(atPath: directory.path) else {
            return []
        }
        return try FileManager.default.contentsOfDirectory(
            at: directory, includingPropertiesForKeys: [.contentModificationDateKey]
        ).filter {
            $0.pathExtension == "json"
                && UUID(uuidString: String($0.deletingPathExtension().lastPathComponent.suffix(36))) != nil
        }.sorted { $0.lastPathComponent > $1.lastPathComponent }
    }
    private func encoded(_ records: [Record], notes: IngredientNotebook?) throws -> Data {
        let data = try JSONEncoder().encode(Backup(records.map { try $0.load() }, ingredients: notes?.sorted))
        _ = try Backup.read(data)
        return data
    }
    public func export(recipesOnly: Bool = false, recipeID: UUID? = nil) throws -> Data {
        try locked {
            let records = try ModelContext(container).fetch(FetchDescriptor<Record>())
            if let recipeID {
                guard let record = records.first(where: { $0.key == recipeID }) else {
                    throw CocoaError(.fileNoSuchFile)
                }
                return try encoded([record], notes: nil)
            }
            return try encoded(records, notes: recipesOnly ? nil : ingredientNotes())
        }
    }
    public func recover(_ recipe: Recipe) throws {
        try locked {
            var copy = recipe
            let fresh = ModelContext(container)
            if try fresh.fetch(FetchDescriptor<Record>()).contains(where: { $0.key == recipe.id }) {
                copy.id = UUID()
                copy.name += " (recovered)"
                let ids = Dictionary(uniqueKeysWithValues: copy.batches.map { ($0.id, UUID()) })
                for index in copy.batches.indices {
                    let batch = copy.batches[index]
                    copy.batches[index].id = ids[batch.id]!
                    copy.batches[index].parent = batch.parent.flatMap { ids[$0] }
                }
            }
            let record = Record()
            try record.update(copy)
            context.insert(record)
            try commit()
        }
    }
    private func automaticBackup(_ records: [Record], _ notes: IngredientNotebook, kind: String, now: Date)
        throws
    {
        guard let directory = backupDirectory else { return }
        let manager = FileManager.default
        try manager.createDirectory(at: directory, withIntermediateDirectories: true)
        let stamp = now.ISO8601Format().replacingOccurrences(of: ":", with: "-")
        let url = directory.appendingPathComponent("\(kind) \(stamp) \(UUID()).json")
        try encoded(records, notes: notes).write(to: url, options: .atomic)
        try manager.setAttributes([.modificationDate: now], ofItemAtPath: url.path)
        if kind != "Before restore" {
            for old in try backups().filter({ $0.lastPathComponent.hasPrefix(kind + " ") }).dropFirst(
                kind == "Daily" ? 7 : 4)
            {
                try manager.removeItem(at: old)
            }
        }
    }
    public func backUpIfDue(now: Date = .now) throws {
        guard backupDirectory != nil else { return }
        try locked {
            let files = try backups()
            for (kind, unit) in [("Daily", Calendar.Component.day), ("Weekly", .weekOfYear)] {
                if let last = files.first(where: { $0.lastPathComponent.hasPrefix(kind + " ") }),
                    let date = try last.resourceValues(forKeys: [.contentModificationDateKey])
                        .contentModificationDate,
                    Calendar.current.isDate(now, equalTo: date, toGranularity: unit)
                {
                    continue
                }
                let records = try ModelContext(container).fetch(FetchDescriptor<Record>())
                let notes = try ingredientNotes()
                if !records.isEmpty || !notes.notes.isEmpty {
                    try automaticBackup(records, notes, kind: kind, now: now)
                }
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
