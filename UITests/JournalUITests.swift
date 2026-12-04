import XCTest

final class JournalUITests: XCTestCase {
    func testOnboardingTabsAndOfflineCoach() {
        let app = XCUIApplication()
        app.launch()
        let build = app.buttons["Build my week"]
        if build.waitForExistence(timeout: 4) { build.tap() }
        let tabs = app.tabBars
        XCTAssertTrue(tabs.buttons["Today"].waitForExistence(timeout: 10))
        for title in ["Train", "Body", "Nutrition", "Activity", "Today"] {
            let tab = tabs.buttons[title]
            XCTAssertTrue(tab.exists, title)
            tab.tap()
        }
        app.buttons["Open coach"].tap()
        let prompt = app.buttons["Explain my next workout"]
        XCTAssertTrue(prompt.waitForExistence(timeout: 5))
        prompt.tap()
        XCTAssertTrue(app.staticTexts.containing(NSPredicate(format: "label CONTAINS[c] %@", "Offline coach")).first.waitForExistence(timeout: 15))
        app.buttons["Close"].tap()
        app.terminate()
        app.launch()
        XCTAssertTrue(tabs.buttons["Today"].waitForExistence(timeout: 8))
        XCTAssertFalse(app.buttons["Build my week"].exists)
    }
}
