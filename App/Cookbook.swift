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
    var selection: Color { herb.opacity(dark ? 0.16 : 0.12) }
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

/// The default picture for a recipe: a small drawing that fits what it is.
struct RecipeMark: View {
    let art: RecipeArt
    var body: some View {
        switch art {
        case .chili: ChiliMark()
        case .bowl: drawing(Self.bowl)
        case .bread: drawing(Self.bread)
        case .sweet: drawing(Self.cupcake)
        case .herb: drawing(Self.herb)
        case .cookie: drawing(Self.cookie)
        case .pizza: drawing(Self.pizza)
        case .pasta: drawing(Self.pasta)
        case .dumpling: drawing(Self.dumpling)
        case .taco: drawing(Self.taco)
        case .salad: drawing(Self.salad)
        case .fish: drawing(Self.fish)
        case .poultry: drawing(Self.drumstick)
        case .egg: drawing(Self.egg)
        case .cheese: drawing(Self.cheese)
        case .mushroom: drawing(Self.mushroom)
        case .lemon: drawing(Self.lemon)
        case .jar: drawing(Self.jar)
        case .drink: drawing(Self.cocktail)
        case .mug: drawing(Self.mug)
        }
    }

    private func drawing(_ draw: @escaping (inout GraphicsContext) -> Void) -> some View {
        Canvas { context, size in
            context.scaleBy(x: size.width / 116, y: size.height / 84)
            draw(&context)
        }.aspectRatio(116 / 84, contentMode: .fit).accessibilityHidden(true)
    }

    static let red = Color(red: 0.86, green: 0.24, blue: 0.12)
    static let green = Color(red: 0.37, green: 0.51, blue: 0.19)
    static let gold = Color(red: 0.97, green: 0.65, blue: 0.18)
    static let crust = Color(red: 0.78, green: 0.47, blue: 0.2)
    static let cream = Color(red: 0.99, green: 0.93, blue: 0.82)
    static let round = StrokeStyle(lineWidth: 3.5, lineCap: .round)
    static let cocoa = Color(red: 0.36, green: 0.2, blue: 0.1)
    static let yellow = Color(red: 0.98, green: 0.82, blue: 0.24)
    static let slate = Color(red: 0.33, green: 0.52, blue: 0.66)
    static let white = Color(red: 0.99, green: 0.97, blue: 0.92)
    /// Outlines pale shapes so they stay visible on the light page.
    static let rim = Color(red: 0.8, green: 0.68, blue: 0.5)

    static func dot(
        _ c: inout GraphicsContext, _ x: Double, _ y: Double, _ w: Double, _ h: Double, _ color: Color
    ) {
        c.fill(Path(ellipseIn: CGRect(x: x, y: y, width: w, height: h)), with: .color(color))
    }
    static func line(
        _ c: inout GraphicsContext, _ points: [(Double, Double)], _ color: Color, width: Double = 3.5
    ) {
        var path = Path()
        path.addLines(points.map { CGPoint(x: $0.0, y: $0.1) })
        c.stroke(
            path, with: .color(color), style: StrokeStyle(lineWidth: width, lineCap: .round, lineJoin: .round)
        )
    }
    static func steam(_ c: inout GraphicsContext, _ xs: [Double], top: Double, bottom: Double) {
        for x in xs {
            var wisp = Path()
            wisp.move(to: CGPoint(x: x, y: bottom))
            wisp.addCurve(
                to: CGPoint(x: x, y: top), control1: CGPoint(x: x - 6, y: bottom - (bottom - top) * 0.3),
                control2: CGPoint(x: x + 6, y: top + (bottom - top) * 0.3))
            c.stroke(wisp, with: .color(.gray.opacity(0.45)), style: round)
        }
    }

