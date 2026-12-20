import AppKit
import Foundation
import RecipeCore
import Testing

@testable import RecipeLog
@testable import recipe_cli

private func spec(_ json: String) -> () -> Data { { Data(json.utf8) } }

private let stock = """
    {"name": "Chicken stock", "batch": {
      "yieldAmount": "4", "yieldUnit": "qt",
      "ingredients": [
        {"id": 1, "name": "chicken carcasses", "amount": "2", "group": "Bones"},
        {"id": 3, "name": "Yellow onion", "amount": "1", "group": "Aromatics"},
        {"id": 2, "name": "Chicken feet", "prep": "roasted", "group": "Bones"}
      ],
      "steps": ["Cover [1] and [2] with cold water.", "Add [3] and simmer gently for 5 hours."],
      "notes": ["Stovetop"], "next": ["Reduce by a third"], "tasting": ["Clean but thin"]
    }}
    """

private let ramen = """
    {"name": "Shoyu ramen", "batch": {
      "ingredients": [
        {"id": 1, "name": "Chicken stock", "amount": "1.5", "unit": "cups", "component": "chicken STOCK"},
        {"id": 2, "name": "Soy sauce", "amount": "2", "unit": "tbsp", "group": "Tare"}
      ],
      "steps": ["Spoon [2] into the bowl and add hot [1]."]
    }}
    """

@MainActor private func temporaryStore() throws -> (URL, () -> Void) {
    let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
    return (folder.appendingPathComponent("Test.store"), { try? FileManager.default.removeItem(at: folder) })
}

@Test @MainActor func cliCreatesLinkedRecipesBatchesAndMethods() throws {
    let (url, cleanup) = try temporaryStore()
    defer { cleanup() }
    let store = ["--store", url.path]
    let dry = try RecipeCLI.run(store + ["create", "-", "--dry-run"], stdin: spec(stock))
    #expect(dry.contains("Dry run") && dry.contains("2 Chicken carcasses"))
    #expect(try Library(url: url).records().isEmpty)

    _ = try RecipeCLI.run(store + ["create", "-"], stdin: spec(stock))
    _ = try RecipeCLI.run(store + ["create", "-"], stdin: spec(ramen))
    #expect(throws: SpecError.existingName("Chicken stock")) {
        try RecipeCLI.run(store + ["create", "-"], stdin: spec(stock))
    }

    let library = try Library(url: url)
    let recipes = try library.records().map { try $0.load() }
    let broth = try #require(recipes.first { $0.name == "Chicken stock" })
    let bowl = try #require(recipes.first { $0.name == "Shoyu ramen" })
    let b = broth.latest
    #expect(b.layout.sections.map(\.title) == ["", "Bones", "Aromatics"])
    #expect(b.ingredients.map(\.id) == [1, 2, 3])
    #expect(b.ingredients[0].name == "Chicken carcasses" && b.ingredients[1].prep == "Roasted")
    #expect(b.render(b.steps[0].text) == "Cover 2 Chicken carcasses and Chicken feet with cold water.")
    #expect(b.notes == "Stovetop" && b.next == "Reduce by a third" && b.tastings[0].notes == "Clean but thin")
    #expect(broth.nextReferenceID == 4)
    let link = try #require(bowl.latest.ingredients[0].component)
    #expect(link.recipe == broth.id && link.batch == b.id && link.number == 1)

    let batchSpec = """
        {"ingredients": [
          {"id": 1, "name": "Chicken carcasses", "amount": "3", "group": "Bones"},
          {"id": 4, "name": "Ginger", "amount": "1", "unit": "knob", "group": "Aromatics"}
        ], "steps": []}
        """
    _ = try RecipeCLI.run(store + ["add-batch", "chicken stock", "-"], stdin: spec(batchSpec))
    let second = try #require(try Library(url: url).records().first { $0.name == "Chicken stock" }).load()
    #expect(second.batches.map(\.number) == [1, 2])
    #expect(second.latest.plan == "Reduce by a third" && second.latest.parent == b.id)
    #expect(second.nextReferenceID == 5)

    let reused = #"{"ingredients": [{"id": 3, "name": "Leek"}], "steps": []}"#
    #expect(throws: SpecError.reusedID(3, next: 5)) {
        try RecipeCLI.run(store + ["add-batch", "Chicken stock", "-"], stdin: spec(reused))
    }
    let returning = #"{"ingredients": [{"id": 2, "name": "chicken feet"}], "steps": []}"#
    _ = try RecipeCLI.run(store + ["add-batch", "Chicken stock", "-", "--dry-run"], stdin: spec(returning))
    let selfLink =
        #"{"ingredients": [{"id": 1, "name": "Stock", "component": "Chicken stock"}], "steps": []}"#
    #expect(throws: SpecError.selfComponent) {
        try RecipeCLI.run(store + ["add-batch", "Chicken stock", "-"], stdin: spec(selfLink))
    }

    let filled = try RecipeCLI.run(
        store + ["method", "Chicken stock", "2", "-"], stdin: spec("Cover [1] with water.\n\nAdd [4].\n"))
    #expect(
        filled.contains("1. Cover 3 Chicken carcasses with water.")
            && filled.contains("2. Add 1 knob Ginger."))
    #expect(throws: MethodImport.Failure.self) {
        try RecipeCLI.run(store + ["method", "Chicken stock", "2", "-"], stdin: spec("Add [4]."))
    }
    for bad in ["Add [9].", "Add [1:2].", "Add [x]."] {
        let broken = ramen.replacingOccurrences(of: "Spoon [2] into the bowl and add hot [1].", with: bad)
            .replacingOccurrences(of: "Shoyu ramen", with: "Other")
        #expect(throws: SpecError.self) { try RecipeCLI.run(store + ["create", "-"], stdin: spec(broken)) }
    }
}

