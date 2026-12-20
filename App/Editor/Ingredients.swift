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
                    Text(section.label).font(.headline).foregroundStyle(colors.herb)
                }
                ForEach(section.rows) { i in
                    HStack(alignment: .top, spacing: 8) {
                        Text(i.amount + " " + i.unit).monospacedDigit().bold().frame(
                            width: 78, alignment: .trailing
                        ).foregroundStyle(colors.paprika)
                        if i.prep.isEmpty {
                            Text(i.name).font(.headline)
                        } else {
                            Text(
                                "\(Text(i.name).font(.headline))\n\(Text(i.prep).foregroundStyle(.secondary))"
                            )
                        }
                        if let link = i.component {
                            ComponentBadge(journal: journal, id: i.id, link: link, editable: false)
                        }
                        if !i.name.isEmpty { IngredientNoteButton(journal: journal, name: i.name) }
                    }
                }
            }
            trackedValues(editing: editing)
        }
    }
}
