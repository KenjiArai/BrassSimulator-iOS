import XCTest

final class DemoPlaybackTests: XCTestCase {
    @MainActor
    func testSwitchingInstrumentAndControllingPlayback() throws {
        continueAfterFailure = false

        let app = XCUIApplication()
        app.launchArguments = ["-AppleLanguages", "(ja)", "-AppleLocale", "ja_JP"]
        app.launch()

        XCTAssertTrue(app.staticTexts["Scale Practice"].waitForExistence(timeout: 10))
        let play = app.buttons["再生"]
        let pause = app.buttons["一時停止"]
        let stop = app.buttons["停止"]
        let progress = app.progressIndicators.firstMatch

        let initialInstrument = selectedInstrument("B♭ Trumpet", in: app)
        XCTAssertTrue(initialInstrument.isHittable, app.debugDescription)
        initialInstrument.tap()
        let trombone = app.buttons["B♭/F Trombone"]
        XCTAssertTrue(trombone.waitForExistence(timeout: 5), app.debugDescription)
        trombone.tap()

        XCTAssertTrue(selectedInstrument("B♭/F Trombone", in: app).waitForExistence(timeout: 5))
        let readyToPlay = XCTNSPredicateExpectation(predicate: NSPredicate(format: "enabled == YES"), object: play)
        XCTAssertEqual(XCTWaiter.wait(for: [readyToPlay], timeout: 5), .completed, app.debugDescription)
        capture("Trombone lanes")

        play.tap()
        XCTAssertTrue(pause.waitForExistence(timeout: 2), app.debugDescription)
        pause.tap()
        XCTAssertTrue(play.waitForExistence(timeout: 2))

        let pausedPosition = try XCTUnwrap(progress.value as? String)
        XCTAssertFalse(["0%", "100%"].contains(pausedPosition), "Paused position: \(pausedPosition)")
        let positionChanged = XCTNSPredicateExpectation(
            predicate: NSPredicate(format: "value != %@", pausedPosition),
            object: progress
        )
        XCTAssertEqual(XCTWaiter.wait(for: [positionChanged], timeout: 0.5), .timedOut)
        capture("Paused playback")

        play.tap()
        XCTAssertTrue(pause.waitForExistence(timeout: 2))
        stop.tap()
        XCTAssertTrue(play.waitForExistence(timeout: 2))
        XCTAssertEqual(progress.value as? String, "0%")

        play.tap()
        XCTAssertTrue(pause.waitForExistence(timeout: 2))
        XCTAssertTrue(play.waitForExistence(timeout: 8))
        XCTAssertEqual(progress.value as? String, "100%")
        capture("Finished playback")
    }

    @MainActor
    private func selectedInstrument(_ name: String, in app: XCUIApplication) -> XCUIElement {
        app.buttons.containing(NSPredicate(format: "label CONTAINS %@", name)).firstMatch
    }

    @MainActor
    private func capture(_ name: String) {
        let attachment = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
    }
}
