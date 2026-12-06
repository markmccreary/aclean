import XCTest

/// Screens on the iPhone Duo simulator, in whatever state it boots in, then
/// turned sideways. Run by .github/workflows/duo.yml; the screenshots are
/// checked by eye for layout on the wide inner display.
final class DuoShots: XCTestCase {
    private let app = XCUIApplication()
    private let springboard = XCUIApplication(bundleIdentifier: "com.apple.springboard")

    func testDuoScreens() {
        XCUIDevice.shared.orientation = .portrait
        app.launch()
        snap("duo-01-welcome")
        for _ in 0..<3 where !springboard.buttons["Allow Full Access"].firstMatch.waitForExistence(timeout: 1) {
            let ask = app.buttons["Get Started"]
            if ask.waitForExistence(timeout: 10) { ask.tap() }
            if springboard.buttons["Allow Full Access"].firstMatch.waitForExistence(timeout: 15) { break }
        }
        springboard.buttons["Allow Full Access"].firstMatch.tap()
        sleep(3)
        snap("duo-02-library")

        let month = app.buttons.matching(NSPredicate(format: "label CONTAINS[c] 'items'")).firstMatch
        XCTAssertTrue(month.waitForExistence(timeout: 10), "a month row")
        month.tap()
        sleep(3)
        snap("duo-03-month-open")
        app.buttons["Delete"].firstMatch.tap()
        sleep(1)
        app.buttons["Keep"].firstMatch.tap()
        sleep(1)
        snap("duo-04-after-swipes")

        XCUIDevice.shared.orientation = .landscapeLeft
        sleep(3)
        snap("duo-05-landscape")
        XCUIDevice.shared.orientation = .portrait
        sleep(2)

        relaunch(["-rcSeedAlbums", "YES", "-rcAlbums", "YES"]); snap("duo-06-albums")
        relaunch(["-rcDark", "YES", "-rcOpenFirst", "YES"]); snap("duo-07-dark")
        relaunch(["-rcSettings", "YES"]); snap("duo-08-settings")
    }

    private func relaunch(_ arguments: [String]) {
        app.terminate()
        app.launchArguments = arguments
        app.launch()
        sleep(4)
    }

    private func snap(_ name: String) {
        let attachment = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
    }
}
