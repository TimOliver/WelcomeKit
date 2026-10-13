import XCTest
@testable import WelcomeKit

final class WelcomeFlowStateTests: XCTestCase {

    // MARK: - Configuration Validation

    @MainActor
    func testRejectsAnEmptyFlow() {
        XCTAssertThrowsError(try WelcomeFlowState(pages: [])) { error in
            XCTAssertEqual(error as? WelcomeConfigurationError, .emptyPages)
        }
    }

    @MainActor
    func testRejectsAnEmptyPageID() {
        XCTAssertThrowsError(try WelcomeFlowState(pages: [informationPage("")])) { error in
            XCTAssertEqual(error as? WelcomeConfigurationError, .emptyPageID)
        }
    }

    @MainActor
    func testRejectsDuplicatePageIDsAcrossTemplates() {
        let pages = [informationPage("same"), welcomePage("same")]

        XCTAssertThrowsError(try WelcomeFlowState(pages: pages)) { error in
            XCTAssertEqual(error as? WelcomeConfigurationError, .duplicatePageID("same"))
        }
    }

    @MainActor
    func testRejectsAnEmptyOptionID() {
        let page = optionsPage("settings", choices: [option("", selected: false)])

        XCTAssertThrowsError(try WelcomeFlowState(pages: [page])) { error in
            XCTAssertEqual(error as? WelcomeConfigurationError, .emptyOptionID(pageID: "settings"))
        }
    }

    @MainActor
    func testRejectsDuplicateOptionIDsWhenTheFirstValueIsFalse() {
        let page = optionsPage("settings", choices: [
            option("sync", selected: false), option("sync", selected: true)
        ])

        XCTAssertThrowsError(try WelcomeFlowState(pages: [page])) { error in
            XCTAssertEqual(error as? WelcomeConfigurationError,
                           .duplicateOptionID(pageID: "settings", optionID: "sync"))
        }
    }

    // MARK: - Pending Answers

    @MainActor
    func testOptionIDsAreScopedToTheirPage() throws {
        let state = try WelcomeFlowState(pages: [
            optionsPage("first", choices: [option("enabled", selected: true)]),
            optionsPage("second", choices: [option("enabled", selected: false)])
        ])

        state.setSelection(false, pageID: "first", optionID: "enabled")

        XCTAssertEqual(state.selections, [
            "first": ["enabled": false],
            "second": ["enabled": false]
        ])
        state.setSelection(true, pageID: "second", optionID: "enabled")
        XCTAssertEqual(state.selections["first"]?["enabled"], false)
        XCTAssertEqual(state.selections["second"]?["enabled"], true)
    }

    @MainActor
    func testInitialAnswersIncludeBothCheckedAndUncheckedOptions() throws {
        let state = try WelcomeFlowState(pages: [
            welcomePage("intro"),
            optionsPage("settings", choices: [
                option("sync", selected: true), option("analytics", selected: false)
            ]),
            optionsPage("empty", choices: [])
        ])

        XCTAssertEqual(state.index, 0)
        XCTAssertFalse(state.isFinished)
        XCTAssertFalse(state.isLastPage)
        XCTAssertEqual(state.selections, ["settings": ["sync": true, "analytics": false]])
    }

    @MainActor
    func testAnswersSurviveBackwardNavigationAndCompletionIncludesUncheckedValues() throws {
        let state = try WelcomeFlowState(pages: [
            optionsPage("library", choices: [
                option("sync", selected: true), option("samples", selected: false)
            ]),
            optionsPage("privacy", choices: [option("analytics", selected: false)]),
            informationPage("finish")
        ])

        state.setSelection(false, pageID: "library", optionID: "sync")
        state.setSelection(true, pageID: "library", optionID: "samples")
        XCTAssertTrue(state.move(to: 1))
        state.setSelection(true, pageID: "privacy", optionID: "analytics")
        XCTAssertTrue(state.move(to: 0))
        XCTAssertEqual(state.selections["library"], ["sync": false, "samples": true])
        XCTAssertEqual(state.selections["privacy"], ["analytics": true])

        state.setSelection(false, pageID: "library", optionID: "samples")
        XCTAssertTrue(state.move(to: 2))
        let result = try XCTUnwrap(state.complete())
        guard case .completed(let answers) = result else {
            return XCTFail("The last page should produce completed answers.")
        }
        XCTAssertEqual(answers.values, [
            "library": ["sync": false, "samples": false],
            "privacy": ["analytics": true]
        ])
        XCTAssertEqual(answers["library", "sync"], false)
        XCTAssertNil(answers["finish", "sync"])
        XCTAssertNil(answers["library", "unknown"])
    }

    // MARK: - Invalid State Changes

    @MainActor
    func testOutOfRangeNavigationLeavesTheCurrentPageUnchanged() throws {
        let state = try WelcomeFlowState(pages: [informationPage("first"), informationPage("last")])

        XCTAssertFalse(state.move(to: -1))
        XCTAssertEqual(state.index, 0)
        XCTAssertTrue(state.move(to: 1))
        XCTAssertFalse(state.move(to: 2))
        XCTAssertEqual(state.index, 1)
        XCTAssertTrue(state.isLastPage)
        XCTAssertTrue(state.move(to: 0))
        XCTAssertFalse(state.isLastPage)
    }

    @MainActor
    func testUnknownSelectionIDsCannotCreateAnswers() throws {
        let state = try WelcomeFlowState(pages: [
            informationPage("intro"),
            optionsPage("settings", choices: [option("sync", selected: false)])
        ])

        state.setSelection(true, pageID: "missing", optionID: "sync")
        state.setSelection(true, pageID: "intro", optionID: "sync")
        state.setSelection(true, pageID: "settings", optionID: "missing")

        XCTAssertEqual(state.selections, ["settings": ["sync": false]])
    }