    static func cookie(_ c: inout GraphicsContext) {
        let whole = Path(ellipseIn: CGRect(x: 24, y: 8, width: 68, height: 68))
        let bite = Path(ellipseIn: CGRect(x: 76, y: 2, width: 26, height: 26))
        c.fill(whole.subtracting(bite), with: .color(Color(red: 0.86, green: 0.6, blue: 0.32)))
        var edge = c
        edge.clip(to: whole.subtracting(bite))
        edge.stroke(
            Path(ellipseIn: CGRect(x: 27, y: 11, width: 62, height: 62)), with: .color(crust.opacity(0.5)),
            lineWidth: 3)
        for (x, y) in [
            (38.0, 26.0), (56.0, 20.0), (46.0, 44.0), (66.0, 38.0), (40.0, 58.0), (62.0, 58.0), (76.0, 50.0),
        ] {
            dot(&c, x, y, 8, 6, cocoa)
        }
        for (x, y) in [(96.0, 30.0), (100.0, 40.0), (92.0, 22.0)] {
            dot(&c, x, y, 4, 3, Color(red: 0.86, green: 0.6, blue: 0.32))
        }
    }

    static func pizza(_ c: inout GraphicsContext) {
        let slice = Path { p in
            p.move(to: CGPoint(x: 18, y: 78))
            p.addLine(to: CGPoint(x: 56, y: 12))
            p.addQuadCurve(to: CGPoint(x: 104, y: 44), control: CGPoint(x: 90, y: 14))
            p.closeSubpath()
        }
        c.fill(slice, with: .color(Color(red: 0.99, green: 0.8, blue: 0.38)))
        var crustLine = Path()
        crustLine.move(to: CGPoint(x: 56, y: 12))
        crustLine.addQuadCurve(to: CGPoint(x: 104, y: 44), control: CGPoint(x: 90, y: 14))
        c.stroke(crustLine, with: .color(crust), style: StrokeStyle(lineWidth: 9, lineCap: .round))
        for (x, y) in [(56.0, 30.0), (74.0, 38.0), (46.0, 52.0), (64.0, 54.0), (82.0, 28.0)] {
            dot(&c, x, y, 11, 11, red)
        }
        for (x, y) in [(36.0, 64.0), (70.0, 24.0), (86.0, 44.0)] { dot(&c, x, y, 6, 4, green) }
    }

    static func pasta(_ c: inout GraphicsContext) {
        dot(&c, 6, 46, 104, 32, white)
        c.stroke(
            Path(ellipseIn: CGRect(x: 6, y: 46, width: 104, height: 32)), with: .color(rim), lineWidth: 2)
        dot(&c, 16, 51, 84, 22, .gray.opacity(0.08))
        let noodle = Color(red: 0.97, green: 0.8, blue: 0.42)
        for (w, h) in [(64.0, 24.0), (52.0, 20.0), (40.0, 16.0), (30.0, 12.0), (56.0, 14.0)] {
            c.stroke(
                Path(ellipseIn: CGRect(x: 56 - w / 2, y: 52 - h / 2, width: w, height: h)),
                with: .color(noodle),
                lineWidth: 3)
        }
        dot(&c, 42, 38, 30, 16, red)
        dot(&c, 48, 40, 8, 5, .white.opacity(0.45))
        dot(&c, 60, 36, 9, 5, green)
        line(&c, [(80, 50), (96, 14)], .gray, width: 3.5)
        for dx in [-4.0, 0, 4] { line(&c, [(96 + dx, 14), (98 + dx, 4)], .gray, width: 2) }
    }

    static func dumpling(_ c: inout GraphicsContext) {
        steam(&c, [48, 66], top: 4, bottom: 22)
        let body = Path { p in
            p.move(to: CGPoint(x: 12, y: 66))
            p.addCurve(
                to: CGPoint(x: 104, y: 66), control1: CGPoint(x: 26, y: 12), control2: CGPoint(x: 90, y: 12))
            p.addQuadCurve(to: CGPoint(x: 12, y: 66), control: CGPoint(x: 58, y: 80))
        }
        c.fill(body, with: .color(white))
        c.stroke(body, with: .color(rim), lineWidth: 2)
        for i in 0..<6 {
            let x = 28 + Double(i) * 12
            let top = 34 - 8 * sin(Double(i + 1) / 7 * .pi)
            line(&c, [(x - 3, top + 14), (x + 2, top)], crust.opacity(0.45), width: 2)
        }
        var base = Path()
        base.move(to: CGPoint(x: 16, y: 66))
        base.addQuadCurve(to: CGPoint(x: 100, y: 66), control: CGPoint(x: 58, y: 79))
        c.stroke(base, with: .color(gold.opacity(0.8)), style: StrokeStyle(lineWidth: 4, lineCap: .round))
        for (x, y) in [(18.0, 76.0), (94.0, 76.0), (104.0, 72.0)] { dot(&c, x, y, 5, 3.5, green) }
    }

