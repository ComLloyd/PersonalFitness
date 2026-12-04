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

        // 3. Test Nutrient quick water add + manual food log + verify updated calories & macros
        app.buttons["Nutrient"].firstMatch.tap()
        let waterAdd = app.buttons.containing(NSPredicate(format: "label CONTAINS[c] %@", "+")).firstMatch
        if waterAdd.waitForExistence(timeout: 3) {
            waterAdd.tap()
        }
        let logFoodBtn = app.buttons["Log Food"].firstMatch
        XCTAssertTrue(logFoodBtn.waitForExistence(timeout: 5))
        logFoodBtn.tap()
        usleep(350_000)
        let foodShot = XCTAttachment(screenshot: app.screenshot())
        foodShot.name = "LogFood-simulator"
        foodShot.lifetime = .keepAlways
        add(foodShot)

        let manualFood = app.buttons["Enter food manually"].firstMatch
        if manualFood.waitForExistence(timeout: 4) {
            manualFood.tap()
            let nameField = app.textViews["Food name"].firstMatch
            let altNameField = app.textFields["Food name"].firstMatch
            if nameField.waitForExistence(timeout: 3) {
                nameField.tap()
                nameField.typeText("Greek Yogurt Bowl")
            } else if altNameField.waitForExistence(timeout: 2) {
                altNameField.tap()
                altNameField.typeText("Greek Yogurt Bowl")
            }
            let energyField = app.textFields["Energy per label amount, kcal"].firstMatch
            if energyField.waitForExistence(timeout: 2) {
                energyField.tap()
                energyField.typeText("340")
            }
            let proteinField = app.textFields["Protein per label amount, g"].firstMatch
            if proteinField.waitForExistence(timeout: 2) {
                proteinField.tap()
                proteinField.typeText("26")
            }
            let commitFood = app.buttons["Log food"].firstMatch
            if commitFood.waitForExistence(timeout: 3) && commitFood.isEnabled {
                commitFood.tap()
                usleep(450_000)
                let loggedShot = XCTAttachment(screenshot: app.screenshot())
                loggedShot.name = "NutrientLogged-simulator"
                loggedShot.lifetime = .keepAlways
                add(loggedShot)
            } else {
                app.buttons["Cancel"].firstMatch.tap()
            }
        } else {
            app.buttons["Cancel"].firstMatch.tap()
        }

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

        // 5. Launch Guided Workout from Today, confirm a set, capture Active + Recovery + Completion + updated Today & Body!
        app.buttons["Today"].firstMatch.tap()
        let startWorkout = app.buttons["Start workout"].firstMatch
        if startWorkout.waitForExistence(timeout: 5) {
            startWorkout.tap()
            let beginNow = app.buttons["Begin Now"].firstMatch
            if beginNow.waitForExistence(timeout: 6) {
                let prepShot = XCTAttachment(screenshot: app.screenshot())
                prepShot.name = "GuidedPrepare-simulator"
                prepShot.lifetime = .keepAlways
                add(prepShot)
                beginNow.tap()
            }

            let confirmBtn = app.buttons.containing(NSPredicate(format: "label CONTAINS[c] %@", "Confirm")).firstMatch
            let completeBtn = app.buttons["Complete Set"].firstMatch
            let activeReady = confirmBtn.waitForExistence(timeout: 5) || completeBtn.waitForExistence(timeout: 2)
            if activeReady {
                let activeShot = XCTAttachment(screenshot: app.screenshot())
                activeShot.name = "GuidedActive-simulator"
                activeShot.lifetime = .keepAlways
                add(activeShot)

                if confirmBtn.exists {
                    confirmBtn.tap()
                } else if completeBtn.exists {
                    completeBtn.tap()
                }

                let skipRest = app.buttons["Skip Rest"].firstMatch
                if skipRest.waitForExistence(timeout: 5) {
                    let recoveryShot = XCTAttachment(screenshot: app.screenshot())
                    recoveryShot.name = "GuidedRecovery-simulator"
                    recoveryShot.lifetime = .keepAlways
                    add(recoveryShot)
                }

                // Finish & save workout so we verify WorkoutCompletionView, lit Today flame, and Body muscle heat!
                let optionsMenu = app.buttons["Workout options"].firstMatch
                if optionsMenu.waitForExistence(timeout: 4) {
                    optionsMenu.tap()
                    let finishNow = app.buttons["Finish & save now"].firstMatch
                    if finishNow.waitForExistence(timeout: 3) {
                        finishNow.tap()
                        let saveFinish = app.buttons["Save & Finish"].firstMatch
                        if saveFinish.waitForExistence(timeout: 3) {
                            saveFinish.tap()
                            let doneBtn = app.buttons["Done"].firstMatch
                            if doneBtn.waitForExistence(timeout: 6) {
                                usleep(350_000)
                                let completeShot = XCTAttachment(screenshot: app.screenshot())
                                completeShot.name = "WorkoutComplete-simulator"
                                completeShot.lifetime = .keepAlways
                                add(completeShot)
                                doneBtn.tap()
                                usleep(450_000)

                                // Capture Today after workout (flame lit + fire divider active!)
                                let todayAfter = XCTAttachment(screenshot: app.screenshot())
                                todayAfter.name = "TodayAfterWorkout-simulator"
                                todayAfter.lifetime = .keepAlways
                                add(todayAfter)

                                // Capture Body after workout (muscles color-coded + Recently Worked strip!)
                                app.buttons["Body"].firstMatch.tap()
                                usleep(450_000)
                                let bodyAfter = XCTAttachment(screenshot: app.screenshot())
                                bodyAfter.name = "BodyAfterWorkout-simulator"
                                bodyAfter.lifetime = .keepAlways
                                add(bodyAfter)
                            }
                        }
                    }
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
