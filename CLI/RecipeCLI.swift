import Foundation
import RecipeCore

/// Reads and changes the Recipe Log library for scripts and agents. Writes go through `Library`, so
/// they are validated and stored exactly as the app stores them, and the open app reloads them.
@main enum RecipeCLI {
    @MainActor static func main() {
        do {
            print(try run(Array(CommandLine.arguments.dropFirst())))
        } catch {
            FileHandle.standardError.write(Data(("error: " + error.localizedDescription + "\n").utf8))
            exit(1)
        }
    }

    static let usage = """
        usage: recipe-cli [--store PATH] <command>
          list                                   recipes with their batch numbers, as JSON
          show <recipe> [batch]                  a recipe, or one batch, as JSON
          create <spec.json> [--dry-run]         add a recipe from a RecipeSpec file
          add-batch <recipe> <batch.json> [--dry-run]
                                                 add a batch from a BatchSpec file
          method <recipe> <batch> <steps.txt> [--dry-run]
                                                 fill a blank method, one step per line
        <recipe> is a name or ID. A file argument of - reads standard input.
        """

    enum Failure: LocalizedError {
        case usage
        case notFound(String)
        case ambiguous(String)
        case noBatch(Int)
        var errorDescription: String? {
            switch self {
            case .usage: RecipeCLI.usage
            case .notFound(let q): "No recipe matches \"\(q)\". Run list."
            case .ambiguous(let q): "More than one recipe matches \"\(q)\". Use its ID."
            case .noBatch(let n): "No batch #\(n). Run show to see the batch numbers."
            }
        }
    }

    @MainActor static func run(_ arguments: [String], stdin: () -> Data = readStandardInput) throws -> String
    {
        var args = arguments
        var store: URL?
        if let i = args.firstIndex(of: "--store") {
            guard i + 1 < args.count else { throw Failure.usage }
            store = URL(fileURLWithPath: args[i + 1])
            args.removeSubrange(i...(i + 1))
        }
        let dryRun = args.contains("--dry-run")
        args.removeAll { $0 == "--dry-run" }
        guard let command = args.first else { throw Failure.usage }
        let library = try Library(url: store)
        let records = try library.records()
        let recipes = try records.map { try $0.load() }
        func find(_ query: String) throws -> Record {
            let exact = records.filter {
                $0.key.uuidString.caseInsensitiveCompare(query) == .orderedSame
                    || $0.name.caseInsensitiveCompare(query) == .orderedSame
            }
            let matches =
                exact.isEmpty ? records.filter { $0.name.localizedCaseInsensitiveContains(query) } : exact
            guard let first = matches.first else { throw Failure.notFound(query) }
            guard matches.count == 1 else { throw Failure.ambiguous(query) }
            return first
        }
        func read(_ path: String) throws -> Data {
            path == "-" ? stdin() : try Data(contentsOf: URL(fileURLWithPath: path))
        }
        func save(_ recipe: Recipe, _ existing: Record?, batch: UUID) throws -> String {
            if !dryRun {
                try library.save(recipe, existing: existing)
            }
            // Only the default store is open in the app.
            if !dryRun && store == nil {
                DistributedNotificationCenter.default().postNotificationName(
                    Library.changed, object: nil, userInfo: nil, deliverImmediately: true)
            }
            let b = recipe.batches.first { $0.id == batch } ?? recipe.latest
            let warnings = b.warnings.map { "warning: " + $0 }
            return
                ([dryRun ? "Dry run, nothing saved." : "Saved.", "ID: \(recipe.id)", "", recipe.name]
                + [b.document(notes: true)] + warnings).joined(separator: "\n")
        }

        switch (command, args.count) {
        case ("list", 1):
            return try json(
                zip(records, recipes).map {
                    ListEntry(id: $0.key.uuidString, name: $0.name, batches: $1.batches.map(\.number))
                })
        case ("show", 2), ("show", 3):
            var recipe = try find(args[1]).load()
            recipe.picture = nil
            guard args.count == 3 else { return try json(recipe) }
            guard let n = Int(args[2]), let batch = recipe.batches.first(where: { $0.number == n }) else {
                throw Failure.noBatch(Int(args[2]) ?? 0)
            }
            return try json(batch)
        case ("create", 2):
            let spec = try JSONDecoder().decode(RecipeSpec.self, from: read(args[1]))
            let recipe = try spec.build(library: recipes)
            return try save(recipe, nil, batch: recipe.latest.id)
        case ("add-batch", 3):
            let record = try find(args[1])
            let spec = try JSONDecoder().decode(BatchSpec.self, from: read(args[2]))
            var recipe = try record.load()
            try spec.append(to: &recipe, library: recipes)
            return try save(recipe, record, batch: recipe.latest.id)
        case ("method", 4):
            let record = try find(args[1])
            var recipe = try record.load()
            guard let n = Int(args[2]), let batch = recipe.batches.first(where: { $0.number == n }) else {
                throw Failure.noBatch(Int(args[2]) ?? 0)
            }
            let text = String(decoding: try read(args[3]), as: UTF8.self)
            let steps = Bullets.items(text)
            try MethodImport(recipe: recipe, batch: batch, steps: steps).apply(to: &recipe)
            return try save(recipe, record, batch: batch.id)
        default:
            throw Failure.usage
        }
    }

    struct ListEntry: Encodable {
        let id: String
        let name: String
        let batches: [Int]
    }

    static func json(_ value: some Encodable) throws -> String {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes]
        encoder.dateEncodingStrategy = .iso8601
        return String(decoding: try encoder.encode(value), as: UTF8.self)
    }

    static func readStandardInput() -> Data { FileHandle.standardInput.readDataToEndOfFile() }
}
