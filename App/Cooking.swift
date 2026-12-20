import SwiftUI

#if SWIFT_PACKAGE
    import RecipeCore
#endif

extension Journal {
    func locate(_ timer: CookingTimer) {
        guard let source = timer.source,
            let recipeID = components.batches.first(where: { $0.value.contains { $0.id == source.batchID } })?
                .key
        else {
            error = "The original batch is unavailable."
            return
        }
        if recipe.id != recipeID || selected != source.batchID {
            open(recipe: recipeID, batch: source.batchID)
        }
        guard recipe.id == recipeID, batch.id == source.batchID else { return }
        guard batch.steps.contains(where: { $0.id == source.stepID }) else {
            error = "The original step has been removed."
            return
        }
        isEditing = false
        page = .ingredients
        timerStep = source.stepID
    }
}

struct TimerStrip: View {
    let journal: Journal
    @Environment(TimerBoard.self) var board
    var body: some View {
        if !board.timers.isEmpty {
            TimelineView(.periodic(from: .now, by: 1)) { tick in
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack {
                        ForEach(board.ordered(at: tick.date)) { timer in
                            let seconds = timer.remaining(at: tick.date)
                            let clock = String(
                                format: "%02d:%02d:%02d", seconds / 3600, (seconds / 60) % 60, seconds % 60)
                            Button {
                                if timer.source != nil {
                                    journal.locate(timer)
                                } else {
                                    board.isPresented = true
                                }
                            } label: {
                                Label(
                                    "\(timer.recipe) · #\(timer.batch) · Step \(timer.step)   \(timer.finished ? "Done" : clock)",
                                    systemImage: timer.finished
                                        ? "bell.fill" : timer.paused == nil ? "timer" : "pause.fill"
                                )
                                .monospacedDigit().bold()
                            }.help("Go to the original cooking step").tint(
                                timer.finished ? .orange : .accentColor)
                        }
                    }.padding(8)
                }
            }.background(.bar)
        }
    }
}

extension Editor {
    var cooking: Bool { cookMode && !journal.isEditing && shown != .notes }
    var cookingControls: some View {
        HStack {
            Toggle("Cook", systemImage: "frying.pan", isOn: $cookMode).toggleStyle(.button)
                .accessibilityIdentifier("cookMode")
                .help("Enlarge the recipe, check off ingredients and mark the current step")
            if cooking {
                Toggle("Keep display awake", isOn: $preventSleep).help(
                    "Prevent idle display sleep while this cooking view is open")
                Button("Reset") {
                    checked.removeAll()
                    currentStep = nil
                }.help("Clear this cooking checklist")
            }
        }.onChange(of: cooking && preventSleep) { _, enabled in setAwake(enabled) }
            .onDisappear { setAwake(false) }
    }
    func setAwake(_ enabled: Bool) {
        if let activity {
            ProcessInfo.processInfo.endActivity(activity)
            self.activity = nil
        }
        if enabled {
            activity = ProcessInfo.processInfo.beginActivity(
                options: .idleDisplaySleepDisabled, reason: "Reading a recipe while cooking")
        }
    }
    func check(_ item: Ingredient) -> some View {
        Toggle(
            item.name,
            isOn: Binding(
                get: { checked.contains(item.id) },
                set: { included in
                    if included { checked.insert(item.id) } else { checked.remove(item.id) }
                })
        ).labelsHidden().toggleStyle(.checkbox).accessibilityLabel("Prepared " + item.name)
    }
}
