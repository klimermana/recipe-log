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
        app.typeKey("n", modifierFlags: [.command, .shift])
        app.typeKey("c", modifierFlags: [.command, .shift])
        XCTAssertTrue(app.staticTexts["Compare batches"].waitForExistence(timeout: 5))
        app.typeKey(.escape, modifierFlags: [])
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