    static func taco(_ c: inout GraphicsContext) {
        var t = c
        t.translateBy(x: 58, y: 46)
        t.rotate(by: .degrees(-12))
        // A folded shell: the dome is the fold, the fillings spill from the open edge below it.
        for i in 0..<8 {
            let x = -44 + Double(i) * 11
            t.fill(
                Path(ellipseIn: CGRect(x: x, y: 8 + Double(i % 2) * 3, width: 16, height: 12)),
                with: .color(green))
        }
        for x in [-34.0, -6, 22] {
            t.fill(Path(ellipseIn: CGRect(x: x, y: 10, width: 11, height: 10)), with: .color(red))
        }
        for x in [-20.0, 8, 34] {
            t.fill(Path(ellipseIn: CGRect(x: x, y: 13, width: 10, height: 6)), with: .color(yellow))
        }
        let shell = Path { p in
            p.move(to: CGPoint(x: -50, y: 12))
            p.addCurve(
                to: CGPoint(x: 50, y: 12), control1: CGPoint(x: -48, y: -46), control2: CGPoint(x: 48, y: -46)
            )
            p.addQuadCurve(to: CGPoint(x: -50, y: 12), control: CGPoint(x: 0, y: 4))
        }
        t.fill(shell, with: .color(Color(red: 0.95, green: 0.72, blue: 0.3)))
        var fold = Path()
        fold.move(to: CGPoint(x: -38, y: 2))
        fold.addCurve(
            to: CGPoint(x: 38, y: 2), control1: CGPoint(x: -34, y: -34), control2: CGPoint(x: 34, y: -34))
        t.stroke(fold, with: .color(crust.opacity(0.45)), style: StrokeStyle(lineWidth: 2.5, lineCap: .round))
        for (x, y) in [(-22.0, -18.0), (4.0, -26.0), (24.0, -14.0), (-6.0, -8.0)] {
            t.fill(Path(ellipseIn: CGRect(x: x, y: y, width: 5, height: 3)), with: .color(crust.opacity(0.6)))
        }
    }

    static func salad(_ c: inout GraphicsContext) {
        let leaves: [(Double, Double, Double)] = [
            (24, 40, -20), (38, 30, -50), (56, 26, -80), (72, 30, -110), (88, 38, -150), (46, 40, -30),
            (66, 38, -130),
        ]
        for (x, y, angle) in leaves {
            var leaf = c
            leaf.translateBy(x: x, y: y)
            leaf.rotate(by: .degrees(angle))
            leaf.fill(Path(ellipseIn: CGRect(x: -4, y: -7, width: 26, height: 14)), with: .color(green))
            leaf.stroke(
                Path { p in
                    p.move(to: CGPoint(x: 0, y: 0))
                    p.addLine(to: CGPoint(x: 18, y: 0))
                }, with: .color(.white.opacity(0.35)), lineWidth: 1.2)
        }
        for (x, y) in [(40.0, 30.0), (66.0, 26.0)] { dot(&c, x, y, 12, 12, red) }
        dot(&c, 52, 34, 12, 8, yellow)
        let bowl = Path { p in
            p.move(to: CGPoint(x: 10, y: 44))
            p.addCurve(
                to: CGPoint(x: 58, y: 78), control1: CGPoint(x: 12, y: 66), control2: CGPoint(x: 34, y: 78))
            p.addCurve(
                to: CGPoint(x: 106, y: 44), control1: CGPoint(x: 82, y: 78), control2: CGPoint(x: 104, y: 66))
            p.closeSubpath()
        }
        c.fill(bowl, with: .color(crust))
        for y in [54.0, 64.0] {
            var grain = Path()
            grain.move(to: CGPoint(x: 22, y: y))
            grain.addQuadCurve(to: CGPoint(x: 94, y: y), control: CGPoint(x: 58, y: y + 8))
            c.stroke(
                grain, with: .color(.black.opacity(0.15)), style: StrokeStyle(lineWidth: 2, lineCap: .round))
        }
    }

