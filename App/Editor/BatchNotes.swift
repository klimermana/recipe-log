import AppKit
import SwiftUI

#if SWIFT_PACKAGE
    import RecipeCore
#endif

extension Editor {
    @ViewBuilder var notes: some View {
        bullets("Cooking notes", "What happened in the kitchen?", text: $batch.notes)
        bullets("Try next time", "What would you change?", text: $batch.next)
        heading("Tastings")
        tastings
        usedIn
    }
    @ViewBuilder var usedIn: some View {
        let uses = journal.components.uses(of: journal.recipe.id, batch: batch.id)
        if !uses.isEmpty {
            heading("Used in")
            ForEach(uses) { use in
                Button(
                    (use.recipeName.isEmpty ? "Untitled recipe" : use.recipeName) + " #\(use.batch.number) · "
                        + use.batch.date.formatted(date: .abbreviated, time: .omitted)
                ) { journal.open(recipe: use.recipe, batch: use.batch.id) }.buttonStyle(.link).help(
                    "Open the dish batch that used this batch, with its notes and tastings")
            }
        }
    }
    /// Shown on every page once filled, and always on Notes so it can be written while reading.
    @ViewBuilder var plan: some View {
        if shown == .notes || !(batch.plan ?? "").isEmpty {
            VStack(alignment: .leading, spacing: 6) {
                Label(
                    "Changes for this batch"
                        + (journal.recipe.base(of: batch).map { " · from #\($0.number)" } ?? ""),
                    systemImage: "lightbulb"
                ).font(.headline).foregroundStyle(.secondary)
                BulletList(
                    text: Binding(get: { batch.plan ?? "" }, set: { batch.plan = $0.isEmpty ? nil : $0 }),
                    placeholder: "What are you changing this time, and why?", snapshot: journal.snapshot)
            }.padding(12).frame(maxWidth: .infinity, alignment: .leading).background(
                .orange.opacity(0.1), in: RoundedRectangle(cornerRadius: 10))
        }
    }
    @ViewBuilder var tastings: some View {
        ForEach($batch.tastings) { $t in
            VStack(alignment: .leading, spacing: 6) {
                HStack {
                    DatePicker("Tasted", selection: $t.date).help("Change the date and time of this tasting")
                        .labelsHidden()
                    Spacer()
                    Button("Remove tasting", systemImage: "minus.circle") {
                        let id = t.id
                        journal.snapshot()
                        batch.tastings.removeAll { $0.id == id }
                    }.help("Remove this tasting and its notes").labelStyle(.iconOnly).buttonStyle(.borderless)
                }
                BulletList(text: $t.notes, placeholder: "How did it taste?", snapshot: journal.snapshot)
            }.padding().background(.quaternary.opacity(0.45), in: RoundedRectangle(cornerRadius: 12))
        }
        Button("Add Tasting", systemImage: "plus") {
            journal.snapshot()
            batch.tastings.append(Tasting())
        }.help("Record another dated tasting")
    }
    func heading(_ text: String) -> some View {
        HStack(spacing: 12) {
            Text(text).font(.system(size: 24, weight: .semibold, design: .serif))
            if text == "Ingredients" {
                Text("\(batch.ingredients.filter{!$0.name.isEmpty}.count)").font(.callout.bold())
                    .foregroundStyle(
                        colors.herb)
            }
            Rectangle().fill(colors.herb.opacity(0.28)).frame(height: 1).layoutPriority(-1)
        }.padding(.top, 10)
    }
    func bullets(_ label: String, _ placeholder: String, text: Binding<String>) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(label).font(.headline).foregroundStyle(.secondary)
            BulletList(text: text, placeholder: placeholder, snapshot: journal.snapshot)
        }
    }
}
