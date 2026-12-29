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

    func testHaircuts() {
        let app = XCUIApplication()
        app.launchArguments = ["--demo-screenshot"]
        app.launch()
        XCTAssertTrue(app.buttons["Character sheet"].waitForExistence(timeout: 10))
        func snapshot(_ name: String) {
            let image = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
            image.name = name
            image.lifetime = .keepAlways
            add(image)
        }
        var previous = "Swept"
        for cut in ["Buzzed", "Bald Top"] {
            app.buttons["Character sheet"].tap()
            app.buttons["Create portrait"].tap()
            app.segmentedControls.buttons["Hair"].tap()
            XCTAssertTrue(app.buttons[previous].isSelected)
            app.buttons[cut].tap()
            XCTAssertTrue(app.buttons[cut].isSelected)
            snapshot(cut)
            app.buttons["Save"].tap()
            app.buttons["Done"].tap()
            XCTAssertTrue(app.buttons["Menu"].waitForExistence(timeout: 5))
            snapshot(cut + "HUD")
            previous = cut
        }
    }

    func testPortraitSliders() {
        let app = XCUIApplication()
        app.launchArguments = ["--demo-screenshot"]
        app.launch()
        XCTAssertTrue(app.buttons["Character sheet"].waitForExistence(timeout: 10))
        app.buttons["Character sheet"].tap()
        app.buttons["Create portrait"].tap()
        app.buttons["Soft"].swipeUp()
        app.sliders["Nose size"].adjust(toNormalizedSliderPosition: 0.9)
        app.sliders["Ear size"].adjust(toNormalizedSliderPosition: 0.85)
        app.segmentedControls.buttons["Eyes"].tap()
        app.sliders["Eye size"].adjust(toNormalizedSliderPosition: 0.8)
        app.segmentedControls.buttons["Style"].tap()
        for item in ["Glasses", "Scar", "Earring"] { app.buttons[item].tap() }
        app.sliders["Glasses color"].adjust(toNormalizedSliderPosition: 0.57)
        app.sliders["Scar color"].adjust(toNormalizedSliderPosition: 0.35)
        app.sliders["Earring color"].adjust(toNormalizedSliderPosition: 0.75)
        let image = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        image.name = "Details"
        image.lifetime = .keepAlways
        add(image)
        app.buttons["Save"].tap()
        app.buttons["Create portrait"].tap()
        app.segmentedControls.buttons["Style"].tap()
        for item in ["Glasses", "Scar", "Earring"] { XCTAssertTrue(app.buttons[item].isSelected) }
        app.buttons["Plain"].tap()
        XCTAssertFalse(app.sliders["Glasses color"].exists)
    }

    func testAvatarAndHUD() {
        let app = XCUIApplication()
        app.launchArguments = ["--demo-screenshot"]
        app.launch()
        func snapshot(_ name: String) {
            let image = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
            image.name = name
            image.lifetime = .keepAlways
            add(image)
        }
        XCTAssertTrue(app.buttons["Character sheet"].waitForExistence(timeout: 10))
        snapshot("DefaultHUD")
        app.buttons["Character sheet"].tap()
        app.buttons["Create portrait"].tap()
        XCTAssertTrue(app.buttons["Soft"].waitForExistence(timeout: 5))
        snapshot("Creator")
        app.buttons["Soft"].tap()
        app.buttons["Medium olive"].tap()
        snapshot("Skin")
        app.segmentedControls.buttons["Hair"].tap()
        app.buttons["Long"].tap()
        app.buttons["None"].tap()
        app.buttons["Copper"].tap()
        snapshot("Hair")
        app.segmentedControls.buttons["Style"].tap()
        app.buttons["Glasses"].tap()
        app.segmentedControls.buttons["Eyes"].tap()
        app.buttons["Blue"].tap()
        app.buttons["Arched"].tap()
        snapshot("Eyes")
        app.segmentedControls.buttons["Outfit"].tap()
        app.buttons["Hoodie"].tap()
        app.buttons["Ocean"].firstMatch.tap()
        snapshot("Outfit")
        app.segmentedControls.buttons["Style"].tap()
        app.buttons["Moonrise"].tap()
        for scene in ["City", "Forest", "Castle"] {
            app.buttons[scene].tap()
            snapshot(scene)
        }
        app.buttons["Save"].tap()
        app.buttons["Create portrait"].tap()
        XCTAssertTrue(app.buttons["Soft"].isSelected)
        app.navigationBars.buttons.firstMatch.tap()
        app.buttons["Done"].tap()
        snapshot("CustomHUD")
        for minimal in [true, false] {
            app.buttons["Menu"].tap()
            app.buttons["Settings & about"].tap()
            let toggle = app.switches.firstMatch
            XCTAssertTrue(toggle.waitForExistence(timeout: 5))
            if (toggle.value as? String == "1") != minimal {
                toggle.coordinate(withNormalizedOffset: CGVector(dx: 0.92, dy: 0.5)).tap()
            }
            app.buttons["homeShortcut"].tap()
            XCTAssertTrue(app.buttons["Character sheet"].waitForExistence(timeout: 5))
            XCTAssertEqual(app.buttons["Character sheet"].value as? String, minimal ? "Minimal HUD" : "Portrait and bars")
            snapshot(minimal ? "MinimalHUD" : "PortraitHUD")
        }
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
