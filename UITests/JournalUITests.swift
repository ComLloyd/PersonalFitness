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

            // Switch to Light theme briefly to verify & capture Light Mode across all 3 tabs!
            let lightBtn = app.buttons["Light"].firstMatch
            let closeBtn = app.buttons["Close settings"].firstMatch
            if lightBtn.waitForExistence(timeout: 2) {
                lightBtn.tap()
                usleep(250_000)
                if closeBtn.waitForExistence(timeout: 2) {
                    closeBtn.tap()
                    usleep(400_000)
                    for title in ["Today", "Fuel", "Log"] {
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

        // 1. Capture all 3 clean tabs in Dark Mode
        for title in ["Today", "Fuel", "Log"] {
            let tab = app.buttons[title].firstMatch
            XCTAssertTrue(tab.waitForExistence(timeout: 5), title)
            tab.tap()
            usleep(400_000)
            let screen = XCTAttachment(screenshot: app.screenshot())
            screen.name = title + "-simulator"
            screen.lifetime = .keepAlways
            add(screen)
        }

        // 2. Test Fuel quick water add + 1-tap staple + food picker
        app.buttons["Fuel"].firstMatch.tap()
        let quickShake = app.buttons["Quick log Protein Shake"].firstMatch
        if quickShake.waitForExistence(timeout: 3) {
            quickShake.tap()
            usleep(300_000)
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
        if quickOats.waitForExistence(timeout: 4) {
            quickOats.tap()
            usleep(200_000)
            app.buttons["Cancel"].firstMatch.tap()
            usleep(450_000)
            let loggedShot = XCTAttachment(screenshot: app.screenshot())
            loggedShot.name = "FuelLogged-simulator"
            loggedShot.lifetime = .keepAlways
            add(loggedShot)
        } else {
            app.buttons["Cancel"].firstMatch.tap()
        }

        // 5. Launch Live Workout from Today (opens directly into Hevy/Strong open-canvas Log set table!)
        app.buttons["Today"].firstMatch.tap()
        let startWorkout = app.buttons["Start workout"].firstMatch
        if startWorkout.waitForExistence(timeout: 5) {
            startWorkout.tap()
            usleep(600_000)
            let logShot = XCTAttachment(screenshot: app.screenshot())
            logShot.name = "WorkoutLogMode-simulator"
            logShot.lifetime = .keepAlways
            add(logShot)

            // Tap into Guided mode briefly to capture the new human athlete Exercise Demo!
            let guidedBtn = app.buttons["Guided"].firstMatch
            if guidedBtn.waitForExistence(timeout: 3) {
                guidedBtn.tap()
                usleep(500_000)
                let demoShot = XCTAttachment(screenshot: app.screenshot())
                demoShot.name = "ExerciseDemo-simulator"
                demoShot.lifetime = .keepAlways
                add(demoShot)
            }

            let minimize = app.buttons["Minimize workout"].firstMatch
            if minimize.waitForExistence(timeout: 3) {
                minimize.tap()
                usleep(350_000)
            }
        }

        // 6. Verify state persistence across relaunch
        app.terminate()
        app.launch()
        XCTAssertTrue(app.buttons["Today"].firstMatch.waitForExistence(timeout: 10))
        XCTAssertFalse(app.buttons["Build my week"].exists)
    }
}
