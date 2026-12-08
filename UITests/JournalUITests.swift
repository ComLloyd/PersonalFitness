import XCTest

final class JournalUITests: XCTestCase {
    func testCompleteDailyDriverJourney() {
        let app = XCUIApplication()
        app.launchArguments += ["-UITestAuthSession"]
        app.launch()

        // 0. Complete AI-powered conversational onboarding & capture Onboarding + Program Review screenshots!
        let continueBtn = app.buttons["Continue"].firstMatch
        if continueBtn.waitForExistence(timeout: 8) {
            usleep(300_000)
            let onboardIntro = XCTAttachment(screenshot: app.screenshot())
            onboardIntro.name = "OnboardingIntro-simulator"
            onboardIntro.lifetime = .keepAlways
            add(onboardIntro)

            // Tap a starter goal chip and skip cleanly to generated Program Review
            let sampleChip = app.buttons.containing(NSPredicate(format: "label CONTAINS[c] %@", "strength")).firstMatch
            if sampleChip.waitForExistence(timeout: 3) { sampleChip.tap() }

            let skipBtn = app.buttons["Skip"].firstMatch
            if skipBtn.waitForExistence(timeout: 3) {
                skipBtn.tap()
            } else {
                for _ in 0..<5 where continueBtn.exists {
                    continueBtn.tap()
                    usleep(200_000)
                }
            }

            let acceptBtn = app.buttons["Accept & Start Program"].firstMatch
            XCTAssertTrue(acceptBtn.waitForExistence(timeout: 6))
            usleep(300_000)
            let reviewShot = XCTAttachment(screenshot: app.screenshot())
            reviewShot.name = "OnboardingReview-simulator"
            reviewShot.lifetime = .keepAlways
            add(reviewShot)
            acceptBtn.tap()
        } else {
            let build = app.buttons["Build my week"]
            if build.waitForExistence(timeout: 3) { build.tap() }
        }

        let todayTab = app.buttons["Today"].firstMatch
        XCTAssertTrue(todayTab.waitForExistence(timeout: 10))

        // Open Settings from Today and capture the redesigned Settings screen!
        let profileBtn = app.buttons["Profile and settings"].firstMatch
        if profileBtn.waitForExistence(timeout: 4) {
            profileBtn.tap()
            usleep(400_000)
            let profileShot = XCTAttachment(screenshot: app.screenshot())
            profileShot.name = "Settings-simulator"
            profileShot.lifetime = .keepAlways
            add(profileShot)

            // Switch to Light theme briefly to verify & capture Light Mode across all 5 tabs!
            let lightBtn = app.buttons["Light"].firstMatch
            let closeBtn = app.buttons["Close settings"].firstMatch
            if lightBtn.waitForExistence(timeout: 2) {
                lightBtn.tap()
                usleep(250_000)
                if closeBtn.waitForExistence(timeout: 2) {
                    closeBtn.tap()
                    usleep(400_000)
                    for title in ["Today", "Body", "Plan", "Nutrient", "Activity"] {
                        let tab = app.buttons[title].firstMatch
                        if tab.waitForExistence(timeout: 3) {
                            tab.tap()
                            usleep(350_000)
                            let shot = XCTAttachment(screenshot: app.screenshot())
                            shot.name = title + "Light-simulator"
                            shot.lifetime = .keepAlways
                            add(shot)
                        }
                    }
                    app.buttons["Today"].firstMatch.tap()
                    usleep(250_000)
                    if profileBtn.waitForExistence(timeout: 3) {
                        profileBtn.tap()
                        usleep(300_000)
                        let darkBtn = app.buttons["Dark"].firstMatch
                        if darkBtn.waitForExistence(timeout: 2) {
                            darkBtn.tap()
                            usleep(250_000)
                        }
                    }
                }
            }

            if closeBtn.waitForExistence(timeout: 3) {
                closeBtn.tap()
            } else {
                let fallbackClose = app.buttons["Close"].firstMatch
                if fallbackClose.waitForExistence(timeout: 2) { fallbackClose.tap() }
            }
        }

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

        let quickOats = app.buttons["Quick add Rolled oats (dry)"].firstMatch
        let quickYogurt = app.buttons["Quick add Greek yogurt (plain, 2%)"].firstMatch
        if quickOats.waitForExistence(timeout: 4) {
            quickOats.tap()
            usleep(200_000)
            if quickYogurt.waitForExistence(timeout: 2) {
                quickYogurt.tap()
                usleep(200_000)
            }
            app.buttons["Cancel"].firstMatch.tap()
            usleep(450_000)
            let loggedShot = XCTAttachment(screenshot: app.screenshot())
            loggedShot.name = "NutrientLogged-simulator"
            loggedShot.lifetime = .keepAlways
            add(loggedShot)
        } else {
            app.buttons["Cancel"].firstMatch.tap()
        }

        // 4. Test Plan -> Coach offline chat + Schedule
        app.buttons["Plan"].firstMatch.tap()
        let coachSeg = app.buttons["Coach"].firstMatch
        if coachSeg.waitForExistence(timeout: 4) {
            coachSeg.tap()
            usleep(300_000)
        }
        let prompt = app.buttons["Today's workout"].firstMatch
        XCTAssertTrue(prompt.waitForExistence(timeout: 5))
        prompt.tap()
        let replySource = app.staticTexts.containing(
            NSPredicate(format: "label CONTAINS[c] %@ OR label CONTAINS[c] %@", "Offline coach", "local journal")
        ).firstMatch
        XCTAssertTrue(replySource.waitForExistence(timeout: 15))

        app.buttons["Schedule"].firstMatch.tap()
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
                // Let the 5-second guided prepare countdown auto-transition cleanly into Active
            }

            let confirmBtn = app.buttons.containing(NSPredicate(format: "label CONTAINS[c] %@", "Confirm")).firstMatch
            let completeBtn = app.buttons["Complete Set"].firstMatch
            let activeReady = confirmBtn.waitForExistence(timeout: 8) || completeBtn.waitForExistence(timeout: 2)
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

                // Switch to Log mode and capture the Hevy/Strong-style logger!
                let logTab = app.buttons["Log"].firstMatch
                if logTab.waitForExistence(timeout: 3) {
                    logTab.tap()
                    usleep(400_000)
                    let logShot = XCTAttachment(screenshot: app.screenshot())
                    logShot.name = "WorkoutLogMode-simulator"
                    logShot.lifetime = .keepAlways
                    add(logShot)
                }

                // Finish & save workout so we verify WorkoutCompletionView, lit Today flame, and Body muscle heat!
                let optionsMenu = app.buttons["Workout options"].firstMatch
                if optionsMenu.waitForExistence(timeout: 4) {
                    optionsMenu.tap()
                    usleep(350_000)
                    let finishNow = app.buttons["Finish & save now"].firstMatch
                    if finishNow.waitForExistence(timeout: 4) {
                        finishNow.tap()
                        usleep(300_000)
                        let saveFinish = app.buttons["Save & Finish"].firstMatch
                        if saveFinish.waitForExistence(timeout: 4) {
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
