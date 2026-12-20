import AppKit
import SwiftUI
import UniformTypeIdentifiers

#if SWIFT_PACKAGE
    import RecipeCore
#endif

/// The recipe's picture beside its name. Click or drop an image to set one; the default
/// illustration stands in until then.
struct RecipePicture: View {
    @Bindable var j: Journal
    @State private var hovering = false
    @State private var targeted = false
    @State private var image: NSImage?

    var body: some View {
        Button(action: choose) {
            ZStack {
                if let image {
                    Image(nsImage: image).resizable().scaledToFill()
                        .frame(width: 86, height: 64).clipShape(RoundedRectangle(cornerRadius: 8))
                } else {
                    ChiliMark().opacity(hovering || targeted ? 0.35 : 1)
                    if hovering || targeted {
                        Image(systemName: "photo.badge.plus").font(.title2).foregroundStyle(.secondary)
                    }
                }
            }
            .frame(width: 86, height: 64)
            .overlay {
                if targeted { RoundedRectangle(cornerRadius: 8).stroke(.tint, lineWidth: 2) }
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .onHover { hovering = $0 }
        .help(image == nil ? "Choose a picture for this recipe, or drop one here" : "Change the picture")
        .contextMenu {
            Button("Choose Picture…", action: choose)
            if image != nil {
                Button("Remove Picture", role: .destructive) { set(nil) }
            }
        }
        // Decode once per picture, not on every recipe edit.
        .onChange(of: j.recipe.picture, initial: true) { _, data in image = data.flatMap(NSImage.init(data:))
        }
        .dropDestination(for: URL.self) { urls, _ in
            guard let url = urls.first, let data = RecipePicture.thumbnail(url) else { return false }
            set(data)
            return true
        } isTargeted: {
            targeted = $0
        }
    }

    private func choose() {
        let panel = NSOpenPanel()
        panel.allowedContentTypes = [.image]
        panel.message = "Choose a picture for \(j.recipe.name.isEmpty ? "this recipe" : j.recipe.name)."
        guard panel.runModal() == .OK, let url = panel.url else { return }
        guard let data = RecipePicture.thumbnail(url) else {
            j.error = "That file could not be read as a picture."
            return
        }
        set(data)
    }

    private func set(_ data: Data?) {
        j.snapshot()
        j.recipe.picture = data
    }

    /// Pictures are stored in the recipe, so keep them small: at most 320 points, JPEG.
    static func thumbnail(_ url: URL, side: CGFloat = 320) -> Data? {
        guard let source = CGImageSourceCreateWithURL(url as CFURL, nil),
            let image = CGImageSourceCreateThumbnailAtIndex(
                source, 0,
                [
                    kCGImageSourceCreateThumbnailFromImageAlways: true,
                    kCGImageSourceCreateThumbnailWithTransform: true,
                    kCGImageSourceThumbnailMaxPixelSize: side,
                ] as CFDictionary)
        else { return nil }
        // JPEG has no transparency: put transparent pictures on white instead of black.
        guard
            let context = CGContext(
                data: nil, width: image.width, height: image.height, bitsPerComponent: 8, bytesPerRow: 0,
                space: CGColorSpace(name: CGColorSpace.sRGB)!,
                bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue)
        else { return nil }
        let rect = CGRect(x: 0, y: 0, width: image.width, height: image.height)
        context.setFillColor(.white)
        context.fill(rect)
        context.draw(image, in: rect)
        guard let flat = context.makeImage() else { return nil }
        return NSBitmapImageRep(cgImage: flat).representation(
            using: .jpeg, properties: [.compressionFactor: 0.8])
    }
}

/// Notes about one ingredient, shared by every recipe that uses it.
struct IngredientNoteEditor: View {
    @Bindable var j: Journal
    let name: String

    private func field(_ key: WritableKeyPath<IngredientNote, String>) -> Binding<String> {
        Binding(
            get: { j.note(for: name)[keyPath: key] },
            set: { value in
                var note = j.note(for: name)
                note[keyPath: key] = value
                j.setNote(note)
            })
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text(name).font(.system(size: 22, weight: .bold, design: .serif))
            section("Brands to use", "checkmark.circle", "Add a brand you like", field(\.use))
            section("Brands to avoid", "xmark.circle", "Add a brand to skip", field(\.avoid))
            section("Notes", "text.bubble", "Where to buy, how to store, substitutes…", field(\.notes))
            let uses = j.recipes(using: name)
            if !uses.isEmpty {
                VStack(alignment: .leading, spacing: 4) {
                    Label("Used in", systemImage: "book").font(.headline).foregroundStyle(.secondary)
                    ForEach(uses, id: \.key) { record in
                        Button(record.name.isEmpty ? "Untitled recipe" : record.name) { j.open(record) }
                            .buttonStyle(.link).help("Open this recipe")
                    }
                }
            }
        }
    }

    private func section(_ title: String, _ icon: String, _ placeholder: String, _ text: Binding<String>)
        -> some View
    {
        VStack(alignment: .leading, spacing: 6) {
            Label(title, systemImage: icon).font(.headline).foregroundStyle(.secondary)
            BulletList(text: text, placeholder: placeholder, snapshot: {})
        }
    }
}

/// Opens an ingredient's notes in a popover. Shows a marker when notes exist.
struct IngredientNoteButton: View {
    @Bindable var j: Journal
    let name: String
    @State private var open = false

