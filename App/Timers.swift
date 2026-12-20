import SwiftUI

#if SWIFT_PACKAGE
    import RecipeCore
#endif

@Observable @MainActor final class TimerBoard {
    private(set) var timers = [CookingTimer]()
    var isPresented = false
    private var alarm: Task<Void, Never>?
    private let key = "recipeLog.activeCookingTimers"
    private let defaults: UserDefaults
    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        if let data = defaults.data(forKey: key),
            let saved = try? JSONDecoder().decode([CookingTimer].self, from: data)
        {
            timers = saved
        }
    }
    func start(_ timer: CookingTimer) {
        let existing = timers.first { old in
            if let source = old.source { return source == timer.source && old.duration == timer.duration }
            // Timers saved before source IDs were introduced.
            return old.recipe == timer.recipe && old.batch == timer.batch && old.step == timer.step
                && old.instruction == timer.instruction && old.duration == timer.duration
        }
        if existing == nil { timers.append(timer) }
        isPresented = true
        refresh()
    }
    func pause(_ id: UUID) {
        guard let index = timers.firstIndex(where: { $0.id == id }) else { return }
        timers[index].togglePause(at: .now)
        refresh()
    }
    func extend(_ id: UUID) {
        guard let index = timers.firstIndex(where: { $0.id == id }) else { return }
        timers[index].extend(at: .now)
        refresh()
    }
    func remove(_ id: UUID) {
        timers.removeAll { $0.id == id }
        refresh()
    }
    /// Least time left first; finished timers have none. Ties keep the order they were started.
    func ordered(at now: Date) -> [CookingTimer] {
        timers.enumerated().sorted {
            ($0.element.remaining(at: now), $0.offset) < ($1.element.remaining(at: now), $1.offset)
        }.map(\.element)
    }
    func refresh() {
        alarm?.cancel()
        alarm = nil
        var notify = false
        let now = Date.now
        for i in timers.indices {
            if let next = timers[i].nextAlert, next <= now, timers[i].advance(at: now) { notify = true }
        }
        if notify {
            NSSound.beep()
            if !NSApp.isActive {
                NSApp.requestUserAttention(.informationalRequest)
            } else {
                isPresented = true
            }
        }
        if timers.isEmpty {
            isPresented = false
            defaults.removeObject(forKey: key)
            return
        }
        if let data = try? JSONEncoder().encode(timers) { defaults.set(data, forKey: key) }
        guard let deadline = timers.compactMap(\.nextAlert).min() else { return }
        alarm = Task { [weak self] in
            do {
                try await Task.sleep(for: .seconds(max(0, deadline.timeIntervalSinceNow)))
                self?.refresh()
            } catch {}
        }
    }
}

struct TimedInstruction: View {
    @Environment(TimerBoard.self) var board
    let batchID: UUID
    let stepID: UUID
    let text: String
    let recipe: String
    let batch: Int
    let step: Int
    var toggleDone: (() -> Void)?
    var body: some View {
        let times = CookingTime.find(in: text)
        Group {
            if toggleDone != nil, !times.isEmpty {
                Text(linked(times)).textSelection(.enabled)
            } else {
                Text(linked(times)).allowsHitTesting(toggleDone == nil)
            }
        }.accessibilityIdentifier("instruction-\(step)").help(
            times.map {
                "Click " + $0.label + " to start or view "
                    + Duration.seconds($0.seconds).formatted(
                        .units(allowed: [.hours, .minutes, .seconds], width: .wide))
            }.joined(separator: " • ")
        ).font(toggleDone == nil ? .title3 : .system(size: 16)).lineSpacing(toggleDone == nil ? 4 : 5)
            .environment(
                \.openURL,
                OpenURLAction { url in
                    if url.scheme == "recipe-check" {
                        toggleDone?()
                        return .handled
                    }
                    guard url.scheme == "recipe-timer", let index = Int(url.lastPathComponent),
                        times.indices.contains(index)
                    else { return .discarded }
                    start(times[index], index: index)
                    return .handled
                })
    }
    func start(_ time: CookingTime, index: Int) {
        board.start(
            CookingTimer(
                recipe: recipe, batch: batch, step: step, instruction: text, time: time,
                source: .init(batchID: batchID, stepID: stepID, index: index)))
    }
    func linked(_ times: [CookingTime]) -> AttributedString {
        let input = text as NSString
        // Route non-duration text through the same link handler so it never intercepts a timer.
        func plain(_ text: String) -> AttributedString {
            var body = AttributedString(text)
            if toggleDone != nil && !times.isEmpty {
                body.link = URL(string: "recipe-check://toggle")
                body.foregroundColor = .primary
            }
            return body
        }
        var result = AttributedString()
        var start = 0
        for (i, time) in times.enumerated() {
            result += plain(
                input.substring(with: NSRange(location: start, length: time.range.location - start)))
            var link = AttributedString(time.label)
            link.link = URL(string: "recipe-timer://start/\(i)")
            link.underlineStyle = .single
            link.inlinePresentationIntent = .stronglyEmphasized
            result += link
            start = NSMaxRange(time.range)
        }
        result += plain(input.substring(from: start))
        return result
    }
}

