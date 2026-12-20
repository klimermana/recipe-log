import AppKit
import SwiftUI

#if SWIFT_PACKAGE
    import RecipeCore
#endif

extension Editor {
    func addValue(_ value: TrackedValue) -> TrackedValue {
        journal.snapshot()
        var value = value
        value.id = journal.recipe.nextReferenceID
        journal.recipe.nextReferenceID += 1
        batch.values.append(value)
        return value
    }
    func updateValue(_ value: TrackedValue) {
        guard let i = batch.values.firstIndex(where: { $0.id == value.id }), batch.values[i] != value else {
            return
        }
        journal.snapshot()
        batch.values[i] = value
    }
    @ViewBuilder func trackedValues(editing: Bool) -> some View {
        if editing || !batch.values.isEmpty {
            heading("Tracked values")
        }
        if editing {
            if batch.values.isEmpty {
                Text(
                    "Track a temperature, time or amount to compare it between batches. Or select one in a step and choose Track Value."
                )
                .foregroundStyle(.secondary)
            }
            ForEach($batch.values) { $value in
                HStack {
                    TextField("Name", text: $value.name).textFieldStyle(.plain).font(.body.weight(.medium))
                    ValueFields(value: $value)
                    Button("Remove value", systemImage: "minus.circle") {
                        let id = value.id
                        journal.snapshot()
                        batch.values.removeAll { $0.id == id }
                    }.labelStyle(.iconOnly).buttonStyle(.borderless).help(
                        "Stop tracking this value. Steps that still use it show a warning.")
                }.controlSize(.small).id("value-\(value.id)")
            }
            Button("Add Value", systemImage: "plus") {
                _ = addValue(TrackedValue(0, kind: .temperature, "", "°F"))
            }
            .help("Track another temperature, time or amount")
        } else {
            ForEach(batch.values) { value in
                HStack(alignment: .firstTextBaseline) {
                    Text(value.label).monospacedDigit().bold().frame(width: 78, alignment: .trailing)
                        .foregroundStyle(colors.paprika)
                    Text(value.name).font(.headline)
                }
            }
        }
    }
    func moveStep(_ id: UUID, _ delta: Int) {
        guard let index = batch.steps.firstIndex(where: { $0.id == id }),
            batch.steps.indices.contains(index + delta)
        else { return }
        journal.snapshot()
        batch.steps.swapAt(index, index + delta)
    }
    /// Takes the mode explicitly so a page being replaced is not re-rendered in the new mode.
    @ViewBuilder func steps(editing: Bool, filter: String?, tagged: [UUID: [String]]) -> some View {
        ForEach(Array(batch.steps.enumerated()), id: \.element.id) { index, step in
            let tags = tagged[step.id] ?? []
            if filter == nil || tags.contains(filter!) {
                HStack(alignment: .top, spacing: 10) {
                    if cooking {
                        Button {
                            currentStep = step.id
                        } label: {
                            Text("\(index + 1)").font(.title2.bold()).frame(width: 36, height: 36)
                        }.accessibilityLabel("Mark step \(index+1) as current").accessibilityAddTraits(
                            currentStep == step.id ? .isSelected : [])
                    } else {
                        Text("\(index + 1)").bold().frame(width: 25, height: 25).foregroundStyle(colors.paper)
                            .background(colors.herb, in: Circle())
                    }
                    VStack(alignment: .leading, spacing: 4) {
                        if !tags.isEmpty {
                            Text(tags.joined(separator: " · ")).font(.caption.weight(.medium))
                                .foregroundStyle(colors.herb).help("Ingredient groups used in this step")
                        }
                        if editing {
                            stepEditor(step)
                        } else {
                            TimedInstruction(
                                batchID: batch.id, stepID: step.id, text: batch.render(step.text),
                                recipe: journal.recipe.name,
                                batch: batch.number, step: index + 1, large: cooking)
                        }
                    }
                }.padding(cooking ? 8 : 0).background(
                    !editing && currentStep == step.id ? Color.accentColor.opacity(0.16) : Color.clear,
                    in: RoundedRectangle(cornerRadius: 10)
                ).id(step.id.uuidString)
            }
        }
    }
    @ViewBuilder func method(editing: Bool) -> some View {
        let tagged = batch.groupsByStep
        var seen = Set<String>()
        let groups = batch.layout.sections.map(\.title).filter { title in
            tagged.values.contains { $0.contains(title) } && seen.insert(title).inserted
        }
        let filter = editing || groups.count < 2 ? nil : stepFilter.flatMap { groups.contains($0) ? $0 : nil }
        if editing {
            Text("Type @ to insert an ingredient. Click a green amount to change its share.").foregroundStyle(
                .secondary)
        }
        if !editing && groups.count > 1 {
            // The same folder tabs as the page, on a folder of their own inside the page.
            let folder = colors.tray.opacity(0.4)
            VStack(alignment: .leading, spacing: 0) {
                FolderTabs(
                    tabs: [(String?.none, "All")] + groups.map { (String?.some($0), $0) },
                    selection: $stepFilter, paper: folder, tray: colors.tray, compact: true
                ).help("Show only the steps that use one ingredient group")
                VStack(alignment: .leading, spacing: 14) {
                    steps(editing: false, filter: filter, tagged: tagged)
                }
                .padding(14).frame(maxWidth: .infinity, alignment: .leading)
                .background(
                    folder,
                    in: UnevenRoundedRectangle(
                        bottomLeadingRadius: 10, bottomTrailingRadius: 10, topTrailingRadius: 10))
            }
        } else {
            steps(editing: editing, filter: filter, tagged: tagged)
        }
        if editing {
            Button("Add Step", systemImage: "plus") {
                journal.snapshot()
                batch.steps.append(Step())
            }.help("Add another cooking instruction")
            ForEach(Array(batch.warnings.enumerated()), id: \.offset) { _, line in
                Text(line).foregroundStyle(colors.paprika)
            }
        }
    }
    func stepEditor(_ step: Step) -> some View {
        HStack(alignment: .top) {
            StepEditor(
                step: Binding(
                    get: { step },
                    set: { updated in
                        if let index = batch.steps.firstIndex(where: { $0.id == updated.id }) {
                            batch.steps[index] = updated
                        }
                    }), batch: batch, track: addValue, update: updateValue, active: activeStep == step.id,
                activate: { activeStep = step.id })
            Menu("Step options", systemImage: "ellipsis") {
                Button("Move Up") { moveStep(step.id, -1) }.help("Move this step earlier")
                Button("Move Down") { moveStep(step.id, 1) }.help("Move this step later")
                Button("Remove Step", role: .destructive) {
                    let id = step.id
                    journal.snapshot()
                    batch.steps.removeAll { $0.id == id }
                }.help("Delete this instruction")
            }.help("Reorder or remove this step").labelStyle(.iconOnly).menuStyle(.borderlessButton)
                .fixedSize()
        }
    }
}