    static func fish(_ c: inout GraphicsContext) {
        let tail = Path { p in
            p.move(to: CGPoint(x: 80, y: 42))
            p.addLine(to: CGPoint(x: 106, y: 20))
            p.addQuadCurve(to: CGPoint(x: 106, y: 64), control: CGPoint(x: 96, y: 42))
            p.closeSubpath()
        }
        c.fill(tail, with: .color(slate.opacity(0.85)))
        let body = Path { p in
            p.move(to: CGPoint(x: 10, y: 44))
            p.addCurve(
                to: CGPoint(x: 86, y: 42), control1: CGPoint(x: 28, y: 10), control2: CGPoint(x: 70, y: 14))
            p.addCurve(
                to: CGPoint(x: 10, y: 44), control1: CGPoint(x: 70, y: 72), control2: CGPoint(x: 28, y: 76))
        }
        c.fill(body, with: .color(slate))
        var belly = c
        belly.clip(to: body)
        belly.fill(
            Path(ellipseIn: CGRect(x: 10, y: 46, width: 76, height: 40)), with: .color(.white.opacity(0.3)))
        var gill = Path()
        gill.move(to: CGPoint(x: 34, y: 28))
        gill.addQuadCurve(to: CGPoint(x: 34, y: 58), control: CGPoint(x: 42, y: 43))
        c.stroke(
            gill, with: .color(.black.opacity(0.25)), style: StrokeStyle(lineWidth: 2.5, lineCap: .round))
        for (x, y) in [(48.0, 34.0), (60.0, 34.0), (54.0, 44.0), (66.0, 44.0)] {
            var scale = Path()
            scale.move(to: CGPoint(x: x, y: y))
            scale.addQuadCurve(to: CGPoint(x: x + 8, y: y), control: CGPoint(x: x + 4, y: y + 6))
            c.stroke(
                scale, with: .color(.white.opacity(0.45)), style: StrokeStyle(lineWidth: 1.8, lineCap: .round)
            )
        }
        dot(&c, 19, 35, 9, 9, .white)
        dot(&c, 22, 37.5, 4, 4, .black)
    }

    static func drumstick(_ c: inout GraphicsContext) {
        line(&c, [(56, 46), (90, 70)], rim, width: 13)
        dot(&c, 84.5, 68.5, 17, 17, rim)
        dot(&c, 90.5, 59.5, 17, 17, rim)
        line(&c, [(56, 46), (90, 70)], white, width: 9)
        dot(&c, 86, 70, 14, 14, white)
        dot(&c, 92, 61, 14, 14, white)
        var meat = c
        meat.translateBy(x: 40, y: 34)
        meat.rotate(by: .degrees(-35))
        let shape = Path(ellipseIn: CGRect(x: -32, y: -24, width: 64, height: 48))
        meat.fill(shape, with: .color(crust))
        meat.fill(
            Path(ellipseIn: CGRect(x: -26, y: -20, width: 40, height: 22)), with: .color(gold.opacity(0.35)))
        var gleam = Path()
        gleam.move(to: CGPoint(x: -20, y: -10))
        gleam.addQuadCurve(to: CGPoint(x: 4, y: -18), control: CGPoint(x: -10, y: -20))
        meat.stroke(
            gleam, with: .color(.white.opacity(0.5)), style: StrokeStyle(lineWidth: 3, lineCap: .round))
        for (x, y) in [(20.0, 66.0), (32.0, 74.0), (104.0, 40.0)] { dot(&c, x, y, 6, 4, green) }
    }

    static func egg(_ c: inout GraphicsContext) {
        let white = Path { p in
            p.move(to: CGPoint(x: 14, y: 44))
            p.addCurve(
                to: CGPoint(x: 56, y: 10), control1: CGPoint(x: 12, y: 20), control2: CGPoint(x: 34, y: 8))
            p.addCurve(
                to: CGPoint(x: 102, y: 38), control1: CGPoint(x: 80, y: 12), control2: CGPoint(x: 104, y: 18))
            p.addCurve(
                to: CGPoint(x: 60, y: 78), control1: CGPoint(x: 100, y: 62), control2: CGPoint(x: 84, y: 80))
            p.addCurve(
                to: CGPoint(x: 14, y: 44), control1: CGPoint(x: 32, y: 76), control2: CGPoint(x: 16, y: 66))
        }
        c.fill(white, with: .color(Self.white))
        c.stroke(white, with: .color(rim), lineWidth: 2)
        dot(&c, 42, 28, 30, 30, gold)
        var gleam = Path()
        gleam.move(to: CGPoint(x: 49, y: 40))
        gleam.addQuadCurve(to: CGPoint(x: 58, y: 33), control: CGPoint(x: 51, y: 34))
        c.stroke(
            gleam, with: .color(.white.opacity(0.7)), style: StrokeStyle(lineWidth: 2.5, lineCap: .round))
        for (x, y) in [(30.0, 52.0), (80.0, 40.0), (70.0, 64.0), (86.0, 54.0)] {
            dot(&c, x, y, 2.5, 2.5, .black.opacity(0.5))
        }
    }