struct TimerButton: View {
    @Environment(TimerBoard.self) var board
    var body: some View {
        @Bindable var board = board
        let done = board.timers.filter(\.finished).count
        Button {
            board.isPresented.toggle()
        } label: {
            HStack(spacing: 4) {
                Image(systemName: done > 0 ? "bell.fill" : "timer")
                Text("Timers")
                if done > 0 {
                    Text("\(done) done").foregroundStyle(.orange).bold()
                } else if !board.timers.isEmpty {
                    Text("\(board.timers.count)").monospacedDigit()
                }
            }
        }
        .accessibilityLabel("Cooking timers, \(board.timers.count) total, \(done) finished")
        .help("Show cooking timers across all recipes")
        .popover(isPresented: $board.isPresented) {
            VStack(alignment: .leading, spacing: 10) {
                Text("Cooking timers").font(.headline)
                if board.timers.isEmpty {
                    Text("Click an underlined time in Read mode to start a timer.").foregroundStyle(
                        .secondary)
                } else {
                    ScrollView {
                        VStack(spacing: 10) {
                            ForEach(board.ordered(at: .now)) { timer in
                                Divider()
                                timerRow(timer)
                            }
                        }
                    }.frame(height: CGFloat(min(3, board.timers.count) * 116))
                }
            }.padding().frame(width: 380)
        }
    }
    func timerRow(_ timer: CookingTimer) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                Text(timer.recipe).bold().lineLimit(1)
                Spacer()
                Text("Batch \(timer.batch) · Step \(timer.step) · \(timer.duration)").font(.caption)
                    .fixedSize()
            }
            Text(timer.instruction).lineLimit(2).help(timer.instruction)
            HStack {
                if timer.finished {
                    Text("Done").foregroundStyle(.orange).bold()
                } else if timer.paused != nil {
                    countdown(timer, date: .now)
                    Text("Paused").font(.caption)
                } else {
                    TimelineView(.periodic(from: .now, by: 1)) { context in
                        countdown(timer, date: context.date)
                    }
                }
                Spacer()
                Button("+1 min") { board.extend(timer.id) }.help("Add one minute to this timer")
                if !timer.finished {
                    Button(
                        timer.paused == nil ? "Pause" : "Resume",
                        systemImage: timer.paused == nil ? "pause.fill" : "play.fill"
                    ) { board.pause(timer.id) }
                    .labelStyle(.iconOnly).help(
                        timer.paused == nil ? "Pause this timer" : "Resume this timer")
                }
                Button(timer.finished ? "Dismiss" : "Cancel", systemImage: "xmark") {
                    board.remove(timer.id)
                }.labelStyle(.iconOnly).help(
                    timer.finished ? "Dismiss this finished timer" : "Cancel this timer")
            }
        }
    }
    func countdown(_ timer: CookingTimer, date: Date) -> some View {
        let n = timer.remaining(at: date)
        return Text(String(format: "%02d:%02d:%02d", n / 3600, (n / 60) % 60, n % 60))
            .font(.title3.monospacedDigit().bold())
    }
}
