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

        XCTAssertEqual(WelcomeFlowState.validate(pages), .duplicateOptionID("sync"))
    }

    @MainActor
    func testRejectsDuplicateOptionIDsOnDifferentPages() {
        let pages = [
            optionsPage("first", choices: [option("enabled", selected: true)]),
            optionsPage("second", choices: [option("enabled", selected: false)])
        ]

        XCTAssertEqual(WelcomeFlowState.validate(pages), .duplicateOptionID("enabled"))
    }

    @MainActor
    func testAcceptsUniquePageIDsAndOptionIDs() {
        let pages = [
            page("intro"),
            optionsPage("first", choices: [option("sync", selected: true)]),
            optionsPage("second", choices: [option("analytics", selected: false)])
        ]

        XCTAssertNil(WelcomeFlowState.validate(pages))
    }

    // MARK: - Pending Answers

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
        XCTAssertEqual(state.selections, ["sync": true, "analytics": false])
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

        state.setSelection(false, optionID: "sync")
        state.setSelection(true, optionID: "samples")
        XCTAssertTrue(state.move(to: 1))
        state.setSelection(true, optionID: "analytics")
        XCTAssertTrue(state.move(to: 0))
        XCTAssertEqual(state.selections, ["sync": false, "samples": true, "analytics": true])

        state.setSelection(false, optionID: "samples")
        XCTAssertTrue(state.move(to: 2))
        let result = try XCTUnwrap(state.complete())
        guard case .completed(let answers) = result else {
            return XCTFail("The last page should produce completed answers.")
        }
        XCTAssertEqual(answers.values, ["sync": false, "samples": false, "analytics": true])
        XCTAssertEqual(answers["sync"], false)
        XCTAssertEqual(answers["analytics"], true)
        XCTAssertNil(answers["unknown"])
        XCTAssertEqual(answers.selectedOptions, ["analytics"])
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

        state.setSelection(true, optionID: "missing")

        XCTAssertEqual(state.selections, ["sync": false])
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
        XCTAssertEqual(state.complete(), .completed(WelcomeAnswers(values: ["sync": true])))
        XCTAssertTrue(state.isFinished)
        XCTAssertNil(state.complete())
        XCTAssertNil(state.skip())
        XCTAssertFalse(state.move(to: 0))
        state.setSelection(false, optionID: "sync")
        XCTAssertEqual(state.selections["sync"], true)
    }

    @MainActor
    func testSkipProducesNoAnswersAndPreventsLaterCompletionOrMutation() {
        let state = WelcomeFlowState(pages: [
            optionsPage("settings", choices: [option("sync", selected: false)]),
            page("last")
        ])
        state.setSelection(true, optionID: "sync")

        XCTAssertEqual(state.skip(), .skipped)
        XCTAssertTrue(state.isFinished)
        XCTAssertNil(state.skip())
        XCTAssertNil(state.complete())
        XCTAssertFalse(state.move(to: 1))
        XCTAssertEqual(state.index, 0)
        state.setSelection(false, optionID: "sync")
        XCTAssertEqual(state.selections["sync"], true)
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
        firstPresentation.setSelection(false, optionID: "sync")
        firstPresentation.setSelection(true, optionID: "analytics")
        XCTAssertTrue(firstPresentation.move(to: 1))
        XCTAssertNotNil(firstPresentation.complete())

        let nextPresentation = WelcomeFlowState(pages: pages)

        XCTAssertEqual(nextPresentation.index, 0)
        XCTAssertFalse(nextPresentation.isFinished)
        XCTAssertEqual(nextPresentation.selections, ["sync": true, "analytics": false])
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
    private func page(_ id: WelcomePage.ID) -> WelcomePage {
        WelcomePage(id: id, title: .plain(id.rawValue))
    }

    @MainActor
    private func optionsPage(_ id: WelcomePage.ID, choices: [WelcomeOption]) -> WelcomePage {
        WelcomePage(id: id, title: .plain(id.rawValue), options: choices)
    }

    private func option(_ id: WelcomeOption.ID, selected: Bool) -> WelcomeOption {
        WelcomeOption(id: id, title: id.rawValue, initiallySelected: selected)
    }
}
