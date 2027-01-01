import XCTest

final class LifeRPGUITests: XCTestCase {
    private func openQuests(_ app: XCUIApplication) {
        if !app.buttons["Menu"].exists { app.buttons["homeShortcut"].tap() }
        app.buttons["Menu"].tap()
        app.buttons["Quests"].tap()
    }

    func testHealingAndMaintenanceFilters() {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchArguments = ["--demo-screenshot", "--demo-training", "--demo-fetch", "--demo-traits"]
        app.launch()
        let filter = app.buttons["taskFilter"]
        let kit = app.buttons["Fetch Restock the first aid kit"]
        let blades = app.buttons["Fetch Replace wiper blades"]
        let practice = app.buttons["Complete Alternate picking"]
        XCTAssertTrue(filter.waitForExistence(timeout: 10))
        func select(_ name: String) {
            filter.tap()
            let option = app.buttons[name]
            XCTAssertTrue(option.waitForExistence(timeout: 5))
            option.tap()
            XCTAssertTrue(option.waitForNonExistence(timeout: 5))
            XCTAssertEqual(filter.value as? String, name)
        }
        select("Healing")
        XCTAssertTrue(kit.isHittable)
        XCTAssertFalse(blades.exists)
        XCTAssertFalse(practice.exists)
        XCTAssertFalse(app.buttons["trainingSection"].exists)
        XCTAssertFalse(app.buttons["Fetch Pack for camp"].exists)
        XCTAssertFalse(app.buttons["Complete Make the bed"].exists)
        captureScreen("HealingFilter")
        select("Maintenance")
        XCTAssertTrue(blades.isHittable)
        XCTAssertFalse(kit.exists)
        XCTAssertFalse(practice.exists)
        XCTAssertFalse(app.buttons["Fetch Pack for camp"].exists)
        captureScreen("MaintenanceFilter")
        blades.tap()
        app.buttons["Collect Passenger’s blade"].tap()
        app.buttons["Complete Replace wiper blades"].tap()
        app.buttons["Confirm completion"].tap()
        XCTAssertTrue(app.buttons["Done"].waitForExistence(timeout: 6))
        app.buttons["Done"].tap()
        XCTAssertTrue(app.staticTexts["No maintenance quests"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.buttons["Open assets"].exists)
        select("All tasks")
        XCTAssertTrue(practice.waitForExistence(timeout: 5))
        openQuests(app)
        app.buttons["Quest log"].tap()
        XCTAssertTrue(app.navigationBars["Quest log"].waitForExistence(timeout: 5))
        select("Maintenance")
        XCTAssertTrue(app.buttons["Completed · 1"].waitForExistence(timeout: 5))
        select("Healing")
        XCTAssertTrue(kit.isHittable)
        XCTAssertTrue(app.buttons["Completed · 0"].exists)
    }

    func testHealingFromFilteredHome() {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchArguments = ["--demo-screenshot"]
        app.launch()
        let filter = app.buttons["taskFilter"]
        XCTAssertTrue(filter.waitForExistence(timeout: 10))
        captureScreen("TaskToolbar")
        filter.tap()
        XCTAssertTrue(app.buttons["Habits"].waitForExistence(timeout: 4))
        captureScreen("FilterMenu")
        app.buttons["Habits"].tap()
        XCTAssertTrue(app.buttons["Complete Review materials model"].waitForNonExistence(timeout: 5))
        XCTAssertEqual(filter.value as? String, "Habits")
        app.buttons["newQuest"].tap()
        XCTAssertTrue(app.buttons["Healing quest"].waitForExistence(timeout: 4))
        captureScreen("AddTaskMenu")
        app.buttons["Healing quest"].tap()
        let name = app.textFields["What will you do?"]
        XCTAssertTrue(name.waitForExistence(timeout: 4))
        name.tap()
        name.typeText("Stretch")
        app.buttons["Save"].tap()
        XCTAssertTrue(app.buttons["Complete Stretch"].waitForExistence(timeout: 5))
        XCTAssertEqual(filter.value as? String, "All tasks")
    }

    func testFetchMaintenanceAndHealing() {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchArguments = ["--demo-screenshot", "--demo-fetch"]
        app.launch()
        let blades = app.buttons["Fetch Replace wiper blades"]
        XCTAssertTrue(blades.waitForExistence(timeout: 10))
        captureScreen("CompactFetch")
        blades.tap()
        let finish = app.buttons["Complete Replace wiper blades"]
        XCTAssertFalse(finish.exists)
        app.buttons["Collect Passenger’s blade"].tap()
        XCTAssertTrue(finish.waitForExistence(timeout: 4))
        finish.tap()
        app.buttons["Confirm completion"].tap()
        XCTAssertTrue(app.buttons["Done"].waitForExistence(timeout: 6))
        app.buttons["Done"].tap()
        XCTAssertTrue(blades.waitForNonExistence(timeout: 5))

        let kit = app.buttons["Fetch Restock the first aid kit"]
        kit.tap()
        app.buttons["Collect Gauze"].tap()
        let heal = app.buttons["Complete Restock the first aid kit"]
        XCTAssertFalse(heal.exists)
        app.buttons["Collect Medical tape"].tap()
        XCTAssertTrue(heal.waitForExistence(timeout: 4))
        heal.tap()
        app.buttons["Confirm completion"].tap()
        XCTAssertTrue(app.buttons["Done"].waitForExistence(timeout: 6))
        app.buttons["Done"].tap()
        XCTAssertTrue(kit.waitForNonExistence(timeout: 5))
    }

    func testTrainingFetchSessionsFirst() {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchArguments = ["--demo-screenshot", "--demo-training", "--demo-fetch"]
        app.launch()
        app.buttons["Complete Alternate picking"].tap()
        app.buttons["confirmPractice"].tap()
        XCTAssertTrue(app.buttons["Open loot box"].waitForExistence(timeout: 5))
        XCTAssertFalse(app.buttons["Open both loot boxes"].exists)
        app.buttons["Open loot box"].tap()
        let done = app.buttons.matching(NSPredicate(format: "identifier == 'practiceReveal' AND label == 'Done'")).firstMatch
        XCTAssertTrue(done.waitForExistence(timeout: 8))
        done.tap()
        app.buttons["Fetch Picking precision"].tap()
        app.buttons["Add one Picks"].tap()
        XCTAssertFalse(app.buttons["Review and claim loot box"].exists)
        app.buttons["Collect Metronome"].tap()
        app.buttons["Review and claim loot box"].tap()
        XCTAssertTrue(app.staticTexts["10 / 10 sessions"].waitForExistence(timeout: 5))
        let detail = app.collectionViews.containing(.staticText, identifier: "10 / 10 sessions").firstMatch
        detail.buttons["Uncheck Metronome"].tap()
        XCTAssertFalse(app.buttons["Claim quest loot box"].exists)
        detail.buttons["Collect Metronome"].tap()
        detail.buttons["Claim quest loot box"].tap()
        let close = app.buttons.matching(NSPredicate(format: "identifier == 'fetchRewardDone' AND label == 'Done'")).firstMatch
        XCTAssertTrue(close.waitForExistence(timeout: 8))
        close.tap()
        XCTAssertTrue(app.buttons["New training quest"].waitForExistence(timeout: 5))
        XCTAssertFalse(app.buttons["Claim quest loot box"].exists)
    }

    func captureScreen(_ name: String) {
        let image = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        image.name = name
        image.lifetime = .keepAlways
        add(image)
    }

    func testTrainingAndAvailableSwipes() {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchArguments = ["--demo-screenshot", "--demo-training", "--demo-traits"]
        app.launch()
        let section = app.buttons["trainingSection"]
        XCTAssertTrue(section.waitForExistence(timeout: 10))
        if section.value as? String == "Collapsed" { section.tap() }
        let goal = app.buttons["Training details for Picking precision"]
        XCTAssertTrue(goal.waitForExistence(timeout: 5))
        captureScreen("TodayWithoutBadges")
        goal.swipeRight()
        captureScreen("BlockedTraining")
        let blocked = app.buttons["completionBlocked"]
        XCTAssertTrue(blocked.waitForExistence(timeout: 3))
        blocked.tap()
        XCTAssertFalse(app.buttons["Confirm completion"].exists)
        let ready = app.cells.containing(.button, identifier: "Complete Review materials model").firstMatch
        if !ready.isHittable { app.swipeUp() }
        ready.swipeRight()
        if app.buttons["Complete"].firstMatch.waitForExistence(timeout: 1) { app.buttons["Complete"].firstMatch.tap() }
        XCTAssertTrue(app.buttons["Confirm completion"].waitForExistence(timeout: 5))
    }

    func testFetchQuantities() {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchArguments = ["--demo-screenshot", "--demo-fetch"]
        app.launch()
        let card = app.buttons["Fetch Pack for camp"]
        XCTAssertTrue(card.waitForExistence(timeout: 10))
        captureScreen("FetchCards")
        card.swipeRight()
        let blocked = app.buttons["completionBlocked"]
        XCTAssertTrue(blocked.waitForExistence(timeout: 3))
        captureScreen("BlockedSwipe")
        blocked.tap()
        XCTAssertFalse(app.buttons["Confirm completion"].waitForExistence(timeout: 1.5))
        let complete = app.buttons["Complete Pack for camp"]
        let one = app.buttons["Add one Tent stakes"]
        if !one.exists { card.tap() }
        XCTAssertTrue(one.waitForExistence(timeout: 4))
        XCTAssertFalse(complete.exists)
        one.tap()
        app.buttons["Collect Trail mix"].tap()
        XCTAssertFalse(complete.exists)
        captureScreen("FetchPartial")
        one.tap()
        XCTAssertTrue(complete.waitForExistence(timeout: 4))
        app.buttons["Uncheck Headlamp"].tap()
        XCTAssertFalse(complete.exists)
        app.buttons["Collect Headlamp"].tap()
        complete.tap()
        XCTAssertTrue(app.buttons["Confirm completion"].waitForExistence(timeout: 5))
    }

    func testCreateFetchQuest() {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchArguments = ["--ui-testing"]
        app.launch()
        app.buttons["newQuest"].tap()
        app.buttons["Character quest"].tap()
        let name = app.textFields["Quest name"]
        name.tap()
        name.typeText("Replace cables\n")
        app.switches["fetchToggle"].firstMatch.coordinate(withNormalizedOffset: CGVector(dx: 0.92, dy: 0.5)).tap()
        let item = app.textFields["Item name"].firstMatch
        XCTAssertTrue(item.waitForExistence(timeout: 5))
        XCTAssertFalse(app.datePickers.firstMatch.exists)
        let save = app.buttons["saveCharacterQuest"]
        XCTAssertFalse(save.isEnabled)
        item.tap()
        item.typeText("USB cable\n")
        captureScreen("FetchEditor")
        save.tap()
        app.buttons["Fetch Replace cables"].tap()
        XCTAssertFalse(app.buttons["Complete Replace cables"].exists)
        app.buttons["Collect USB cable"].tap()
        XCTAssertTrue(app.buttons["Complete Replace cables"].waitForExistence(timeout: 4))
    }

    func testTrainingFetch() {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchArguments = ["--demo-screenshot", "--demo-training", "--demo-fetch"]
        app.launch()
        let goal = app.buttons["Fetch Picking precision"]
        XCTAssertTrue(goal.waitForExistence(timeout: 8))
        goal.tap()
        captureScreen("FetchTraining")
        XCTAssertFalse(app.buttons["Review and claim loot box"].exists)
        app.buttons["Add one Picks"].tap()
        app.buttons["Collect Metronome"].tap()
        XCTAssertFalse(app.buttons["Review and claim loot box"].exists)
        app.buttons["Training details"].tap()
        XCTAssertTrue(app.staticTexts["9 / 10 sessions"].waitForExistence(timeout: 5))
        app.buttons["detailLogPractice"].tap()
        app.buttons["confirmPractice"].tap()
        XCTAssertTrue(app.buttons["Open both loot boxes"].waitForExistence(timeout: 6))
    }

    func testCompactCards() {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchArguments = ["--demo-screenshot", "--demo-cards", "--demo-assets"]
        app.launch()
        XCTAssertTrue(app.buttons["Complete Change engine oil"].waitForExistence(timeout: 10))
        XCTAssertTrue(app.staticTexts["Damage taken · $8"].exists)
        XCTAssertTrue(app.staticTexts["0/2"].exists)
        XCTAssertTrue(app.staticTexts["+10 MP"].exists)
        XCTAssertTrue(app.staticTexts["−$4/day"].exists)
        XCTAssertTrue(app.staticTexts["−$25 if late"].exists)
        XCTAssertFalse(app.staticTexts["Damage: 0 points"].exists)
        XCTAssertFalse(app.staticTexts["No damage"].exists)
        captureScreen("CompactDamage")
    }

    func testHomeScrollClearsBottomBar() {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchArguments = ["--demo-screenshot", "--demo-training", "--demo-traits"]
        app.launch()
        let create = app.buttons["newQuest"]
        XCTAssertTrue(create.waitForExistence(timeout: 10))
        let filter = app.buttons["taskFilter"]
        XCTAssertTrue(filter.isHittable)
        captureScreen("CompactToday")
        let initialFilter = filter.frame
        let initialAdd = create.frame
        XCTAssertLessThan(initialFilter.maxX, initialAdd.minX)
        XCTAssertEqual(initialFilter.midY, initialAdd.midY, accuracy: 1)
        let home = app.buttons["homeShortcut"]
        let barTop = home.frame.minY - 9
        app.swipeUp()
        let last = app.buttons["Complete Clean the desk"]
        XCTAssertTrue(last.waitForExistence(timeout: 5))
        let photo = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        photo.name = "HomeBottom"
        photo.lifetime = .keepAlways
        add(photo)
        let row = app.cells.containing(.button, identifier: "Complete Clean the desk").firstMatch
        XCTAssertTrue(row.exists)
        XCTAssertLessThanOrEqual(row.frame.maxY, barTop)
        XCTAssertTrue(last.isHittable)
        XCTAssertEqual(filter.frame, initialFilter)
        XCTAssertEqual(create.frame, initialAdd)
        XCTAssertTrue(filter.isHittable && create.isHittable)
        app.swipeDown()
        XCTAssertTrue(create.isHittable)
    }

    func testFirstClassMeasurement() {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchArguments = ["--demo-screenshot", "--screen-classes"]
        app.launch()
        app.buttons["class.writer"].tap()
        app.buttons["logMeasurement"].tap()
        for (field, text) in [("Measurement name", "Manuscript"), ("Unit", "pages"), ("Value", "25")] {
            let input = app.textFields[field]
            input.tap()
            input.typeText(text + "\n")
        }
        app.buttons["saveReading"].tap()
        let row = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH 'reading.'")).firstMatch
        XCTAssertTrue(row.waitForExistence(timeout: 5))
        XCTAssertTrue(row.label.contains("25 pages"))
        XCTAssertTrue(row.label.contains("0 h"))
        row.tap()
        let input = app.textFields["Value"]
        input.tap()
        input.typeText(String(repeating: XCUIKeyboardKey.delete.rawValue, count: 4) + "27.5\n")
        app.buttons["saveReading"].tap()
        XCTAssertTrue(row.waitForExistence(timeout: 5))
        XCTAssertTrue(row.label.contains("27.5 pages"))
        row.tap()
        app.buttons["Delete reading"].tap()
        app.buttons["Delete"].tap()
        XCTAssertTrue(row.waitForNonExistence(timeout: 5))
        XCTAssertTrue(app.buttons["logMeasurement"].exists)
    }

    func testClassDashboard() {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchArguments = ["--demo-screenshot", "--demo-progress", "--screen-classes"]
        app.launch()
        func capture(_ name: String) {
            let photo = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
            photo.name = name
            photo.lifetime = .keepAlways
            add(photo)
        }
        let chess = app.buttons["class.chess"]
        XCTAssertTrue(chess.waitForExistence(timeout: 10))
        capture("ClassList")
        chess.tap()
        let log = app.buttons["logMeasurement"]
        XCTAssertTrue(log.waitForExistence(timeout: 5))
        XCTAssertTrue(app.staticTexts["Class XP"].exists)
        capture("ClassProgress")
        log.tap()
        let value = app.textFields["Value"]
        value.tap()
        value.typeText("1305\n")
        capture("NewReading")
        app.buttons["saveReading"].tap()
        XCTAssertTrue(app.staticTexts.matching(NSPredicate(format: "label ENDSWITH '305 Elo'")).firstMatch.waitForExistence(timeout: 5))
        app.buttons["chooseMetric"].tap()
        app.buttons["New measurement"].tap()
        let name = app.textFields["Measurement name"]
        name.tap()
        name.typeText("Puzzle accuracy\n")
        let unit = app.textFields["Unit"]
        unit.tap()
        unit.typeText("%\n")
        value.tap()
        value.typeText("87.5\n")
        app.buttons["saveReading"].tap()
        XCTAssertTrue(app.staticTexts["87.5 %"].waitForExistence(timeout: 5))
        app.buttons["Skills"].tap()
        XCTAssertTrue(app.buttons["Add skill"].waitForExistence(timeout: 5))
        XCTAssertFalse(app.staticTexts["Class XP"].exists)
        capture("ClassSkills")
        app.buttons["New practice"].tap()
        XCTAssertTrue(app.textFields["Practice name"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.buttons.matching(NSPredicate(format: "label CONTAINS 'Chess Player' OR value CONTAINS 'Chess Player'")).firstMatch.exists)
    }

    func testFirstHabitFromHome() {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchArguments = ["--ui-testing"]
        app.launch()
        app.buttons["newQuest"].tap()
        app.buttons["Habit"].tap()
        app.buttons["New trait"].tap()
        let trait = app.textFields["Trait name"]
        trait.tap()
        trait.typeText("Organized\n")
        app.buttons["saveTrait"].tap()
        let habit = app.textFields["Habit name"]
        habit.tap()
        habit.typeText("Clean desk\n")
        XCTAssertFalse(app.buttons["FP"].exists)
        for bar in ["HP", "MP"] {
            XCTAssertFalse(app.buttons[bar].isSelected)
        }
        XCTAssertFalse(app.steppers.firstMatch.exists)
        XCTAssertTrue(app.buttons["saveTraitHabit"].isEnabled)
        app.buttons["saveTraitHabit"].tap()
        app.buttons["Complete Clean desk"].tap()
        app.buttons["Confirm completion"].tap()
        XCTAssertTrue(app.staticTexts["+2 trait points today"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.buttons["Done"].waitForExistence(timeout: 10))
        app.buttons["Done"].tap()
        let next = app.buttons["Upcoming Clean desk"]
        XCTAssertTrue(next.waitForExistence(timeout: 5))
        XCTAssertFalse(next.isEnabled)
        app.cells.containing(.button, identifier: "Upcoming Clean desk").firstMatch.swipeRight()
        XCTAssertTrue(app.buttons["completionBlocked"].waitForExistence(timeout: 3))
        XCTAssertFalse(app.buttons["Confirm completion"].exists)
    }

    func testTraits() {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchArguments = ["--demo-screenshot", "--demo-traits"]
        app.launch()
        func capture(_ name: String) {
            let photo = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
            photo.name = name
            photo.lifetime = .keepAlways
            add(photo)
        }
        app.buttons["Character sheet"].tap()
        XCTAssertTrue(app.buttons["trait.Mindful"].waitForExistence(timeout: 5))
        capture("Traits")
        if !app.buttons["newTrait"].isHittable { app.swipeUp() }
        capture("CharacterLists")
        app.buttons["newTrait"].tap()
        let name = app.textFields["Trait name"]
        name.tap()
        name.typeText("Curious\n")
        app.buttons["saveTrait"].tap()
        app.buttons["trait.Curious"].tap()
        app.buttons["Add habit"].tap()
        let habit = app.textFields["Habit name"]
        habit.tap()
        habit.typeText("Read one page\n")
        capture("HabitDefault")
        app.buttons["MP"].tap()
        XCTAssertTrue(app.steppers.firstMatch.exists)
        app.buttons["MP"].tap()
        XCTAssertTrue(app.buttons["saveTraitHabit"].isEnabled)
        XCTAssertFalse(app.steppers.firstMatch.exists)
        app.buttons["MP"].tap()
        capture("Habit")
        app.buttons["saveTraitHabit"].tap()
        // The Home list behind the sheet also offers completion for this habit.
        let habitRow = app.cells.containing(.button, identifier: "Edit Read one page").firstMatch
        habitRow.buttons["Complete Read one page"].tap()
        app.buttons["Confirm completion"].tap()
        XCTAssertTrue(app.buttons["Done"].waitForExistence(timeout: 10))
        app.buttons["Done"].tap()
        XCTAssertTrue(app.staticTexts["Rank I"].waitForExistence(timeout: 5))
        capture("TraitDetail")
    }

    func testFinishTraining() {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchArguments = ["--demo-screenshot", "--demo-training"]
        app.launch()
        func capture(_ name: String) {
            let photo = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
            photo.name = name
            photo.lifetime = .keepAlways
            add(photo)
        }
        let log = app.buttons["Complete Alternate picking"]
        XCTAssertTrue(log.waitForExistence(timeout: 10))
        let goal = app.buttons["Training details for Picking precision"]
        XCTAssertTrue(goal.exists)
        capture("TrainingHome")
        app.buttons["trainingSection"].tap()
        XCTAssertTrue(goal.waitForNonExistence(timeout: 5))
        XCTAssertTrue(log.exists)
        capture("Collapsed")
        app.buttons["trainingSection"].tap()
        XCTAssertTrue(goal.waitForExistence(timeout: 5))
        log.tap()
        app.buttons["Add 15 minutes"].tap()
        XCTAssertTrue(app.staticTexts["17.25 / 20 h"].waitForExistence(timeout: 4))
        capture("TrainingSession")
        app.buttons["confirmPractice"].tap()
        XCTAssertTrue(app.buttons["Open both loot boxes"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.staticTexts["Practice XP"].exists)
        XCTAssertTrue(app.descendants(matching: .any)["skillExperience"].exists)
        capture("TrainingComplete")
        app.buttons["Open both loot boxes"].tap()
        XCTAssertTrue(app.buttons["Next loot box"].waitForExistence(timeout: 8))
        app.buttons["Next loot box"].tap()
        XCTAssertTrue(app.buttons["Done"].waitForExistence(timeout: 8))
        app.buttons["Done"].tap()
        XCTAssertTrue(app.buttons["practiceReveal"].waitForNonExistence(timeout: 5))
        XCTAssertTrue(log.waitForNonExistence(timeout: 6))
        openQuests(app)
        XCTAssertTrue(app.buttons["Training"].waitForExistence(timeout: 5))
        app.buttons["Training"].tap()
        let detail = app.buttons["Training details for Alternate picking"]
        XCTAssertTrue(detail.waitForExistence(timeout: 5))
        detail.tap()
        XCTAssertTrue(app.staticTexts["10 / 10 sessions"].waitForExistence(timeout: 5))
        capture("TrainingHistory")
    }

    func testCreateTrainingQuest() {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchArguments = ["--demo-screenshot"]
        app.launch()
        app.buttons["newQuest"].tap()
        app.buttons["Practice"].tap()
        let name = app.textFields["Practice name"]
        name.tap()
        name.typeText("Code drills\n")
        let practiceScreen = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        practiceScreen.name = "CreatePractice"
        practiceScreen.lifetime = .keepAlways
        add(practiceScreen)
        app.buttons["savePractice"].tap()
        app.buttons["newQuest"].tap()
        app.buttons["Training quest"].tap()
        let title = app.textFields["Quest name"]
        title.tap()
        title.typeText("Master loops\n")
        app.buttons["present.Epic"].tap()
        let goalScreen = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        goalScreen.name = "CreateTraining"
        goalScreen.lifetime = .keepAlways
        add(goalScreen)
        app.buttons["saveTraining"].tap()
        let details = app.buttons["Training details for Master loops"]
        XCTAssertTrue(details.waitForExistence(timeout: 5))
        details.tap()
        XCTAssertTrue(app.staticTexts["0 / 10 sessions"].waitForExistence(timeout: 5))
        app.buttons["detailLogPractice"].tap()
        app.buttons["confirmPractice"].tap()
        XCTAssertTrue(app.buttons["Open loot box"].waitForExistence(timeout: 5))
        app.buttons["Open loot box"].tap()
        let done = app.buttons.matching(NSPredicate(format: "identifier == 'practiceReveal' AND label == 'Done'")).firstMatch
        XCTAssertTrue(done.waitForExistence(timeout: 8))
        done.tap()
        XCTAssertTrue(app.staticTexts["1 / 10 sessions"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.staticTexts["9 left"].exists)
        app.buttons["Done"].tap()
        XCTAssertTrue(app.buttons["Upcoming Code drills"].waitForExistence(timeout: 5))
        let next = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        next.name = "Tomorrow"
        next.lifetime = .keepAlways
        add(next)
    }

    func testRewardChest() {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchArguments = ["--demo-screenshot", "--demo-rewards"]
        app.launch()
        func capture(_ name: String) {
            let photo = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
            photo.name = name
            photo.lifetime = .keepAlways
            add(photo)
        }
        app.buttons["Rewards"].tap()
        XCTAssertTrue(app.buttons["Use Hobbies"].waitForExistence(timeout: 5))
        capture("Chest")
        app.buttons["Use Hobbies"].tap()
        let amount = app.textFields["Amount ($)"]
        amount.tap()
        amount.typeText("2.50")
        capture("Spend")
        app.buttons["Use reward"].tap()
        XCTAssertTrue(app.staticTexts["$30.00"].waitForExistence(timeout: 5))
        app.buttons["Reward history"].tap()
        XCTAssertTrue(app.buttons["Undo last use"].waitForExistence(timeout: 5))
        app.buttons["Undo last use"].tap()
        app.navigationBars.buttons.firstMatch.tap()
        XCTAssertTrue(app.staticTexts["$32.50"].waitForExistence(timeout: 5))
        app.buttons["Reward budget"].tap()
        XCTAssertTrue(app.buttons["Save target"].waitForExistence(timeout: 5))
        capture("Budget")
        let monthly = app.textFields["Monthly target"]
        // Put the cursor after the existing amount.
        monthly.coordinate(withNormalizedOffset: CGVector(dx: 0.99, dy: 0.5)).tap()
        monthly.typeText(String(repeating: XCUIKeyboardKey.delete.rawValue, count: 3) + "25")
        XCTAssertTrue(app.buttons["Save target"].isHittable)
        capture("BudgetKeyboard")
        app.toolbars.buttons["Done"].tap()
        XCTAssertTrue(app.keyboards.firstMatch.waitForNonExistence(timeout: 5))
        app.buttons["Save target"].tap()
        XCTAssertTrue(app.buttons["Use Hobbies"].waitForExistence(timeout: 5))
        app.buttons["Reward budget"].tap()
        XCTAssertTrue(monthly.waitForExistence(timeout: 5))
        XCTAssertEqual(monthly.value as? String, "25")
        app.navigationBars.buttons.firstMatch.tap()

        app.buttons["Use Gaming time"].tap()
        app.textFields["Minutes"].tap()
        app.textFields["Minutes"].typeText("35")
        app.buttons["Use reward"].tap()
        XCTAssertTrue(app.staticTexts["1 h"].waitForExistence(timeout: 5))

        app.buttons["Wishlist"].tap()
        app.buttons["Add item"].tap()
        XCTAssertTrue(app.textFields["Item name"].waitForExistence(timeout: 5))
        app.textFields["Item name"].tap()
        app.textFields["Item name"].typeText("Board game")
        app.textFields["Item cost"].tap()
        app.textFields["Item cost"].typeText("26")
        app.toolbars.buttons["Done"].tap()
        app.navigationBars.buttons["Save"].tap()
        XCTAssertTrue(app.staticTexts["Board game"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.staticTexts["$26.00"].exists)
        capture("Wishlist")
        app.staticTexts["Nice candle"].swipeLeft()
        app.buttons["Remove"].tap()
        XCTAssertTrue(app.staticTexts["Nice candle"].waitForNonExistence(timeout: 5))
        app.staticTexts["Board game"].tap()
        app.buttons["Remove from wishlist"].tap()
        XCTAssertTrue(app.staticTexts["Board game"].waitForNonExistence(timeout: 5))

        // A row's title and value can be read as one label.
        func shows(_ text: String) -> Bool {
            app.descendants(matching: .any).matching(NSPredicate(format: "label CONTAINS %@ OR value CONTAINS %@", text, text))
                .firstMatch.waitForExistence(timeout: 5)
        }
        func labels() -> String { app.staticTexts.allElementsBoundByIndex.map(\.label).joined(separator: " | ") }
        app.buttons["Reward table"].tap()
        app.buttons["present.Rare"].tap()
        capture("RewardTable")
        XCTAssertTrue(shows("around $26.00"), labels())
        app.buttons["Change ranges"].tap()
        let maximum = app.textFields["Money maximum"]
        XCTAssertTrue(maximum.waitForExistence(timeout: 5))
        // Put the cursor after the existing amount.
        maximum.coordinate(withNormalizedOffset: CGVector(dx: 0.99, dy: 0.5)).tap()
        maximum.typeText(String(repeating: XCUIKeyboardKey.delete.rawValue, count: 2) + "102")
        XCTAssertTrue(shows("$52.00"), labels())
        let spread = app.textFields["Money spread"]
        XCTAssertEqual(spread.value as? String, "5")
        spread.coordinate(withNormalizedOffset: CGVector(dx: 0.99, dy: 0.5)).tap()
        spread.typeText(XCUIKeyboardKey.delete.rawValue + "8")
        capture("Ranges")
        app.toolbars.buttons["Done"].tap()
        app.navigationBars.buttons["Save"].tap()
        XCTAssertTrue(shows("around $52.00"), labels())
        app.buttons["Change ranges"].tap()
        XCTAssertTrue(spread.waitForExistence(timeout: 5))
        XCTAssertEqual(spread.value as? String, "8")
        app.navigationBars.buttons.element(boundBy: 0).tap()
        // Even the only time bucket can be removed.
        let bucket = app.staticTexts["Gaming time"]
        for _ in 0..<4 where !bucket.isHittable { app.swipeUp() }
        bucket.tap()
        app.buttons["Remove from table"].tap()
        XCTAssertTrue(bucket.waitForNonExistence(timeout: 5))
        capture("Removed")

        let addTreat = app.buttons["Add treat"]
        for _ in 0..<4 where !addTreat.isHittable { app.swipeUp() }
        addTreat.tap()
        let treat = app.textFields["Treat name"]
        XCTAssertTrue(treat.waitForExistence(timeout: 5))
        treat.tap()
        treat.typeText("Piece of candy\n")
        app.buttons.matching(NSPredicate(format: "identifier CONTAINS 'Increment' OR label CONTAINS 'Increment'")).firstMatch.tap()
        XCTAssertTrue(shows("Up to 1 a day"), labels())
        capture("Treat")
        app.navigationBars.buttons["Save"].tap()
        XCTAssertTrue(app.staticTexts["Piece of candy"].waitForExistence(timeout: 5))
        capture("Treats")
        app.staticTexts["Piece of candy"].swipeLeft()
        app.buttons["Remove"].tap()
        XCTAssertTrue(app.staticTexts["Piece of candy"].waitForNonExistence(timeout: 5))
    }

    func testCharacterQuest() {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchArguments = ["--demo-screenshot"]
        app.launch()
        func capture(_ name: String) {
            let photo = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
            photo.name = name
            photo.lifetime = .keepAlways
            add(photo)
        }
        XCTAssertTrue(app.buttons["newQuest"].waitForExistence(timeout: 10))
        app.buttons["newQuest"].tap()
        app.buttons["Character quest"].tap()
        let name = app.textFields["Quest name"]
        name.tap()
        name.typeText("Review monthly budget\n")
        let time = app.sliders["estimatedTime"]
        time.adjust(toNormalizedSliderPosition: 0.6)
        XCTAssertTrue(app.buttons["present.Uncommon"].isSelected)
        app.buttons["present.Epic"].tap()
        time.adjust(toNormalizedSliderPosition: 0.1)
        XCTAssertTrue(app.buttons["present.Epic"].isSelected)
        capture("Create")
        app.switches["recurringCharacterQuest"].firstMatch.coordinate(withNormalizedOffset: CGVector(dx: 0.92, dy: 0.5)).tap()
        let damage = app.switches["financialDamage"].firstMatch
        for _ in 0..<3 where !damage.isHittable { app.swipeUp() }
        damage.coordinate(withNormalizedOffset: CGVector(dx: 0.92, dy: 0.5)).tap()
        let amount = app.textFields["damageAmount"]
        XCTAssertTrue(amount.waitForExistence(timeout: 5))
        // Switching damage on brings the whole panel above the Create button.
        let late = app.buttons["Every day late"]
        let shown = expectation(for: NSPredicate(format: "hittable == true"), evaluatedWith: late)
        wait(for: [shown], timeout: 5)
        app.buttons["5 dollars more"].tap()
        XCTAssertEqual(amount.value as? String, "30")
        capture("RecurringWithDamage")
        app.buttons["saveCharacterQuest"].tap()
        let complete = app.buttons["Complete Review monthly budget"]
        XCTAssertTrue(complete.waitForExistence(timeout: 5))
        complete.tap()
        app.buttons["Confirm completion"].tap()
        XCTAssertTrue(app.buttons["Done"].waitForExistence(timeout: 8))
        capture("Prize")
        app.buttons["Done"].tap()
        openQuests(app)
        XCTAssertTrue(app.buttons["Reward table"].waitForExistence(timeout: 5))
        capture("Hub")
        app.buttons["Reward table"].tap()
        for (kind, name) in [("money", "Hobbies"), ("time", "Guitar time")] {
            let add = app.buttons["Add \(kind) bucket"]
            for _ in 0..<4 where !add.isHittable { app.swipeUp() }
            add.tap()
            let field = app.textFields["Bucket name"]
            XCTAssertTrue(field.waitForExistence(timeout: 5))
            field.tap()
            field.typeText(name + "\n")
            if kind == "time" {
                app.buttons["Reward icon"].tap()
                let search = app.searchFields.firstMatch
                search.tap()
                search.typeText("music")
                XCTAssertTrue(app.buttons["Guitar"].waitForExistence(timeout: 5))
                capture("IconSearch")
                app.buttons["Guitar"].tap()
            }
            app.buttons["Save"].tap()
            XCTAssertTrue(app.buttons.matching(NSPredicate(format: "label CONTAINS %@", name)).firstMatch.waitForExistence(timeout: 5))
        }
        capture("Buckets")
        app.buttons["Done"].tap()
        XCTAssertTrue(app.buttons["Quest defaults"].waitForExistence(timeout: 5))
    }

    func testFinancialAllowance() {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchArguments = ["--ui-testing"]
        app.launch()
        app.buttons["domainShortcut.Financial"].tap()
        XCTAssertTrue(app.navigationBars["Financial"].waitForExistence(timeout: 5))
        captureScreen("FinancialSetup")
        let points = app.descendants(matching: .any)["financialPoints"].firstMatch
        let spend = app.buttons["recordExpense"]
        func setPart(_ name: String, _ value: String) {
            app.buttons["amount." + name].tap()
            let field = app.alerts.textFields.firstMatch
            XCTAssertTrue(field.waitForExistence(timeout: 4))
            field.typeText(value)
            app.alerts.buttons["Set"].tap()
        }
        func type(_ amount: String) {
            XCTAssertTrue(app.buttons["key.1"].waitForExistence(timeout: 5))
            for key in amount { app.buttons["key.\(key)"].tap() }
        }
        func holds(_ element: XCUIElement, _ value: String) {
            let matches = XCTNSPredicateExpectation(predicate: NSPredicate(format: "value == %@", value), object: element)
            XCTAssertEqual(XCTWaiter.wait(for: [matches], timeout: 5), .completed, "\(element.value ?? "nothing")")
        }

        // Without a plan, Spend opens it.
        XCTAssertEqual(spend.value as? String, "Set up")
        spend.tap()
        XCTAssertTrue(app.buttons["savePlan"].waitForExistence(timeout: 5))
        setPart("Allowance", "2000")
        setPart("Buffer", "490")
        app.buttons["more.Buffer"].tap()
        setPart("Luxury subscriptions", "150")
        XCTAssertTrue(app.staticTexts["$1,850"].waitForExistence(timeout: 4))
        captureScreen("FinancialPlan")
        app.buttons["savePlan"].tap()
        XCTAssertTrue(spend.waitForExistence(timeout: 5))
        holds(spend, "$0 / $1,850")

        spend.tap()
        type("2110.50")
        XCTAssertEqual(app.staticTexts["spendAmount"].label, "$2,110.50")
        captureScreen("FinancialSpend")
        app.buttons["saveFinance"].tap()
        holds(spend, "$2,110.50 / $1,850")
        holds(points, "74 of 100 FP")
        app.buttons["financialDetail"].tap()
        // Let the drawer finish opening before the picture.
        Thread.sleep(forTimeInterval: 1)
        captureScreen("FinancialOver")
        spend.tap()
        app.buttons["correctTotal"].tap()
        XCTAssertTrue(app.navigationBars["Fix total"].waitForExistence(timeout: 5))
        type("1110")
        app.buttons["saveFinance"].firstMatch.tap()
        XCTAssertTrue(app.navigationBars["Spend"].waitForExistence(timeout: 5))
        app.navigationBars["Spend"].buttons.firstMatch.tap()
        holds(spend, "$1,110 / $1,850")
        holds(points, "100 of 100 FP")
        XCTAssertFalse(app.buttons["Shopping list"].exists)

        app.buttons["openHistory"].tap()
        XCTAssertTrue(app.staticTexts["1 expense, total fixed"].waitForExistence(timeout: 5))
        app.buttons["Monthly"].tap()
        XCTAssertTrue(app.staticTexts["Spent each month, in dollars"].waitForExistence(timeout: 5))
        app.buttons["historyDay"].tap()
        XCTAssertTrue(app.buttons["deleteEntry"].waitForExistence(timeout: 5))
        captureScreen("FinancialDay")
    }

    func testFinancialPages() {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchArguments = ["--demo-screenshot", "--demo-finances"]
        app.launch()
        app.buttons["domainShortcut.Financial"].tap()
        let late = app.buttons["lateQuests"]
        XCTAssertTrue(late.waitForExistence(timeout: 10))
        XCTAssertEqual(late.value as? String, "−$12")
        captureScreen("FinancialMain")
        late.tap()
        XCTAssertTrue(app.staticTexts["Return library books"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.buttons["lateQuest"].exists)
        captureScreen("FinancialLate")
        app.navigationBars["Late quests"].buttons.firstMatch.tap()
        app.buttons["openHistory"].tap()
        XCTAssertTrue(app.staticTexts["FP at the end of each month"].waitForExistence(timeout: 5))
        captureScreen("FinancialHistoryFP")
        app.buttons["Daily"].tap()
        captureScreen("FinancialHistoryDaily")
        app.buttons["Monthly"].tap()
        captureScreen("FinancialHistoryMonthly")
        app.navigationBars["History"].buttons.firstMatch.tap()
        app.buttons["openStats"].tap()
        XCTAssertTrue(app.buttons["plan.allowance"].waitForExistence(timeout: 5))
        captureScreen("FinancialStats")
        app.buttons["life.food"].tap()
        let field = app.textFields["lifeValue"]
        XCTAssertTrue(field.waitForExistence(timeout: 5))
        field.typeText("450")
        app.buttons["Save"].tap()
        XCTAssertTrue(app.staticTexts["$450 a month"].waitForExistence(timeout: 5))
    }

    func testDomainShortcuts() {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchArguments = ["--demo-screenshot", "--demo-training", "--demo-traits"]
        app.launch()
        let home = app.buttons["homeShortcut"]
        XCTAssertTrue(home.waitForExistence(timeout: 10))
        let center = home.frame.midY
        var previous = home.frame.maxX
        captureScreen("DomainHome")
        for (name, tile) in [("Physical", "logMeal"), ("Mental", "checkIn"), ("Financial", "recordExpense")] {
            let button = app.buttons["domainShortcut." + name]
            XCTAssertTrue(button.isHittable)
            XCTAssertGreaterThanOrEqual(button.frame.minX, previous - 1)
            XCTAssertEqual(button.frame.midY, center, accuracy: 1)
            previous = button.frame.maxX
            button.tap()
            XCTAssertTrue(app.navigationBars[name].waitForExistence(timeout: 5))
            XCTAssertTrue(app.buttons[tile].waitForExistence(timeout: 5))
        }
        XCTAssertGreaterThanOrEqual(app.buttons["rewardsShortcut"].frame.minX, previous - 1)
        home.tap()
        XCTAssertTrue(app.buttons["Menu"].waitForExistence(timeout: 5))
    }

    func testHomeMenuAndQuestLog() {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchArguments = ["--demo-screenshot"]
        app.launch()
        let menu = app.buttons["Menu"]
        XCTAssertTrue(menu.waitForExistence(timeout: 10))
        for item in ["Assets", "Quests", "Growth"] { XCTAssertFalse(app.buttons[item].exists) }
        XCTAssertTrue(app.buttons["Rewards"].exists)
        captureScreen("SimpleHome")
        menu.tap()
        XCTAssertTrue(app.buttons["Assets"].waitForExistence(timeout: 4))
        XCTAssertTrue(app.buttons["Quests"].exists)
        XCTAssertTrue(app.buttons["Siri & Shortcuts"].waitForExistence(timeout: 4))
        XCTAssertTrue(app.buttons["Settings"].exists)
        XCTAssertTrue(app.buttons["About"].exists)
        for item in ["Training", "Shopping", "Quest log", "Domain health", "Backups", "Completion sound", "Preview presents"] {
            XCTAssertFalse(app.buttons[item].exists)
        }
        captureScreen("CleanMenu")
        app.buttons["Settings"].tap()
        XCTAssertTrue(app.navigationBars["Settings"].waitForExistence(timeout: 4))
        XCTAssertTrue(app.buttons["Completion sound"].exists)
        app.buttons["Backups"].tap()
        XCTAssertTrue(app.buttons["Export backup"].waitForExistence(timeout: 4))
        XCTAssertTrue(app.buttons["Import backup"].exists)
        for item in ["About", "Siri & Shortcuts"] {
            app.buttons["homeShortcut"].tap()
            menu.tap()
            app.buttons[item].tap()
            XCTAssertTrue(app.navigationBars[item].waitForExistence(timeout: 4))
            if item == "About" {
                let stamp = NSPredicate(format: "label MATCHES %@ OR value MATCHES %@", ".*\\d{6}\\.\\d{6}.*", ".*\\d{6}\\.\\d{6}.*")
                XCTAssertTrue(app.staticTexts.matching(stamp).firstMatch.waitForExistence(timeout: 4))
                XCTAssertTrue(app.staticTexts.matching(NSPredicate(format: "label CONTAINS[c] 'New in 1.'")).firstMatch.exists)
                captureScreen("About")
            }
        }
        openQuests(app)
        XCTAssertTrue(app.buttons["Quest log"].waitForExistence(timeout: 4))
        captureScreen("QuestsMenu")
        app.buttons["Quest log"].tap()
        XCTAssertTrue(app.navigationBars["Quest log"].waitForExistence(timeout: 4))
        XCTAssertTrue(app.buttons["Completed · 0"].exists)
        app.navigationBars["Quest log"].buttons.firstMatch.tap()
        app.buttons["Training"].tap()
        XCTAssertTrue(app.navigationBars["Training"].waitForExistence(timeout: 4))
    }

    func testLoadoutFiltersAndHealthNavigation() {
        let app = XCUIApplication()
        app.launchArguments = ["--demo-screenshot"]
        app.launch()
        XCTAssertTrue(app.buttons["Complete Review materials model"].waitForExistence(timeout: 10))
        let filter = app.buttons["taskFilter"]
        filter.tap()
        app.buttons["Habits"].tap()
        XCTAssertFalse(app.buttons["Complete Review materials model"].exists)
        XCTAssertTrue(app.buttons["Complete Write a scene"].exists)
        filter.tap()
        app.collectionViews.buttons["Quests"].tap()
        XCTAssertTrue(app.buttons["Complete Review materials model"].waitForExistence(timeout: 5))
        XCTAssertFalse(app.buttons["Complete Write a scene"].exists)
        filter.tap()
        app.buttons["All tasks"].tap()
        XCTAssertTrue(app.buttons["Complete Write a scene"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.buttons["Complete Review materials model"].waitForExistence(timeout: 5))
        for (domain, title) in [("Financial", "Financial"), ("Mental", "Mental"), ("Physical", "Physical")] {
            app.buttons["homeShortcut"].tap()
            app.buttons[domain + " health"].firstMatch.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).tap()
            XCTAssertTrue(app.navigationBars[title].waitForExistence(timeout: 5))
        }
        app.buttons["Rewards"].tap()
        XCTAssertTrue(app.navigationBars["Rewards"].waitForExistence(timeout: 5))
        openQuests(app)
        XCTAssertTrue(app.navigationBars["Quests"].waitForExistence(timeout: 5))
        app.buttons["homeShortcut"].tap()
        app.buttons["Financial health"].firstMatch.tap()
        XCTAssertTrue(app.buttons["openStats"].waitForExistence(timeout: 5))
        app.buttons["openStats"].tap()
        XCTAssertTrue(app.buttons["Wallet setup"].waitForExistence(timeout: 5))
        XCTAssertFalse(app.buttons["Shopping list"].exists)
        app.buttons["Wallet setup"].tap()
        XCTAssertTrue(app.navigationBars["Wallet setup"].waitForExistence(timeout: 5))
        app.buttons["homeShortcut"].tap()
        app.buttons["Menu"].tap()
        app.buttons["Assets"].tap()
        XCTAssertTrue(app.navigationBars["Assets"].waitForExistence(timeout: 5))
    }

    func testRepeatAndDeleteAsset() {
        let app = XCUIApplication()
        app.launchArguments = ["--demo-screenshot", "--demo-assets", "--screen-assets"]
        app.launch()
        func snapshot(_ name: String) {
            let image = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
            image.name = name
            image.lifetime = .keepAlways
            add(image)
        }
        let car = app.buttons["asset-Honda Civic"]
        XCTAssertTrue(car.waitForExistence(timeout: 10))
        car.tap()
        app.buttons["Add maintenance quest"].tap()
        app.segmentedControls.buttons["Recurring"].tap()
        snapshot("Recurring")
        app.textFields["Quest title"].tap()
        app.textFields["Quest title"].typeText("Tire service")
        app.textFields["Amount ($)"].tap()
        app.textFields["Amount ($)"].typeText("700")
        app.buttons["Save"].tap()
        let schedule = app.buttons["schedule-Tire service"]
        XCTAssertTrue(schedule.waitForExistence(timeout: 5))
        XCTAssertTrue(app.buttons["Complete Tire service"].exists)
        snapshot("Schedules")
        schedule.tap()
        app.swipeUp()
        app.buttons["Stop repeating"].tap()
        app.buttons["Stop future quests"].tap()
        XCTAssertTrue(schedule.waitForNonExistence(timeout: 5))
        XCTAssertTrue(app.buttons["Complete Tire service"].exists)
        app.navigationBars.buttons["Edit"].tap()
        app.swipeUp()
        app.buttons["Delete asset"].tap()
        let field = app.textFields["Confirm asset name"]
        XCTAssertTrue(field.waitForExistence(timeout: 5))
        let remove = app.buttons["Delete permanently"]
        XCTAssertFalse(remove.isEnabled)
        field.tap()
        field.typeText("Honda")
        XCTAssertFalse(remove.isEnabled)
        field.typeText(" Civic")
        XCTAssertTrue(remove.isEnabled)
        remove.tap()
        app.buttons["Delete asset and maintenance"].tap()
        XCTAssertTrue(app.navigationBars["Assets"].waitForExistence(timeout: 5))
        XCTAssertFalse(car.exists)
    }

    func testAssets() {
        let app = XCUIApplication()
        app.launchArguments = ["--demo-screenshot", "--demo-assets"]
        app.launch()
        func snapshot(_ name: String) {
            let image = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
            image.name = name
            image.lifetime = .keepAlways
            add(image)
        }
        app.buttons["Menu"].tap()
        XCTAssertTrue(app.buttons["Assets"].waitForExistence(timeout: 10))
        app.buttons["Assets"].tap()
        XCTAssertTrue(app.navigationBars["Assets"].waitForExistence(timeout: 5))
        snapshot("Assets")
        app.buttons["Add asset"].tap()
        XCTAssertTrue(app.buttons["Add photo"].waitForExistence(timeout: 5))
        app.textFields["Asset name"].tap()
        app.textFields["Asset name"].typeText("Test piano")
        app.textFields["Original cost ($)"].tap()
        app.textFields["Original cost ($)"].typeText("1200")
        app.buttons["Save"].tap()
        let piano = app.buttons["asset-Test piano"]
        XCTAssertTrue(piano.waitForExistence(timeout: 5))
        piano.tap()
        XCTAssertTrue(app.buttons["Show financial details"].waitForExistence(timeout: 5))
        XCTAssertFalse(app.staticTexts["$1,200.00"].exists)
        app.buttons["Add maintenance quest"].tap()
        app.textFields["Quest title"].tap()
        app.textFields["Quest title"].typeText("Tune piano")
        app.textFields["Amount ($)"].tap()
        app.textFields["Amount ($)"].typeText("200")
        app.buttons["Save"].tap()
        XCTAssertTrue(app.buttons["Complete Tune piano"].waitForExistence(timeout: 5))
        snapshot("Maintenance")
        app.buttons["homeShortcut"].tap()
        let button = app.buttons["Complete Tune piano"]
        XCTAssertTrue(button.waitForExistence(timeout: 5))
        button.tap()
        app.buttons["Confirm completion"].tap()
        XCTAssertTrue(app.buttons["Done"].waitForExistence(timeout: 6))
        app.buttons["Done"].tap()
        XCTAssertTrue(button.waitForNonExistence(timeout: 5))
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
            app.buttons["Settings"].tap()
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
        app.swipeUp()
        XCTAssertTrue(app.buttons["newClass"].isHittable)
        XCTAssertTrue(app.buttons["newTrait"].isHittable)
        captureScreen("CharacterActions")
        app.swipeDown()
        app.buttons["Edit profile"].tap()
        XCTAssertTrue(app.buttons["Choose photo"].waitForExistence(timeout: 5))
        app.navigationBars.buttons.firstMatch.tap()
        app.buttons["Done"].tap()
        XCTAssertTrue(app.buttons["Mental recovery"].waitForExistence(timeout: 5))
    }

    func testHabitDoesNotAwardExperience() {
        let app = XCUIApplication()
        app.launchArguments = ["--demo-screenshot"]
        app.launch()
        app.buttons["Complete Write a scene"].tap()
        app.buttons["Confirm completion"].tap()
        XCTAssertTrue(app.buttons["Done"].waitForExistence(timeout: 9))
        XCTAssertFalse(app.staticTexts.matching(NSPredicate(format: "label CONTAINS 'XP'")).firstMatch.exists)
        XCTAssertFalse(app.descendants(matching: .any)["skillExperience"].exists)
        app.buttons["Done"].tap()
    }

    func testCreateAndCompleteQuest() {
        let app = XCUIApplication()
        app.launchArguments = ["--ui-testing"]
        app.launch()
        app.buttons["Character sheet"].tap()
        XCTAssertTrue(app.buttons["newTrait"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.buttons["newClass"].exists)
        captureScreen("EmptyCharacterSheet")
        app.buttons["newClass"].tap()
        let name = app.textFields["Class name"]
        XCTAssertTrue(name.waitForExistence(timeout: 10))
        name.tap(); name.typeText("Engineer")
        app.buttons["classDomain.Physical"].tap()
        app.buttons["Save"].tap()
        let card = app.buttons.matching(NSPredicate(format: "label CONTAINS 'Engineer' AND identifier BEGINSWITH 'class.'")).firstMatch
        XCTAssertTrue(card.waitForExistence(timeout: 5))
        card.tap()
        app.buttons["Edit class"].tap()
        XCTAssertTrue(app.buttons["classDomain.Physical"].isSelected)
        app.buttons["classDomain.Financial"].tap()
        app.buttons["saveClass"].tap()
        XCTAssertTrue(app.staticTexts["Financial"].waitForExistence(timeout: 5))
        app.navigationBars["Engineer"].buttons.firstMatch.tap()
        app.buttons["Done"].tap()
        openQuests(app)
        app.buttons["Quest log"].tap()
        app.buttons["newQuest"].tap()
        XCTAssertFalse(app.buttons["Class quest"].exists)
        app.buttons["Character quest"].tap()
        let title = app.textFields["Quest name"]
        XCTAssertTrue(title.waitForExistence(timeout: 10))
        title.tap()
        title.typeText("Read\n")
        app.buttons["saveCharacterQuest"].tap()
        let complete = app.buttons["Complete Read"]
        XCTAssertTrue(complete.waitForExistence(timeout: 10))
        complete.tap()
        app.buttons["Confirm completion"].tap()
        XCTAssertTrue(app.buttons["Done"].waitForExistence(timeout: 10))
        XCTAssertFalse(app.staticTexts.matching(NSPredicate(format: "label CONTAINS 'XP'")).firstMatch.exists)
        XCTAssertFalse(app.staticTexts["LEVEL UP"].exists)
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
        app.buttons["newQuest"].tap()
        app.buttons["Healing quest"].tap()
        XCTAssertTrue(app.navigationBars["Healing quest"].waitForExistence(timeout: 5))
        app.buttons["Cancel"].tap()
    }

    func testMentalCheckIn() {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchArguments = ["--demo-screenshot"]
        app.launch()
        app.buttons["domainShortcut.Mental"].tap()
        let start = app.buttons["checkIn"]
        XCTAssertTrue(start.waitForExistence(timeout: 5))
        captureScreen("MentalEmpty")
        start.tap()
        XCTAssertTrue(app.buttons["saveCheckIn"].waitForExistence(timeout: 5))
        XCTAssertFalse(app.buttons["saveCheckIn"].isEnabled)
        // The sleep question only appears in the morning check-in.
        if app.buttons["I don't know"].exists { app.buttons["I don't know"].tap() }
        // The two scales: fourth step from upset, seventh step of alertness.
        let mood = app.descendants(matching: .any)["moodRow"].firstMatch
        XCTAssertTrue(mood.waitForExistence(timeout: 5))
        mood.coordinate(withNormalizedOffset: CGVector(dx: 3.5 / 9, dy: 0.8)).tap()
        let alert = app.descendants(matching: .any)["alertRow"].firstMatch
        alert.coordinate(withNormalizedOffset: CGVector(dx: 6.5 / 9, dy: 0.8)).tap()
        let result = app.staticTexts["checkInResult"]
        XCTAssertTrue(result.waitForExistence(timeout: 5))
        XCTAssertTrue(result.label.hasSuffix("Strained") || result.label.hasSuffix("Clear")
                      || result.label.hasSuffix("Depleted"), result.label)
        captureScreen("MoodScales")
        app.buttons["saveCheckIn"].tap()
        let points = app.descendants(matching: .any)["mentalPoints"].firstMatch
        XCTAssertTrue(points.waitForExistence(timeout: 5))
        XCTAssertTrue(points.value as? String == nil || (points.value as! String).contains("of 100 MP"),
                      String(describing: points.value))
        captureScreen("MentalPage")

        // The question mark opens the working.
        app.buttons["mentalDetail"].tap()
        XCTAssertTrue(app.descendants(matching: .any)["mentalBreakdown"].firstMatch.waitForExistence(timeout: 5))
        captureScreen("MentalDetail")
        app.buttons["mentalDetail"].tap()

        app.buttons["openStats"].tap()
        let focus = app.buttons["stat.focus"]
        XCTAssertTrue(focus.waitForExistence(timeout: 5))
        focus.tap()
        let value = app.textFields["statValue"]
        XCTAssertTrue(value.waitForExistence(timeout: 5))
        value.tap()
        value.typeText("25 min")
        app.buttons["Save"].tap()
        XCTAssertTrue(app.staticTexts["25 min"].waitForExistence(timeout: 5))
        captureScreen("MentalStats")
        app.navigationBars.buttons.firstMatch.tap()

        app.buttons["openHistory"].tap()
        XCTAssertTrue(app.descendants(matching: .any)["dayChart"].firstMatch.waitForExistence(timeout: 5))
        app.buttons["Mood"].tap()
        captureScreen("MentalHistory")
        app.buttons["historyDay"].firstMatch.tap()
        XCTAssertTrue(app.descendants(matching: .any)["mpCurve"].firstMatch.waitForExistence(timeout: 5))
        captureScreen("MentalDay")
    }

    func testPhysicalLogging() throws {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchArguments = ["--demo-screenshot", "--demo-physical", "--screen-physical"]
        app.launch()
        let points = app.descendants(matching: .any)["physicalPoints"].firstMatch
        XCTAssertTrue(points.waitForExistence(timeout: 10))
        captureScreen("PhysicalPage")
        app.buttons["physicalDetail"].tap()
        XCTAssertTrue(app.descendants(matching: .any)["physicalBreakdown"].firstMatch.waitForExistence(timeout: 5))
        captureScreen("PhysicalDetail")
        app.buttons["fullHealth"].tap()
        XCTAssertTrue(app.navigationBars["What 100 HP takes"].waitForExistence(timeout: 5))
        captureScreen("FullHealth")
        app.navigationBars.buttons.firstMatch.tap()

        func open(_ id: String) {
            let button = app.buttons[id].firstMatch
            XCTAssertTrue(button.waitForExistence(timeout: 5))
            for _ in 0..<4 where !button.isHittable { app.swipeUp() }
            button.tap()
        }
        // The plus button carries on past the end of the slider.
        open("logMeal")
        XCTAssertTrue(app.buttons["saveMeal"].waitForExistence(timeout: 5))
        XCTAssertFalse(app.buttons["saveMeal"].isEnabled)
        captureScreen("MealEmpty")
        // A simulated drag sometimes lets go halfway, so it gets three tries.
        for _ in 0..<3 where app.staticTexts["amount.Meat"].label != "300 g" {
            app.sliders["slider.Meat"].adjust(toNormalizedSliderPosition: 1)
        }
        XCTAssertEqual(app.staticTexts["amount.Meat"].label, "300 g")
        for _ in 0..<3 { app.buttons["more.Meat"].tap() }
        XCTAssertEqual(app.staticTexts["amount.Meat"].label, "315 g")
        app.buttons["less.Meat"].tap()
        XCTAssertEqual(app.staticTexts["amount.Meat"].label, "310 g")
        app.sliders["slider.Meat"].adjust(toNormalizedSliderPosition: 0.4)
        for name in ["Green", "Fruit", "Bread", "Sweet", "Water"] {
            app.sliders["slider." + name].adjust(toNormalizedSliderPosition: 0.35)
        }
        app.buttons["more.Water"].tap()
        captureScreen("Meal")
        app.buttons["mealEstimates"].tap()
        XCTAssertTrue(app.descendants(matching: .any)["mealFacts"].firstMatch.waitForExistence(timeout: 5))
        captureScreen("MealEstimates")
        app.buttons["saveMeal"].tap()

        open("logExercise")
        XCTAssertTrue(app.buttons["exercise.lift"].waitForExistence(timeout: 5))
        app.buttons["exercise.lift"].tap()
        app.buttons["45 minutes"].tap()
        app.buttons["effort.7"].tap()
        XCTAssertTrue(app.staticTexts["effortText"].label.contains("counts double"))
        captureScreen("Exercise")
        app.buttons["saveExercise"].tap()

        // Tapping the body adds an ache, and the row under it clears one.
        open("logAilment")
        let figure = app.descendants(matching: .any)["body3D"].firstMatch
        XCTAssertTrue(figure.waitForExistence(timeout: 5))
        XCTAssertEqual(app.buttons.matching(identifier: "ailment").count, 1)
        captureScreen("HurtOrSick")
        func touch(_ x: Double, _ y: Double) -> XCUICoordinate { figure.coordinate(withNormalizedOffset: CGVector(dx: x, dy: y)) }
        func expectSheet(_ part: String) {
            let sheet = app.buttons["saveAilment"]
            XCTAssertTrue(sheet.waitForExistence(timeout: 5))
            XCTAssertTrue(sheet.label.contains("sore " + part), sheet.label)
        }
        func cancel() {
            app.navigationBars.buttons["Cancel"].tap()
            XCTAssertTrue(app.buttons["saveAilment"].waitForNonExistence(timeout: 5))
        }
        touch(0.5, 0.21).tap()
        expectSheet("chest")
        cancel()
        // The organs show from the front, and a tap goes through the skin to them.
        touch(0.508, 0.276).tap()
        expectSheet("heart")
        cancel()
        // A sideways drag turns the body and leaves the page where it was.
        let top = figure.frame.minY
        for _ in 0..<6 where !(figure.value as? String ?? "").contains("back") {
            touch(0.4, 0.5).press(forDuration: 0.05, thenDragTo: touch(0.7, 0.5), withVelocity: .slow, thenHoldForDuration: 0.2)
        }
        XCTAssertTrue((figure.value as? String ?? "").contains("back"))
        XCTAssertEqual(figure.frame.minY, top, accuracy: 1)
        captureScreen("HurtBack")
        // The same place twice opens the sheet twice.
        for _ in 0..<2 {
            touch(0.508, 0.276).tap()
            expectSheet("upper back")
            cancel()
        }
        // Every part is in the menu too, and choosing an organ turns the body to the front.
        app.buttons["hurtPart"].tap()
        app.buttons["Organs"].tap()
        app.buttons["Liver"].tap()
        expectSheet("liver")
        cancel()
        XCTAssertTrue((figure.value as? String ?? "").contains("front"))
        app.buttons["hurtPart"].tap()
        app.buttons["Left arm"].tap()
        app.buttons["Left wrist"].tap()
        expectSheet("left wrist")
        captureScreen("NewAche")
        app.buttons["saveAilment"].tap()
        XCTAssertTrue(app.buttons["saveAilment"].waitForNonExistence(timeout: 5))
        XCTAssertEqual(app.buttons.matching(identifier: "ailment").count, 2)
        open("ailment")
        open("ailmentBetter")
        XCTAssertTrue(app.buttons["ailmentBetter"].waitForNonExistence(timeout: 5))
        XCTAssertEqual(app.buttons.matching(identifier: "ailment").count, 1)
        // What cleared up stays in the record.
        XCTAssertTrue(app.buttons["pastAilment"].waitForExistence(timeout: 5))
        captureScreen("PastAches")
        app.navigationBars.buttons.firstMatch.tap()

        // A pound a week less is 500 calories a day less.
        open("openStats")
        XCTAssertTrue(app.buttons["goal.pace"].waitForExistence(timeout: 5))
        captureScreen("PhysicalStats")
        open("goal.pace")
        let calories = app.staticTexts["goalCalories"]
        XCTAssertTrue(calories.waitForExistence(timeout: 5))
        let slower = try XCTUnwrap(Int(calories.label.filter(\.isNumber))) + 250
        XCTAssertTrue((1500...2200).contains(slower - 250), calories.label)
        captureScreen("WeightGoal")
        app.buttons["less.pace"].tap()
        XCTAssertEqual(calories.label, slower.formatted())
        app.buttons["saveGoal"].tap()
        XCTAssertTrue(app.buttons["goal.pace"].waitForExistence(timeout: 5))
        app.navigationBars.buttons.firstMatch.tap()

        open("openHistory")
        XCTAssertTrue(app.descendants(matching: .any)["dayChart"].firstMatch.waitForExistence(timeout: 5))
        captureScreen("PhysicalHistory")
        app.buttons["Exercise"].firstMatch.tap()
        captureScreen("ExerciseHistory")
        open("historyDay")
        XCTAssertTrue(app.buttons["deleteEntry"].firstMatch.waitForExistence(timeout: 5))
        captureScreen("PhysicalDay")
    }
}