    static func cheese(_ c: inout GraphicsContext) {
        let top = Path { p in
            p.move(to: CGPoint(x: 14, y: 36))
            p.addLine(to: CGPoint(x: 80, y: 14))
            p.addLine(to: CGPoint(x: 104, y: 36))
            p.closeSubpath()
        }
        let front = Path(roundedRect: CGRect(x: 14, y: 36, width: 90, height: 38), cornerRadius: 3)
        c.fill(front, with: .color(Color(red: 0.98, green: 0.76, blue: 0.28)))
        c.fill(top, with: .color(Color(red: 1, green: 0.87, blue: 0.5)))
        var holes = c
        holes.clip(to: front)
        for (x, y, d) in [
            (24.0, 46.0, 12.0), (50.0, 56.0, 16.0), (80.0, 44.0, 10.0), (88.0, 62.0, 12.0), (8.0, 62.0, 12.0),
        ] {
            holes.fill(
                Path(ellipseIn: CGRect(x: x, y: y, width: d, height: d * 0.85)),
                with: .color(crust.opacity(0.45)))
        }
        dot(&c, 56, 26, 9, 5, crust.opacity(0.35))
    }

    static func mushroom(_ c: inout GraphicsContext) {
        let stem = Path(roundedRect: CGRect(x: 44, y: 40, width: 28, height: 38), cornerRadius: 9)
        c.fill(stem, with: .color(white))
        c.stroke(stem, with: .color(rim), lineWidth: 2)
        line(&c, [(52, 52), (52, 70)], crust.opacity(0.2), width: 2)
        let cap = Path { p in
            p.move(to: CGPoint(x: 12, y: 46))
            p.addCurve(
                to: CGPoint(x: 104, y: 46), control1: CGPoint(x: 14, y: 2), control2: CGPoint(x: 102, y: 2))
            p.addQuadCurve(to: CGPoint(x: 12, y: 46), control: CGPoint(x: 58, y: 54))
        }
        c.fill(cap, with: .color(Color(red: 0.66, green: 0.4, blue: 0.22)))
        var gleam = Path()
        gleam.move(to: CGPoint(x: 26, y: 34))
        gleam.addQuadCurve(to: CGPoint(x: 46, y: 16), control: CGPoint(x: 30, y: 20))
        c.stroke(gleam, with: .color(.white.opacity(0.45)), style: StrokeStyle(lineWidth: 3, lineCap: .round))
        for (x, y) in [(60.0, 20.0), (78.0, 28.0), (50.0, 34.0), (88.0, 38.0)] {
            dot(&c, x, y, 6, 4, white.opacity(0.6))
        }
        for (x, y) in [(20.0, 72.0), (88.0, 74.0), (98.0, 66.0)] { dot(&c, x, y, 6, 4, green) }
    }

    static func lemon(_ c: inout GraphicsContext) {
        let body = Path { p in
            p.move(to: CGPoint(x: 8, y: 40))
            p.addCurve(
                to: CGPoint(x: 78, y: 34), control1: CGPoint(x: 22, y: 6), control2: CGPoint(x: 66, y: 2))
            p.addCurve(
                to: CGPoint(x: 8, y: 40), control1: CGPoint(x: 74, y: 74), control2: CGPoint(x: 18, y: 78))
        }
        c.fill(body, with: .color(yellow))
        var gleam = Path()
        gleam.move(to: CGPoint(x: 22, y: 30))
        gleam.addQuadCurve(to: CGPoint(x: 40, y: 18), control: CGPoint(x: 28, y: 20))
        c.stroke(gleam, with: .color(.white.opacity(0.6)), style: StrokeStyle(lineWidth: 3, lineCap: .round))
        var leaf = c
        leaf.translateBy(x: 66, y: 14)
        leaf.rotate(by: .degrees(-25))
        leaf.fill(Path(ellipseIn: CGRect(x: 0, y: -6, width: 26, height: 12)), with: .color(green))
        dot(&c, 64, 40, 42, 42, yellow)
        dot(&c, 67.5, 43.5, 35, 35, Color(red: 1, green: 0.95, blue: 0.62))
        for i in 0..<8 {
            let a = Double(i) / 8 * 2 * .pi
            line(&c, [(85, 61), (85 + 15 * cos(a), 61 + 15 * sin(a))], .white.opacity(0.9), width: 1.8)
        }
        dot(&c, 82, 58, 6, 6, yellow.opacity(0.8))
    }

