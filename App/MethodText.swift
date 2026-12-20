import AppKit
import SwiftUI

#if SWIFT_PACKAGE
    import RecipeCore
#endif

// NSTextView owns the caret. Resolve UTF-16 offsets only against the same
// displayed text, in which each linked ingredient occupies one character.
struct StepInsertion {
    let replacement: NSRange
    let query: String?
    init(text: String, selection: NSRange?) {
        let end = NSRange(location: text.utf16.count, length: 0)
        guard let selection else {
            replacement = end
            query = nil
            return
        }
        guard selection.location >= 0, selection.location <= end.location, selection.length >= 0,
            selection.length <= end.location - selection.location, let range = Range(selection, in: text),
            range.lowerBound == text.endIndex || text.indices.contains(range.lowerBound),
            range.upperBound == text.endIndex || text.indices.contains(range.upperBound)
        else {
            replacement = end
            query = nil
            return
        }
        let prefix = text[..<range.lowerBound]
        if range.isEmpty, let mark = prefix.lastIndex(of: "@"),
            !prefix[mark...].contains(where: { "[\n\u{fffc}".contains($0) })
        {
            replacement = NSRange(mark..<range.lowerBound, in: text)
            query = String(prefix[mark...].dropFirst())
        } else {
            replacement = selection
            query = nil
        }
    }
}

final class IngredientAttachment: NSTextAttachment {
    let token: String
    static let herb = NSColor(srgbRed: 0.28, green: 0.39, blue: 0.16, alpha: 1)
    static let paprika = NSColor(srgbRed: 0.66, green: 0.27, blue: 0.13, alpha: 1)
    @MainActor init(token: String, label: String, color: NSColor = herb) {
        self.token = token
        super.init(data: nil, ofType: nil)
        let string = NSAttributedString(
            string: label,
            attributes: [
                .font: NSFont.systemFont(ofSize: 13, weight: .semibold), .foregroundColor: NSColor.white,
            ])
        let size = NSSize(width: ceil(string.size().width) + 14, height: 21)
        let icon = NSImage(size: size, flipped: false) { rect in
            color.setFill()
            NSBezierPath(roundedRect: rect, xRadius: 6, yRadius: 6).fill()
            string.draw(at: NSPoint(x: 7, y: 3))
            return true
        }
        icon.accessibilityDescription = label
        attachmentCell = NSTextAttachmentCell(imageCell: icon)
    }
    required init?(coder: NSCoder) { return nil }
}

@MainActor final class MethodView: NSTextView {
    var edit: ((String, NSRange) -> Void)?
    var focused: (() -> Void)?
    override func becomeFirstResponder() -> Bool {
        let accepted = super.becomeFirstResponder()
        if accepted { focused?() }
        return accepted
    }
    override func mouseDown(with event: NSEvent) {
        let point = convert(event.locationInWindow, from: nil)
        let local = NSPoint(x: point.x - textContainerOrigin.x, y: point.y - textContainerOrigin.y)
        if let manager = layoutManager, let container = textContainer, let storage = textStorage,
            storage.length > 0
        {
            let glyph = manager.glyphIndex(for: local, in: container)
            if glyph < manager.numberOfGlyphs,
                manager.boundingRect(forGlyphRange: NSRange(location: glyph, length: 1), in: container)
                    .contains(local)
            {
                let index = manager.characterIndexForGlyph(at: glyph)
                if index < storage.length,
                    let chip = storage.attribute(.attachment, at: index, effectiveRange: nil)
                        as? IngredientAttachment
                {
                    edit?(chip.token, NSRange(location: index, length: 1))
                    return
                }
            }
        }
        super.mouseDown(with: event)
    }
    override func paste(_ sender: Any?) { pasteAsPlainText(sender) }
    override func copy(_ sender: Any?) {
        let selected = attributedString().attributedSubstring(from: selectedRange())
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(Self.stored(selected), forType: .string)
    }
    static func stored(_ content: NSAttributedString) -> String {
        var result = ""
        content.enumerateAttribute(.attachment, in: NSRange(location: 0, length: content.length)) {
            value, range, _ in
            result +=
                (value as? IngredientAttachment)?.token ?? (content.string as NSString).substring(with: range)
        }
        return result
    }
}

