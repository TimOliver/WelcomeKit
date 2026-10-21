import XCTest

final class WelcomeKitExampleUITests: XCTestCase {

    // MARK: - Test Setup

    private var app: XCUIApplication!

    override func setUpWithError() throws {
        // Stop at the first failure, and start every test in portrait.
        continueAfterFailure = false
        XCUIDevice.shared.orientation = .portrait

        // Launch the app and wait for the flow's first page.
        app = XCUIApplication()
        app.launch()
        waitForPage("welcome")
    }

    // MARK: - Onboarding Flow

    func testSelectionSurvivesNavigationAndOnlyGetStartedReportsAnswers() {
        // The first page shows Skip but not Back.
        capture("01-welcome")
        XCTAssertFalse(backButton.exists)
        XCTAssertTrue(app.buttons["welcome.skip"].exists)

        // Continue and a swipe both advance the flow to the samples page.
        tapPrimary()
        waitForPage("features")
        capture("02-features")
        app.scrollViews["welcome.content.features"].swipeLeft()
        waitForPage("content")
        capture("03-content")
        tapPrimary()
        waitForPage("samples")
        capture("04-samples")

        // Selecting the option survives going back a page and returning.
        let option = revealSamplesOption()
        XCTAssertEqual(option.value as? String, "Not selected")
        option.tap()
        XCTAssertEqual(option.value as? String, "Selected")
        backButton.tap()
        waitForPage("content")
        tapPrimary()
        waitForPage("samples")
        XCTAssertEqual(revealSamplesOption().value as? String, "Selected")

        // The last page has no Skip, and swiping past it doesn't finish the flow.
        XCTAssertFalse(app.buttons["welcome.skip"].exists)
        app.scrollViews["welcome.content.samples"].swipeLeft()
        XCTAssertFalse(app.staticTexts["example.result"].exists)

        // Only Get Started finishes the flow and reports the selected answer.
        XCTAssertTrue(app.buttons["welcome.primary"].waitForExistence(timeout: 3))
        XCTAssertEqual(app.buttons["welcome.primary"].label, "Get Started")
        tapPrimary()
        waitForHome(result: "Add starter projects: Yes")
        capture("06-home-selected")
    }

    func testSkipReportsSkippedInsteadOfPendingSelections() {
        // Select the option, then step back to a page that still offers Skip.
        advanceToSamples()
        revealSamplesOption().tap()
        backButton.tap()
        waitForPage("content")

        // Skipping reports a plain skip rather than the pending selection.
        app.buttons["welcome.skip"].tap()
        waitForHome(result: "Skipped")
        capture("07-home-skipped")
    }

    func testStartOverClearsSelectionsAndShowsTheLatestCompletedAnswer() {
        // Finish the flow once with the option selected.
        advanceToSamples()
        let option = revealSamplesOption()
        XCTAssertEqual(option.value as? String, "Not selected")
        option.tap()
        tapPrimary()
        waitForHome(result: "Add starter projects: Yes")

        // Starting over clears the selection, and finishing again shows the new answer.
        revealStartOverButton().tap()
        waitForPage("welcome")
        advanceToSamples()
        XCTAssertEqual(revealSamplesOption().value as? String, "Not selected")
        tapPrimary()
        waitForHome(result: "Add starter projects: No")
    }

    // MARK: - Accessibility & Rotation

    func testLargeTextRemainsUsableAfterRotation() {
        // Relaunch at the largest accessibility text size, then rotate to landscape.
        app.terminate()
        app.launchArguments += ["-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityXXXL"]
        app.launch()
        XCUIDevice.shared.orientation = .landscapeLeft

        // A failure stops the test without running Swift defers, so restore the orientation in a
        // teardown block. Otherwise every later test would start in landscape.
        addTeardownBlock { @MainActor in XCUIDevice.shared.orientation = .portrait }

        // Continue still reaches each page at this size.
        for page in ["features", "content", "samples"] {
            tapPrimary()
            XCTAssertTrue(app.scrollViews["welcome.content.\(page)"].waitForExistence(timeout: 5))
        }

        // The option can be scrolled to, selected, and submitted.
        let option = revealSamplesOption()
        option.tap()
        XCTAssertEqual(option.value as? String, "Selected")
        capture("05-accessibility-landscape")
        tapPrimary()
        waitForHome(result: "Add starter projects: Yes")

        // The home screen's result can be scrolled into view.
        let result = app.staticTexts["example.result"]
        for _ in 0..<4 where !result.isHittable {
            app.swipeUp()
        }
        XCTAssertTrue(result.isHittable)

        // Start Over is reachable too, and returns to the first page.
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
        // Wait until the button can be tapped, then tap it.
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
        // The page's title exists and is on screen.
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
        // The home screen shows its title and the expected outcome.
        XCTAssertTrue(app.navigationBars["WelcomeKit"].waitForExistence(timeout: 5))
        let result = app.staticTexts["example.result"]
        XCTAssertTrue(result.waitForExistence(timeout: 5))
        XCTAssertEqual(result.label, expectedResult)

        // Start Over is available, and the flow's controls are gone.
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
        // Read the frames of the pages and the page dots.
        let pagesFrame = app.scrollViews["welcome.pages"].frame
        let progressFrame = app.descendants(matching: .any)["welcome.progress"].firstMatch.frame

        // Drag from just above the dots to near the top of the pages, in screen coordinates.
        let origin = app.coordinate(withNormalizedOffset: .zero)
        let x = progressFrame.midX
        let start = origin.withOffset(CGVector(dx: x, dy: progressFrame.minY - 12))
        let end = origin.withOffset(CGVector(dx: x, dy: pagesFrame.minY + pagesFrame.height * 0.2))
        start.press(forDuration: 0.05, thenDragTo: end)
    }
}