    // MARK: - Flow Completion

    @MainActor
    func testCompletionIsAvailableOnlyOnTheLastPageAndCanHappenOnlyOnce() throws {
        let state = try WelcomeFlowState(pages: [
            informationPage("intro"),
            optionsPage("settings", choices: [option("sync", selected: true)])
        ])

        XCTAssertNil(state.complete())
        XCTAssertFalse(state.isFinished)
        XCTAssertTrue(state.move(to: 1))
        XCTAssertEqual(state.complete(), .completed(WelcomeAnswers(values: ["settings": ["sync": true]])))
        XCTAssertTrue(state.isFinished)
        XCTAssertNil(state.complete())
        XCTAssertNil(state.skip())
        XCTAssertFalse(state.move(to: 0))
        state.setSelection(false, pageID: "settings", optionID: "sync")
        XCTAssertEqual(state.selections["settings"]?["sync"], true)
    }

    @MainActor
    func testSkipProducesNoAnswersAndPreventsLaterCompletionOrMutation() throws {
        let state = try WelcomeFlowState(pages: [
            optionsPage("settings", choices: [option("sync", selected: false)]),
            welcomePage("last")
        ])
        state.setSelection(true, pageID: "settings", optionID: "sync")

        XCTAssertEqual(state.skip(), .skipped)
        XCTAssertTrue(state.isFinished)
        XCTAssertNil(state.skip())
        XCTAssertNil(state.complete())
        XCTAssertFalse(state.move(to: 1))
        XCTAssertEqual(state.index, 0)
        state.setSelection(false, pageID: "settings", optionID: "sync")
        XCTAssertEqual(state.selections["settings"]?["sync"], true)
    }

    @MainActor
    func testSkipIsUnavailableOnTheLastPageWithoutFinishingTheFlow() throws {
        let state = try WelcomeFlowState(pages: [informationPage("first"), informationPage("last")])
        XCTAssertTrue(state.move(to: 1))

        XCTAssertNil(state.skip())
        XCTAssertFalse(state.isFinished)
        XCTAssertTrue(state.move(to: 0))
        XCTAssertEqual(state.skip(), .skipped)
    }

    @MainActor
    func testSinglePageFlowCanCompleteButCannotSkip() throws {
        let state = try WelcomeFlowState(pages: [welcomePage("only")])

        XCTAssertTrue(state.isLastPage)
        XCTAssertNil(state.skip())
        XCTAssertFalse(state.isFinished)
        XCTAssertEqual(state.complete(), .completed(WelcomeAnswers(values: [:])))
        XCTAssertFalse(state.consumeWelcomeAnimation())
    }

    // MARK: - Presentation State

    @MainActor
    func testNewPresentationUsesSuppliedInitialValuesAgain() throws {
        let pages = [
            optionsPage("settings", choices: [
                option("sync", selected: true), option("analytics", selected: false)
            ]),
            informationPage("finish")
        ]
        let firstPresentation = try WelcomeFlowState(pages: pages)
        firstPresentation.setSelection(false, pageID: "settings", optionID: "sync")
        firstPresentation.setSelection(true, pageID: "settings", optionID: "analytics")
        XCTAssertTrue(firstPresentation.move(to: 1))
        XCTAssertNotNil(firstPresentation.complete())

        let nextPresentation = try WelcomeFlowState(pages: pages)

        XCTAssertEqual(nextPresentation.index, 0)
        XCTAssertFalse(nextPresentation.isFinished)
        XCTAssertEqual(nextPresentation.selections, ["settings": ["sync": true, "analytics": false]])
    }

    @MainActor
    func testWelcomeAnimationRunsOncePerWelcomePageAtItsActualIndex() throws {
        let pages = [
            informationPage("information"), welcomePage("welcome"),
            optionsPage("settings", choices: []), welcomePage("another-welcome")
        ]
        let state = try WelcomeFlowState(pages: pages)

        XCTAssertFalse(state.consumeWelcomeAnimation())
        XCTAssertTrue(state.move(to: 1))
        XCTAssertTrue(state.consumeWelcomeAnimation())
        XCTAssertFalse(state.consumeWelcomeAnimation())
        XCTAssertTrue(state.move(to: 2))
        XCTAssertFalse(state.consumeWelcomeAnimation())
        XCTAssertTrue(state.move(to: 3))
        XCTAssertTrue(state.consumeWelcomeAnimation())
        XCTAssertTrue(state.move(to: 1))
        XCTAssertFalse(state.consumeWelcomeAnimation())
        XCTAssertTrue(state.move(to: 3))
        XCTAssertFalse(state.consumeWelcomeAnimation())

        let nextPresentation = try WelcomeFlowState(pages: pages)
        XCTAssertTrue(nextPresentation.move(to: 1))
        XCTAssertTrue(nextPresentation.consumeWelcomeAnimation())
    }

    // MARK: - Page Fixtures

    @MainActor
    private func informationPage(_ id: String) -> WelcomePage {
        WelcomePage(id: id, template: .information(WelcomeContent(title: id)))
    }

    @MainActor
    private func welcomePage(_ id: String) -> WelcomePage {
        WelcomePage(id: id, template: .welcome(WelcomeContent(title: id)))
    }

    @MainActor
    private func optionsPage(_ id: String, choices: [WelcomeOption]) -> WelcomePage {
        WelcomePage(id: id, template: .options(WelcomeOptions(content: WelcomeContent(title: id),
                                                             choices: choices)))
    }

    private func option(_ id: String, selected: Bool) -> WelcomeOption {
        WelcomeOption(id: id, title: id, initiallySelected: selected)
    }
}
