import XCTest
@testable import WelcomeKit

final class WelcomeFlowStateTests: XCTestCase {

    // MARK: - Configuration Validation

    @MainActor
    func testRejectsAnEmptyFlow() {
        XCTAssertEqual(WelcomeFlowState.validate([]), .emptyPages)
    }

    @MainActor
    func testRejectsAnEmptyPageID() {
        XCTAssertEqual(WelcomeFlowState.validate([page("")]), .emptyPageID)
    }

    @MainActor
    func testRejectsDuplicatePageIDs() {
        XCTAssertEqual(WelcomeFlowState.validate([page("same"), page("same")]), .duplicatePageID("same"))
    }

    @MainActor
    func testRejectsAnEmptyOptionID() {
        let pages = [optionsPage("settings", choices: [option("", selected: false)])]

        XCTAssertEqual(WelcomeFlowState.validate(pages), .emptyOptionID(pageID: "settings"))
    }

    @MainActor
    func testRejectsDuplicateOptionIDsWhenTheFirstValueIsFalse() {
        let pages = [optionsPage("settings", choices: [
            option("sync", selected: false), option("sync", selected: true)
        ])]

        XCTAssertEqual(WelcomeFlowState.validate(pages), .duplicateOptionID(pageID: "settings", optionID: "sync"))
    }

    @MainActor
    func testAcceptsUniquePageIDsAndOptionIDsScopedToTheirPage() {
        let pages = [
            page("intro"),
            optionsPage("first", choices: [option("enabled", selected: true)]),
            optionsPage("second", choices: [option("enabled", selected: false)])
        ]

        XCTAssertNil(WelcomeFlowState.validate(pages))
    }

    // MARK: - Pending Answers

    @MainActor
    func testOptionIDsAreScopedToTheirPage() {
        let state = WelcomeFlowState(pages: [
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
    func testInitialAnswersIncludeBothCheckedAndUncheckedOptions() {
        let state = WelcomeFlowState(pages: [
            page("intro"),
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
        let state = WelcomeFlowState(pages: [
            optionsPage("library", choices: [
                option("sync", selected: true), option("samples", selected: false)
            ]),
            optionsPage("privacy", choices: [option("analytics", selected: false)]),
            page("finish")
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
    func testOutOfRangeNavigationLeavesTheCurrentPageUnchanged() {
        let state = WelcomeFlowState(pages: [page("first"), page("last")])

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
    func testUnknownSelectionIDsCannotCreateAnswers() {
        let state = WelcomeFlowState(pages: [
            page("intro"),
            optionsPage("settings", choices: [option("sync", selected: false)])
        ])

        state.setSelection(true, pageID: "missing", optionID: "sync")
        state.setSelection(true, pageID: "intro", optionID: "sync")
        state.setSelection(true, pageID: "settings", optionID: "missing")

        XCTAssertEqual(state.selections, ["settings": ["sync": false]])
    }

    // MARK: - Flow Completion

    @MainActor
    func testCompletionIsAvailableOnlyOnTheLastPageAndCanHappenOnlyOnce() {
        let state = WelcomeFlowState(pages: [
            page("intro"),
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
    func testSkipProducesNoAnswersAndPreventsLaterCompletionOrMutation() {
        let state = WelcomeFlowState(pages: [
            optionsPage("settings", choices: [option("sync", selected: false)]),
            page("last")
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
    func testSkipIsUnavailableOnTheLastPageWithoutFinishingTheFlow() {
        let state = WelcomeFlowState(pages: [page("first"), page("last")])
        XCTAssertTrue(state.move(to: 1))

        XCTAssertNil(state.skip())
        XCTAssertFalse(state.isFinished)
        XCTAssertTrue(state.move(to: 0))
        XCTAssertEqual(state.skip(), .skipped)
    }

    @MainActor
    func testSinglePageFlowCanCompleteButCannotSkip() {
        let state = WelcomeFlowState(pages: [page("only")])

        XCTAssertTrue(state.isLastPage)
        XCTAssertNil(state.skip())
        XCTAssertFalse(state.isFinished)
        XCTAssertEqual(state.complete(), .completed(WelcomeAnswers(values: [:])))
        XCTAssertFalse(state.consumeEntranceAnimation())
    }

    // MARK: - Presentation State

    @MainActor
    func testNewPresentationUsesSuppliedInitialValuesAgain() {
        let pages = [
            optionsPage("settings", choices: [
                option("sync", selected: true), option("analytics", selected: false)
            ]),
            page("finish")
        ]
        let firstPresentation = WelcomeFlowState(pages: pages)
        firstPresentation.setSelection(false, pageID: "settings", optionID: "sync")
        firstPresentation.setSelection(true, pageID: "settings", optionID: "analytics")
        XCTAssertTrue(firstPresentation.move(to: 1))
        XCTAssertNotNil(firstPresentation.complete())

        let nextPresentation = WelcomeFlowState(pages: pages)

        XCTAssertEqual(nextPresentation.index, 0)
        XCTAssertFalse(nextPresentation.isFinished)
        XCTAssertEqual(nextPresentation.selections, ["settings": ["sync": true, "analytics": false]])
    }

    // MARK: - Entrance Animation

    @MainActor
    func testEntranceAnimationRunsOncePerPresentationOnTheFirstPage() {
        let pages = [page("first"), page("second"), page("third")]
        let state = WelcomeFlowState(pages: pages)

        XCTAssertTrue(state.consumeEntranceAnimation())
        XCTAssertFalse(state.consumeEntranceAnimation())
        XCTAssertTrue(state.move(to: 1))
        XCTAssertFalse(state.consumeEntranceAnimation())
        XCTAssertTrue(state.move(to: 0))
        XCTAssertFalse(state.consumeEntranceAnimation())

        let nextPresentation = WelcomeFlowState(pages: pages)
        XCTAssertTrue(nextPresentation.consumeEntranceAnimation())
    }

    @MainActor
    func testEntranceAnimationWaitsForTheFirstPageWhenTheFlowStartsElsewhere() {
        let state = WelcomeFlowState(pages: [page("first"), page("second")])

        XCTAssertTrue(state.move(to: 1))
        XCTAssertFalse(state.consumeEntranceAnimation())
        XCTAssertTrue(state.move(to: 0))
        XCTAssertTrue(state.consumeEntranceAnimation())
    }

    @MainActor
    func testEntranceAnimationCanBeDisabledForTheFlow() {
        let state = WelcomeFlowState(pages: [page("first"), page("second")], animatesEntrance: false)

        XCTAssertFalse(state.consumeEntranceAnimation())
        XCTAssertTrue(state.move(to: 1))
        XCTAssertTrue(state.move(to: 0))
        XCTAssertFalse(state.consumeEntranceAnimation())
    }

    @MainActor
    func testEntranceAnimationIsUnavailableAfterTheFlowFinishes() {
        let state = WelcomeFlowState(pages: [page("only")])

        XCTAssertNotNil(state.complete())
        XCTAssertFalse(state.consumeEntranceAnimation())
    }

    // MARK: - Page Fixtures

    @MainActor
    private func page(_ id: String) -> WelcomePage {
        WelcomePage(id: id, title: id)
    }

    @MainActor
    private func optionsPage(_ id: String, choices: [WelcomeOption]) -> WelcomePage {
        WelcomePage(id: id, title: id, options: choices)
    }

    private func option(_ id: String, selected: Bool) -> WelcomeOption {
        WelcomeOption(id: id, title: id, initiallySelected: selected)
    }
}
