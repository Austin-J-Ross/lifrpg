import XCTest

final class LifeRPGUITests: XCTestCase {
    func testLoadoutFiltersAndHealthNavigation() {
        let app = XCUIApplication()
        app.launchArguments = ["--demo-screenshot"]
        app.launch()
        XCTAssertTrue(app.buttons["Complete Review materials model"].waitForExistence(timeout: 10))
        app.buttons["Habits"].tap()
        XCTAssertFalse(app.buttons["Complete Review materials model"].exists)
        XCTAssertTrue(app.buttons["Complete Write a scene"].exists)
        app.buttons["Habits"].tap()
        XCTAssertTrue(app.buttons["Complete Review materials model"].waitForExistence(timeout: 5))
        for (domain, title) in [("Financial", "Life stats"), ("Mental", "Mental stats"), ("Physical", "Physical stats")] {
            app.buttons["homeShortcut"].tap()
            app.buttons[domain + " health"].firstMatch.tap()
            XCTAssertTrue(app.navigationBars[title].waitForExistence(timeout: 5))
        }
        app.buttons["Shopping"].tap()
        XCTAssertTrue(app.navigationBars["Shopping list"].waitForExistence(timeout: 5))
        app.buttons["homeShortcut"].tap()
        XCTAssertTrue(app.buttons["questLog"].waitForExistence(timeout: 5))
    }

    func testCharacterSheet() {
        let app = XCUIApplication()
        app.launchArguments = ["--demo-screenshot", "--critical-health"]
        app.launch()
        XCTAssertTrue(app.buttons["Character sheet"].waitForExistence(timeout: 10))
        app.buttons["Character sheet"].tap()
        XCTAssertTrue(app.staticTexts["Alex Morgan"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.staticTexts["Age 29"].exists)
        XCTAssertTrue(app.staticTexts["Health Conscious"].exists)
        XCTAssertEqual(app.buttons["Mental health"].firstMatch.value as? String, "5 of 100 MP")
        XCTAssertTrue(app.buttons.matching(NSPredicate(format: "label CONTAINS 'Materials Engineer' AND label CONTAINS '12'")).firstMatch.exists)
        let image = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        image.name = "CharacterSheet"
        image.lifetime = .keepAlways
        add(image)
        app.buttons["Edit profile"].tap()
        XCTAssertTrue(app.buttons["Choose photo"].waitForExistence(timeout: 5))
        app.navigationBars.buttons.firstMatch.tap()
        app.buttons["Done"].tap()
        XCTAssertTrue(app.buttons["Mental recovery"].waitForExistence(timeout: 5))
    }

    func testHabitExperience() {
        let app = XCUIApplication()
        app.launchArguments = ["--demo-screenshot"]
        app.launch()
        app.buttons["Complete Write a scene"].tap()
        app.buttons["Confirm completion"].tap()
        XCTAssertTrue(app.staticTexts["Habit complete"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.staticTexts["140 / 150 XP"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.descendants(matching: .any)["skillExperience"].exists)
        app.buttons["Done"].tap()
    }

    func testCreateAndCompleteQuest() {
        let app = XCUIApplication()
        app.launchArguments = ["--ui-testing"]
        app.launch()
        app.buttons["Classes"].tap()
        app.buttons["newClass"].tap()
        let name = app.textFields["Class name"]
        XCTAssertTrue(name.waitForExistence(timeout: 10))
        name.tap(); name.typeText("Engineer")
        app.buttons["classDomain.Physical"].tap()
        app.buttons["Save"].tap()
        let card = app.buttons.matching(NSPredicate(format: "label CONTAINS 'Personal · Physical'")).firstMatch
        XCTAssertTrue(card.waitForExistence(timeout: 5))
        card.tap()
        app.buttons["Edit class"].tap()
        XCTAssertTrue(app.buttons["classDomain.Physical"].isSelected)
        app.buttons["classDomain.Financial"].tap()
        app.buttons["saveClass"].tap()
        XCTAssertTrue(app.staticTexts["Financial"].waitForExistence(timeout: 5))
        app.buttons["homeShortcut"].tap()
        app.buttons["questLog"].tap()
        app.buttons["newQuest"].tap()
        let title = app.textFields["Title"]
        XCTAssertTrue(title.waitForExistence(timeout: 10))
        title.tap(); title.typeText("Read")
        app.buttons["saveQuest"].tap()
        let complete = app.buttons["Complete Read"]
        XCTAssertTrue(complete.waitForExistence(timeout: 10))
        XCTAssertTrue(app.staticTexts.matching(NSPredicate(format: "label CONTAINS 'FP/day · Financial'")).firstMatch.waitForExistence(timeout: 5))
        complete.tap()
        app.buttons["Confirm completion"].tap()
        XCTAssertTrue(app.staticTexts["Quest complete"].waitForExistence(timeout: 10))
        XCTAssertTrue(app.staticTexts["Level 1 → 2"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.staticTexts["0 / 150 XP"].exists)
        XCTAssertTrue(app.staticTexts["LEVEL UP"].exists)
        app.buttons["Done"].tap()
        XCTAssertFalse(complete.exists)
    }
}

extension LifeRPGUITests {
    func testCriticalRecovery() {
        let app = XCUIApplication()
        app.launchArguments = ["--demo-screenshot", "--critical-health"]
        app.launch()
        let recovery = app.buttons["Mental recovery"]
        XCTAssertTrue(recovery.waitForExistence(timeout: 10))
        app.buttons["Later"].tap()
        XCTAssertFalse(app.buttons["Later"].exists)
        recovery.tap()
        app.buttons["Create healing quest"].tap()
        let title = app.textFields["What will you do?"]
        XCTAssertTrue(title.waitForExistence(timeout: 5))
        title.tap()
        title.typeText("Take a walk")
        app.buttons["Save"].tap()
        let complete = app.buttons["Complete Take a walk"]
        if !complete.waitForExistence(timeout: 2) || !complete.isHittable { app.swipeUp() }
        XCTAssertTrue(complete.waitForExistence(timeout: 5))
        complete.tap()
        app.buttons["Confirm completion"].tap()
        XCTAssertTrue(app.staticTexts["Mental · +15 MP"].waitForExistence(timeout: 5))
        app.buttons["Done"].tap()
        let healed = app.buttons["Mental health"]
        if !healed.waitForExistence(timeout: 2) { app.swipeDown() }
        XCTAssertTrue(healed.waitForExistence(timeout: 5))
        XCTAssertEqual(healed.value as? String, "20 of 100 MP")
        XCTAssertFalse(recovery.exists)
        app.buttons["newHealingQuest"].tap()
        XCTAssertTrue(app.navigationBars["Healing quest"].waitForExistence(timeout: 5))
        app.buttons["Cancel"].tap()
    }
}