/// The CLI writes through its own connection while the app has the recipe open, as two processes do.
@Test @MainActor func appReloadsExternalChangesAndNeverOverwritesThem() throws {
    let (url, cleanup) = try temporaryStore()
    defer { cleanup() }
    _ = try RecipeCLI.run(["--store", url.path, "create", "-"], stdin: spec(stock))
    let journal = Journal(store: try Library(url: url))
    #expect(journal.recipe.name == "Chicken stock")
    journal.page = .method

    let next = #"{"ingredients": [{"id": 1, "name": "Chicken carcasses", "amount": "3"}], "steps": []}"#
    _ = try RecipeCLI.run(["--store", url.path, "add-batch", "Chicken stock", "-"], stdin: spec(next))
    journal.libraryChanged()
    #expect(journal.recipe.batches.count == 2)
    #expect(journal.page == .method && journal.error == nil)

    _ = try RecipeCLI.run(["--store", url.path, "add-batch", "Chicken stock", "-"], stdin: spec(next))
    journal.batch.notes = "Edited in the window before it heard about the change"
    #expect(!journal.flush())
    #expect(journal.error?.contains("changed outside") == true)
    #expect(journal.recipe.batches.count == 3)
    let stored = try #require(try Library(url: url).records().first).load()
    #expect(stored.batches.count == 3 && stored.batches.allSatisfy { !$0.notes.contains("Edited") })
    journal.batch.notes = "Edited after reloading"
    #expect(journal.flush())
    let saved = try #require(try Library(url: url).records().first).load()
    #expect(saved.batches.first { $0.id == journal.selected }?.notes == "Edited after reloading")
    #expect(journal.selected == saved.batches[0].id)
}

@Test @MainActor func recordsFromAReplacedContextNeverSaveSilently() throws {
    let (url, cleanup) = try temporaryStore()
    defer { cleanup() }
    _ = try RecipeCLI.run(["--store", url.path, "create", "-"], stdin: spec(stock))
    let library = try Library(url: url)
    let old = try #require(try library.records().first)
    var changed = try old.load()
    changed.name = "Renamed"
    library.refresh()
    #expect(throws: Library.Conflict.self) { try library.save(changed, existing: old) }
    let fresh = try #require(try library.records().first)
    try library.save(changed, existing: fresh)
    #expect(try Library(url: url).records().first?.name == "Renamed")
}