struct PortionEdit: Identifiable {
    let id = UUID()
    let token: String
    let range: NSRange
}

@Observable @MainActor final class StepSession {
    @ObservationIgnored weak var view: NSTextView?
    @ObservationIgnored var focused: (() -> Void)?
    var query: String?
    var editing: PortionEdit?
    func replace(_ portion: Portion?, item: Ingredient?, existing: PortionEdit? = nil) {
        if let portion, let item {
            put(
                NSAttributedString(
                    attachment: IngredientAttachment(token: portion.token, label: portion.label(for: item))),
                existing: existing)
        } else {
            put(NSAttributedString(string: ""), existing: existing)
        }
    }
    /// Inserts at the given range, or replaces the current selection without consuming an @ query.
    func insert(_ value: TrackedValue, at range: NSRange? = nil) {
        guard let range = range ?? view?.selectedRange() else { return }
        put(Self.chip(value), existing: nil, at: range)
    }
    func text(at range: NSRange) -> String? {
        guard let view, NSMaxRange(range) <= view.attributedString().length else { return nil }
        return view.attributedString().attributedSubstring(from: range).string
    }
    func detach(_ item: Ingredient, existing: PortionEdit) {
        put(NSAttributedString(string: item.name, attributes: MethodText.style), existing: existing)
    }
    /// Swaps a value chip back to plain text, keeping the words in the step.
    func detach(_ value: TrackedValue, existing: PortionEdit) {
        put(NSAttributedString(string: value.label, attributes: MethodText.style), existing: existing)
    }
    static func chip(_ value: TrackedValue) -> NSAttributedString {
        NSAttributedString(
            attachment: IngredientAttachment(
                token: value.token, label: value.label, color: IngredientAttachment.paprika))
    }
    /// The selected plain text, or nil when nothing is selected or it spans a chip.
    func selection() -> (String, NSRange)? {
        guard let view, !view.hasMarkedText() else { return nil }
        let range = view.selectedRange()
        guard range.length > 0, NSMaxRange(range) <= view.attributedString().length else { return nil }
        let text = view.attributedString().attributedSubstring(from: range).string as NSString
        guard !text.contains("\u{fffc}") else { return nil }
        // Keep surrounding spaces in the step; only the phrase itself becomes the chip.
        let inner = text.range(of: #"\S(.*\S)?"#, options: [.regularExpression])
        guard inner.location != NSNotFound else { return nil }
        return (
            text.substring(with: inner),
            NSRange(location: range.location + inner.location, length: inner.length)
        )
    }
    private func put(_ content: NSAttributedString, existing: PortionEdit?, at explicit: NSRange? = nil) {
        guard let view, let storage = view.textStorage, !view.hasMarkedText() else { return }
        let range: NSRange
        if let existing {
            range = existing.range
            guard range.location < storage.length,
                (storage.attribute(.attachment, at: range.location, effectiveRange: nil)
                    as? IngredientAttachment)?.token == existing.token
            else { return }
        } else if let explicit, NSMaxRange(explicit) <= storage.length {
            range = explicit
        } else {
            range = StepInsertion(text: view.string, selection: view.selectedRange()).replacement
        }
        view.window?.makeFirstResponder(view)
        guard view.shouldChangeText(in: range, replacementString: content.string) else { return }
        storage.replaceCharacters(in: range, with: content)
        view.setSelectedRange(NSRange(location: range.location + content.length, length: 0))
        view.didChangeText()
        editing = nil
        query = nil
    }
}

struct MethodText: NSViewRepresentable {
    let journal: Journal
    let stepID: UUID
    let batch: Batch
    let session: StepSession

