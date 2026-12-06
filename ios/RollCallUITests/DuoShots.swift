import XCTest

/// Screens on the iPhone Duo simulator, in whatever state it boots in, then
/// turned sideways. Run by .github/workflows/duo.yml; the screenshots are
/// checked by eye for layout on the wide inner display.
final class DuoShots: XCTestCase {
    private let app = XCUIApplication()
    private let springboard = XCUIApplication(bundleIdentifier: "com.apple.springboard")

    /// "closed" or "open"; the CI script sets it through TEST_RUNNER_DUO_STATE.
    private let state = ProcessInfo.processInfo.environment["DUO_STATE"] ?? "closed"

    func testDuoScreens() {
        XCUIDevice.shared.orientation = .portrait
        app.launch()
        let getStarted = app.buttons["Get Started"]
        if getStarted.waitForExistence(timeout: 6) {
            snap("01-welcome")
            for _ in 0..<3 where !springboard.buttons["Allow Full Access"].firstMatch.waitForExistence(timeout: 1) {
                if getStarted.exists { getStarted.tap() }
                if springboard.buttons["Allow Full Access"].firstMatch.waitForExistence(timeout: 15) { break }
            }
            springboard.buttons["Allow Full Access"].firstMatch.tap()
        }
        sleep(3)
        snap("02-library")

        let month = app.buttons.matching(NSPredicate(format: "label CONTAINS[c] 'items'")).firstMatch
        XCTAssertTrue(month.waitForExistence(timeout: 10), "a month row")
        month.tap()
        sleep(3)
        snap("03-month-open")
        app.buttons["Delete"].firstMatch.tap()
        sleep(1)
        app.buttons["Keep"].firstMatch.tap()
        sleep(1)
        snap("04-after-swipes")

        XCUIDevice.shared.orientation = .landscapeLeft
        sleep(3)
        snap("05-landscape")
        XCUIDevice.shared.orientation = .portrait
        sleep(2)

        relaunch(["-rcSeedAlbums", "YES", "-rcAlbums", "YES"]); snap("06-albums")
        relaunch(["-rcDark", "YES", "-rcOpenFirst", "YES"]); snap("07-dark")
        relaunch(["-rcSettings", "YES"]); snap("08-settings")
    }

    private func relaunch(_ arguments: [String]) {
        app.terminate()
        app.launchArguments = arguments
        app.launch()
        sleep(4)
    }

    private func snap(_ name: String) {
        let attachment = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        attachment.name = "duo-\(state)-\(name)"
        attachment.lifetime = .keepAlways
        add(attachment)
    }
}
