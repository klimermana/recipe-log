import AppKit
import SwiftUI

enum SuggestionKey {
    case previous, next, accept, dismiss

    init?(keyCode: UInt16, modifiers: NSEvent.ModifierFlags) {
        guard modifiers.intersection([.command, .control, .option, .shift]).isEmpty else { return nil }
        switch keyCode {
        case 126: self = .previous
        case 125: self = .next
        case 36, 76: self = .accept
        case 53: self = .dismiss
        default: return nil
        }
    }
}

struct SuggestionCursor<ID: Hashable> {
    enum Result: Equatable {
        case passThrough, moved
        case accept(ID)
        case dismiss
    }
    private(set) var highlighted: ID?

    mutating func handle(_ key: SuggestionKey, choices: [ID]) -> Result {
        guard !choices.isEmpty else { return .passThrough }
        let index = highlighted.flatMap { choices.firstIndex(of: $0) }
        switch key {
        case .next:
            highlighted = choices[index.map { ($0 + 1) % choices.count } ?? 0]
        case .previous:
            highlighted = choices[((index ?? 0) + choices.count - 1) % choices.count]
        case .accept:
            guard let index else { return .passThrough }
            return .accept(choices[index])
        case .dismiss:
            return .dismiss
        }
        return .moved
    }
}

// A focused AppKit field editor normally uses arrow keys for caret movement.
// Intercept only the active list's navigation keys, before the field consumes them.
private struct SuggestionKeys: NSViewRepresentable {
    var handle: (SuggestionKey) -> Bool

    final class Host: NSView {
        var handle: ((SuggestionKey) -> Bool)?
        private var monitor: Any?

        override func viewDidMoveToWindow() {
            super.viewDidMoveToWindow()
            stop()
            guard window != nil else { return }
            monitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { [weak self] event in
                guard let self, let window = self.window, event.window === window, window.isKeyWindow,
                    let editor = window.firstResponder as? NSTextView, !editor.hasMarkedText(),
                    let key = SuggestionKey(keyCode: event.keyCode, modifiers: event.modifierFlags),
                    self.handle?(key) == true
                else { return event }
                return nil
            }
        }
        func stop() {
            if let monitor { NSEvent.removeMonitor(monitor) }
            monitor = nil
        }
    }
    func makeNSView(context: Context) -> Host { Host() }
    func updateNSView(_ view: Host, context: Context) { view.handle = handle }
    static func dismantleNSView(_ view: Host, coordinator: ()) {
        view.stop()
        view.handle = nil
    }
}

struct SuggestionList<Item, ID: Hashable>: View {
    let items: [Item]
    let id: KeyPath<Item, ID>
    let label: (Item) -> String
    let choose: (Item) -> Void
    let dismiss: () -> Void
    @State private var cursor = SuggestionCursor<ID>()

    private func handle(_ key: SuggestionKey) -> Bool {
        switch cursor.handle(key, choices: items.map { $0[keyPath: id] }) {
        case .passThrough: return false
        case .moved: break
        case .dismiss: dismiss()
        case .accept(let selected):
            guard let item = items.first(where: { $0[keyPath: id] == selected }) else { return false }
            choose(item)
        }
        return true
    }

    var body: some View {
        if !items.isEmpty {
            ScrollViewReader { proxy in
                ScrollView {
                    VStack(alignment: .leading, spacing: 0) {
                        ForEach(items, id: id) { item in
                            let selected = cursor.highlighted == item[keyPath: id]
                            Button {
                                choose(item)
                            } label: {
                                Text(label(item)).lineLimit(1)
                                    .frame(maxWidth: .infinity, alignment: .leading)
                                    .padding(.horizontal, 6).frame(height: 24)
                                    .contentShape(Rectangle())
                            }.help("Use \(label(item))")
                                .buttonStyle(.plain)
                                .focusable(false)
                                .foregroundStyle(selected ? Color.white : Color.primary)
                                .background(
                                    selected ? Color.accentColor : Color.clear,
                                    in: RoundedRectangle(cornerRadius: 5)
                                )
                                .accessibilityAddTraits(selected ? .isSelected : [])
                        }
                    }
                }
                .frame(height: CGFloat(min(items.count, 6) * 24))
                .onChange(of: cursor.highlighted) { _, value in
                    if let value { proxy.scrollTo(value) }
                }
            }
            .padding(4)
            .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 8))
            .background(SuggestionKeys(handle: handle))
        }
    }
}