    static func jar(_ c: inout GraphicsContext) {
        let glass = Path(roundedRect: CGRect(x: 30, y: 20, width: 56, height: 60), cornerRadius: 11)
        c.fill(glass, with: .color(Color(red: 0.86, green: 0.92, blue: 0.94).opacity(0.85)))
        var inside = c
        inside.clip(to: glass)
        inside.fill(Path(CGRect(x: 30, y: 36, width: 56, height: 44)), with: .color(red))
        for (x, y) in [(40.0, 66.0), (64.0, 70.0), (72.0, 42.0)] {
            inside.fill(
                Path(ellipseIn: CGRect(x: x, y: y, width: 6, height: 4)), with: .color(.white.opacity(0.35)))
        }
        c.fill(
            Path(roundedRect: CGRect(x: 38, y: 48, width: 40, height: 16), cornerRadius: 2),
            with: .color(white))
        line(&c, [(44, 56), (72, 56)], crust.opacity(0.5), width: 2)
        c.fill(
            Path(roundedRect: CGRect(x: 27, y: 10, width: 62, height: 13), cornerRadius: 3),
            with: .color(gold))
        for x in stride(from: 33.0, through: 83, by: 7) {
            line(&c, [(x, 12), (x, 21)], crust.opacity(0.35), width: 1.5)
        }
        line(&c, [(36, 30), (36, 44)], .white.opacity(0.7), width: 3)
    }

    static func cocktail(_ c: inout GraphicsContext) {
        let bowl = Path { p in
            p.move(to: CGPoint(x: 26, y: 14))
            p.addLine(to: CGPoint(x: 90, y: 14))
            p.addLine(to: CGPoint(x: 58, y: 48))
            p.closeSubpath()
        }
        let liquid = Path { p in
            p.move(to: CGPoint(x: 31, y: 19))
            p.addLine(to: CGPoint(x: 85, y: 19))
            p.addLine(to: CGPoint(x: 58, y: 46))
            p.closeSubpath()
        }
        c.fill(bowl, with: .color(Color(red: 0.86, green: 0.92, blue: 0.94).opacity(0.7)))
        c.fill(liquid, with: .color(Color(red: 0.93, green: 0.42, blue: 0.3)))
        c.stroke(bowl, with: .color(.gray.opacity(0.55)), style: StrokeStyle(lineWidth: 2, lineJoin: .round))
        line(&c, [(58, 48), (58, 74)], .gray.opacity(0.7), width: 3)
        dot(&c, 40, 71, 36, 7, .gray.opacity(0.55))
        line(&c, [(46, 26), (54, 20)], .white.opacity(0.6), width: 2.5)
        dot(&c, 80, 4, 20, 20, yellow)
        dot(&c, 83, 7, 14, 14, Color(red: 1, green: 0.95, blue: 0.62))
        line(&c, [(90, 8), (90, 20)], yellow.opacity(0.8), width: 1.5)
        line(&c, [(84, 14), (96, 14)], yellow.opacity(0.8), width: 1.5)
    }

    static func mug(_ c: inout GraphicsContext) {
        steam(&c, [40, 54, 68], top: 2, bottom: 20)
        dot(&c, 12, 70, 86, 11, white)
        c.stroke(
            Path(ellipseIn: CGRect(x: 12, y: 70, width: 86, height: 11)), with: .color(rim), lineWidth: 2)
        c.stroke(
            Path(roundedRect: CGRect(x: 66, y: 34, width: 24, height: 26), cornerRadius: 11),
            with: .color(red),
            lineWidth: 6)
        c.fill(
            Path(roundedRect: CGRect(x: 26, y: 24, width: 50, height: 50), cornerRadius: 9), with: .color(red)
        )
        dot(&c, 29, 23, 44, 9, cocoa)
        line(&c, [(34, 38), (34, 62)], .white.opacity(0.45), width: 3)
    }

