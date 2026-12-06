import XCTest

/// Walks through Alpha Clean the way a person would, on a simulator whose
/// Photos library CI filled with dated samples, and keeps a screenshot of
/// every screen. Also proves the whole keep / delete / review / delete flow.
final class TourTests: XCTestCase {
    private let app = XCUIApplication()
    private let springboard = XCUIApplication(bundleIdentifier: "com.apple.springboard")

    override func setUp() {
        continueAfterFailure = true
    }

    func testTour() {
        app.launch()
        snap("01-permission")

        // The first prompt on a fresh simulator can be slow, or hidden behind a
        // first-boot banner, so ask up to three times.
        for _ in 0..<3 where !springboard.buttons["Allow Full Access"].waitForExistence(timeout: 1) {
            let ask = app.buttons["Get Started"]
            if ask.waitForExistence(timeout: 10) { ask.tap() }
            if springboard.buttons["Allow Full Access"].waitForExistence(timeout: 15) { break }
        }
        tapSystemButton("Allow Full Access")
        XCTAssertTrue(app.navigationBars["Alpha Clean"].waitForExistence(timeout: 15), "month list")
        pause(2)
        snap("02-months")

        // Older years start folded; open 2025 and fold it again.
        let year2025 = app.buttons.matching(NSPredicate(format: "label BEGINSWITH '2025'")).firstMatch
        XCTAssertTrue(year2025.waitForExistence(timeout: 5), "2025 header")
        year2025.tap()
        pause(1)
        snap("02y-year-open")
        year2025.tap()
        pause(1)

        // Open the newest month.
        let firstMonth = app.buttons.matching(NSPredicate(format: "label CONTAINS[c] 'items'")).firstMatch
        XCTAssertTrue(firstMonth.waitForExistence(timeout: 10), "a month row")
        firstMonth.tap()
        pause(2)
        snap("03-deck")

        // Favorite from the card, then take it back.
        let heart = app.buttons["Favorite"].firstMatch
        XCTAssertTrue(heart.waitForExistence(timeout: 5), "favorite button")
        heart.tap()
        pause(1)
        snap("03f-favorited")
        let filled = app.buttons["Remove from Favorites"].firstMatch
        XCTAssertTrue(filled.waitForExistence(timeout: 5), "heart filled")
        filled.tap()
        pause(1)

        // Two deletes and a keep, by gesture and by button.
        drag(dx: -320)
        pause(1)
        app.buttons["Delete"].tap()
        pause(1)
        drag(dx: 320)
        pause(1)
        snap("04-after-three")

        app.buttons["Undo"].tap()
        pause(1)
        app.buttons["Keep"].tap()
        pause(1)

        let review = app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Review'")).firstMatch
        XCTAssertTrue(review.exists, "review button")
        review.tap()
        pause(2)
        snap("05-review")

        let deleteAll = app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Delete 2'")).firstMatch
        XCTAssertTrue(deleteAll.waitForExistence(timeout: 5), "delete button shows 2")
        deleteAll.tap()
        pause(1)
        snap("06-ios-confirm")
        tapSystemButton("Delete")
        pause(3)
        snap("07-after-delete")

        // Mid-drag stamps, settings and dark mode, through debug launch flags.
        relaunch(["-rcOpenFirst", "YES", "-rcDrag", "left"]); snap("08-drag-delete")
        relaunch(["-rcOpenFirst", "YES", "-rcDrag", "right"]); snap("09-drag-keep")
        relaunch(["-rcSettings", "YES"]); snap("10-settings")
        relaunch(["-rcDark", "YES"]); snap("11-months-dark")
        relaunch(["-rcDark", "YES", "-rcOpenFirst", "YES"]); snap("12-deck-dark")

        // Albums: a seeded "Road trip" album and favorites, then into the album.
        relaunch(["-rcSeedAlbums", "YES", "-rcAlbums", "YES"])
        pause(2)
        snap("13-albums")
        let roadTrip = app.buttons.matching(NSPredicate(format: "label CONTAINS 'Road trip'")).firstMatch
        XCTAssertTrue(roadTrip.waitForExistence(timeout: 10), "Road trip album")
        roadTrip.tap()
        pause(2)
        snap("14-album-months")
        let albumMonth = app.buttons.matching(NSPredicate(format: "label CONTAINS[c] 'items'")).firstMatch
        XCTAssertTrue(albumMonth.waitForExistence(timeout: 10), "a month in the album")
        albumMonth.tap()
        pause(2)
        snap("15-album-deck")
        relaunch(["-rcDark", "YES", "-rcAlbums", "YES"]); snap("16-albums-dark")

        // Continuous mode: keep tapping Keep and the deck runs on from
        // November into October without stopping.
        relaunch(["-continuous", "YES", "-rcOpenFirst", "YES"])
        pause(2)
        var crossed = false
        for _ in 0..<15 {
            if app.navigationBars["October 2026"].exists { crossed = true; break }
            app.buttons["Keep"].tap()
            usleep(700_000)
        }
        XCTAssertTrue(crossed, "continuous mode moved on to October")
        snap("18-continuous-october")
        relaunch(["-rcDark", "YES", "-rcSettings", "YES"]); snap("17-settings-dark")
    }

    /// Runs after testTour (alphabetical order) while CI records the screen,
    /// so the card motion can be checked frame by frame.
    func testZMotion() {
        relaunch(["-rcOpenFirst", "YES"])
        pause(2)
        drag(dx: -300)
        pause(2)
        app.buttons["Keep"].tap()
        pause(2)
        drag(dx: 300)
        pause(2)
        app.buttons["Undo"].tap()
        pause(2)
    }

    // MARK: - Helpers

    private func relaunch(_ arguments: [String]) {
        app.terminate()
        app.launchArguments = arguments
        app.launch()
        pause(3)
    }

    /// Taps a button in an alert iOS shows on the app's behalf, wherever it lives.
    private func tapSystemButton(_ label: String) {
        for source in [springboard, app] {
            let button = source.buttons[label]
            if button.waitForExistence(timeout: 6) {
                button.tap()
                return
            }
        }
        XCTFail("no system button \(label)")
    }

    private func drag(dx: CGFloat) {
        let start = app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.45))
        start.press(forDuration: 0.05, thenDragTo: start.withOffset(CGVector(dx: dx, dy: 10)))
    }

    private func pause(_ seconds: UInt32) {
        sleep(seconds)
    }

    private func snap(_ name: String) {
        let attachment = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
    }
}
