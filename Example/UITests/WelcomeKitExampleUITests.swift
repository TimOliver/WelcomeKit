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
        XCTAssertFalse(option.isSelected)
        option.tap()
        XCTAssertTrue(option.isSelected)
        backButton.tap()
        waitForPage("content")
        tapPrimary()
        waitForPage("samples")
        XCTAssertTrue(revealSamplesOption().isSelected)

        // The last page has no Skip, and swiping past it doesn't finish the flow.
        XCTAssertFalse(app.buttons["welcome.skip"].exists)
        app.scrollViews["welcome.content.samples"].swipeLeft()
        XCTAssertFalse(app.cells["example.result.status"].exists)

        // Only Get Started finishes the flow and reports the selected answer.
        XCTAssertTrue(app.buttons["welcome.primary"].waitForExistence(timeout: 3))
        XCTAssertEqual(app.buttons["welcome.primary"].label, "Get Started")
        tapPrimary()
        waitForHome(status: "Completed", starterProjects: "Added")
        capture("06-home-selected")
    }

    func testSkipReportsSkippedInsteadOfPendingSelections() {
        // Select the option, then step back to a page that still offers Skip.
        advanceToSamples()
        revealSamplesOption().tap()
        backButton.tap()
        waitForPage("content")

        // Skipping keeps the Results section visible and discards the pending selection.
        app.buttons["welcome.skip"].tap()
        waitForHome(status: "Skipped", starterProjects: "No selection")
        capture("07-home-skipped")
    }

    func testPresentAgainClearsSelectionsAndShowsTheLatestCompletedAnswer() {
        // Finish the flow once with the option selected.
        advanceToSamples()
        let option = revealSamplesOption()
        XCTAssertFalse(option.isSelected)
        option.tap()
        tapPrimary()
        waitForHome(status: "Completed", starterProjects: "Added")

        // Presenting again clears the selection, and finishing again shows the new answer.
        presentButton.tap()
        waitForPage("welcome")
        advanceToSamples()
        XCTAssertFalse(revealSamplesOption().isSelected)
        tapPrimary()
        waitForHome(status: "Completed", starterProjects: "Not added")
    }

    func testLargeTitleReturnsAfterDismissingInLandscape() {
        addTeardownBlock { @MainActor in XCUIDevice.shared.orientation = .portrait }
        XCUIDevice.shared.orientation = .landscapeLeft
        app.buttons["welcome.skip"].tap()
        XCTAssertTrue(app.cells["example.result.status"].waitForExistence(timeout: 5))

        // Present and dismiss again while the navigation bar is using its compact title.
        presentButton.tap()
        waitForPage("welcome")
        app.buttons["welcome.skip"].tap()
        XCTAssertTrue(app.cells["example.result.status"].waitForExistence(timeout: 5))
        XCUIDevice.shared.orientation = .portrait
        capture("home-portrait")
        waitForHome(status: "Skipped", starterProjects: "No selection")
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
        XCTAssertTrue(option.isSelected)
        capture("05-accessibility-landscape")
        tapPrimary()
        waitForHome(status: "Completed", starterProjects: "Added")

        // The results can scroll independently of the replay button at the largest text size.
        let buttonFrame = presentButton.frame
        for identifier in ["example.result.status", "example.result.samples"] {
            let row = app.cells[identifier]
            for _ in 0..<8 where !row.isHittable || row.frame.maxY > buttonFrame.minY {
                scrollHomeUp(above: buttonFrame)
            }
            XCTAssertTrue(row.isHittable)
            XCTAssertLessThanOrEqual(row.frame.maxY, buttonFrame.minY)
        }

        // The button stays in place and returns to the first page.
        XCTAssertEqual(presentButton.frame, buttonFrame)
        capture("08-home-accessibility-landscape")
        presentButton.tap()
        XCTAssertTrue(app.scrollViews["welcome.content.welcome"].waitForExistence(timeout: 5))
    }

    // MARK: - Test Helpers

    /// Back is hidden on the first page, so it only exists once the flow has moved forward.
    private var backButton: XCUIElement {
        app.buttons["welcome.back"]
    }

    /// The replay action is always in reach once the flow has finished.
    private var presentButton: XCUIElement {
        app.buttons["example.present"]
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

    /// Waits for a page to settle. A tap during a page change redirects it from wherever the
    /// pages are, so each action waits for its page to fill the screen before the next.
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

    /// Checks the native navigation title and the latest outcome listed by the host.
    /// - Parameters:
    ///   - status: The expected Status row value.
    ///   - starterProjects: The expected Starter projects row value.
    private func waitForHome(status: String, starterProjects: String) {
        // The home screen shows its title and the expected status.
        XCTAssertTrue(app.navigationBars["WelcomeKit"].waitForExistence(timeout: 5))
        // An unscrolled portrait table should show its large title above the description.
        // The bar itself still exists when the title collapses or slides offscreen.
        if XCUIDevice.shared.orientation == .portrait {
            let title = app.staticTexts["WelcomeKit"].firstMatch
            let description = app.staticTexts["example.description"]
            XCTAssertTrue(title.waitForExistence(timeout: 3))
            XCTAssertTrue(description.exists)
            let frame = title.frame
            XCTAssertTrue(app.frame.contains(frame))
            XCTAssertEqual(frame.minX, description.frame.minX, accuracy: 2)
            XCTAssertLessThanOrEqual(frame.maxY, description.frame.minY)
        }
        let statusRow = app.cells["example.result.status"]
        XCTAssertTrue(statusRow.waitForExistence(timeout: 5))
        XCTAssertEqual(statusRow.label, "Status")
        XCTAssertEqual(statusRow.value as? String, status)

        let samplesRow = app.cells["example.result.samples"]
        XCTAssertTrue(samplesRow.exists)
        XCTAssertEqual(samplesRow.label, "Starter projects")
        XCTAssertEqual(samplesRow.value as? String, starterProjects)

        // Present Again is available, and the flow's controls are gone.
        XCTAssertTrue(presentButton.waitForExistence(timeout: 5))
        XCTAssertTrue(presentButton.isHittable)
        XCTAssertEqual(presentButton.label, "Present Again")
        XCTAssertFalse(app.buttons["welcome.primary"].exists)
    }

    /// Start the drag above the floating button so the table receives the gesture.
    private func scrollHomeUp(above buttonFrame: CGRect) {
        let table = app.tables["example.home"]
        let start = table.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0))
            .withOffset(CGVector(dx: 0, dy: buttonFrame.minY - table.frame.minY - 16))
        let end = table.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.25))
        start.press(forDuration: 0.05, thenDragTo: end)
    }

    /// Scrolls within the page so the option is reachable at large text sizes and in landscape.
    private func revealSamplesOption() -> XCUIElement {
        let option = app.buttons["welcome.option.samples.addSamples"]
        let page = app.scrollViews["welcome.content.samples"]
        for _ in 0..<8 where !option.isHittable {
            // Target the page's display on a folding phone. Drag through the middle of
            // the viewport to avoid the controls, which can sit along either edge.
            let start = page.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.65))
            let end = page.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.25))
            start.press(forDuration: 0.05, thenDragTo: end)
        }
        XCTAssertTrue(option.isHittable)
        return option
    }
}
