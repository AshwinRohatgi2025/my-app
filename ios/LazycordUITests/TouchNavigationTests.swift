import XCTest

final class TouchNavigationTests: XCTestCase {
    @MainActor
    func testTouchControlsAndAppearance() {
        let app = XCUIApplication()
        app.launchArguments = ["--demo", "--ui-testing"]
        app.launch()
        XCTAssertTrue(app.buttons["More"].waitForExistence(timeout: 10))
        for identifier in ["Home", "Saved", "Reload"] {
            let button = app.buttons[identifier]
            XCTAssertTrue(button.exists)
            XCTAssertGreaterThanOrEqual(button.frame.height, 44)
        }
        app.buttons["More"].tap()
        app.buttons["Appearance"].tap()
        XCTAssertTrue(app.switches["ThemeToggle"].waitForExistence(timeout: 5))
        XCTAssertFalse(app.staticTexts["Keyboard shortcuts"].exists)
        app.buttons["Done"].tap()
        app.buttons["Saved"].tap()
        XCTAssertTrue(app.textFields["ChannelName"].waitForExistence(timeout: 5))
        app.textFields["ChannelName"].tap()
        app.textFields["ChannelName"].typeText("General")
        app.textFields["ChannelLink"].tap()
        app.textFields["ChannelLink"].typeText("https://discord.com/channels/123/456")
        app.swipeUp()
        app.buttons["SaveChannel"].tap()
        XCTAssertTrue(app.buttons["General"].waitForExistence(timeout: 5))
        app.buttons["Done"].tap()
        let image = XCTAttachment(screenshot: app.screenshot())
        image.name = "iOS offline touch preview"
        image.lifetime = .keepAlways
        add(image)
    }
}
