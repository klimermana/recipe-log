import AppKit
import SwiftUI
import UniformTypeIdentifiers

#if SWIFT_PACKAGE
    import RecipeCore
#endif

/// The recipe's picture beside its name: a photo, a chosen drawing, or the drawing that fits the
/// name. Click to choose; drop an image to use it as the photo.
struct RecipePicture: View {
    @Bindable var journal: Journal
    @State private var hovering = false
    @State private var targeted = false
    @State private var choosing = false
    @State private var image: NSImage?

    var body: some View {
        Button {
            choosing = true
        } label: {
            ZStack {
                if let image {
                    Image(nsImage: image).resizable().scaledToFill()
                        .frame(width: 86, height: 64).clipShape(RoundedRectangle(cornerRadius: 8))
                } else {
                    RecipeMark(art: journal.recipe.drawing).opacity(hovering || targeted ? 0.35 : 1)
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
        .help("Choose a drawing or photo for this recipe, or drop a picture here")
        .popover(isPresented: $choosing, arrowEdge: .bottom) { picker }
        .contextMenu {
            Button("Choose Photo…", action: choosePhoto)
            if image != nil {
                Button("Remove Photo", role: .destructive) { setPhoto(nil) }
            }
        }
        // Decode once per picture, not on every recipe edit.
        .onChange(of: journal.recipe.picture, initial: true) { _, data in
            image = data.flatMap(NSImage.init(data:))
        }
        .dropDestination(for: URL.self) { urls, _ in
            guard let url = urls.first, let data = PictureFile.thumbnail(url) else { return false }
            setPhoto(data)
            return true
        } isTargeted: {
            targeted = $0
        }
    }

    private var picker: some View {
        let chosen =
            journal.recipe.picture == nil ? journal.recipe.art.flatMap(RecipeArt.init(rawValue:)) : nil
        let automatic = RecipeArt.of(name: journal.recipe.name, tags: journal.recipe.tags)
        return VStack(alignment: .leading, spacing: 10) {
            Text("Recipe picture").font(.headline)
            LazyVGrid(columns: Array(repeating: GridItem(.fixed(78), spacing: 6), count: 5), spacing: 6) {
                tile(
                    automatic, title: "Automatic: " + automatic.title,
                    selected: journal.recipe.picture == nil && chosen == nil
                ) {
                    setDrawing(nil)
                }
                ForEach(RecipeArt.allCases, id: \.self) { art in
                    tile(art, title: art.title, selected: chosen == art) { setDrawing(art) }
                }
            }
            Divider()
            HStack {
                Button("Choose Photo…", action: choosePhoto).help("Use a photo or image file instead")
                if image != nil {
                    Button("Remove Photo", role: .destructive) { setPhoto(nil) }
                        .help("Go back to the drawing")
                }
            }
        }.padding(14)
    }

    private func tile(_ art: RecipeArt, title: String, selected: Bool, action: @escaping () -> Void)
        -> some View
    {
        Button(action: action) {
            VStack(spacing: 3) {
                RecipeMark(art: art).frame(width: 62, height: 45)
                Text(title).font(.caption2).lineLimit(1).truncationMode(.tail)
                    .foregroundStyle(selected ? .primary : .secondary)
            }
            .padding(5).frame(width: 78)
            .background(
                selected ? Color.accentColor.opacity(0.18) : .clear, in: RoundedRectangle(cornerRadius: 8)
            )
            .overlay { if selected { RoundedRectangle(cornerRadius: 8).stroke(.tint, lineWidth: 1.5) } }
            .contentShape(Rectangle())
        }.buttonStyle(.plain).help(title)
    }

    private func setDrawing(_ art: RecipeArt?) {
        guard journal.recipe.art != art?.rawValue || journal.recipe.picture != nil else { return }
        journal.snapshot()
        journal.recipe.picture = nil
        journal.recipe.art = art?.rawValue
        choosing = false
    }

    private func choosePhoto() {
        choosing = false
        let panel = NSOpenPanel()
        panel.allowedContentTypes = [.image, .svg, .pdf]
        panel.message =
            "Choose a picture for \(journal.recipe.name.isEmpty ? "this recipe" : journal.recipe.name)."
        guard panel.runModal() == .OK, let url = panel.url else { return }
        guard let data = PictureFile.thumbnail(url) else {
            journal.error = "That file could not be read as a picture."
            return
        }
        setPhoto(data)
    }

    private func setPhoto(_ data: Data?) {
        journal.snapshot()
        journal.recipe.picture = data
    }
}

/// Notes about one ingredient, shared by every recipe that uses it.
struct IngredientNoteEditor: View {
    @Bindable var journal: Journal
    let name: String

    private func field(_ key: WritableKeyPath<IngredientNote, String>) -> Binding<String> {
        Binding(
            get: { journal.note(for: name)[keyPath: key] },
            set: { value in
                var note = journal.note(for: name)
                note[keyPath: key] = value
                journal.setNote(note)
            })
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text(name).font(.system(size: 22, weight: .bold, design: .serif))
            section("Brands to use", "checkmark.circle", "Add a brand you like", field(\.use))
            section("Brands to avoid", "xmark.circle", "Add a brand to skip", field(\.avoid))
            section("Notes", "text.bubble", "Where to buy, how to store, substitutes…", field(\.notes))
            let uses = journal.recipes(using: name)
            if !uses.isEmpty {
                VStack(alignment: .leading, spacing: 4) {
                    Label("Used in", systemImage: "book").font(.headline).foregroundStyle(.secondary)
                    ForEach(uses, id: \.key) { record in
                        Button(record.name.isEmpty ? "Untitled recipe" : record.name) { journal.open(record) }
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
    @Bindable var journal: Journal
    let name: String
    @State private var open = false

    var body: some View {
        let note = journal.ingredientNotes[name]
        Button {
            open = true
        } label: {
            Image(systemName: note == nil ? "info.circle" : "info.circle.fill")
                .foregroundStyle(note == nil ? AnyShapeStyle(.secondary) : AnyShapeStyle(.tint))
        }
        .buttonStyle(.borderless)
        .help(note.map(IngredientNoteButton.summary) ?? "Write notes about \(name): brands to use or avoid")
        .accessibilityLabel("Notes about \(name)")
        .popover(isPresented: $open, arrowEdge: .trailing) {
            ScrollView {
                IngredientNoteEditor(journal: journal, name: name).padding(18)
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
    @Bindable var journal: Journal
    @Environment(\.dismiss) private var dismiss
    @State private var selection: String?
    @State private var search = ""

    init(journal: Journal) {
        self.journal = journal
        _selection = State(initialValue: journal.noteFor)
    }

    private var names: [String] {
        var seen = Set<String>()
        let typed = search.trimmingCharacters(in: .whitespacesAndNewlines)
        let all =
            [journal.noteFor].compactMap { $0 } + journal.ingredientNotes.sorted.map(\.name) + journal.recent
            + [typed]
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
                        if journal.ingredientNotes[name] != nil {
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
                    IngredientNoteEditor(journal: journal, name: selection).padding(24)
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

/// The shoulders turn outward where the tab meets the page.
private struct PageTab: Shape {
    func path(in rect: CGRect) -> Path {
        let radius = min(10, rect.height / 3, rect.width / 4)
        let left = rect.minX + radius
        let right = rect.maxX - radius
        return Path { path in
            path.move(to: CGPoint(x: rect.minX, y: rect.maxY))
            path.addArc(
                tangent1End: CGPoint(x: left, y: rect.maxY), tangent2End: CGPoint(x: left, y: rect.minY),
                radius: radius)
            path.addArc(
                tangent1End: CGPoint(x: left, y: rect.minY), tangent2End: CGPoint(x: right, y: rect.minY),
                radius: radius)
            path.addArc(
                tangent1End: CGPoint(x: right, y: rect.minY), tangent2End: CGPoint(x: right, y: rect.maxY),
                radius: radius)
            path.addArc(
                tangent1End: CGPoint(x: right, y: rect.maxY),
                tangent2End: CGPoint(x: rect.maxX, y: rect.maxY), radius: radius)
            path.closeSubpath()
        }
    }
}

/// Tabs drawn like folder tabs: the selected one joins the page below it with no dividing line.
struct FolderTabs<Tab: Hashable>: View {
    let tabs: [(Tab, String)]
    @Binding var selection: Tab
    let paper: Color
    let accent: Color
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
        HStack(alignment: .bottom, spacing: compact ? -6 : -8) {
            ForEach(tabs, id: \.0) { tab, title in
                let selected = tab == selection
                Button {
                    selection = tab
                } label: {
                    Text(title).lineLimit(1)
                        .font(.system(size: compact ? 13 : 16, weight: .semibold, design: .serif))
                        .foregroundStyle(selected ? accent : Color.secondary)
                        .padding(.horizontal, compact ? 18 : 26)
                        .padding(.vertical, compact ? 7 : 9)
                        .background(PageTab().fill(selected ? paper : paper.opacity(0.32)))
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(selected ? .isSelected : [])
                .zIndex(selected ? 1 : 0)
            }
        }
    }
}
