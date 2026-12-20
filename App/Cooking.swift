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
            if cooking {
                Toggle("Keep display awake", isOn: $preventSleep).help(
                    "Prevent idle display sleep while this cooking view is open")
                Button("Reset") {
                    checked.removeAll()
                    completedSteps.removeAll()
                }.help("Clear this cooking checklist")
            }
        }.onChange(of: cooking && preventSleep, initial: true) { _, enabled in setAwake(enabled) }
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
}

extension Binding {
    func toggleMembership<ID: Hashable>(_ id: ID) where Value == Set<ID> {
        if !wrappedValue.insert(id).inserted { wrappedValue.remove(id) }
    }
}

extension View {
    /// Leave nested links and note buttons in charge of their own clicks.
    @ViewBuilder func cookingRow<ID: Hashable>(enabled: Bool, id: ID, completed: Binding<Set<ID>>)
        -> some View
    {
        if enabled {
            let done = completed.wrappedValue.contains(id)
            let toggle = { completed.toggleMembership(id) }
            self.frame(maxWidth: .infinity, alignment: .leading)
                .background {
                    Color.clear.contentShape(Rectangle()).onTapGesture(perform: toggle)
                }
                .focusable()
                .onKeyPress(.space) {
                    toggle()
                    return .handled
                }
                .accessibilityAction(named: done ? "Mark incomplete" : "Mark done", toggle)
        } else {
            self
        }
    }
}
