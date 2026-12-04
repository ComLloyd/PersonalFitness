import XCTest

final class JournalUITests: XCTestCase {
    func testOnboardingFiveTabsAndPlanCoach() {
        let app = XCUIApplication()
        app.launch()
        let build = app.buttons["Build my week"]
        if build.waitForExistence(timeout: 10) { build.tap() }

        let todayTab = app.buttons["Today"].firstMatch
        XCTAssertTrue(todayTab.waitForExistence(timeout: 10))

        // Capture all 5 redesigned tabs in exact navigation order
        for title in ["Today", "Body", "Plan", "Nutrient", "Activity"] {
            let tab = app.buttons[title].firstMatch
            XCTAssertTrue(tab.waitForExistence(timeout: 5), title)
            tab.tap()
            usleep(450_000)
            let screen = XCTAttachment(screenshot: app.screenshot())
            screen.name = title + "-simulator"
            screen.lifetime = .keepAlways
            add(screen)
        }

        // Verify Plan -> Chat offline coach + View Plan switch
        app.buttons["Plan"].firstMatch.tap()
        let prompt = app.buttons["Today's workout"].firstMatch
        XCTAssertTrue(prompt.waitForExistence(timeout: 5))
        prompt.tap()
        let replySource = app.staticTexts.containing(
            NSPredicate(format: "label CONTAINS[c] %@ OR label CONTAINS[c] %@", "Offline coach", "local journal")
        ).firstMatch
        XCTAssertTrue(replySource.waitForExistence(timeout: 15))

        let viewPlan = app.buttons["View Plan"].firstMatch
        XCTAssertTrue(viewPlan.waitForExistence(timeout: 5))
        viewPlan.tap()
        usleep(350_000)
        let planScreen = XCTAttachment(screenshot: app.screenshot())
        planScreen.name = "ViewPlan-simulator"
        planScreen.lifetime = .keepAlways
        add(planScreen)

        // Verify persistence across relaunch
        app.terminate()
        app.launch()
        XCTAssertTrue(app.buttons["Today"].firstMatch.waitForExistence(timeout: 10))
        XCTAssertFalse(app.buttons["Build my week"].exists)
    }
}
