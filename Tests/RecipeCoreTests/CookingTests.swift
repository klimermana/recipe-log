import Foundation
import RecipeCore
import Testing

@testable import RecipeLog

@Test func rangeUsesOneTimerAtFirstCheck() throws {
    let sentence = "🌶️ Heat gently to 225–250°F. Hold for 15–20 minutes, then heat to 325°F."
    let found = CookingTime.find(in: sentence)
    #expect(found.count == 1)
    let time = try #require(found.first)
    #expect(time.label == "15–20 minutes")
    #expect((sentence as NSString).substring(with: time.range) == time.label)
    #expect(time.seconds == 900)
    let now = Date()
    var timer = CookingTimer(
        recipe: "Chili Crisp", batch: 1, step: 6, instruction: sentence, time: time, now: now)
    #expect(!timer.advance(at: now.addingTimeInterval(899)) == true)
    #expect(timer.advance(at: now.addingTimeInterval(900)) == true)
    #expect(timer.finished)
    #expect(timer.nextAlert == nil)
    #expect(!timer.advance(at: now.addingTimeInterval(1200)) == true)
    timer.extend(at: now.addingTimeInterval(1200))
    #expect(timer.remaining(at: now.addingTimeInterval(1200)) == 60)
    #expect(timer.advance(at: now.addingTimeInterval(1260)) == true)
}

@Test func commonCookingDurations() {
    for (text, seconds) in [
        ("Wait 1 hour and 30 minutes, then toast 5 sec.", [5400.0, 5]),
        ("Cook 15 min to 20 min.", [900]), ("Proof for 1½ hours.", [5400]), ("Rest half an hour", [1800]),
        ("Mix 45s, bake 10 to 12 mins.", [45, 600]), ("1h30m", [5400]),
        ("Rest for 1/2 hr. Cook 2.5 minutes.", [1800, 150]),
        ("Use 1 tsp of salt as needed, 10 ml oil and 2 g sugar at 180°C.", []),
        ("Chill for two days.", [172800]), ("After a 15-minute rest", [900]),
    ] {
        #expect(CookingTime.find(in: text).map(\.seconds) == seconds, "\(text)")
    }
}

@Test func independentCookingStagesSurvivePauseAndRestore() throws {
    let now = Date()
    let time = try #require(CookingTime.find(in: "10 minutes").first)
    var first = CookingTimer(recipe: "Bread", batch: 1, step: 3, instruction: "Proof", time: time, now: now)
    var second = CookingTimer(recipe: "Bread", batch: 2, step: 4, instruction: "Bake", time: time, now: now)
    first.togglePause(at: now.addingTimeInterval(30))
    #expect(first.nextAlert == nil)
    #expect(first.remaining(at: now.addingTimeInterval(900)) == 570)
    #expect(second.advance(at: now.addingTimeInterval(600)) == true)
    let saved = try JSONEncoder().encode([first, second])
    let restored = try JSONDecoder().decode([CookingTimer].self, from: saved)
    #expect(restored[1].finished && restored[1].step == 4)
    first = restored[0]
    first.togglePause(at: now.addingTimeInterval(800))
    #expect(first.nextAlert == now.addingTimeInterval(1370))
    #expect(first.instruction == "Proof")
    #expect(first.id != second.id)
}

@Test func fractionalLinksDisplayAndScale() throws {
    var b = chili().latest
    b.steps = [Step("Heat [1:1/2]."), Step("Add [1:¼].")]
    let portion = try #require(Portion("[1:1/2]"))
    #expect(portion.label(for: b.ingredients[0]) == "½ · 75 ml peanut oil")
    #expect(portion.token == "[1:½]")
    #expect(b.allocated(1) == 0.75)
    #expect(b.scaled(2).render(b.steps[0].text) == "Heat 150 ml peanut oil.")
    #expect(Portion("[1:1/0]") == nil)
    #expect(Portion("[1:2]") == nil)
    #expect(Portion("[1:0]") == nil)
}

@Test @MainActor func inlineAmountsPreserveStepSource() {
    let content = NSMutableAttributedString(string: "Heat 🌶️ ")
    for token in ["[1:½]", "[2]"] {
        content.append(
            NSAttributedString(attachment: IngredientAttachment(token: token, label: "Ingredient")))
    }
    #expect(MethodView.stored(content) == "Heat 🌶️ [1:½][2]")
}
@Test @MainActor func insertingAndReplacingPortionsInNativeView() throws {
    let view = MethodView(frame: CGRect(x: 0, y: 0, width: 400, height: 90))
    view.isRichText = true
    let session = StepSession()
    session.view = view
    let ingredient = Ingredient(1, "oil", "1.5", "cup")
    let text = "Heat 🌶️ @oil gently."
    view.string = text
    let location = (text as NSString).range(of: "@oil")
    view.setSelectedRange(NSRange(location: NSMaxRange(location), length: 0))
    session.replace(Portion(id: 1, share: 1), item: ingredient)
    #expect(MethodView.stored(view.attributedString()) == "Heat 🌶️ [1] gently.")
    let range = NSRange(location: location.location, length: 1)
    let edit = PortionEdit(token: "[1]", range: range)
    session.replace(Portion(id: 1, share: 0.5), item: ingredient, existing: edit)
    #expect(MethodView.stored(view.attributedString()) == "Heat 🌶️ [1:½] gently.")
    session.replace(nil, item: nil, existing: edit)
    #expect(MethodView.stored(view.attributedString()) == "Heat 🌶️ [1:½] gently.")
    session.replace(nil, item: nil, existing: PortionEdit(token: "[1:½]", range: range))
    #expect(view.string == "Heat 🌶️  gently.")
    view.setSelectedRange(NSRange(location: location.location, length: 0))
    session.replace(Portion(id: 1, share: 1), item: ingredient)
    session.detach(ingredient, existing: edit)
    #expect(MethodView.stored(view.attributedString()) == "Heat 🌶️ oil gently.")
}

