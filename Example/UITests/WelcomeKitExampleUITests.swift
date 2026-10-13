import XCTest

final class WelcomeKitExampleUITests: XCTestCase {

    // MARK: - Test Setup

    private var app: XCUIApplication!

    override func setUpWithError() throws {
        continueAfterFailure = false
        app = XCUIApplication()
        app.launchArguments = ["--uitesting"]
        app.launch()
        waitForPage("welcome")
    }

    // MARK: - Onboarding Flow

    func testSelectionSurvivesNavigationAndOnlyGetStartedQueuesSamples() {
        capture("01-welcome")
        XCTAssertFalse(app.buttons["welcome.back"].exists)
        XCTAssertTrue(app.buttons["welcome.skip"].exists)
        tapPrimary()
        waitForPage("features")
        capture("02-features")
        app.scrollViews["welcome.content.features"].swipeLeft()
        waitForPage("content")
        capture("03-content")
        tapPrimary()
        waitForPage("samples")
        capture("04-samples")

        let option = revealSamplesOption()
        XCTAssertEqual(option.value as? String, "Not selected")
        option.tap()
        XCTAssertEqual(option.value as? String, "Selected")
        app.buttons["welcome.back"].tap()
        waitForPage("content")
        tapPrimary()
        waitForPage("samples")
        XCTAssertEqual(revealSamplesOption().value as? String, "Selected")

        XCTAssertFalse(app.buttons["welcome.skip"].exists)
        app.scrollViews["welcome.content.samples"].swipeLeft()
        XCTAssertFalse(app.staticTexts["example.samplesQueued"].exists)
        XCTAssertTrue(app.buttons["welcome.primary"].waitForExistence(timeout: 3))
        XCTAssertEqual(app.buttons["welcome.primary"].label, "Get Started")
        tapPrimary()
        XCTAssertTrue(app.staticTexts["example.samplesQueued"].waitForExistence(timeout: 5))
        XCTAssertFalse(app.buttons["welcome.primary"].exists)
    }

    func testSkipDiscardsCheckedSamples() {
        advanceToSamples()
        revealSamplesOption().tap()
        app.buttons["welcome.back"].tap()
        waitForPage("content")
        app.buttons["welcome.skip"].tap()
        XCTAssertTrue(app.staticTexts["example.emptyState"].waitForExistence(timeout: 5))
        XCTAssertFalse(app.staticTexts["example.samplesQueued"].exists)
    }

    func testUncheckedCompletionAndReplayStartFresh() {
        advanceToSamples()
        XCTAssertEqual(revealSamplesOption().value as? String, "Not selected")
        tapPrimary()
        XCTAssertTrue(app.staticTexts["example.emptyState"].waitForExistence(timeout: 5))

        let replay = app.buttons["example.replay"]
        for _ in 0..<4 where !replay.isHittable {
            app.swipeUp()
        }
        XCTAssertTrue(replay.isHittable)
        replay.tap()
        waitForPage("welcome")
        advanceToSamples()
        XCTAssertEqual(revealSamplesOption().value as? String, "Not selected")
    }

    // MARK: - Accessibility & Rotation

    func testLargeTextRemainsUsableAfterRotation() {
        app.terminate()
        app.launchArguments += ["-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityXXXL"]
        app.launch()
        XCUIDevice.shared.orientation = .landscapeLeft
        defer { XCUIDevice.shared.orientation = .portrait }
        for page in ["features", "content", "samples"] {
            tapPrimary()
            XCTAssertTrue(app.scrollViews["welcome.content.\(page)"].waitForExistence(timeout: 5))
        }
        let option = revealSamplesOption()
        option.tap()
        XCTAssertEqual(option.value as? String, "Selected")
        capture("05-accessibility-landscape")
        tapPrimary()
        XCTAssertTrue(app.staticTexts["example.samplesQueued"].waitForExistence(timeout: 5))
    }

    // MARK: - Test Helpers

    private func capture(_ name: String) {
        // Capture the display after rotation; an app-frame crop can retain stale bounds.
        let attachment = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
    }

    private func advanceToSamples() {
        for page in ["features", "content", "samples"] {
            tapPrimary()
            waitForPage(page)
        }
    }

    /// Waits for page transitions to finish before tapping Continue or Get Started.
    private func tapPrimary() {
        let primary = app.buttons["welcome.primary"]
        let enabled = XCTNSPredicateExpectation(
            predicate: NSPredicate(format: "enabled == true AND hittable == true"), object: primary
        )
        XCTAssertEqual(XCTWaiter.wait(for: [enabled], timeout: 5), .completed)
        primary.tap()
    }

    private func waitForPage(_ id: String) {
        let title = app.staticTexts["welcome.title.\(id)"]
        XCTAssertTrue(title.waitForExistence(timeout: 5))
        let visible = XCTNSPredicateExpectation(predicate: NSPredicate(format: "hittable == true"), object: title)
        XCTAssertEqual(XCTWaiter.wait(for: [visible], timeout: 5), .completed)
    }

    /// Scrolls within the page so the option is reachable at large text sizes and in landscape.
    private func revealSamplesOption() -> XCUIElement {
        let option = app.buttons["welcome.option.samples.addSamples"]
        let scroll = app.scrollViews["welcome.content.samples"]
        for _ in 0..<5 where !option.isHittable {
            scroll.swipeUp()
        }
        XCTAssertTrue(option.isHittable)
        return option
    }
}
