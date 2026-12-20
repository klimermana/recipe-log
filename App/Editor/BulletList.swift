import AppKit
import SwiftUI

#if SWIFT_PACKAGE
    import RecipeCore
#endif

/// Editable bullets with stable identities. An empty bullet being typed exists only here: the stored
/// String cannot tell "no bullets" from "one empty bullet".
struct BulletDraft: Equatable {
    struct Item: Identifiable, Equatable {
        let id = UUID()
        var text: String
    }
    private(set) var items: [Item]
    init(_ text: String) { items = Bullets.lines(text).map { Item(text: $0) } }
    var text: String { Bullets.join(items.map(\.text)) }

    mutating func add(after id: Item.ID? = nil) -> Item.ID {
        let item = Item(text: "")
        if let id, let i = items.firstIndex(where: { $0.id == id }) {
            items.insert(item, at: i + 1)
        } else {
            items.removeAll { $0.text.trimmingCharacters(in: .whitespaces).isEmpty }
            items.append(item)
        }
        return item.id
    }
    /// Pasted or typed line breaks become separate bullets. Returns the bullet to focus.
    mutating func update(_ id: Item.ID, to value: String) -> Item.ID? {
        guard let i = items.firstIndex(where: { $0.id == id }) else { return nil }
        let parts = Bullets.split(value)
        items[i].text = parts[0]
        let extra = parts.dropFirst().map { Item(text: $0) }
        items.insert(contentsOf: extra, at: i + 1)
        return extra.last?.id
    }
    mutating func remove(_ id: Item.ID) { items.removeAll { $0.id == id } }
    mutating func prune() { items.removeAll { $0.text.trimmingCharacters(in: .whitespaces).isEmpty } }
}

struct BulletList: View {
    @Binding var text: String
    let placeholder: String
    let snapshot: () -> Void
    @State private var draft: BulletDraft
    @FocusState private var focus: BulletDraft.Item.ID?

    init(text: Binding<String>, placeholder: String, snapshot: @escaping () -> Void) {
        _text = text
        self.placeholder = placeholder
        self.snapshot = snapshot
        _draft = State(initialValue: BulletDraft(text.wrappedValue))
    }

    private func change(_ edit: (inout BulletDraft) -> Void) {
        edit(&draft)
        if draft.text != text { text = draft.text }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            ForEach(draft.items) { item in
                HStack(alignment: .firstTextBaseline, spacing: 6) {
                    Text("•").foregroundStyle(.secondary)
                    TextField(
                        placeholder,
                        text: Binding(
                            get: { draft.items.first { $0.id == item.id }?.text ?? "" },
                            set: { value in
                                var next: BulletDraft.Item.ID?
                                change { next = $0.update(item.id, to: value) }
                                if let next { focus = next }
                            }), axis: .vertical
                    )
                    .textFieldStyle(.plain).lineLimit(1...).focused($focus, equals: item.id)
                    .onSubmit {
                        guard !item.text.trimmingCharacters(in: .whitespaces).isEmpty else { return }
                        var next: BulletDraft.Item.ID?
                        change { next = $0.add(after: item.id) }
                        focus = next
                    }
                    Button("Remove note", systemImage: "xmark") {
                        snapshot()
                        change { $0.remove(item.id) }
                    }.labelStyle(.iconOnly).buttonStyle(.borderless).foregroundStyle(.tertiary)
                        .help("Remove this note")
                }
            }
            Button(draft.items.isEmpty ? placeholder : "Add note", systemImage: "plus") {
                snapshot()
                var next: BulletDraft.Item.ID?
                change { next = $0.add() }
                focus = next
            }.buttonStyle(.borderless).foregroundStyle(.secondary).help("Add a bullet point")
        }
        // Empty bullets are dropped once editing moves on, so a stray Return leaves nothing behind.
        .onChange(of: focus) { _, now in if now == nil { change { $0.prune() } } }
        // Undo, switching batches or other outside edits replace the draft.
        .onChange(of: text) { _, now in if now != draft.text { draft = BulletDraft(now) } }
    }
}
