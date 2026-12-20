import XCTest

@MainActor final class RecipeLogUITests: XCTestCase {
    private func launch() -> XCUIApplication {
        let app = XCUIApplication()
        app.launchArguments = ["--isolated-ui-tests"]
        app.launch()
        return app
    }
    func testNewRecipeSupportsCookingAndBatchComparison() {
        let app = launch()
        app.typeKey("n", modifierFlags: .command)
        let name = app.textFields["recipeName"].firstMatch
        XCTAssertTrue(name.waitForExistence(timeout: 5))
        name.click()
        name.typeText("Kitchen test")
        app.typeKey("e", modifierFlags: .command)
        let cook = app.descendants(matching: .any)["cookMode"].firstMatch
        XCTAssertTrue(cook.waitForExistence(timeout: 5))
        cook.click()
        XCTAssertTrue(app.buttons["Reset"].waitForExistence(timeout: 3))
        app.buttons["New Batch"].firstMatch.click()
        app.typeKey("c", modifierFlags: [.command, .shift])
        XCTAssertTrue(app.staticTexts["Compare batches"].waitForExistence(timeout: 5))
        app.typeKey(.escape, modifierFlags: [])
    }
    func testCookModeChecksMultipleRowsAndHidesMarksWhenTurnedOff() throws {
        let app = launch()
        app.typeKey("n", modifierFlags: .command)
        app.buttons["Method"].firstMatch.click()
        let instruction = app.textViews["Method instruction"].firstMatch
        XCTAssertTrue(instruction.waitForExistence(timeout: 4))
        instruction.click()
        app.typeText("Stir the soup.")
        XCTAssertEqual(instruction.value as? String, "Stir the soup.")
        app.buttons["Add Step"].firstMatch.click()
        app.textViews.matching(identifier: "Method instruction").element(boundBy: 1).click()
        app.typeText("Serve the soup.")
        app.typeKey("e", modifierFlags: .command)
        let cook = app.descendants(matching: .any)["cookMode"].firstMatch
        cook.click()
        let first = app.descendants(matching: .any)["instruction-1"].firstMatch
        let second = app.descendants(matching: .any)["instruction-2"].firstMatch
        first.click()
        second.click()
        let firstMark = app.descendants(matching: .any)["Step 1 done"].firstMatch
        let secondMark = app.descendants(matching: .any)["Step 2 done"].firstMatch
        XCTAssertTrue(firstMark.waitForExistence(timeout: 2))
        XCTAssertTrue(secondMark.exists)
        first.click()
        XCTAssertFalse(firstMark.exists)
        XCTAssertTrue(secondMark.exists)
        cook.click()
        XCTAssertFalse(secondMark.exists)
        cook.click()
        XCTAssertTrue(secondMark.exists)
        app.buttons["Reset"].click()
        XCTAssertFalse(secondMark.exists)
    }

    func testIngredientTextTogglesAndTimerLinkDoesNotCompleteStep() {
        let app = launch()
        app.typeKey("n", modifierFlags: .command)
        let name = app.descendants(matching: .any)["ingredientName"].firstMatch
        name.click()
        app.typeText("Salt")
        app.buttons["Method"].firstMatch.click()
        let method = app.textViews["Method instruction"].firstMatch
        method.click()
        method.typeText("Simmer for 5 minutes.")
        XCTAssertEqual(method.value as? String, "Simmer for 5 minutes.")
        app.typeKey("e", modifierFlags: .command)
        app.descendants(matching: .any)["cookMode"].firstMatch.click()
        let ingredient = app.staticTexts["Salt"].firstMatch
        ingredient.click()
        let checked = app.descendants(matching: .any)["Salt done"].firstMatch
        XCTAssertTrue(checked.waitForExistence(timeout: 2))
        ingredient.click()
        XCTAssertFalse(checked.exists)
        let duration = app.descendants(matching: .any)["instruction-1"].firstMatch

        let start = duration.coordinate(withNormalizedOffset: CGVector(dx: 0, dy: 0.5))
        let words = start.withOffset(CGVector(dx: 25, dy: 0))
        words.click()
        XCTAssertTrue(app.descendants(matching: .any)["Step 1 done"].firstMatch.exists)
        words.click()
        XCTAssertFalse(app.descendants(matching: .any)["Step 1 done"].firstMatch.exists)
        start.withOffset(CGVector(dx: 115, dy: 0)).click()
        XCTAssertTrue(app.buttons["+1 min"].firstMatch.waitForExistence(timeout: 3))
        app.typeKey(.escape, modifierFlags: [])
        XCTAssertFalse(app.descendants(matching: .any)["Step 1 done"].firstMatch.exists)
    }

    func testNewIngredientMovesFocusToQuantity() {
        let app = launch()
        app.typeKey("n", modifierFlags: .command)
        let add = app.descendants(matching: .any)["addIngredient"].firstMatch
        XCTAssertTrue(add.waitForExistence(timeout: 5))
        add.click()
        app.typeText("25")
        XCTAssertEqual(app.textFields.matching(NSPredicate(format: "value == '25'")).count, 1)
    }
}