    @MainActor final class Coordinator: NSObject, NSTextViewDelegate {
        var owner: MethodText
        var updating = false
        var model: String?
        var items = [Ingredient]()
        var values = [TrackedValue]()
        // SwiftUI measures a view many times per layout; text height only changes with text or width.
        var revision = 0
        var measured: (width: CGFloat, revision: Int, height: CGFloat)?
        init(_ owner: MethodText) { self.owner = owner }
        func textDidChange(_ notification: Notification) {
            guard !updating, let view = notification.object as? MethodView else { return }
            let value = MethodView.stored(view.attributedString())
            revision += 1
            model = value
            owner.journal.updateStep(owner.stepID, in: owner.batch.id, text: value)
            owner.session.editing = nil
            view.typingAttributes = MethodText.style
            view.invalidateIntrinsicContentSize()
            updateQuery(view)
        }
        func textViewDidChangeSelection(_ notification: Notification) {
            if !updating, let view = notification.object as? NSTextView { updateQuery(view) }
        }
        func textDidEndEditing(_ notification: Notification) { owner.session.query = nil }
        func updateQuery(_ view: NSTextView) {
            guard view.window?.firstResponder === view, !view.hasMarkedText() else { return }
            owner.session.query = StepInsertion(text: view.string, selection: view.selectedRange()).query
        }
    }
    static var style: [NSAttributedString.Key: Any] {
        [.font: NSFont.systemFont(ofSize: 15), .foregroundColor: NSColor.labelColor]
    }
    func makeCoordinator() -> Coordinator { Coordinator(self) }
    func makeNSView(context: Context) -> NSTextView {
        let view = MethodView(frame: .zero)
        view.isRichText = true
        view.allowsUndo = true
        view.drawsBackground = false
        view.isHorizontallyResizable = false
        view.isVerticallyResizable = true
        view.textContainer?.widthTracksTextView = true
        view.textContainerInset = NSSize(width: 3, height: 6)
        view.isAutomaticTextReplacementEnabled = false
        view.isAutomaticLinkDetectionEnabled = false
        view.typingAttributes = Self.style
        view.delegate = context.coordinator
        view.setAccessibilityLabel("Method instruction")
        view.edit = { [weak session] token, range in
            session?.query = nil
            session?.editing = PortionEdit(token: token, range: range)
        }
        view.focused = { [weak session] in session?.focused?() }
        session.view = view
        return view
    }
    func updateNSView(_ view: NSTextView, context: Context) {
        let coordinator = context.coordinator
        coordinator.owner = self
        // An older SwiftUI render can arrive between native keystrokes. Read the live
        // step before replacing text storage or moving the insertion point.
        guard journal.selected == batch.id,
            let text = journal.batch.steps.first(where: { $0.id == stepID })?.text
        else { return }
        guard
            coordinator.model != text || coordinator.items != batch.ingredients
                || coordinator.values != batch.values
        else { return }
        coordinator.updating = true
        defer { coordinator.updating = false }
        let value = NSMutableAttributedString(string: text, attributes: Self.style)
        for token in MethodToken.parse(text).reversed() {
            let chip: NSAttributedString
            switch token.kind {
            case .tracked(let id):
                guard let tracked = batch.values.first(where: { $0.id == id }) else { continue }
                chip = StepSession.chip(tracked)
            case .ingredient(let portion):
                guard let item = batch.ingredients.first(where: { $0.id == portion.id }) else { continue }
                chip = NSAttributedString(
                    attachment: IngredientAttachment(token: token.source, label: portion.label(for: item)))
            case .text, .invalid: continue
            }
            value.replaceCharacters(in: token.range, with: chip)
        }
        let caret = coordinator.model == nil ? value.length : view.selectedRange().location
        view.textStorage?.setAttributedString(value)
        view.setAccessibilityHelp(batch.render(text, stepID: stepID))
        let safe = StepInsertion(
            text: value.string, selection: NSRange(location: min(caret, value.length), length: 0))
        view.setSelectedRange(NSRange(location: NSMaxRange(safe.replacement), length: 0))
        view.typingAttributes = Self.style
        coordinator.revision += 1
        coordinator.model = text
        coordinator.items = batch.ingredients
        coordinator.values = batch.values
    }
    func sizeThatFits(_ proposal: ProposedViewSize, nsView: NSTextView, context: Context) -> CGSize? {
        guard let width = proposal.width, width.isFinite, width > 16 else { return nil }
        let coordinator = context.coordinator
        if let last = coordinator.measured, last.width == width, last.revision == coordinator.revision {
            return CGSize(width: width, height: last.height)
        }
        let bounds = nsView.attributedString().boundingRect(
            with: NSSize(width: width - 16, height: CGFloat.greatestFiniteMagnitude),
            options: [.usesLineFragmentOrigin, .usesFontLeading])
        let height = max(42, ceil(bounds.height) + 22)
        coordinator.measured = (width, coordinator.revision, height)
        return CGSize(width: width, height: height)
    }
}