    var body: some View {
        let note = j.ingredientNotes[name]
        Button {
            open = true
        } label: {
            Image(systemName: note == nil ? "info.circle" : "info.circle.fill")
                .foregroundStyle(note == nil ? AnyShapeStyle(.tertiary) : AnyShapeStyle(.tint))
        }
        .buttonStyle(.borderless)
        .help(note.map(IngredientNoteButton.summary) ?? "Write notes about \(name): brands to use or avoid")
        .accessibilityLabel("Notes about \(name)")
        .popover(isPresented: $open, arrowEdge: .trailing) {
            ScrollView {
                IngredientNoteEditor(j: j, name: name).padding(18)
            }.frame(width: 340).frame(minHeight: 220, maxHeight: 460)
        }
    }

    static func summary(_ note: IngredientNote) -> String {
        [
            Bullets.items(note.use).isEmpty ? nil : "Use: " + Bullets.items(note.use).joined(separator: ", "),
            Bullets.items(note.avoid).isEmpty
                ? nil : "Avoid: " + Bullets.items(note.avoid).joined(separator: ", "),
            Bullets.items(note.notes).first,
        ].compactMap { $0 }.joined(separator: "\n")
    }
}

/// Every ingredient note in one place, with the ingredients from the library to add more.
struct IngredientNotesPanel: View {
    @Bindable var j: Journal
    @Environment(\.dismiss) private var dismiss
    @State private var selection: String?
    @State private var search = ""

    init(j: Journal) {
        self.j = j
        _selection = State(initialValue: j.noteFor)
    }

    private var names: [String] {
        var seen = Set<String>()
        let typed = search.trimmingCharacters(in: .whitespacesAndNewlines)
        let all = [j.noteFor].compactMap { $0 } + j.ingredientNotes.sorted.map(\.name) + j.recent + [typed]
        return all.filter { name in
            let key = IngredientNotebook.key(name)
            guard !key.isEmpty, seen.insert(key).inserted else { return false }
            return search.isEmpty || name.localizedCaseInsensitiveContains(search)
        }
    }

    var body: some View {
        NavigationSplitView {
            List(selection: $selection) {
                ForEach(names, id: \.self) { name in
                    HStack {
                        Text(name)
                        Spacer()
                        if j.ingredientNotes[name] != nil {
                            Image(systemName: "info.circle.fill").foregroundStyle(.tint)
                        }
                    }.tag(name)
                }
            }
            .searchable(text: $search, placement: .sidebar, prompt: "Find or add an ingredient")
            .onSubmit(of: .search) {
                let name = search.trimmingCharacters(in: .whitespacesAndNewlines)
                let key = IngredientNotebook.key(name)
                if !name.isEmpty { selection = names.first { IngredientNotebook.key($0) == key } ?? name }
            }
            .navigationSplitViewColumnWidth(min: 180, ideal: 220)
        } detail: {
            if let selection {
                ScrollView {
                    IngredientNoteEditor(j: j, name: selection).padding(24)
                        .frame(maxWidth: .infinity, alignment: .leading)
                }.id(selection)
            } else {
                ContentUnavailableView(
                    "Ingredient notes", systemImage: "carrot",
                    description: Text("Choose an ingredient to note brands to use or avoid."))
            }
        }
        .frame(minWidth: 640, minHeight: 440)
        .toolbar { Button("Done") { dismiss() }.keyboardShortcut(.defaultAction) }
    }
}

/// Tabs drawn like folder tabs: the selected one joins the page below it with no dividing line.
struct FolderTabs<Tab: Hashable>: View {
    let tabs: [(Tab, String)]
    @Binding var selection: Tab
    let paper: Color
    let tray: Color
    /// Smaller tabs for filters inside a page, such as the method's ingredient groups.
    var compact = false

    var body: some View {
        if compact {
            ScrollView(.horizontal, showsIndicators: false) { row }
        } else {
            row
        }
    }

    private var row: some View {
        HStack(alignment: .bottom, spacing: 2) {
            ForEach(tabs, id: \.0) { tab, title in
                let selected = tab == selection
                Button {
                    selection = tab
                } label: {
                    Text(title).lineLimit(1)
                        .font(
                            .system(compact ? .callout : .body, design: .serif)
                                .weight(selected ? .semibold : .regular)
                        )
                        .foregroundStyle(selected ? .primary : .secondary)
                        .padding(.horizontal, compact ? 12 : 18)
                        .padding(.vertical, compact ? (selected ? 6 : 4) : (selected ? 8 : 6))
                        .background(
                            UnevenRoundedRectangle(topLeadingRadius: 9, topTrailingRadius: 9)
                                .fill(selected ? paper : tray.opacity(0.55))
                        )
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(selected ? .isSelected : [])
                .zIndex(selected ? 1 : 0)
            }
        }
    }
}
