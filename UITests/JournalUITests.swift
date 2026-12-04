import XCTest

final class JournalUITests: XCTestCase {
    func testCompleteDailyDriverJourney() {
        let app = XCUIApplication()
        app.launch()
        let build = app.buttons["Build my week"]
        if build.waitForExistence(timeout: 10) { build.tap() }

        let todayTab = app.buttons["Today"].firstMatch
        XCTAssertTrue(todayTab.waitForExistence(timeout: 10))

        // 1. Capture all 5 redesigned tabs in exact order
        for title in ["Today", "Body", "Plan", "Nutrient", "Activity"] {
            let tab = app.buttons[title].firstMatch
            XCTAssertTrue(tab.waitForExistence(timeout: 5), title)
            tab.tap()
            usleep(400_000)
            let screen = XCTAttachment(screenshot: app.screenshot())
            screen.name = title + "-simulator"
            screen.lifetime = .keepAlways
            add(screen)
        }

        // 2. Capture Body Rear view
        app.buttons["Body"].firstMatch.tap()
        let rearBtn = app.buttons["Rear"].firstMatch
        if rearBtn.waitForExistence(timeout: 4) {
            rearBtn.tap()
            usleep(350_000)
            let rearShot = XCTAttachment(screenshot: app.screenshot())
            rearShot.name = "BodyRear-simulator"
            rearShot.lifetime = .keepAlways
            add(rearShot)
        }

        // 3. Test Nutrient Log Food sheet & quick water add
        app.buttons["Nutrient"].firstMatch.tap()
        let logFoodBtn = app.buttons["Log Food"].firstMatch
        XCTAssertTrue(logFoodBtn.waitForExistence(timeout: 5))
        logFoodBtn.tap()
        usleep(350_000)
        let foodShot = XCTAttachment(screenshot: app.screenshot())
        foodShot.name = "LogFood-simulator"
        foodShot.lifetime = .keepAlways
        add(foodShot)
        app.buttons["Cancel"].firstMatch.tap()

        // 4. Test Plan -> Chat offline coach + View Plan
        app.buttons["Plan"].firstMatch.tap()
        let prompt = app.buttons["Today's workout"].firstMatch
        XCTAssertTrue(prompt.waitForExistence(timeout: 5))
        prompt.tap()
        let replySource = app.staticTexts.containing(
            NSPredicate(format: "label CONTAINS[c] %@ OR label CONTAINS[c] %@", "Offline coach", "local journal")
        ).firstMatch
        XCTAssertTrue(replySource.waitForExistence(timeout: 15))

        app.buttons["View Plan"].firstMatch.tap()
        usleep(350_000)
        let planShot = XCTAttachment(screenshot: app.screenshot())
        planShot.name = "ViewPlan-simulator"
        planShot.lifetime = .keepAlways
        add(planShot)

        // 5. Launch Guided Workout from Today (or via custom workout if recovery day), confirm a set, capture Recovery screen!
        app.buttons["Today"].firstMatch.tap()
        let startWorkout = app.buttons["Start workout"].firstMatch
        if startWorkout.waitForExistence(timeout: 5) {
            startWorkout.tap()
            let beginNow = app.buttons["Begin Now"].firstMatch
            if beginNow.waitForExistence(timeout: 6) {
                usleep(250_000)
                let prepShot = XCTAttachment(screenshot: app.screenshot())
                prepShot.name = "GuidedPrepare-simulator"
                prepShot.lifetime = .keepAlways
                add(prepShot)
                beginNow.tap()
                usleep(350_000)
                let activeShot = XCTAttachment(screenshot: app.screenshot())
                activeShot.name = "GuidedActive-simulator"
                activeShot.lifetime = .keepAlways
                add(activeShot)

                let confirmBtn = app.buttons.containing(NSPredicate(format: "label CONTAINS[c] %@", "Confirm")).firstMatch
                let completeBtn = app.buttons["Complete Set"].firstMatch
                if confirmBtn.waitForExistence(timeout: 3) {
                    confirmBtn.tap()
                } else if completeBtn.waitForExistence(timeout: 3) {
                    completeBtn.tap()
                }
                let skipRest = app.buttons["Skip Rest"].firstMatch
                if skipRest.waitForExistence(timeout: 5) {
                    usleep(250_000)
                    let recoveryShot = XCTAttachment(screenshot: app.screenshot())
                    recoveryShot.name = "GuidedRecovery-simulator"
                    recoveryShot.lifetime = .keepAlways
                    add(recoveryShot)
                }
                let minimize = app.buttons["Minimize workout"].firstMatch
                if minimize.exists { minimize.tap() }
            }
        }

        // 6. Verify state persistence across relaunch
        app.terminate()
        app.launch()
        XCTAssertTrue(app.buttons["Today"].firstMatch.waitForExistence(timeout: 10))
        XCTAssertFalse(app.buttons["Build my week"].exists)
    }
}