@Test @MainActor func shelfRestoresAndClearsIndependentTimers() throws {
    let suite = "TimerTests." + UUID().uuidString
    let defaults = try #require(UserDefaults(suiteName: suite))
    defer { defaults.removePersistentDomain(forName: suite) }
    let board = TimerBoard(defaults: defaults)
    let duration = try #require(CookingTime.find(in: "20 minutes").first)
    let timer = CookingTimer(recipe: "Loaf", batch: 2, step: 4, instruction: "Bake", time: duration)
    board.start(timer)
    board.pause(timer.id)
    let restored = TimerBoard(defaults: defaults)
    #expect(restored.timers.first?.paused != nil)
    restored.extend(timer.id)
    #expect(restored.timers.first?.remaining(at: .now) == 1260)
    restored.remove(timer.id)
    #expect(TimerBoard(defaults: defaults).timers.isEmpty)
}

@Test @MainActor func repeatedClicksKeepTheOriginalCountdownAcrossLaunches() throws {
    let suite = "TimerTests." + UUID().uuidString
    let defaults = try #require(UserDefaults(suiteName: suite))
    defer { defaults.removePersistentDomain(forName: suite) }
    let board = TimerBoard(defaults: defaults)
    let duration = try #require(CookingTime.find(in: "5 minutes").first)
    let batch = UUID()
    let step = UUID()
    func link(_ batchID: UUID, _ index: Int) -> CookingTimer {
        CookingTimer(
            recipe: "Loaf", batch: 2, step: 4, instruction: "Bake 5 minutes, rest 5 minutes", time: duration,
            source: .init(batchID: batchID, stepID: step, index: index))
    }
    let timer = link(batch, 0)
    board.start(timer)
    board.extend(timer.id)
    board.isPresented = false
    board.start(link(batch, 0))
    #expect(board.isPresented)
    #expect(board.timers.count == 1)
    #expect(board.timers.first?.end == timer.end.addingTimeInterval(60))
    board.pause(timer.id)
    let restored = TimerBoard(defaults: defaults)
    restored.start(link(batch, 1))
    restored.start(link(UUID(), 0))
    restored.start(link(batch, 0))
    #expect(restored.timers.first?.paused != nil)
    #expect(restored.timers.count == 3)
    restored.remove(timer.id)
    restored.start(link(batch, 0))
    #expect(restored.timers.count == 3)
    for entry in restored.timers { restored.remove(entry.id) }
}

@Test @MainActor func timersListLeastTimeLeftFirst() throws {
    let suite = "TimerTests." + UUID().uuidString
    let defaults = try #require(UserDefaults(suiteName: suite))
    defer { defaults.removePersistentDomain(forName: suite) }
    let board = TimerBoard(defaults: defaults)
    func timer(_ text: String) throws -> CookingTimer {
        CookingTimer(
            recipe: text, batch: 1, step: 1, instruction: text,
            time: try #require(CookingTime.find(in: text).first))
    }
    for text in ["10 minutes", "5 minutes", "20 minutes"] { board.start(try timer(text)) }
    #expect(board.ordered(at: .now).map(\.recipe) == ["5 minutes", "10 minutes", "20 minutes"])
    let paused = try #require(board.timers.first { $0.recipe == "10 minutes" })
    board.pause(paused.id)
    let later = Date.now.addingTimeInterval(1000)
    #expect(board.ordered(at: later).map(\.recipe) == ["5 minutes", "20 minutes", "10 minutes"])
    for entry in board.timers { board.remove(entry.id) }
}

@Test @MainActor func timerNavigationFollowsStepIdentityAfterReordering() throws {
    let database = try Library(memory: true)
    var recipe = chili()
    let first = recipe.latest
    let step = first.steps[0]
    let time = try #require(CookingTime.find(in: "5 minutes").first)
    let timer = CookingTimer(
        recipe: recipe.name, batch: 1, step: 1, instruction: step.text, time: time,
        source: .init(batchID: first.id, stepID: step.id, index: 0))
    recipe.duplicate()
    recipe.batches[0].steps.reverse()
    try database.save(recipe, existing: nil)
    let journal = Journal(store: database)
    journal.locate(timer)
    #expect(journal.selected == first.id && journal.timerStep == step.id)
    #expect(!journal.isEditing)
}
