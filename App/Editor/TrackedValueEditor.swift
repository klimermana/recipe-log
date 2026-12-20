import AppKit
import SwiftUI

#if SWIFT_PACKAGE
    import RecipeCore
#endif

struct ValuePanel: View {
    let title: String
    let save: (TrackedValue) -> Void
    let cancel: () -> Void
    let detach: (() -> Void)?
    @State private var value: TrackedValue
    init(
        value: TrackedValue, title: String, save: @escaping (TrackedValue) -> Void,
        cancel: @escaping () -> Void, detach: (() -> Void)? = nil
    ) {
        self.title = title
        self.save = save
        self.cancel = cancel
        self.detach = detach
        _value = State(initialValue: value)
    }
    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(title).font(.headline)
            HStack {
                TextField("Name, such as Oil temperature", text: $value.name).frame(minWidth: 160)
                ValueFields(value: $value)
            }.controlSize(.small)
            HStack {
                if let detach {
                    Button("Remove from step", role: .destructive) { detach() }.help(
                        "Keep the text in the step but stop tracking it here")
                }
                Spacer()
                Button("Cancel") { cancel() }.help("Leave the step unchanged")
                Button("Save") { save(value) }.disabled(
                    value.name.trimmingCharacters(in: .whitespaces).isEmpty
                )
                .buttonStyle(.borderedProminent).help("Save this tracked value")
            }
        }.padding(10).background(.quaternary, in: RoundedRectangle(cornerRadius: 8))
    }
}

/// Value, kind and unit controls shared by the step panel and the tracked values list.
struct ValueFields: View {
    @Binding var value: TrackedValue
    var body: some View {
        TextField("Value", text: $value.value).frame(width: 70).monospacedDigit()
        let units = value.kind.units
        if !units.isEmpty {
            Picker("Unit", selection: $value.unit) {
                ForEach(units.contains(value.unit) ? units : [value.unit] + units, id: \.self) { Text($0) }
            }.labelsHidden().fixedSize().help("Unit for this value")
        } else if value.kind == .amount {
            TextField("Unit", text: $value.unit).frame(width: 60)
        }
        Picker(
            "Kind",
            selection: Binding(
                get: { value.kind },
                set: { kind in
                    value.kind = kind
                    if !kind.units.isEmpty && !kind.units.contains(value.unit) { value.unit = kind.units[0] }
                    if kind == .text { value.unit = "" }
                })
        ) {
            ForEach(TrackedValue.Kind.allCases, id: \.self) { Text($0.rawValue.capitalized) }
        }.labelsHidden().fixedSize().help("Temperature, time, amount or text")
    }
}
