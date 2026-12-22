//
//  NewMammiouxUITests.swift
//  NewMammiouxUITests
//
//  Created by Teresa Van Dusen on 8/11/20.
//

import XCTest

final class NewMammiouxUITests: XCTestCase {

    private var app: XCUIApplication!

    override func setUpWithError() throws {
        continueAfterFailure = false
        app = XCUIApplication()
        app.launchArguments = ["-ui-testing"]
    }

    @MainActor
    func testLaunchShowsEmptyFeedingLog() throws {
        app.launch()
        XCTAssertTrue(app.navigationBars["Feeding Log"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.staticTexts["No Feedings Yet"].exists)
    }

    /// Goals can be changed without entering a baby name first.
    @MainActor
    func testSettingsEditableWithoutBabyName() throws {
        app.launch()
        app.buttons["Settings"].tap()

        let nameField = app.textFields["Baby's name"]
        XCTAssertTrue(nameField.waitForExistence(timeout: 5))
        XCTAssertEqual(nameField.value as? String, "Baby's name") // placeholder, i.e. empty

        XCTAssertTrue(element(labelContaining: "10 min").exists)
        app.steppers.firstMatch.buttons.element(boundBy: 1).tap() // Increment left side
        XCTAssertTrue(element(labelContaining: "11 min").waitForExistence(timeout: 2))
    }

    private func element(labelContaining text: String) -> XCUIElement {
        app.descendants(matching: .any)
            .matching(NSPredicate(format: "label CONTAINS %@", text))
            .firstMatch
    }

    @MainActor
    func testFeedingIsLoggedAndLogCanBeCleared() throws {
        app.launch()
        let left = app.buttons["Left side"]
        XCTAssertTrue(left.waitForExistence(timeout: 5))
        left.tap()
        sleep(2)
        left.tap()

        let cells = app.collectionViews.firstMatch.cells
        XCTAssertTrue(cells.firstMatch.waitForExistence(timeout: 5))
        XCTAssertTrue(app.buttons["Share Log"].isEnabled)
        XCTAssertFalse(app.buttons["Clear Log"].exists, "Delete-all should not be on the main screen")

        // Delete-all lives at the bottom of Settings and needs confirmation.
        app.buttons["Settings"].tap()
        let deleteAll = app.buttons["Delete All Feeding Records"]
        app.swipeUp()
        XCTAssertTrue(deleteAll.waitForExistence(timeout: 5))
        deleteAll.tap()
        app.buttons["Delete All"].tap()
        let disabled = expectation(for: NSPredicate(format: "isEnabled == false"), evaluatedWith: deleteAll)
        wait(for: [disabled], timeout: 5)

        app.navigationBars.buttons.element(boundBy: 0).tap() // Back
        XCTAssertTrue(app.staticTexts["No Feedings Yet"].waitForExistence(timeout: 5))
    }

    @MainActor
    func testLaunchPerformance() throws {
        measure(metrics: [XCTApplicationLaunchMetric()]) {
            XCUIApplication().launch()
        }
    }
}