    static func bowl(_ c: inout GraphicsContext) {
        for x in [44.0, 58, 72] {
            var steam = Path()
            steam.move(to: CGPoint(x: x, y: 32))
            steam.addCurve(
                to: CGPoint(x: x, y: 6), control1: CGPoint(x: x - 8, y: 24),
                control2: CGPoint(x: x + 8, y: 14))
            c.stroke(steam, with: .color(.gray.opacity(0.45)), style: round)
        }
        for (start, end) in [((66.0, 44.0), (106.0, 12.0)), ((72.0, 46.0), (111.0, 19.0))] {
            var stick = Path()
            stick.move(to: CGPoint(x: start.0, y: start.1))
            stick.addLine(to: CGPoint(x: end.0, y: end.1))
            c.stroke(stick, with: .color(crust), style: round)
        }
        let body = Path { p in
            p.move(to: CGPoint(x: 12, y: 44))
            p.addCurve(
                to: CGPoint(x: 58, y: 78), control1: CGPoint(x: 14, y: 66), control2: CGPoint(x: 34, y: 78))
            p.addCurve(
                to: CGPoint(x: 104, y: 44), control1: CGPoint(x: 82, y: 78), control2: CGPoint(x: 102, y: 66))
            p.closeSubpath()
        }
        c.fill(
            Path(roundedRect: CGRect(x: 44, y: 74, width: 28, height: 7), cornerRadius: 3), with: .color(red))
        c.fill(body, with: .color(red))
        var band = Path()
        band.move(to: CGPoint(x: 22, y: 56))
        band.addQuadCurve(to: CGPoint(x: 94, y: 56), control: CGPoint(x: 58, y: 68))
        c.stroke(band, with: .color(.white.opacity(0.6)), style: StrokeStyle(lineWidth: 2.5, lineCap: .round))
        c.fill(Path(ellipseIn: CGRect(x: 12, y: 37, width: 92, height: 14)), with: .color(gold.opacity(0.85)))
        for y in [41.0, 45.0] {
            var noodle = Path()
            noodle.move(to: CGPoint(x: 50, y: y))
            for i in 0..<4 {
                let x = 50 + Double(i) * 10
                noodle.addQuadCurve(to: CGPoint(x: x + 10, y: y), control: CGPoint(x: x + 5, y: y - 3))
            }
            c.stroke(noodle, with: .color(cream), style: StrokeStyle(lineWidth: 2, lineCap: .round))
        }
        c.fill(Path(ellipseIn: CGRect(x: 24, y: 39, width: 18, height: 9)), with: .color(cream))
        c.fill(Path(ellipseIn: CGRect(x: 29, y: 40.5, width: 8, height: 6)), with: .color(gold))
        for (x, y) in [(46.0, 39.0), (90.0, 42.0), (84.0, 39.5)] {
            c.fill(Path(ellipseIn: CGRect(x: x, y: y, width: 5, height: 3.5)), with: .color(green))
        }
    }

    static func bread(_ c: inout GraphicsContext) {
        let loaf = Path { p in
            p.move(to: CGPoint(x: 12, y: 72))
            p.addLine(to: CGPoint(x: 12, y: 54))
            p.addCurve(
                to: CGPoint(x: 104, y: 54), control1: CGPoint(x: 14, y: 16), control2: CGPoint(x: 102, y: 16))
            p.addLine(to: CGPoint(x: 104, y: 72))
            p.addQuadCurve(to: CGPoint(x: 12, y: 72), control: CGPoint(x: 58, y: 80))
        }
        c.fill(loaf, with: .color(crust))
        var base = Path()
        base.move(to: CGPoint(x: 14, y: 70))
        base.addQuadCurve(to: CGPoint(x: 102, y: 70), control: CGPoint(x: 58, y: 77))
        c.stroke(base, with: .color(.black.opacity(0.18)), style: StrokeStyle(lineWidth: 3, lineCap: .round))
        for x in [34.0, 54, 74] {
            var cut = Path()
            cut.move(to: CGPoint(x: x, y: 48))
            cut.addQuadCurve(to: CGPoint(x: x + 14, y: 32), control: CGPoint(x: x + 4, y: 36))
            c.stroke(cut, with: .color(cream), style: StrokeStyle(lineWidth: 4, lineCap: .round))
        }
        var gleam = Path()
        gleam.move(to: CGPoint(x: 22, y: 50))
        gleam.addQuadCurve(to: CGPoint(x: 30, y: 36), control: CGPoint(x: 23, y: 40))
        c.stroke(gleam, with: .color(.white.opacity(0.5)), style: StrokeStyle(lineWidth: 3, lineCap: .round))
        for (x, y) in [(60.0, 58.0), (40.0, 62.0), (82.0, 60.0)] {
            c.fill(Path(ellipseIn: CGRect(x: x, y: y, width: 5, height: 3)), with: .color(cream.opacity(0.8)))
        }
    }

