import XCTest

/// App Store screenshots on the 6.9-inch simulator. Run on its own by
/// .github/workflows/store-screenshots.yml, with the camera roll that
/// scripts/make_store_samples.py draws.
final class StoreShots: XCTestCase {
    private let app = XCUIApplication()
    private let springboard = XCUIApplication(bundleIdentifier: "com.apple.springboard")

    func testStoreShots() {
        app.launch()
        for _ in 0..<3 where !springboard.buttons["Allow Full Access"].firstMatch.waitForExistence(timeout: 1) {
            let ask = app.buttons["Get Started"]
            if ask.waitForExistence(timeout: 10) { ask.tap() }
            if springboard.buttons["Allow Full Access"].firstMatch.waitForExistence(timeout: 15) { break }
        }
        springboard.buttons["Allow Full Access"].firstMatch.tap()
        XCTAssertTrue(app.navigationBars["aClean"].waitForExistence(timeout: 15))
        sleep(2)

        // Sort part of the newest month: some kept, some marked.
        app.buttons.matching(NSPredicate(format: "label CONTAINS[c] 'items'")).firstMatch.tap()
        sleep(2)
        for decision in ["Keep", "Delete", "Keep", "Delete", "Delete", "Keep", "Delete"] {
            app.buttons[decision].tap()
            usleep(800_000)
        }
        app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Review'")).firstMatch.tap()
        sleep(3)
        snap("3-review")
        app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Delete 4'")).firstMatch.tap()
        sleep(1)
        // iOS's own confirmation: its Delete button, not the app's.
        let confirm = springboard.alerts.buttons["Delete"].exists ? springboard.alerts.buttons["Delete"] : springboard.buttons["Delete"]
        if confirm.waitForExistence(timeout: 10) {
            confirm.tap()
        } else {
            let inApp = app.alerts.buttons["Delete"]
            XCTAssertTrue(inApp.waitForExistence(timeout: 5), "iOS delete confirmation")
            inApp.tap()
        }
        sleep(4)
        XCTAssertFalse(springboard.alerts.firstMatch.exists, "confirmation dismissed")

        // The simulator's first-boot banner fades within a minute; the
        // first-impression shot comes last so it's clear of it.
        relaunch(["-rcOpenFirst", "YES", "-rcDrag", "left"]); snap("2-delete")
        relaunch([]); snap("4-months")
        relaunch(["-rcSeedAlbums", "YES", "-rcAlbums", "YES"]); sleep(2); snap("5-albums")
        relaunch(["-rcDark", "YES", "-rcOpenFirst", "YES"]); snap("6-dark")
        relaunch(["-rcOpenFirst", "YES", "-rcDrag", "right"]); sleep(3); snap("1-keep")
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