@Test @MainActor func cliSetsBuiltInDrawingsAndPicturesFromSVG() throws {
    let (url, cleanup) = try temporaryStore()
    defer { cleanup() }
    let store = ["--store", url.path]
    let fishy = stock.replacingOccurrences(
        of: #""name": "Chicken stock","#, with: #""name": "Stock", "art": "fish","#)
    _ = try RecipeCLI.run(store + ["create", "-"], stdin: spec(fishy))
    func stored() throws -> Recipe { try #require(try Library(url: url).records().first).load() }
    #expect(try stored().drawing == .fish)
    let badArt = stock.replacingOccurrences(
        of: #""name": "Chicken stock","#, with: #""name": "Other", "art": "spoon","#)
    #expect(throws: SpecError.unknownArt("spoon")) {
        try RecipeCLI.run(store + ["create", "-"], stdin: spec(badArt))
    }
    #expect(try RecipeCLI.run(store + ["art", "--list"]).contains("taco\tTaco"))

    let folder = url.deletingLastPathComponent()
    let art = folder.appendingPathComponent("art.svg")
    try
        ##"<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 116 84"><circle cx="58" cy="42" r="30" fill="#DB3D1F"/></svg>"##
        .write(to: art, atomically: true, encoding: .utf8)
    let out = try RecipeCLI.run(store + ["picture", "Stock", art.path])
    let preview = try #require(out.split(separator: "\n").first?.split(separator: ": ").last.map(String.init))
    #expect(preview.hasSuffix(".png") && FileManager.default.fileExists(atPath: preview))
    defer { try? FileManager.default.removeItem(atPath: preview) }
    let picture = try #require(try stored().picture)
    let image = try #require(NSBitmapImageRep(data: picture))
    #expect(picture.starts(with: [0x89, 0x50, 0x4E, 0x47]) && image.pixelsWide == 320 && image.hasAlpha)
    #expect(try stored().art == "fish")

    let opaque = folder.appendingPathComponent("opaque.svg")
    try
        ##"<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 116 84"><rect width="116" height="84" fill="#FCEDD1"/></svg>"##
        .write(to: opaque, atomically: true, encoding: .utf8)
    _ = try RecipeCLI.run(store + ["picture", "Stock", opaque.path])
    #expect(try stored().picture?.starts(with: [0xFF, 0xD8]) == true)

    // A transparent PDF and a transparent PNG keep their transparency and scale to 320 pixels.
    let pdf = folder.appendingPathComponent("art.pdf")
    var box = CGRect(x: 0, y: 0, width: 116, height: 84)
    let page = try #require(CGContext(pdf as CFURL, mediaBox: &box, nil))
    page.beginPDFPage(nil)
    page.setFillColor(CGColor(red: 0.86, green: 0.24, blue: 0.12, alpha: 1))
    page.fillEllipse(in: CGRect(x: 28, y: 12, width: 60, height: 60))
    page.endPDFPage()
    page.closePDF()
    let png = folder.appendingPathComponent("art.png")
    let raster = try #require(
        NSBitmapImageRep(
            bitmapDataPlanes: nil, pixelsWide: 64, pixelsHigh: 32, bitsPerSample: 8, samplesPerPixel: 4,
            hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0))
    raster.setColor(.red, atX: 10, y: 10)
    try #require(raster.representation(using: .png, properties: [:])).write(to: png)
    for file in [pdf, png] {
        _ = try RecipeCLI.run(store + ["picture", "Stock", file.path])
        let stored = try #require(try stored().picture)
        let rep = try #require(NSBitmapImageRep(data: stored))
        #expect(stored.starts(with: [0x89, 0x50, 0x4E, 0x47]), "\(file.lastPathComponent) lost transparency")
        #expect(rep.colorAt(x: 0, y: 0)?.alphaComponent == 0)
        if file == pdf { #expect(rep.pixelsWide == 320) }
    }
    try? FileManager.default.removeItem(
        at: FileManager.default.temporaryDirectory.appendingPathComponent(
            "recipe-picture-\(try stored().id).jpg"))

    _ = try RecipeCLI.run(store + ["art", "Stock", "jar"])
    #expect(try stored().picture == nil && stored().drawing == .jar)
    _ = try RecipeCLI.run(store + ["art", "Stock", "auto"])
    #expect(try stored().art == nil && stored().drawing == .bowl)
    #expect(throws: RecipeCLI.Failure.self) {
        try RecipeCLI.run(store + ["picture", "Stock", folder.appendingPathComponent("missing.png").path])
    }
}

@Test @MainActor func listingDrawingsRequiresNoLibrary() throws {
    let (url, cleanup) = try temporaryStore()
    defer { cleanup() }
    let output = try RecipeCLI.run(["--store", url.path, "art", "--list"])
    #expect(output.contains("bowl"))
    #expect(!FileManager.default.fileExists(atPath: url.path))
}