    static func cupcake(_ c: inout GraphicsContext) {
        let wrapper = Path { p in
            p.move(to: CGPoint(x: 34, y: 48))
            p.addLine(to: CGPoint(x: 82, y: 48))
            p.addLine(to: CGPoint(x: 76, y: 80))
            p.addLine(to: CGPoint(x: 40, y: 80))
            p.closeSubpath()
        }
        c.fill(wrapper, with: .color(red))
        for i in 1..<6 {
            let t = Double(i) / 6
            var stripe = Path()
            stripe.move(to: CGPoint(x: 34 + 48 * t, y: 49))
            stripe.addLine(to: CGPoint(x: 40 + 36 * t, y: 79))
            c.stroke(stripe, with: .color(.white.opacity(0.35)), style: StrokeStyle(lineWidth: 2))
        }
        for rect in [
            CGRect(x: 28, y: 34, width: 28, height: 20), CGRect(x: 60, y: 34, width: 28, height: 20),
            CGRect(x: 40, y: 22, width: 36, height: 26),
        ] {
            c.fill(Path(ellipseIn: rect), with: .color(cream))
        }
        var stem = Path()
        stem.move(to: CGPoint(x: 60, y: 16))
        stem.addQuadCurve(to: CGPoint(x: 70, y: 4), control: CGPoint(x: 62, y: 6))
        c.stroke(stem, with: .color(green), style: StrokeStyle(lineWidth: 2.5, lineCap: .round))
        c.fill(Path(ellipseIn: CGRect(x: 52, y: 13, width: 14, height: 13)), with: .color(red))
        for (x, y) in [(36.0, 40.0), (78.0, 41.0), (48.0, 30.0), (70.0, 29.0), (62.0, 40.0)] {
            c.fill(Path(ellipseIn: CGRect(x: x, y: y, width: 5, height: 3)), with: .color(gold))
        }
    }

    static func herb(_ c: inout GraphicsContext) {
        var stem = Path()
        stem.move(to: CGPoint(x: 26, y: 78))
        stem.addCurve(
            to: CGPoint(x: 92, y: 10), control1: CGPoint(x: 48, y: 60), control2: CGPoint(x: 62, y: 22))
        c.stroke(stem, with: .color(green), style: StrokeStyle(lineWidth: 3.5, lineCap: .round))
        let leaves: [(Double, Double, Double)] = [
            (40, 60, -150), (52, 64, 20), (52, 44, -140), (64, 46, 10), (64, 28, -130), (76, 30, 0),
            (88, 14, -60),
        ]
        for (x, y, angle) in leaves {
            var leaf = c
            leaf.translateBy(x: x, y: y)
            leaf.rotate(by: .degrees(angle))
            leaf.fill(Path(ellipseIn: CGRect(x: 0, y: -5.5, width: 22, height: 11)), with: .color(green))
            var vein = Path()
            vein.move(to: CGPoint(x: 3, y: 0))
            vein.addLine(to: CGPoint(x: 17, y: 0))
            leaf.stroke(vein, with: .color(.white.opacity(0.4)), style: StrokeStyle(lineWidth: 1.2))
        }
        for (x, y) in [(84.0, 62.0), (96.0, 52.0), (100.0, 66.0)] {
            c.fill(Path(ellipseIn: CGRect(x: x, y: y, width: 6, height: 4)), with: .color(gold))
        }
    }
}
