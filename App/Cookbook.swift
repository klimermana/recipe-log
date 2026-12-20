import SwiftUI

#if SWIFT_PACKAGE
    import RecipeCore
#endif

struct CookbookColors {
    var dark: Bool
    var paper: Color {
        dark ? Color(red: 0.13, green: 0.12, blue: 0.11) : Color(red: 1, green: 0.985, blue: 0.95)
    }
    var paprika: Color {
        dark ? Color(red: 1, green: 0.58, blue: 0.43) : Color(red: 0.69, green: 0.21, blue: 0.11)
    }
    /// The manila folder behind the page; the selected tab is cut from the page itself.
    var tray: Color {
        dark ? Color(red: 0.2, green: 0.18, blue: 0.15) : Color(red: 0.91, green: 0.86, blue: 0.75)
    }
    var herb: Color {
        dark ? Color(red: 0.69, green: 0.79, blue: 0.53) : Color(red: 0.28, green: 0.39, blue: 0.16)
    }
}

/// A small vector illustration for the notebook masthead.
struct ChiliMark: View {
    var body: some View {
        Canvas { context, size in
            context.scaleBy(x: size.width / 116, y: size.height / 84)
            let red = Color(red: 0.86, green: 0.24, blue: 0.12)
            let green = Color(red: 0.37, green: 0.51, blue: 0.19)
            let gold = Color(red: 0.97, green: 0.65, blue: 0.18)
            let pepper = Path { path in
                path.move(to: CGPoint(x: 7, y: 68))
                path.addCurve(
                    to: CGPoint(x: 63, y: 26), control1: CGPoint(x: 43, y: 63),
                    control2: CGPoint(x: 44, y: 34))
                path.addCurve(
                    to: CGPoint(x: 86, y: 47), control1: CGPoint(x: 80, y: 15),
                    control2: CGPoint(x: 99, y: 31))
                path.addCurve(
                    to: CGPoint(x: 7, y: 68), control1: CGPoint(x: 66, y: 73), control2: CGPoint(x: 26, y: 77)
                )
            }
            context.fill(pepper, with: .color(red))
            let stem = Path { path in
                path.move(to: CGPoint(x: 68, y: 24))
                path.addQuadCurve(to: CGPoint(x: 90, y: 44), control: CGPoint(x: 86, y: 26))
                path.addQuadCurve(to: CGPoint(x: 68, y: 24), control: CGPoint(x: 94, y: 13))
            }
            context.fill(stem, with: .color(green))
            var stalk = Path()
            stalk.move(to: CGPoint(x: 83, y: 26))
            stalk.addQuadCurve(to: CGPoint(x: 105, y: 8), control: CGPoint(x: 90, y: 7))
            context.stroke(stalk, with: .color(green), style: StrokeStyle(lineWidth: 5, lineCap: .round))
            var gleam = Path()
            gleam.move(to: CGPoint(x: 51, y: 49))
            gleam.addQuadCurve(to: CGPoint(x: 68, y: 32), control: CGPoint(x: 60, y: 36))
            context.stroke(
                gleam, with: .color(.white.opacity(0.64)), style: StrokeStyle(lineWidth: 3, lineCap: .round))
            for (x, y) in [(25, 43), (36, 30), (82, 68), (95, 59), (100, 70)] {
                context.fill(Path(ellipseIn: CGRect(x: x, y: y, width: 6, height: 4)), with: .color(gold))
            }
        }.aspectRatio(116 / 84, contentMode: .fit).accessibilityHidden(true)
    }
}

struct UnitPicker: View {
    @Binding var value: String
    var yield = false
    var body: some View {
        UnitButton(value: $value, forYield: yield)
            .frame(width: yield ? 98 : 76, height: 20)
    }
}

// Keep the native menu alive for the lifetime of the row. A selection change
// only needs to select one item, never rebuild all the grouped choices.
private struct UnitButton: NSViewRepresentable {
    @Binding var value: String
    let forYield: Bool

    @MainActor final class Coordinator: NSObject {
        var selection: Binding<String>
        var legacy: NSMenuItem?
        let forYield: Bool
        init(_ selection: Binding<String>, forYield: Bool) {
            self.selection = selection
            self.forYield = forYield
        }
        @objc func choose(_ sender: NSPopUpButton) {
            guard let unit = sender.selectedItem?.representedObject as? String else { return }
            if CookingUnits.selection(selection.wrappedValue, forYield: forYield) != unit {
                selection.wrappedValue = unit
            }
        }
    }
    func makeCoordinator() -> Coordinator { Coordinator($value, forYield: forYield) }
    func makeNSView(context: Context) -> NSPopUpButton {
        let button = NSPopUpButton(frame: .zero, pullsDown: false)
        button.controlSize = .small
        button.font = .systemFont(ofSize: NSFont.smallSystemFontSize)
        button.toolTip =
            forYield
            ? "Choose the yield unit without converting the quantity"
            : "Choose an ingredient unit without converting the quantity"
        button.setAccessibilityLabel(forYield ? "Yield unit" : "Ingredient unit")
        button.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        let menu = NSMenu()
        menu.autoenablesItems = false
        menu.addItem(withTitle: "No unit", action: nil, keyEquivalent: "").representedObject = ""
        for group in CookingUnits.groups(forYield: forYield) {
            menu.addItem(.separator())
            menu.addItem(withTitle: group.title, action: nil, keyEquivalent: "").isEnabled = false
            for unit in group.units {
                menu.addItem(withTitle: unit, action: nil, keyEquivalent: "").representedObject = unit
            }
        }
        button.menu = menu
        button.target = context.coordinator
        button.action = #selector(Coordinator.choose(_:))
        return button
    }
    func updateNSView(_ button: NSPopUpButton, context: Context) {
        let coordinator = context.coordinator
        coordinator.selection = $value
        let selected = CookingUnits.selection(value, forYield: forYield)
        if let legacy = coordinator.legacy, legacy.title != selected {
            button.menu?.removeItem(legacy)
            coordinator.legacy = nil
        }
        guard button.selectedItem?.representedObject as? String != selected else { return }
        if let item = button.itemArray.first(where: { $0.representedObject as? String == selected }) {
            button.select(item)
        } else {
            let item = NSMenuItem(title: selected, action: nil, keyEquivalent: "")
            item.representedObject = selected
            button.menu?.insertItem(item, at: 1)
            coordinator.legacy = item
            button.select(item)
        }
    }
}
