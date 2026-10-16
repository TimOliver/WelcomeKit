import XCTest

final class WelcomeKitExampleUITests: XCTestCase {

    // MARK: - Test Setup

    private var app: XCUIApplication!

    override func setUpWithError() throws {
        continueAfterFailure = false
        XCUIDevice.shared.orientation = .portrait
        app = XCUIApplication()
        app.launch()
        waitForPage("welcome")
    }

    // MARK: - Onboarding Flow

    func testSelectionSurvivesNavigationAndOnlyGetStartedReportsAnswers() {
        capture("01-welcome")
        XCTAssertFalse(backButton.exists)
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
        backButton.tap()
        waitForPage("content")
        tapPrimary()
        waitForPage("samples")
        XCTAssertEqual(revealSamplesOption().value as? String, "Selected")

        XCTAssertFalse(app.buttons["welcome.skip"].exists)
        app.scrollViews["welcome.content.samples"].swipeLeft()
        XCTAssertFalse(app.staticTexts["example.result"].exists)
        XCTAssertTrue(app.buttons["welcome.primary"].waitForExistence(timeout: 3))
        XCTAssertEqual(app.buttons["welcome.primary"].label, "Get Started")
        tapPrimary()
        waitForHome(result: "Add starter projects: Yes")
        capture("06-home-selected")
    }

    func testSkipReportsSkippedInsteadOfPendingSelections() {
        advanceToSamples()
        revealSamplesOption().tap()
        backButton.tap()
        waitForPage("content")
        app.buttons["welcome.skip"].tap()
        waitForHome(result: "Skipped")
        capture("07-home-skipped")
    }

    func testStartOverClearsSelectionsAndShowsTheLatestCompletedAnswer() {
        advanceToSamples()
        let option = revealSamplesOption()
        XCTAssertEqual(option.value as? String, "Not selected")
        option.tap()
        tapPrimary()
        waitForHome(result: "Add starter projects: Yes")

        revealStartOverButton().tap()
        waitForPage("welcome")
        advanceToSamples()
        XCTAssertEqual(revealSamplesOption().value as? String, "Not selected")
        tapPrimary()
        waitForHome(result: "Add starter projects: No")
    }

    // MARK: - Accessibility & Rotation

    func testLargeTextRemainsUsableAfterRotation() {
        app.terminate()
        app.launchArguments += ["-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityXXXL"]
        app.launch()
        XCUIDevice.shared.orientation = .landscapeLeft
        // A failure stops the test without running Swift defers, so restore the orientation in a
        // teardown block. Otherwise every later test would start in landscape.
        addTeardownBlock { @MainActor in XCUIDevice.shared.orientation = .portrait }
        for page in ["features", "content", "samples"] {
            tapPrimary()
            XCTAssertTrue(app.scrollViews["welcome.content.\(page)"].waitForExistence(timeout: 5))
        }
        let option = revealSamplesOption()
        option.tap()
        XCTAssertEqual(option.value as? String, "Selected")
        capture("05-accessibility-landscape")
        tapPrimary()
        waitForHome(result: "Add starter projects: Yes")

        let result = app.staticTexts["example.result"]
        for _ in 0..<4 where !result.isHittable {
            app.swipeUp()
        }
        XCTAssertTrue(result.isHittable)
        let startOver = revealStartOverButton()
        capture("08-home-accessibility-landscape")
        startOver.tap()
        XCTAssertTrue(app.scrollViews["welcome.content.welcome"].waitForExistence(timeout: 5))
    }

    // MARK: - Test Helpers

    /// Back is hidden on the first page, so it only exists once the flow has moved forward.
    private var backButton: XCUIElement {
        app.buttons["welcome.back"]
    }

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

    /// Waits for a page to settle. Continue stays enabled during transitions but ignores taps
    /// until the page lands, so the next action must wait for the page to fill the screen.
    private func waitForPage(_ id: String) {
        let title = app.staticTexts["welcome.title.\(id)"]
        XCTAssertTrue(title.waitForExistence(timeout: 5))
        let visible = XCTNSPredicateExpectation(predicate: NSPredicate(format: "hittable == true"), object: title)
        XCTAssertEqual(XCTWaiter.wait(for: [visible], timeout: 5), .completed)

        // A settled page lines up with the horizontally paged container.
        let page = app.scrollViews["welcome.content.\(id)"]
        let pages = app.scrollViews["welcome.pages"]
        let deadline = Date().addingTimeInterval(5)
        while abs(page.frame.minX - pages.frame.minX) > 0.5, Date() < deadline {
            RunLoop.current.run(until: Date().addingTimeInterval(0.05))
        }
        XCTAssertEqual(page.frame.minX, pages.frame.minX, accuracy: 0.5, "\(id) did not settle")
    }

    /// Checks the native navigation title and the latest outcome shown by the host.
    private func waitForHome(result expectedResult: String) {
        XCTAssertTrue(app.navigationBars["WelcomeKit"].waitForExistence(timeout: 5))
        let result = app.staticTexts["example.result"]
        XCTAssertTrue(result.waitForExistence(timeout: 5))
        XCTAssertEqual(result.label, expectedResult)
        let startOver = app.buttons["example.startOver"]
        XCTAssertTrue(startOver.waitForExistence(timeout: 5))
        XCTAssertEqual(startOver.label, "Start Over")
        XCTAssertFalse(app.buttons["welcome.primary"].exists)
    }

    /// Keeps the host's action reachable when larger text needs vertical scrolling.
    private func revealStartOverButton() -> XCUIElement {
        let button = app.buttons["example.startOver"]
        for _ in 0..<4 where !button.isHittable {
            app.swipeUp()
        }
        XCTAssertTrue(button.isHittable)
        return button
    }

    /// Scrolls within the page so the option is reachable at large text sizes and in landscape.
    private func revealSamplesOption() -> XCUIElement {
        let option = app.buttons["welcome.option.samples.addSamples"]
        for _ in 0..<8 where !option.isHittable {
            dragPageContentUp()
        }
        XCTAssertTrue(option.isHittable)
        return option
    }

    /// Drags page content up from just above the page dots toward the top of the pages. On short
    /// screens Back sits in the bottom bar too, so the top of the pages marks the end instead.
    /// Pages run edge to edge beneath the footer, so a swipe that begins on the
    /// primary button would press the button rather than scroll the page.
    private func dragPageContentUp() {
        let pagesFrame = app.scrollViews["welcome.pages"].frame
        let progressFrame = app.descendants(matching: .any)["welcome.progress"].firstMatch.frame
        let origin = app.coordinate(withNormalizedOffset: .zero)
        let x = progressFrame.midX
        let start = origin.withOffset(CGVector(dx: x, dy: progressFrame.minY - 12))
        let end = origin.withOffset(CGVector(dx: x, dy: pagesFrame.minY + pagesFrame.height * 0.2))
        start.press(forDuration: 0.05, thenDragTo: end)
    }
}
