import AppKit
import SwiftUI

#if SWIFT_PACKAGE
    import RecipeCore
#endif

/// Ingredients beside the method while both columns fit their text, stacked otherwise. Reading the
/// proposal directly avoids a measured-width state that re-renders the whole page.
struct CookingColumns: Layout {
    /// The narrowest ingredients column that fits its longest unbreakable word; see `ingredientMinimum`.
    var leftMinimum: CGFloat = 220
    /// About 45 characters of method text per line, the shortest that still reads comfortably.
    var rightMinimum: CGFloat = 300
    var spacing: CGFloat = 32
    var stacked: CGFloat = 18
    func columns(_ width: CGFloat) -> (CGFloat, CGFloat)? {
        let left = max(leftMinimum, min(380, width * 0.38))
        guard width - left - spacing >= rightMinimum else { return nil }
        return (left, width - left - spacing)
    }
    /// Amount column, gaps and buttons, plus the widest word in any name, which cannot wrap.
    static func ingredientMinimum(_ rows: [Ingredient], cooking: Bool = false) -> CGFloat {
        let font = NSFont.systemFont(ofSize: cooking ? 18 : NSFont.systemFontSize, weight: .bold)
        let widest =
            rows.lazy.flatMap { $0.name.split(whereSeparator: \.isWhitespace) }
            .map { (String($0) as NSString).size(withAttributes: [.font: font]).width }.max() ?? 0
        let badge: CGFloat = rows.contains { $0.component != nil } ? 64 : 0
        return max(220, (78 + 8 + widest + 8 + badge + 30 + (cooking ? 28 : 0)).rounded(.up))
    }
    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        guard subviews.count == 2 else { return .zero }
        guard let width = proposal.width else {
            let sizes = subviews.map { $0.sizeThatFits(.unspecified) }
            return CGSize(
                width: sizes.map(\.width).max() ?? 0, height: sizes.map(\.height).reduce(stacked, +))
        }
        if let (left, right) = columns(width) {
            let heights = [
                subviews[0].sizeThatFits(ProposedViewSize(width: left, height: nil)).height,
                subviews[1].sizeThatFits(ProposedViewSize(width: right, height: nil)).height,
            ]
            return CGSize(width: width, height: heights.max() ?? 0)
        }
        let heights = subviews.map { $0.sizeThatFits(ProposedViewSize(width: width, height: nil)).height }
        return CGSize(width: width, height: heights.reduce(stacked, +))
    }
    // The default asks every subview for alignment guides, which costs a full layout pass.
    func explicitAlignment(
        of guide: HorizontalAlignment, in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews,
        cache: inout ()
    ) -> CGFloat? { nil }
    func explicitAlignment(
        of guide: VerticalAlignment, in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews,
        cache: inout ()
    ) -> CGFloat? { nil }
    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        guard subviews.count == 2 else { return }
        if let (left, right) = columns(bounds.width) {
            subviews[0].place(at: bounds.origin, proposal: ProposedViewSize(width: left, height: nil))
            subviews[1].place(
                at: CGPoint(x: bounds.minX + left + spacing, y: bounds.minY),
                proposal: ProposedViewSize(width: right, height: nil))
        } else {
            let full = ProposedViewSize(width: bounds.width, height: nil)
            subviews[0].place(at: bounds.origin, proposal: full)
            let top = subviews[0].sizeThatFits(full).height + stacked
            subviews[1].place(at: CGPoint(x: bounds.minX, y: bounds.minY + top), proposal: full)
        }
    }
}
