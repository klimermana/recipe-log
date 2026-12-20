import AppKit
import SwiftUI

#if SWIFT_PACKAGE
    import RecipeCore
#endif

extension Editor {
    @ViewBuilder func ingredients(_ scroll: ScrollViewProxy, editing: Bool) -> some View {
        if editing {
            IngredientList(journal: journal, batch: $batch, scroll: scroll)
            trackedValues(editing: editing)
        } else {
            let sections = batch.layout.sections
            ForEach(sections) { section in
                if section.id != 0 || (sections.count > 1 && !section.rows.isEmpty) {
                    Text(section.label).font(cooking ? .title3 : .headline).foregroundStyle(colors.herb)
                }
                ForEach(section.rows) { i in
                    HStack(alignment: .top, spacing: 8) {
                        Group {
                            if cooking {
                                let done = checked.contains(i.id)
                                Image(systemName: done ? "checkmark.square.fill" : "square")
                                    .foregroundStyle(done ? colors.herb : Color.secondary)
                                    .accessibilityLabel(done ? "\(i.name) done" : "\(i.name) pending")
                            }
                            Text(i.amount + " " + i.unit).monospacedDigit().bold().frame(
                                width: 78, alignment: .trailing
                            ).foregroundStyle(colors.paprika)
                            if i.prep.isEmpty {
                                Text(i.name).font(cooking ? .system(size: 15, weight: .semibold) : .headline)
                            } else {
                                Text(
                                    "\(Text(i.name).font(cooking ? .system(size:15,weight:.semibold) : .headline))\n\(Text(i.prep).foregroundStyle(.secondary))"
                                )
                            }
                        }.allowsHitTesting(!cooking)
                        if let link = i.component {
                            ComponentBadge(journal: journal, id: i.id, link: link, editable: false)
                        }
                        if !i.name.isEmpty { IngredientNoteButton(journal: journal, name: i.name) }
                    }.cookingRow(enabled: cooking, id: i.id, completed: $checked)
                }
            }
            trackedValues(editing: editing)
        }
    }
}
