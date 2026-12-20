import AppKit
import SwiftUI

#if SWIFT_PACKAGE
    import RecipeCore
#endif

struct PortionPanel: View {
    let item: Ingredient
    let original: Portion
    let used: Double
    let save: (Portion?) -> Void
    let useName: () -> Void
    let cancel: () -> Void
    @State private var input: String
    init(
        item: Ingredient, original: Portion, used: Double, save: @escaping (Portion?) -> Void,
        useName: @escaping () -> Void, cancel: @escaping () -> Void
    ) {
        self.item = item
        self.original = original
        self.used = used
        self.save = save
        self.useName = useName
        self.cancel = cancel
        _input = State(initialValue: Amount.show(original.share))
    }
    var body: some View {
        let value = Amount.parse(input).flatMap { Portion(id: item.id, share: $0) }
        let remainder = 1 - used + original.share
        VStack(alignment: .leading, spacing: 8) {
            Text("Total · " + item.label()).font(.headline)
            HStack {
                TextField("Fraction", text: $input).frame(width: 60)
                ForEach(["¼", "⅓", "½", "⅔", "¾", "1"], id: \.self) { fraction in
                    Button(fraction) { input = fraction }.help("Use \(fraction) of the total")
                }
                if remainder > 1e-8 && remainder < 1 {
                    Button("Rest") { input = Amount.show(remainder) }.help(
                        "Use everything not assigned elsewhere")
                }
            }.controlSize(.small)
            if let value {
                Text("This step · " + item.label(value.share)).bold()
                if value.share > remainder + 1e-8 {
                    Text("This would use more than the batch total.").foregroundStyle(.orange)
                } else if remainder - value.share > 1e-8 {
                    Text("Left to assign · " + item.label(remainder - value.share))
                }
            } else {
                Text("Enter a share above 0 and up to 1, such as 1/3.").foregroundStyle(.orange)
            }
            HStack {
                Button("Remove link", role: .destructive) { save(nil) }.help(
                    "Remove this occurrence from the instruction")
                Button("Use name only", action: useName)
                    .help("Replace the amount with plain text for an ingredient prepared earlier")
                Spacer()
                Button("Cancel") { cancel() }.help("Keep the original amount")
                Button("Apply") { if let value { save(value) } }.disabled(value == nil).buttonStyle(
                    .borderedProminent
                ).help("Update this ingredient in the step")
            }
        }.padding(10).background(.quaternary, in: RoundedRectangle(cornerRadius: 8))
    }
}
