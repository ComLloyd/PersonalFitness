import XCTest

final class JournalUITests: XCTestCase {
    func testOnboardingTabsAndOfflineCoach() {
        let app = XCUIApplication()
        app.launch()
        let build = app.buttons["Build my week"]
        if build.waitForExistence(timeout: 10) { build.tap() }
        let tabs = app.tabBars
        XCTAssertTrue(tabs.buttons["Today"].waitForExistence(timeout: 10))
        for title in ["Train", "Body", "Nutrition", "Activity", "Today"] {
            let tab = tabs.buttons[title]
            XCTAssertTrue(tab.exists, title)
            tab.tap()
            let screen = XCTAttachment(screenshot: app.screenshot())
            screen.name = title + "-simulator"
            screen.lifetime = .keepAlways
            add(screen)
        }
        let coachButton = app.buttons["Open coach"].firstMatch
        XCTAssertTrue(coachButton.waitForExistence(timeout: 5))
        coachButton.tap()
        let prompt = app.buttons["Explain my next workout"]
        XCTAssertTrue(prompt.waitForExistence(timeout: 5))
        prompt.tap()
        let replySource = app.staticTexts.containing(
            NSPredicate(format: "label CONTAINS[c] %@ OR label CONTAINS[c] %@", "Offline coach", "local journal")
        ).firstMatch
        XCTAssertTrue(replySource.waitForExistence(timeout: 15))
        app.buttons["Close"].firstMatch.tap()
        app.terminate()
        app.launch()
        XCTAssertTrue(tabs.buttons["Today"].waitForExistence(timeout: 8))
        XCTAssertFalse(app.buttons["Build my week"].exists)
    }
}
