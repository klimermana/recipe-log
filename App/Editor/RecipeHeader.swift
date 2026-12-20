import AppKit
import SwiftUI

#if SWIFT_PACKAGE
    import RecipeCore
#endif

extension Editor {
    @ViewBuilder var header: some View {
        HStack(spacing: 12) {
            VStack(alignment: .leading, spacing: 8) {
                let count = batch.ingredients.count {
                    !$0.name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                }
                HStack(spacing: 8) {
                    Text("BATCH  \(batch.number)").font(.caption.bold()).tracking(1.5).foregroundStyle(
                        colors.paprika)
                    if !journal.isEditing {
                        Text("·").foregroundStyle(.secondary)
                        Text(batch.date, style: .date).font(.callout).foregroundStyle(.secondary)
                    }
                    if count > 0 {
                        Text("·").foregroundStyle(.secondary)
                        Text(count == 1 ? "1 ingredient" : "\(count) ingredients").font(.callout)
                            .foregroundStyle(.secondary)
                    }
                }
                // Names and titles can be changed in either mode.
                TextField("Recipe name", text: $journal.recipe.name).textFieldStyle(.plain).focused($naming)
                    .accessibilityIdentifier("recipeName")
                    .font(.system(size: 36, weight: .bold, design: .serif))
                if journal.isEditing || !journal.recipe.tags.isEmpty || tagging {
                    TextField("Add tags, separated by commas", text: $journal.recipe.tags).textFieldStyle(
                        .plain
                    )
                    .foregroundStyle(colors.herb).focused($tagging)
                }
            }.frame(maxWidth: .infinity, alignment: .leading)
            RecipePicture(journal: journal)
        }
        if journal.isEditing {
            HStack(spacing: 8) {
                TextField("Give this batch a title", text: $batch.title).font(.headline).textFieldStyle(
                    .plain
                )
                .focused($titling)
                DatePicker("Prepared", selection: $batch.date, displayedComponents: .date).help(
                    "Change the date you made this batch"
                ).labelsHidden()
                    .controlSize(.small)
            }
            HStack(spacing: 6) {
                Text("Makes").foregroundStyle(.secondary)
                TextField("Qty", text: $batch.yieldAmount).frame(width: 50).monospacedDigit()
                UnitPicker(value: $batch.yieldUnit, yield: true)
            }
        } else {
            HStack(spacing: 16) {
                TextField("Add a batch title", text: $batch.title).font(.headline).textFieldStyle(.plain)
                    .focused($titling)
                if !batch.yieldAmount.isEmpty {
                    Text("Makes \(batch.yieldAmount) \(batch.yieldUnit)").foregroundStyle(colors.herb)
                        .fontWeight(.medium).layoutPriority(1)
                }
            }
        }
    }
}
